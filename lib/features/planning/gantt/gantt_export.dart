// Gantt-Diagramm als Bild: Drucken, PDF/PNG/SVG und „Gantt-Diagramm
// kopieren" (Referenz 17: Ansicht → Gantt ▾ → Gantt-Diagramm kopieren,
// Datei → Drucken → Gantt-Diagramm drucken: ausgewählte Aufgaben, Aufgaben
// eines Zeitraums oder alle).
//
// Ein [GanttSheet] ist das ganze Diagramm in fester Größe: Titelzeile,
// Aufgabenliste (Aufgabe · Start · Fällig · Dauer · Status · Ressourcen) und
// Zeitachse. Gezeichnet wird mit denselben Malern wie die Ansicht
// (`GanttHeaderPainter`/`GanttBodyPainter`), Text über `paintText` – so
// entstehen PNG (Leinwand), SVG und PDF (Vektorszene) aus einem Code-Pfad.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../design/areole_theme.dart';
import '../../../design/tokens.dart';
import '../../../model/mind_map.dart';
import '../../../render/picture_png.dart';
import '../../../render/vector/pdf_scene.dart';
import '../../../render/vector/recording_canvas.dart';
import '../../../render/vector/svg_writer.dart';
import '../../../render/vector/vector_scene.dart';
import '../../input/input_actions.dart' show DateTimeStyle, formatDateTime;
import '../plan_dates.dart';
import '../plan_model.dart';
import '../planning_state.dart';
import 'gantt_geometry.dart';
import 'gantt_painter.dart';

/// Welche Aufgaben ins Bild kommen (wie der Druckdialog der Referenz).
enum GanttRange {
  all('Alle Aufgaben'),
  selected('Ausgewählte Aufgaben'),
  dates('Zeitraum');

  const GanttRange(this.label);
  final String label;
}

class GanttSheetOptions {
  GanttSheetOptions({
    this.zoom = GanttZoom.day,
    this.range = GanttRange.all,
    this.from,
    this.to,
    this.selected = const {},
    this.table = true,
    this.title = '',
    this.dark = false,
    this.overloadedWeeks = const {},
  });

  GanttZoom zoom;
  GanttRange range;
  DateTime? from;
  DateTime? to;
  Set<String> selected;

  /// Aufgabenliste links mit ausgeben.
  bool table;
  String title;
  bool dark;
  Set<DateTime> overloadedWeeks;
}

/// Das ganze Gantt-Diagramm in fester Größe (logische Pixel).
class GanttSheet {
  GanttSheet._({
    required this.rows,
    required this.geometry,
    required this.options,
    required this.calendar,
    required this.first,
    required this.last,
    required this.dependencies,
    required this.branchOf,
    required this.today,
  });

  static const titleHeight = 40.0;
  static const headerHeight = 46.0;
  static const rowHeight = 26.0;
  static const _wName = 230.0,
      _wStart = 74.0,
      _wDue = 74.0,
      _wDur = 66.0,
      _wPct = 50.0,
      _wRes = 140.0;
  static const tableWidth = _wName + _wStart + _wDue + _wDur + _wPct + _wRes;

  /// Baut das Blatt aus der (projizierten) Map. [rowLimit]/[rowOffset]
  /// schneiden Zeilen für Druckseiten heraus.
  factory GanttSheet.of(
    MindMap map,
    GanttSheetOptions o, {
    DateTime? today,
    int rowOffset = 0,
    int? rowLimit,
  }) {
    final cal = map.workCalendar;
    final now = dayOf(today ?? PlanningClock.today());
    var rows = sheetRows(map, o);
    final span = projectSpan(rows);
    var first = o.range == GanttRange.dates && o.from != null
        ? dayOf(o.from!)
        : (span?.start ?? now);
    var last = o.range == GanttRange.dates && o.to != null
        ? dayOf(o.to!)
        : (span?.end ?? now);
    if (last.isBefore(first)) last = first;
    // Etwas Luft und an Wochen/Monate ausrichten.
    switch (o.zoom) {
      case GanttZoom.day:
        if (o.range != GanttRange.dates) {
          first = shiftDays(first, -1);
          last = shiftDays(last, 2);
        }
      case GanttZoom.week:
        first = startOfWeek(first);
        last = shiftDays(startOfWeek(last), 6);
      case GanttZoom.month:
        first = startOfMonth(first);
        last = shiftDays(DateTime(last.year, last.month + 1), -1);
    }
    // Platz für die Beschriftung rechts neben dem letzten Balken.
    if (o.range != GanttRange.dates) {
      last = shiftDays(last, (150 / o.zoom.dayWidth).ceil());
      if (o.zoom == GanttZoom.week) last = shiftDays(startOfWeek(last), 6);
      if (o.zoom == GanttZoom.month) {
        last = shiftDays(DateTime(last.year, last.month + 1), -1);
      }
    }
    if (rowLimit != null) {
      rows = rows.skip(rowOffset).take(rowLimit).toList();
    }
    final days = daysBetween(first, last) + 1;
    final width = math.max(days * o.zoom.dayWidth, 120.0);
    final g = GanttGeometry(
      rows: rows,
      dayWidth: o.zoom.dayWidth,
      scrollDay: dayNumber(first).toDouble(),
      width: width,
      rowHeight: rowHeight,
    );
    final deps = <GanttDependency>[
      for (final r in taskDependencies(map))
        if (g.indexOf(r.fromId) case final a?)
          if (g.indexOf(r.toId) case final b?)
            if (g.dependencyPath(a, b, r.dependency!) case final path?)
              GanttDependency(id: r.id, type: r.dependency!, path: path),
    ];
    final branchOf = <String, int>{};
    for (var i = 0; i < map.root.children.length; i++) {
      final b = map.root.children[i];
      branchOf[b.id] = i;
      for (final d in b.descendants) {
        branchOf[d.id] = i;
      }
    }
    return GanttSheet._(
      rows: rows,
      geometry: g,
      options: o,
      calendar: cal,
      first: first,
      last: last,
      dependencies: deps,
      branchOf: branchOf,
      today: now,
    );
  }

  /// Zeilen des Blatts: alle Gantt-Zeilen, nur ausgewählte (samt ihrer
  /// Oberzweige als Gliederung) oder die, deren Balken den Zeitraum berührt.
  static List<GanttRow> sheetRows(MindMap map, GanttSheetOptions o) {
    final rows = ganttRows(map);
    switch (o.range) {
      case GanttRange.all:
        return rows;
      case GanttRange.selected:
        if (o.selected.isEmpty) return rows;
        final keep = <String>{};
        for (final r in rows) {
          if (!o.selected.contains(r.id)) continue;
          keep.add(r.id);
          for (var p = r.parentId; p != null;) {
            keep.add(p);
            p = rows.where((x) => x.id == p).firstOrNull?.parentId;
          }
        }
        return [for (final r in rows) if (keep.contains(r.id)) r];
      case GanttRange.dates:
        final a = o.from == null ? null : dayOf(o.from!);
        final b = o.to == null ? null : dayOf(o.to!);
        return [
          for (final r in rows)
            if (r.bar case final bar?
                when (a == null || !bar.end.isBefore(a)) &&
                    (b == null || !bar.start.isAfter(b)))
              r,
        ];
    }
  }

  final List<GanttRow> rows;
  final GanttGeometry geometry;
  final GanttSheetOptions options;
  final MapCalendar calendar;
  final DateTime first;
  final DateTime last;
  final List<GanttDependency> dependencies;
  final Map<String, int> branchOf;
  final DateTime today;

  double get _tableW => options.table ? tableWidth : 0;

  Size get size => Size(
    _tableW + geometry.width,
    titleHeight + headerHeight + math.max(1, rows.length) * rowHeight + 1,
  );

  AreolePalette get palette =>
      options.dark ? AreolePalette.dark : AreolePalette.light;

  Color _background(AreolePalette p) =>
      options.dark ? p.canvas : const Color(0xFFFFFFFF);

  /// Zeichnet das Blatt bei (0, 0).
  void paint(Canvas canvas) {
    final p = palette;
    final s = size;
    canvas.drawRect(Offset.zero & s, Paint()..color = _background(p));
    _title(canvas, p, s);
    if (options.table) _table(canvas, p);

    // Zeitachse: Kopf und Balken mit den Malern der Ansicht.
    canvas.save();
    canvas.translate(_tableW, titleHeight);
    GanttHeaderPainter(
      dayWidth: geometry.dayWidth,
      scrollDay: geometry.scrollDay,
      zoom: options.zoom,
      palette: p,
      today: today,
      calendar: calendar,
    ).paint(canvas, Size(geometry.width, headerHeight));
    canvas.restore();

    canvas.save();
    canvas.translate(_tableW, titleHeight + headerHeight);
    GanttBodyPainter(
      g: geometry,
      zoom: options.zoom,
      palette: p,
      today: today,
      selected: const {},
      branchColor: (i) {
        final b = branchOf[rows[i].id];
        return b == null ? p.accent : p.branch(b);
      },
      dependencies: dependencies,
      handles: const {},
      revision: 0,
      calendar: calendar,
      overloadedWeeks: options.overloadedWeeks,
    ).paint(canvas, Size(geometry.width, math.max(1, rows.length) * rowHeight));
    canvas.restore();

    // Trennlinie Liste | Zeitachse und Rahmen.
    final line = Paint()
      ..color = p.chromeLine
      ..strokeWidth = 1;
    if (options.table) {
      canvas.drawLine(
        Offset(_tableW - 0.5, titleHeight),
        Offset(_tableW - 0.5, s.height),
        line,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0.5, titleHeight + 0.5, s.width - 1, s.height - titleHeight - 1),
      line..style = PaintingStyle.stroke,
    );
  }

  TextPainter _tp(String text, TextStyle style, {double? maxWidth, TextAlign align = TextAlign.left}) =>
      TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textAlign: align,
        maxLines: 1,
        ellipsis: maxWidth == null ? null : '…',
      )..layout(maxWidth: maxWidth ?? double.infinity);

  TextStyle _style(AreolePalette p, {double size = 12, FontWeight weight = FontWeight.w400, Color? color}) =>
      TextStyle(
        fontFamily: kAreoleFont,
        fontSize: size,
        fontWeight: weight,
        color: color ?? p.text,
        fontFeatures: kTabularFigures,
      );

  void _title(Canvas canvas, AreolePalette p, Size s) {
    final title = _tp(
      options.title.isEmpty ? 'Gantt-Diagramm' : options.title,
      _style(p, size: 15, weight: FontWeight.w600),
      maxWidth: math.max(120, s.width * 0.6),
    );
    paintText(canvas, title, Offset(2, (titleHeight - title.height) / 2 - 2));
    final info = _tp(
      '${formatDay(first, year: true)} – ${formatDay(last, year: true)} · '
      'Stand ${formatDay(today, year: true)}',
      _style(p, size: 11.5, color: p.textMuted),
    );
    paintText(
      canvas,
      info,
      Offset(s.width - info.width - 2, (titleHeight - info.height) / 2 - 2),
    );
  }

  void _table(Canvas canvas, AreolePalette p) {
    final top = titleHeight;
    canvas.drawRect(
      Rect.fromLTWH(0, top, tableWidth, headerHeight),
      Paint()..color = p.chrome,
    );
    final head = _style(p, size: 11.5, weight: FontWeight.w600, color: p.textMuted);
    var x = 10.0;
    void col(String t, double w, {bool right = false}) {
      final tp = _tp(t, head, maxWidth: w - 8);
      paintText(
        canvas,
        tp,
        Offset(right ? x + w - 8 - tp.width : x, top + headerHeight - tp.height - 9),
      );
      x += w;
    }

    col('Aufgabe', _wName - 10);
    col('Start', _wStart);
    col('Fällig', _wDue);
    col('Dauer', _wDur, right: true);
    col('Status', _wPct, right: true);
    x += 8;
    col('Ressourcen', _wRes - 8);
    final line = Paint()
      ..color = p.chromeLine
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, top + headerHeight - 0.5),
      Offset(tableWidth, top + headerHeight - 0.5),
      line,
    );

    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final y = top + headerHeight + i * rowHeight;
      final bar = r.bar;
      final computed = r.isSummary || r.topic.task.computed;
      final value = _style(p, size: 11.5, color: computed ? p.textMuted : p.textBody);
      final name = r.topic.text.replaceAll('\n', ' ').trim();
      final indent = 10.0 + r.depth * 14;
      final nameTp = _tp(
        name.isEmpty ? 'Ohne Titel' : name,
        _style(
          p,
          size: 12,
          weight: r.hasChildRows || r.isSummary ? FontWeight.w600 : FontWeight.w400,
        ),
        maxWidth: _wName - indent - 6,
      );
      final cy = y + rowHeight / 2;
      if (r.isMilestone) {
        final c = Offset(indent + 4, cy);
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - 4)
            ..lineTo(c.dx + 4, c.dy)
            ..lineTo(c.dx, c.dy + 4)
            ..lineTo(c.dx - 4, c.dy)
            ..close(),
          Paint()..color = p.text,
        );
      }
      paintText(
        canvas,
        nameTp,
        Offset(indent + (r.isMilestone ? 12 : 0), cy - nameTp.height / 2),
      );
      var cx = _wName;
      void cell(String t, double w, {bool right = false, Color? color}) {
        final tp = _tp(t, color == null ? value : value.copyWith(color: color), maxWidth: w - 8);
        paintText(
          canvas,
          tp,
          Offset(right ? cx + w - 8 - tp.width : cx, cy - tp.height / 2),
        );
        cx += w;
      }

      final done = (r.progress ?? 0) >= 100;
      final overdue = bar != null && !done && bar.end.isBefore(today);
      cell(bar == null ? '' : _date(bar.start), _wStart);
      cell(
        bar == null ? '' : _date(bar.end),
        _wDue,
        color: overdue ? p.warning : null,
      );
      cell(
        bar == null ? '' : r.isMilestone ? '◆' : '${bar.workdays} Wt.',
        _wDur,
        right: true,
      );
      cell(r.progress == null ? '' : '${r.progress} %', _wPct, right: true);
      cx += 8;
      cell(r.topic.task.resources.join(', '), _wRes - 8);
      canvas.drawLine(
        Offset(0, y + rowHeight - 0.5),
        Offset(tableWidth, y + rowHeight - 0.5),
        line..color = p.chromeLine.withValues(alpha: 0.7),
      );
    }
  }

  /// `02.11.26`
  static String _date(DateTime d) =>
      formatDateTime(d, DateTimeStyle.dateShortYear);

  // ------------------------------------------------------------ Ausgaben

  /// PNG in [pixelRatio]-facher Auflösung.
  Future<Uint8List> png({double pixelRatio = 2}) async {
    final s = size;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.scale(pixelRatio);
    paint(canvas);
    return recordingToPng(
      rec,
      (s.width * pixelRatio).ceil(),
      (s.height * pixelRatio).ceil(),
    );
  }

  /// Vektorszene (SVG, PDF).
  VectorScene scene() {
    final items = <VItem>[];
    paint(RecordingCanvas(items));
    return VectorScene(
      bounds: Offset.zero & size,
      items: items,
      background: _background(palette),
      title: options.title.isEmpty ? 'Gantt-Diagramm' : options.title,
    );
  }

  String svg() => SvgWriter.write(scene());
}

/// Papier für Druck/PDF.
enum GanttPaper {
  a4('A4', 210, 297),
  a3('A3', 297, 420);

  const GanttPaper(this.label, this.widthMm, this.heightMm);
  final String label;
  final double widthMm;
  final double heightMm;
}

/// PDF des Gantt-Diagramms: Breite auf die Seite eingepasst, Zeilen auf
/// mehrere Seiten verteilt (Kopf auf jeder Seite wiederholt), Seitenzahlen.
Future<Uint8List> ganttPdf(
  MindMap map,
  GanttSheetOptions o,
  PdfFontSet fonts, {
  GanttPaper paper = GanttPaper.a4,
  bool landscape = true,
  DateTime? today,
}) async {
  final mm = PdfPageFormat.mm;
  final wMm = landscape ? paper.heightMm : paper.widthMm;
  final hMm = landscape ? paper.widthMm : paper.heightMm;
  const marginMm = 10.0, footerMm = 7.0;
  final contentW = (wMm - 2 * marginMm) * mm;
  final contentH = (hMm - 2 * marginMm - footerMm) * mm;
  final full = GanttSheet.of(map, o, today: today);
  final scale = contentW / full.size.width;
  final fixed = GanttSheet.titleHeight + GanttSheet.headerHeight + 1;
  final perPage = math.max(
    1,
    ((contentH / scale - fixed) / GanttSheet.rowHeight).floor(),
  );
  final total = math.max(1, full.rows.length);
  final scenes = <VectorScene>[
    for (var off = 0; off < total; off += perPage)
      GanttSheet.of(map, o, today: today, rowOffset: off, rowLimit: perPage)
          .scene(),
  ];
  await fonts.prepare(scenes);
  final doc = pw.Document(
    title: o.title.isEmpty ? 'Gantt-Diagramm' : o.title,
    creator: 'Areole Mindmap',
    producer: 'Areole Mindmap',
    theme: fonts.theme,
  );
  final format = PdfPageFormat(wMm * mm, hMm * mm, marginAll: marginMm * mm);
  for (final (i, scene) in scenes.indexed) {
    doc.addPage(
      pw.Page(
        pageFormat: format,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.SizedBox(
              width: contentW,
              height: scene.bounds.height * scale,
              child: PdfSceneWidget(scene: scene, fonts: fonts),
            ),
            pw.Spacer(),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                'Seite ${i + 1} von ${scenes.length}',
                style: pw.TextStyle(fontSize: 8, color: PdfColor.fromInt(0xFF6B7378)),
              ),
            ),
          ],
        ),
      ),
    );
  }
  return doc.save();
}
