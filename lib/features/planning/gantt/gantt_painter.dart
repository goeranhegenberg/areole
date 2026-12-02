// Zeichnen der Gantt-Zeitachse: Kopf (Monate/Tage, KW, Jahre), Raster mit
// grauen freien Tagen (Wochenenden und Feiertage laut Map-Kalender),
// Heute-Linie, Balken mit Fortschritt, Sammelbalken, Meilenstein-Rauten,
// Abhängigkeitspfeile und Vorschau beim Ziehen. Text läuft über
// `paintText`, damit dieselben Maler auch SVG/PDF-Exporte erzeugen.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../design/areole_theme.dart';
import '../../../design/tokens.dart';
import '../../../model/mind_map.dart';
import '../../../render/vector/recording_canvas.dart' show paintText;
import '../plan_dates.dart';
import '../plan_model.dart';
import '../planning_state.dart';
import 'gantt_geometry.dart';

/// Ein gezeichneter Abhängigkeitspfeil.
class GanttDependency {
  const GanttDependency({
    required this.id,
    required this.type,
    required this.path,
    this.selected = false,
    this.highlighted = false,
  });
  final String id;
  final TaskDependency type;
  final List<Offset> path;
  final bool selected;
  final bool highlighted;
}

/// Vorschau beim Ziehen eines Balkens.
class GanttPreview {
  const GanttPreview(this.spans, {this.label, this.labelRow});
  final Map<int, PlanSpan> spans;
  final String? label;
  final int? labelRow;
}

/// Vorschau beim Verknüpfen.
class GanttLinkPreview {
  const GanttLinkPreview(this.from, this.to, {this.targetRow, this.valid = true});
  final Offset from;
  final Offset to;
  final int? targetRow;
  final bool valid;
}

TextPainter _tp(String text, TextStyle style, {double? maxWidth}) =>
    TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: maxWidth == null ? null : '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);

Color _weekendFill(AreolePalette p) =>
    p.isDark ? const Color(0xFF131C23) : const Color(0xFFF0F3F5);

// ---------------------------------------------------------------------------
// Kopf
// ---------------------------------------------------------------------------

class GanttHeaderPainter extends CustomPainter {
  GanttHeaderPainter({
    required this.dayWidth,
    required this.scrollDay,
    required this.zoom,
    required this.palette,
    required this.today,
    this.calendar = MapCalendar.standard,
  });

  final double dayWidth;
  final double scrollDay;
  final GanttZoom zoom;
  final AreolePalette palette;
  final DateTime today;

  /// Map-Kalender: freie Tage grau.
  final MapCalendar calendar;

  double _x(DateTime d) => (dayNumber(d) - scrollDay) * dayWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = p.chrome);
    final top = size.height * 0.46;
    final line = Paint()
      ..color = p.chromeLine
      ..strokeWidth = 1;
    final first = dayFromNumber(scrollDay.floor());
    final last = dayFromNumber((scrollDay + size.width / dayWidth).ceil() + 1);
    final unit = TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: p.textBody,
      fontFeatures: kTabularFigures,
    );
    final muted = unit.copyWith(color: p.textMuted, fontWeight: FontWeight.w400);
    final group = unit.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: p.text,
    );

    // Obere Zeile: Monate (Tag/Woche) bzw. Jahre (Monat).
    final groups = <(DateTime, DateTime, String)>[];
    if (zoom == GanttZoom.month) {
      for (var y = first.year; y <= last.year; y++) {
        groups.add((DateTime(y), DateTime(y + 1), '$y'));
      }
    } else {
      var m = startOfMonth(first);
      while (!m.isAfter(last)) {
        final next = DateTime(m.year, m.month + 1);
        groups.add((m, next, '${germanMonths[m.month - 1]} ${m.year}'));
        m = next;
      }
    }
    for (final (a, b, label) in groups) {
      final x0 = _x(a), x1 = _x(b);
      canvas.drawLine(Offset(x0, 0), Offset(x0, size.height), line);
      // Beschriftung klebt am linken Rand, solange die Gruppe sichtbar ist.
      final tp = _tp(label, group);
      final lx = math.max(x0, 0.0) + 8;
      if (lx + tp.width < x1 - 4 || x0 >= 0) {
        paintText(canvas, tp, Offset(math.min(lx, x1 - tp.width - 6), (top - tp.height) / 2 + 1));
      }
    }
    canvas.drawLine(Offset(0, top), Offset(size.width, top), line);

    // Untere Zeile: Tage, Kalenderwochen bzw. Monate.
    final cellTop = top;
    final cellH = size.height - top;
    switch (zoom) {
      case GanttZoom.day:
        for (var d = first; !d.isAfter(last); d = shiftDays(d, 1)) {
          final x = _x(d);
          final free = !calendar.isWorkingDay(d);
          if (free) {
            canvas.drawRect(
              Rect.fromLTWH(x, cellTop, dayWidth, cellH),
              Paint()..color = _weekendFill(p),
            );
          }
          canvas.drawLine(Offset(x, cellTop), Offset(x, size.height), line);
          final isToday = sameDay(d, today);
          final tp = _tp(
            d.day.toString().padLeft(2, '0'),
            isToday
                ? unit.copyWith(color: Colors.white, fontWeight: FontWeight.w700)
                : free
                ? muted
                : unit,
          );
          final c = Offset(x + dayWidth / 2, cellTop + cellH / 2);
          if (isToday) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromCenter(center: c, width: dayWidth - 4, height: 18),
                const Radius.circular(9),
              ),
              Paint()..color = p.accent,
            );
          }
          paintText(canvas, tp, c - Offset(tp.width / 2, tp.height / 2));
        }
      case GanttZoom.week:
        for (var d = startOfWeek(first); !d.isAfter(last); d = shiftDays(d, 7)) {
          final x = _x(d);
          canvas.drawLine(Offset(x, cellTop), Offset(x, size.height), line);
          final kw = _tp('KW ${isoWeek(d)}', unit);
          final date = _tp('${d.day}.${d.month}.', muted);
          final y = cellTop + (cellH - kw.height) / 2;
          paintText(canvas, kw, Offset(x + 7, y));
          if (7 * dayWidth > kw.width + date.width + 20) {
            paintText(canvas, date, Offset(x + 12 + kw.width, y));
          }
        }
        _todayTick(canvas, cellTop, size.height);
      case GanttZoom.month:
        for (var m = startOfMonth(first); !m.isAfter(last); m = DateTime(m.year, m.month + 1)) {
          final x = _x(m);
          final w = _x(DateTime(m.year, m.month + 1)) - x;
          canvas.drawLine(Offset(x, cellTop), Offset(x, size.height), line);
          final tp = _tp(germanMonthsShort[m.month - 1], unit);
          if (tp.width < w - 4) {
            paintText(canvas, tp, Offset(x + (w - tp.width) / 2, cellTop + (cellH - tp.height) / 2));
          }
        }
        _todayTick(canvas, cellTop, size.height);
    }
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      line,
    );
  }

  void _todayTick(Canvas canvas, double top, double bottom) {
    final x = _x(today) + dayWidth / 2;
    final path = Path()
      ..moveTo(x - 5, bottom)
      ..lineTo(x + 5, bottom)
      ..lineTo(x, bottom - 6)
      ..close();
    canvas.drawPath(path, Paint()..color = palette.accent);
  }

  @override
  bool shouldRepaint(GanttHeaderPainter old) =>
      old.dayWidth != dayWidth ||
      old.scrollDay != scrollDay ||
      old.zoom != zoom ||
      old.palette != palette ||
      old.today != today ||
      old.calendar != calendar;
}

// ---------------------------------------------------------------------------
// Zeitachse
// ---------------------------------------------------------------------------

class GanttBodyPainter extends CustomPainter {
  GanttBodyPainter({
    required this.g,
    required this.zoom,
    required this.palette,
    required this.today,
    required this.selected,
    required this.branchColor,
    required this.dependencies,
    required this.handles,
    required this.revision,
    this.hoverRow,
    this.preview,
    this.link,
    this.calendar = MapCalendar.standard,
    this.overloadedWeeks = const {},
  });

  /// Map-Kalender: freie Tage grau.
  final MapCalendar calendar;

  /// Wochen (Montag) mit überausgelasteten Ressourcen (Referenz: rosa).
  final Set<DateTime> overloadedWeeks;

  final GanttGeometry g;
  final GanttZoom zoom;
  final AreolePalette palette;
  final DateTime today;
  final Set<String> selected;
  final Color Function(int row) branchColor;
  final List<GanttDependency> dependencies;
  final Set<int> handles;
  final int revision;
  final int? hoverRow;
  final GanttPreview? preview;
  final GanttLinkPreview? link;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    canvas.clipRect(Offset.zero & size);
    final clip = canvas.getLocalClipBounds().intersect(Offset.zero & size);
    final first = math.max(0, g.rowAt(clip.top));
    final last = math.min(g.rows.length - 1, g.rowAt(clip.bottom));
    final firstDay = dayFromNumber(g.scrollDay.floor());
    final lastDay = dayFromNumber((g.scrollDay + size.width / g.dayWidth).ceil() + 1);
    final line = Paint()
      ..color = p.chromeLine.withValues(alpha: p.isDark ? 0.7 : 0.75)
      ..strokeWidth = 1;

    // Überausgelastete Wochen (Referenz: rosa hinterlegt).
    if (overloadedWeeks.isNotEmpty) {
      final pink = Paint()
        ..color = p.warning.withValues(alpha: p.isDark ? 0.16 : 0.09);
      for (final mon in overloadedWeeks) {
        final x0 = g.xOf(mon), x1 = g.xOf(shiftDays(mon, 7));
        if (x1 < 0 || x0 > size.width) continue;
        canvas.drawRect(Rect.fromLTRB(x0, clip.top, x1, clip.bottom), pink);
      }
    }

    // Freie Tage grau (Map-Kalender), Raster.
    if (zoom != GanttZoom.month) {
      final weekend = Paint()..color = _weekendFill(p);
      for (var d = firstDay; !d.isAfter(lastDay); d = shiftDays(d, 1)) {
        final x = g.xOf(d);
        if (!calendar.isWorkingDay(d)) {
          canvas.drawRect(Rect.fromLTWH(x, clip.top, g.dayWidth, clip.height), weekend);
        }
        if (zoom == GanttZoom.day || d.weekday == DateTime.monday) {
          canvas.drawLine(Offset(x, clip.top), Offset(x, clip.bottom), line);
        }
      }
    } else {
      for (var m = startOfMonth(firstDay); !m.isAfter(lastDay); m = DateTime(m.year, m.month + 1)) {
        final x = g.xOf(m);
        canvas.drawLine(Offset(x, clip.top), Offset(x, clip.bottom), line);
      }
    }

    // Zeilen: Auswahl, Hover, Trennlinien.
    for (var i = first; i <= last; i++) {
      final r = Rect.fromLTWH(0, g.rowTop(i), size.width, g.rowHeight);
      if (selected.contains(g.rows[i].id)) {
        canvas.drawRect(r, Paint()..color = p.accentSoft.withValues(alpha: p.isDark ? 0.55 : 0.6));
      } else if (i == hoverRow) {
        canvas.drawRect(r, Paint()..color = p.chromeRaised.withValues(alpha: 0.6));
      }
      canvas.drawLine(r.bottomLeft, r.bottomRight, line);
    }

    // Heute-Linie.
    final tx = g.xOf(today) + g.dayWidth / 2;
    canvas.drawLine(
      Offset(tx, clip.top),
      Offset(tx, clip.bottom),
      Paint()
        ..color = p.accent.withValues(alpha: 0.85)
        ..strokeWidth = 1.5,
    );

    // Abhängigkeiten unter den Balken.
    for (final d in dependencies) {
      _dependency(canvas, d);
    }

    // Zeilen, an deren Balkenende ein Pfeil hängt: Beschriftung weiter rechts,
    // damit Pfeil und Text sich nicht kreuzen.
    final pushed = <int>{};
    for (final d in dependencies) {
      final fromEnd =
          d.type == TaskDependency.finishToStart ||
          d.type == TaskDependency.finishToFinish;
      final toEnd =
          d.type == TaskDependency.finishToFinish ||
          d.type == TaskDependency.startToFinish;
      if (fromEnd) pushed.add(g.rowAt(d.path.first.dy));
      if (toEnd) pushed.add(g.rowAt(d.path.last.dy));
    }

    for (var i = first; i <= last; i++) {
      _row(canvas, i, size, pushed.contains(i));
    }

    final pv = preview;
    if (pv != null) {
      for (final e in pv.spans.entries) {
        _ghost(canvas, e.key, e.value);
      }
      if (pv.label != null && pv.labelRow != null) {
        final span = pv.spans[pv.labelRow];
        if (span != null) _bubble(canvas, pv.labelRow!, span, pv.label!);
      }
    }
    final lk = link;
    if (lk != null) _linkPreview(canvas, lk);
  }

  // ------------------------------------------------------------ Zeile

  void _row(Canvas canvas, int i, Size size, bool pushed) {
    final p = palette;
    final row = g.rows[i];
    final bar = row.bar;
    if (bar == null) return;
    final rect = g.rowBar(i)!;
    final sel = selected.contains(row.id);
    final t = row.topic.task;
    final done = (row.progress ?? 0) >= 100;
    final overdue = !done && bar.end.isBefore(today);
    final color = done ? p.done : branchColor(i);

    if (row.isMilestone) {
      final path = Path()
        ..moveTo(rect.center.dx, rect.top)
        ..lineTo(rect.right, rect.center.dy)
        ..lineTo(rect.center.dx, rect.bottom)
        ..lineTo(rect.left, rect.center.dy)
        ..close();
      if (sel) {
        canvas.drawPath(
          path.shift(Offset.zero),
          Paint()
            ..color = p.selection
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..strokeJoin = StrokeJoin.round,
        );
      }
      canvas.drawPath(
        path,
        Paint()..color = done ? p.done : (overdue ? p.warning : p.text),
      );
    } else if (row.isSummary) {
      final ink = p.text.withValues(alpha: p.isDark ? 0.9 : 0.85);
      final r = rect;
      final body = Path()
        ..moveTo(r.left, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right, r.bottom + 5)
        ..lineTo(r.right - 6, r.bottom)
        ..lineTo(r.left + 6, r.bottom)
        ..lineTo(r.left, r.bottom + 5)
        ..close();
      if (sel) {
        canvas.drawPath(
          body,
          Paint()
            ..color = p.selection
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeJoin = StrokeJoin.round,
        );
      }
      canvas.drawPath(body, Paint()..color = ink);
      final prog = (row.progress ?? 0).clamp(0, 100) / 100;
      if (prog > 0) {
        canvas.drawRect(
          Rect.fromLTWH(r.left, r.top, r.width * prog, r.height),
          Paint()..color = done ? p.done : p.accent,
        );
      }
    } else {
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(4));
      if (sel) {
        canvas.drawRRect(
          rr.inflate(2.5),
          Paint()
            ..color = p.selection
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8,
        );
      }
      final track = overdue
          ? p.warning.withValues(alpha: p.isDark ? 0.28 : 0.18)
          : color.withValues(alpha: p.isDark ? 0.32 : 0.22);
      canvas.drawRRect(rr, Paint()..color = track);
      final prog = (row.progress ?? 0).clamp(0, 100) / 100;
      if (prog > 0) {
        canvas.save();
        canvas.clipRRect(rr);
        canvas.drawRect(
          Rect.fromLTWH(rect.left, rect.top, rect.width * prog, rect.height),
          Paint()..color = overdue ? p.warning : color,
        );
        canvas.restore();
      }
      canvas.drawRRect(
        rr,
        Paint()
          ..color = overdue ? p.warning : color.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    // Beschriftung rechts neben dem Balken.
    final text = row.topic.text.replaceAll('\n', ' ').trim();
    final res = t.resources.join(', ');
    final style = TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 11.5,
      fontWeight: row.isSummary ? FontWeight.w600 : FontWeight.w500,
      color: p.textBody,
    );
    final span = TextSpan(
      text: text.isEmpty ? 'Ohne Titel' : text,
      style: style,
      children: [
        if (res.isNotEmpty)
          TextSpan(
            text: '  $res',
            style: style.copyWith(color: p.textMuted, fontWeight: FontWeight.w400),
          ),
      ],
    );
    final tp = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 360);
    final lx = rect.right + (handles.contains(i) ? 22 : pushed ? 16 : 8);
    paintText(canvas, tp, Offset(lx, g.rowCenter(i) - tp.height / 2));

    if (handles.contains(i)) {
      final c = g.handleCenter(i);
      canvas.drawCircle(c, GanttGeometry.handleRadius + 1.5, Paint()..color = p.chrome);
      canvas.drawCircle(
        c,
        GanttGeometry.handleRadius,
        Paint()
          ..color = p.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      canvas.drawCircle(c, 2, Paint()..color = p.accent);
    }
  }

  void _ghost(Canvas canvas, int i, PlanSpan span) {
    final p = palette;
    final row = g.rows[i];
    final r = g.barRect(i, span, milestone: row.isMilestone);
    final rr = RRect.fromRectAndRadius(r.inflate(1), const Radius.circular(5));
    canvas.drawRRect(rr, Paint()..color = p.accent.withValues(alpha: 0.22));
    final dash = Paint()
      ..color = p.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    _dashed(canvas, Path()..addRRect(rr), dash);
  }

  void _bubble(Canvas canvas, int i, PlanSpan span, String label) {
    final p = palette;
    final r = g.barRect(i, span);
    final tp = _tp(
      label,
      TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: p.isDark ? AreoleColors.ink : Colors.white,
        fontFeatures: kTabularFigures,
      ),
    );
    final w = tp.width + 14, h = tp.height + 6;
    var top = r.top - h - 6;
    if (top < 2) top = r.bottom + 6;
    final box = Rect.fromLTWH(r.left, top, w, h);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(6)),
      Paint()..color = p.isDark ? p.text : AreoleColors.ink,
    );
    paintText(canvas, tp, box.topLeft + const Offset(7, 3));
  }

  // ------------------------------------------------------------ Pfeile

  void _dependency(Canvas canvas, GanttDependency d) {
    final p = palette;
    final color = d.selected
        ? p.accent
        : d.highlighted
        ? p.accent.withValues(alpha: 0.75)
        : p.textMuted.withValues(alpha: p.isDark ? 0.85 : 0.75);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = d.selected ? 2.2 : 1.3
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(d.path.first.dx, d.path.first.dy);
    for (final o in d.path.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, paint);
    final tip = d.path.last;
    final prev = d.path[d.path.length - 2];
    final dir = (tip - prev).direction;
    const len = 7.0, spread = 0.45;
    final head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(
        tip.dx - len * math.cos(dir - spread),
        tip.dy - len * math.sin(dir - spread),
      )
      ..lineTo(
        tip.dx - len * math.cos(dir + spread),
        tip.dy - len * math.sin(dir + spread),
      )
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  void _linkPreview(Canvas canvas, GanttLinkPreview l) {
    final p = palette;
    if (l.targetRow != null) {
      final r = g.rowBar(l.targetRow!);
      if (r != null) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(r.inflate(3), const Radius.circular(6)),
          Paint()
            ..color = l.valid ? p.accent : p.warning
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
    final paint = Paint()
      ..color = l.valid ? p.accent : p.warning
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    _dashed(canvas, Path()..moveTo(l.from.dx, l.from.dy)..lineTo(l.to.dx, l.to.dy), paint);
    canvas.drawCircle(l.to, 3.5, Paint()..color = l.valid ? p.accent : p.warning);
  }

  void _dashed(Canvas canvas, Path path, Paint paint) {
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(GanttBodyPainter old) => true;
}
