// Zeichnet die Elemente einer berechneten Map (Umrandung, Zeitachse,
// Verbindungslinie, Anmerkungszeiger, Thema mit Inhalt, Ein-/Ausklapp-Knopf)
// auf einen beliebigen Canvas.
//
// Gemeinsam für die Map-Fläche (`MapPainter`, mit Auswahl/Hover/Animation
// darum herum) und die Vektorszene (`SceneBuilder` über `RecordingCanvas`:
// PNG/SVG/PDF/Vorschau). So sehen Fläche und Export 1:1 gleich aus – auch
// Tags, Aufgabeninfo, Eigenschaften und Zeichenformat pro Wort. Text läuft
// über `paintText` (auf dem `RecordingCanvas` echter Vektortext).

import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../design/areole_theme.dart';
import '../design/icons/classic_markers.dart';
import '../design/icons/custom_icons.dart';
import '../design/icons/stock_icons.dart';
import '../design/icons/task_markers.dart';
import '../design/tokens.dart';
import '../layout/geometry.dart';
import '../layout/layout_engine.dart';
import '../layout/map_layout.dart';
import '../layout/rich_text.dart';
import '../layout/task_card.dart';
import '../layout/flow_shapes.dart';
import '../model/mind_map.dart';
import '../render/vector/recording_canvas.dart';
import 'map_design.dart';
import 'map_painter.dart' show TextPainterCache, classicCountPill;
import 'classic_paint.dart';
import 'property_card_painter.dart';
import 'structure_paint.dart';
import 'task_card_painter.dart';
import 'topic_look.dart';

/// Zeichnet das Bild eines Themas in [rect] (Fläche: dekodiertes Bild,
/// Export: eingebettete Bytes); false = kein Bild da (Platzhalter).
typedef TopicImagePainter = bool Function(Canvas canvas, TopicBox b, Rect rect);

/// Angezeigter Fortschritt eines Themas (Wert, aus Unterzweigen berechnet).
typedef ProgressOf = (int?, bool) Function(Topic topic);

/// Hintergrund der Map: Dateifarbe (im Dunkelmodus angepasst), sonst die
/// Fläche des Designs.
Color mapBackground(MindMap map, AreolePalette p) {
  final argb = map.backgroundColor;
  return argb != null ? p.adaptFill(Color(argb)) : p.canvas;
}

class MapItemPainter {
  MapItemPainter({
    required this.p,
    required this.design,
    required this.texts,
    this.background,
    this.hairline = 1,
    this.devicePixel,
    this.imagePainter,
    this.progressOf,
    this.showCollapseButtons = true,
    this.hideCollapseSign = false,
    this.hoverToggleId,
    this.tagColors = const {},
  });

  /// Palette des Map-Designs.
  final AreolePalette p;
  final MapDesign design;
  final TextPainterCache texts;

  /// Hintergrund hinter Knöpfen/Kapseln (null = Fläche des Designs).
  final Color? background;

  /// Haarlinie in Map-Einheiten (Linien der Referenz: 1 Bildpunkt).
  final double hairline;

  /// Ein Bildpunkt in Map-Einheiten (null = [hairline]).
  final double? devicePixel;
  final TopicImagePainter? imagePainter;
  final ProgressOf? progressOf;

  /// „−"-Kreise an aufgeklappten Zweigen (Export: aus).
  final bool showCollapseButtons;

  /// Datei blendet Ein-/Ausklapp-Knöpfe aus (`HideCollapseSign`).
  final bool hideCollapseSign;
  final String? hoverToggleId;

  /// Tag-Farben aus der Markierungsliste (die Referenz hinterlegt so).
  final Map<String, Argb> tagColors;

  Color get _bg => background ?? p.canvas;

  // ------------------------------------------------------------ Umrandung

  void boundary(
    Canvas canvas,
    BoundaryGeometry b, {
    bool selected = false,
    double scale = 1,
  }) {
    final bd = b.boundary;
    final classic = design.isClassic;
    // Referenz: ohne Dateifarben in der Linienfarbe des umrandeten Zweigs,
    // innen ein Hauch davon (Hauptzweig #3170AF → #FBFCFE).
    final topicLine = classic && b.topicLineArgb != null
        ? p.adaptText(Color(b.topicLineArgb!))
        : null;
    final line = bd.lineColor != null
        ? p.adaptText(Color(bd.lineColor!))
        : topicLine ?? p.boundaryLine;
    final fill = bd.fillColor != null
        ? p.adaptFill(Color(bd.fillColor!)).withValues(alpha: classic ? 1 : 0.35)
        : topicLine != null
        ? Color.alphaBlend(topicLine.withValues(alpha: 0.025), _bg)
        : p.boundaryFill;
    if (!b.summary && fill.a > 0) {
      canvas.drawPath(b.path, Paint()..color = fill);
    }
    final width = bd.lineWidth != null
        ? (bd.lineWidth! * 1.33).clamp(0.6, 8.0)
        : classic
        // Referenz: wächst mit dem Zoom (bei 200/400 % gemessen 1,5 px).
        ? 1.5
        : (b.summary ? 1.8 : 1.4);
    final square = b.shape == BoundaryShape.rectangle;
    final paint = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = square ? StrokeCap.square : StrokeCap.round
      ..strokeJoin = square ? StrokeJoin.miter : StrokeJoin.round;
    // Areole-Standard: gepunktete Kontur; Strichart der Datei, wenn gesetzt.
    final dash = bd.dash ??
        (design.id == MapDesigns.intsode.id && !b.summary
            ? LineDash.roundDot
            : LineDash.solid);
    strokeDashed(canvas, b.path, paint, dash);
    if (selected) {
      canvas.drawPath(
        b.path,
        Paint()
          ..color = p.selection.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, 1.8 / scale),
      );
    }
  }

  // ------------------------------------------------------------ Zeitachse

  void axis(Canvas canvas, TimelineAxis a) {
    final classic = design.isClassic;
    final color = classic ? const Color(0xFF3170AF) : p.textMuted.withValues(alpha: 0.55);
    canvas.drawLine(
      a.start,
      a.end,
      Paint()
        ..color = color
        ..strokeWidth = classic ? 12 : 3
        ..strokeCap = classic ? StrokeCap.butt : StrokeCap.round,
    );
    if (classic) return;
    final head = Path()
      ..moveTo(a.end.dx + 12, a.end.dy)
      ..lineTo(a.end.dx - 2, a.end.dy - 7)
      ..lineTo(a.end.dx - 2, a.end.dy + 7)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
    var i = 0;
    for (final x in a.ticks) {
      final c = Offset(x, a.start.dy);
      final branch = branchColor(p, i++, null);
      canvas.drawCircle(c, 6.5, Paint()..color = _bg);
      canvas.drawCircle(
        c,
        5,
        Paint()
          ..color = branch
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      canvas.drawCircle(c, 1.8, Paint()..color = branch);
    }
  }

  // ------------------------------------------------------------ Linien

  (double, double) _widths(int depth) => switch (depth) {
    1 => (7.0, 2.4),
    2 => (2.4, 1.6),
    _ => (1.6, 1.25),
  };

  /// Linie Elternzweig → Kind; [t] < 1 nur der Anfang (Austreiben).
  void connector(Canvas canvas, Connector c, {double t = 1}) {
    if (design.isClassic) {
      // Linienfarbe des Kindes (wie die Referenz), ohne Abdunkeln (Papier).
      paintClassicConnector(
        canvas,
        c,
        Color(c.lineArgb ?? 0xff808080),
        t: t,
        lineWidth: hairline,
      );
      return;
    }
    final level = design.colors(p.isDark).forBox(
      c.depth <= 1 ? TopicKind.main : TopicKind.sub,
      c.depth,
    );
    final color = c.lineArgb == null && level?.line != null
        ? (design.adaptDark ? p.adaptText(level!.line!) : level!.line!)
        : branchColor(p, c.branchIndex, c.lineArgb);
    final (w0, w1) = _widths(c.depth);
    final lineStyle = c.lineStyle ??
        (design.rendering == BranchRendering.organic ? null : design.branchLine);
    final uniformCurve = lineStyle == BranchLineStyle.curve &&
        design.rendering == BranchRendering.uniform;
    if (c.style == ConnectorStyle.curve &&
        lineStyle != null &&
        (lineStyle != BranchLineStyle.curve || uniformCurve)) {
      paintBranchLine(
        canvas,
        lineStyle,
        c.from,
        c.to,
        color,
        width: c.depth == 1 ? 2.0 : 1.3,
        t: t,
      );
      return;
    }
    switch (c.style) {
      case ConnectorStyle.curve:
        final dx = c.to.dx - c.from.dx;
        final c1 = Offset(c.from.dx + dx * 0.55, c.from.dy);
        final c2 = Offset(c.to.dx - dx * 0.45, c.to.dy);
        _taperedBezier(canvas, c.from, c1, c2, c.to, w0, w1, color, t);
        // Anschlusspunkt am Hauptzweig: kleiner hohler Kreis.
        if (c.depth == 1 && t >= 1) {
          canvas.drawCircle(c.to, 3.2, Paint()..color = _bg);
          canvas.drawCircle(
            c.to,
            3.2,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4,
          );
        }
      case ConnectorStyle.elbow:
        final path = Path()..moveTo(c.from.dx, c.from.dy);
        const r = 9.0;
        if (c.elbowX != null) {
          // Baum: senkrecht am Stiel herunter, dann waagerecht zum Kind.
          final x = c.elbowX!;
          final dir = (c.to.dx - x).sign;
          final vy = (c.to.dy - c.from.dy).sign;
          final rr = math.min(r, (c.to.dy - c.from.dy).abs());
          path
            ..lineTo(x, c.to.dy - vy * rr)
            ..quadraticBezierTo(x, c.to.dy, x + dir * rr, c.to.dy)
            ..lineTo(c.to.dx, c.to.dy);
        } else {
          final y = c.elbowY!;
          final dir = (c.to.dx - c.from.dx).sign;
          final vy = (c.to.dy - c.from.dy).sign;
          final rr = math.min(r, (c.to.dx - c.from.dx).abs() / 2);
          if (dir == 0) {
            path.lineTo(c.to.dx, c.to.dy);
          } else {
            path
              ..lineTo(c.from.dx, y - vy * rr)
              ..quadraticBezierTo(c.from.dx, y, c.from.dx + dir * rr, y)
              ..lineTo(c.to.dx - dir * rr, y)
              ..quadraticBezierTo(c.to.dx, y, c.to.dx, y + vy * rr)
              ..lineTo(c.to.dx, c.to.dy);
          }
        }
        final paint = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = c.depth == 1 ? 2.4 : 1.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        if (t < 1) {
          for (final m in path.computeMetrics()) {
            canvas.drawPath(m.extractPath(0, m.length * t), paint);
          }
        } else {
          canvas.drawPath(path, paint);
        }
      case ConnectorStyle.stem:
        canvas.drawLine(
          c.from,
          Offset.lerp(c.from, c.to, t)!,
          Paint()
            ..color = color
            ..strokeWidth = 1.8
            ..strokeCap = StrokeCap.round,
        );
    }
  }

  /// Organische Linie: kubische Bézierkurve mit abnehmender Strichstärke.
  void _taperedBezier(
    Canvas canvas,
    Offset p0,
    Offset c1,
    Offset c2,
    Offset p3,
    double w0,
    double w1,
    Color color,
    double t,
  ) {
    const n = 18;
    final left = <Offset>[];
    final right = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final s = t * i / n;
      final u = 1 - s;
      final pt = p0 * (u * u * u) +
          c1 * (3 * u * u * s) +
          c2 * (3 * u * s * s) +
          p3 * (s * s * s);
      final d = (c1 - p0) * (3 * u * u) +
          (c2 - c1) * (6 * u * s) +
          (p3 - c2) * (3 * s * s);
      final nrm = unit(Offset(-d.dy, d.dx));
      final w = (w0 + (w1 - w0) * math.pow(s, 0.6)) / 2;
      left.add(pt + nrm * w);
      right.add(pt - nrm * w);
    }
    final path = Path()..moveTo(left.first.dx, left.first.dy);
    for (final q in left.skip(1)) {
      path.lineTo(q.dx, q.dy);
    }
    for (final q in right.reversed) {
      path.lineTo(q.dx, q.dy);
    }
    path.close();
    // Runde Enden im selben Pfad.
    path.addOval(Rect.fromCircle(
      center: left.last + (right.last - left.last) / 2,
      radius: (left.last - right.last).distance / 2,
    ));
    canvas.drawPath(path, Paint()..color = color);
  }

  // ------------------------------------------------------------ Anmerkung

  /// Zeiger nach den Zweigen zeichnen? Im Referenz-Design geht der Zeiger
  /// nahtlos in die Anmerkung über: sein Fuß überdeckt deren Rand.
  static bool pointerAfterTopics(TopicBox cb) => cb.style != null;

  /// Zeiger der Anmerkung zum Besitzer (Sprechblasen-Spitze).
  void calloutPointer(Canvas canvas, TopicBox cb, Offset tip) {
    final look = resolveLook(cb, p, design: design);
    final r = cb.shapeRect;
    Offset a, b;
    if (cb.style != null) {
      // Referenz: schmaler Zeiger mit einer geraden Seite, Fuß bei 30–38,5 %
      // der Kante, die zum Besitzer zeigt.
      const s0 = LayoutEngine.calloutPointerStart;
      const s1 = LayoutEngine.calloutPointerEnd;
      double at(double from, double to, double f) => from + (to - from) * f;
      if (tip.dy <= r.top || tip.dy >= r.bottom) {
        final y = tip.dy <= r.top ? r.top + hairline * 1.5 : r.bottom - hairline * 1.5;
        a = Offset(at(r.left, r.right, s0), y);
        b = Offset(at(r.left, r.right, s1), y);
      } else {
        final x = tip.dx <= r.left ? r.left + hairline * 1.5 : r.right - hairline * 1.5;
        a = Offset(x, at(r.top, r.bottom, s0));
        b = Offset(x, at(r.top, r.bottom, s1));
      }
    } else if (tip.dx < r.left || tip.dx > r.right) {
      final x = tip.dx < r.left ? r.left + 1 : r.right - 1;
      final y = tip.dy.clamp(r.top + 9, r.bottom - 9);
      a = Offset(x, y - 6);
      b = Offset(x, y + 6);
    } else {
      final y = tip.dy > r.bottom ? r.bottom - 1 : r.top + 1;
      final x = tip.dx.clamp(r.left + 16, r.right - 16);
      a = Offset(x - 8, y);
      b = Offset(x + 8, y);
    }
    final wedge = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(b.dx, b.dy)
      ..close();
    canvas.drawPath(wedge, Paint()..color = look.fill ?? p.calloutFill);
    if (look.border != null) {
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(b.dx, b.dy),
        Paint()
          ..color = look.border!
          ..style = PaintingStyle.stroke
          ..strokeWidth = cb.style != null ? hairline : look.borderWidth
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (cb.style == null) {
      canvas.drawCircle(tip, 2.4, Paint()..color = look.border ?? p.accent);
    }
  }

  // ------------------------------------------------------------ Themen

  Path shapePath(Rect r, TopicShape shape, double radius) {
    switch (shape) {
      case TopicShape.octagon:
      case TopicShape.circle:
      case TopicShape.diamond:
      case TopicShape.data:
      case TopicShape.database:
      case TopicShape.predefinedProcess:
      case TopicShape.document:
        return flowShapePath(r, shape)!;
      case TopicShape.ellipse:
        return Path()..addOval(r);
      case TopicShape.capsule:
        return Path()
          ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)));
      case TopicShape.rectangle:
        return Path()
          ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)));
      case TopicShape.hexagon:
        final i = math.min(r.height / 2, 14.0);
        return Path()
          ..moveTo(r.left + i, r.top)
          ..lineTo(r.right - i, r.top)
          ..lineTo(r.right, r.center.dy)
          ..lineTo(r.right - i, r.bottom)
          ..lineTo(r.left + i, r.bottom)
          ..lineTo(r.left, r.center.dy)
          ..close();
      case TopicShape.roundedRectangle:
      case TopicShape.inherit:
      case TopicShape.line:
      case TopicShape.none:
        return Path()
          ..addRRect(RRect.fromRectAndRadius(
              r, Radius.circular(math.min(radius, r.height / 2))));
    }
  }

  /// Form des Themas (Füllung, Rand, Unterstrich, Schatten).
  void body(Canvas canvas, TopicBox b, TopicLook look) {
    if (b.hidden) return;
    if (b.style != null) {
      paintClassicBody(canvas, b, look, lineWidth: hairline);
      return;
    }
    final r = b.rect;
    final isLine = b.shape == TopicShape.line || b.shape == TopicShape.none;
    if (!isLine) {
      final shape = shapePath(r, b.shape, look.radius);
      if (look.shadow) {
        canvas.drawShadow(
          shape.shift(const Offset(0, 1)),
          p.isDark ? const Color(0xFF000000) : const Color(0x55101820),
          4,
          false,
        );
      }
      if (look.fill != null) {
        canvas.drawPath(shape, Paint()..color = look.fill!);
      }
      if (look.border != null && look.borderWidth > 0) {
        final bp = Paint()
          ..color = look.border!
          ..style = PaintingStyle.stroke
          ..strokeWidth = look.borderWidth;
        if (b.kind == TopicKind.floating) {
          strokeDashed(canvas, shape, bp, LineDash.dash);
        } else {
          canvas.drawPath(shape, bp);
        }
      }
    } else if (b.shape == TopicShape.line) {
      // Füllung an einer Linien-Form: Fläche hinter Text und Unterstrich.
      if (look.fill != null) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(3)),
          Paint()..color = look.fill!,
        );
      }
      canvas.drawLine(
        Offset(r.left, r.bottom),
        Offset(r.right, r.bottom),
        Paint()
          ..color = look.branch
          ..strokeWidth = b.level <= 2 ? 1.6 : 1.25
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  /// Inhalt: Marker, Symbole, Bild, Nummer, Text, Tags, Indikatoren,
  /// Aufgabeninfo, Eigenschaften.
  void content(
    Canvas canvas,
    TopicBox b,
    TopicLook look, {
    bool editing = false,
  }) {
    if (b.hidden) return;
    final c = b.content;
    final t = b.topic;
    final classic = b.style != null;
    // Symbole: im Schwarzweiß-Druck hart schwarz/weiß (paintGlyph).
    if (c.overdueRect != null) {
      paintGlyph(canvas, () => paintClassicOverdue(canvas, b.abs(c.overdueRect!),
          late: c.alert == TaskAlert.overdue));
    }
    if (c.rollupRect != null) {
      paintGlyph(canvas, () => TaskMarkers.paintRollup(canvas, b.abs(c.rollupRect!)));
    }
    if (c.progressRect != null) {
      paintGlyph(canvas, () {
      // Elternzweige zeigen den berechneten Fortschritt ihrer Unterzweige
      // (Ansicht → „Berechneten Fortschritt anzeigen", Kranz statt Ring);
      // aufgerollte Zweige der Referenz immer, als gewöhnliches Symbol.
      final (percent, computed) =
          progressOf?.call(t) ?? (t.task.percentage, false);
      if (classic) {
        TaskMarkers.paintProgressClassic(
          canvas,
          b.abs(c.progressRect!),
          percent ?? 0,
          computed: computed,
        );
      } else {
        final track = p.isDark
            ? look.text.withValues(alpha: 0.32)
            : (look.fill != null && b.kind != TopicKind.sub
                ? look.text.withValues(alpha: 0.22)
                : p.chromeLine);
        TaskMarkers.paintProgress(
          canvas,
          b.abs(c.progressRect!),
          percent ?? 0,
          track: b.kind == TopicKind.central
              ? look.text.withValues(alpha: 0.35)
              : track,
          accent: b.kind == TopicKind.central ? look.text : p.accent,
          done: p.done,
          computed: computed,
        );
      }
      });
    }
    if (c.priorityRect != null) {
      paintGlyph(canvas, () {
      if (classic) {
        TaskMarkers.paintPriorityClassic(
            canvas, b.abs(c.priorityRect!), t.task.priority ?? 1);
      } else {
        TaskMarkers.paintPriority(
          canvas,
          b.abs(c.priorityRect!),
          t.task.priority ?? 1,
          dark: p.isDark,
        );
      }
      });
    }
    for (final (urn, rect) in c.iconRects) {
      paintGlyph(canvas, () {
      // Nur der Vektor-Export braucht die Bilddaten eines eigenen Symbols.
      final bytes = canvas is RecordingCanvas && isCustomIcon(urn)
          ? CustomIcons.bytesOf(customIconSignature(urn))
          : null;
      if (bytes != null && canvas is RecordingCanvas) {
        // Vektor-Export: Bilddaten des eigenen Symbols direkt übernehmen.
        canvas.recordImage(b.abs(rect), bytes);
      } else {
        StockIcons.paint(canvas, b.abs(rect), urn);
      }
      });
    }
    if (c.imageRect != null) image(canvas, b, b.abs(c.imageRect!));
    if (c.numberText != null && c.numberRect != null) {
      final np = texts.get(
        c.numberText!,
        c.textStyle
            .toTextStyle(look.text.withValues(alpha: 0.72))
            .copyWith(fontFeatures: kTabularFigures),
        400,
      );
      paintText(canvas, np, b.abs(c.numberRect!).topLeft);
    }
    if (!editing) {
      // Platzhalter „Hauptthema" (klassisch, Datei ohne Text) grau.
      final placeholder = classic && t.textMissing && t.text.isEmpty;
      final base = c.textStyle.toTextStyle(
          placeholder ? const Color(0xFF494949) : look.text);
      final tp = c.displayText != null
          ? texts.get(c.displayText!, base, c.maxTextWidth)
          : t.fontRanges.isEmpty
          ? texts.get(t.text, base, c.maxTextWidth)
          : texts.getSpan(
              '${base.hashCode}|${p.isDark}|${fontRangesKey(t.fontRanges)}|'
              '${t.text}',
              topicTextSpan(
                t.text,
                c.textStyle,
                t.fontRanges,
                base: base,
                adaptColor: p.adaptText,
              ),
              c.maxTextWidth,
            );
      paintText(canvas, tp, b.abs(c.textRect).topLeft);
    }
    if (classic && c.tagRects.isNotEmpty) {
      _classicTags(canvas, b, look);
    } else {
      for (final (tag, rect) in c.tagRects) {
        _tag(canvas, b.abs(rect), tag, look, c.tagFontSize);
      }
    }
    for (final (kind, rect) in c.indicatorRects) {
      paintGlyph(canvas, () {
      if (classic) {
        paintClassicIndicator(canvas, b.abs(rect), kind,
            url: t.hyperlink?.url);
      } else {
        TaskMarkers.paintIndicator(
          canvas,
          b.abs(rect),
          kind,
          look.text.withValues(alpha: 0.6),
        );
      }
      });
    }
    if (c.taskCardRect != null && classic) {
      _classicTaskCard(canvas, b, look, b.abs(c.taskCardRect!));
    } else if (c.taskCardRect != null) {
      paintTaskCard(
        canvas,
        b.abs(c.taskCardRect!),
        t.task,
        palette: p,
        branch: look.branch,
        texts: texts,
        lines: c.taskCardLines,
      );
    }
    if (c.propertyCardRect != null) {
      paintPropertyCard(
        canvas,
        b.abs(c.propertyCardRect!),
        t,
        nameWidth: c.propertyNameWidth,
        palette: p,
        branch: look.branch,
        texts: texts,
      );
    }
  }

  /// Bild am Thema (über [imagePainter], sonst Platzhalter).
  void image(Canvas canvas, TopicBox b, Rect r) {
    if (imagePainter?.call(canvas, b, r) ?? false) return;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(6));
    canvas.drawRRect(rr, Paint()..color = p.accentSoft);
    final m = Paint()..color = p.accent.withValues(alpha: 0.55);
    final base = r.bottom - r.height * 0.22;
    canvas.drawPath(
      Path()
        ..moveTo(r.left + r.width * 0.18, base)
        ..lineTo(r.left + r.width * 0.42, r.top + r.height * 0.38)
        ..lineTo(r.left + r.width * 0.58, base - r.height * 0.12)
        ..lineTo(r.left + r.width * 0.68, r.top + r.height * 0.5)
        ..lineTo(r.left + r.width * 0.84, base)
        ..close(),
      m,
    );
    canvas.drawCircle(
      Offset(r.left + r.width * 0.72, r.top + r.height * 0.3),
      r.height * 0.08,
      m,
    );
  }

  /// Tag als Etikett (Areole: Kapsel in Astfarbe).
  void _tag(
    Canvas canvas,
    Rect r,
    String tag,
    TopicLook look,
    double fontSize,
  ) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    final tint = look.branch;
    canvas.drawRRect(
      rr,
      Paint()..color = tint.withValues(alpha: p.isDark ? 0.22 : 0.12),
    );
    canvas.drawRRect(
      rr.deflate(0.25),
      Paint()
        ..color = tint.withValues(alpha: p.isDark ? 0.45 : 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );
    final tp = texts.get(
      tag,
      TextStyle(
        fontFamily: kAreoleFont,
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: p.isDark ? p.text : Color.lerp(tint, AreoleColors.ink, 0.45),
      ),
      400,
    );
    paintText(
      canvas,
      tp,
      Offset(r.left + (r.width - tp.width) / 2, r.center.dy - tp.height / 2),
    );
  }

  /// Weißer Kasten unter der Form mit Rand in der Linienfarbe des Zweigs
  /// (Referenz: Tags, Aufgabeninfo).
  void _classicBox(Canvas canvas, Rect r, TopicLook look) {
    canvas.drawRect(r, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawRect(
      r.deflate(hairline / 2),
      Paint()
        ..color = look.border ?? look.branch
        ..style = PaintingStyle.stroke
        ..strokeWidth = hairline,
    );
  }

  /// Text in einem Kasten der klassischen Darstellung (Zeile [row], ab [x]).
  TextPainter _boxText(TopicBox b, String text, Color color) => texts.get(
        text,
        LayoutEngine.refBoxStyle(b.style?.fontFamily).toTextStyle(color),
        400,
      );

  /// Tags wie die Referenz: ein Kasten, vorn das Etikett-Symbol, je Tag eine
  /// Zeile mit farbig hinterlegtem Namen (Farbe aus der Markierungsliste).
  void _classicTags(Canvas canvas, TopicBox b, TopicLook look) {
    final rows = [for (final (tag, r) in b.content.tagRects) (tag, b.abs(r))];
    final box = rows.map((e) => e.$2).reduce((a, r) => a.expandToInclude(r));
    _classicBox(canvas, box, look);
    const row = LayoutEngine.refBoxRow, icon = LayoutEngine.refBoxIcon;
    final top = box.top + LayoutEngine.refBoxPadTop;
    _tagIcon(
      canvas,
      Rect.fromLTWH(box.left + LayoutEngine.refBoxPadLeft,
          top + (row - icon) / 2, icon, icon),
    );
    final x = box.left +
        LayoutEngine.refBoxPadLeft +
        icon +
        LayoutEngine.refBoxGap -
        LayoutEngine.refTagInset;
    for (final (i, (tag, _)) in rows.indexed) {
      final argb = tagColors[tag];
      final fill = argb == null ? null : Color(argb);
      final dark = fill != null && fill.computeLuminance() < 0.4;
      final tp = _boxText(
          b, tag, dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000));
      final y = top + i * row;
      if (fill != null) {
        canvas.drawRect(
          Rect.fromLTWH(x, y, tp.width + LayoutEngine.refTagInset * 2, row),
          Paint()..color = fill,
        );
      }
      paintText(canvas, tp,
          Offset(x + LayoutEngine.refTagInset, y + (row - tp.height) / 2));
    }
  }

  /// Etikett-Symbol (Umriss mit Loch) wie die Referenz.
  void _tagIcon(Canvas canvas, Rect r) {
    const ink = Color(0xFF303030);
    final s = r.width / 13;
    final label = Path()
      ..moveTo(r.left + 6.2 * s, r.top + 0.8 * s)
      ..lineTo(r.left + 12.2 * s, r.top + 0.8 * s)
      ..lineTo(r.left + 12.2 * s, r.top + 6.8 * s)
      ..lineTo(r.left + 6.0 * s, r.top + 12.6 * s)
      ..lineTo(r.left + 0.6 * s, r.top + 7.2 * s)
      ..close();
    canvas.drawPath(
      label,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(hairline, 1.0)
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      Offset(r.left + 9.3 * s, r.top + 3.8 * s),
      1.1 * s,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(hairline, 0.9),
    );
  }

  /// Aufgabeninfo wie die Referenz: Kasten wie die Tags, je Zeile ein
  /// Strich-Symbol (Kalender, Person …) und schwarzer Text.
  void _classicTaskCard(
      Canvas canvas, TopicBox b, TopicLook look, Rect box) {
    final lines = b.content.taskCardLines ??
        taskCardLines(b.topic.task, DateTime.now(), classic: true);
    if (lines.isEmpty) return;
    _classicBox(canvas, box, look);
    const row = LayoutEngine.refBoxRow, icon = LayoutEngine.refBoxIcon;
    final top = box.top + LayoutEngine.refBoxPadTop;
    final x = box.left + LayoutEngine.refBoxPadLeft + icon + LayoutEngine.refBoxGap;
    for (final (i, l) in lines.indexed) {
      final y = top + i * row;
      paintClassicTaskKindIcon(
        canvas,
        Rect.fromLTWH(box.left + LayoutEngine.refBoxPadLeft,
            y + (row - icon) / 2, icon, icon),
        l.kind,
        const Color(0xFF3A3A3A),
      );
      final tp = _boxText(b, l.text, const Color(0xFF000000));
      paintText(canvas, tp, Offset(x, y + (row - tp.height) / 2));
    }
  }

  // ------------------------------------------------------------ Knöpfe

  /// Ein-/Ausklapp-Knopf („−" bzw. Zahl der versteckten Unterzweige).
  void toggle(
    Canvas canvas,
    TopicBox b,
    TopicLook look, {
    bool selected = false,
    bool hovered = false,
  }) {
    if (!b.hasToggle) return;
    if (!b.collapsed && !showCollapseButtons) return;
    final c = b.toggleCenter;
    final hot = hoverToggleId == b.id;
    if (b.style != null) {
      final strong = selected || hovered;
      if (!b.collapsed) {
        if (hideCollapseSign && !strong && !hot) return;
        paintClassicToggle(canvas, c, _bg, strong: strong, hot: hot);
        return;
      }
      final (pill, tp) = classicCountPill(b, texts);
      // Linienstück von der Form zur Kapsel (Referenz).
      final r = b.shapeRect;
      final from = switch (b.childArrangement) {
        BranchSide.left => Offset(r.left, b.anchorY),
        BranchSide.down => Offset(r.center.dx, r.bottom),
        BranchSide.up => Offset(r.center.dx, r.top),
        BranchSide.right || BranchSide.none => Offset(r.right, b.anchorY),
      };
      final to = switch (b.childArrangement) {
        BranchSide.left => pill.outerRect.centerRight,
        BranchSide.down => pill.outerRect.topCenter,
        BranchSide.up => pill.outerRect.bottomCenter,
        BranchSide.right || BranchSide.none => pill.outerRect.centerLeft,
      };
      canvas.drawLine(
        from,
        to,
        Paint()
          ..color = look.branch
          ..strokeWidth = hairline,
      );
      paintClassicCountPill(
        canvas,
        pill,
        hot ? const Color(0xFFE8F0FA) : _bg,
        look.branch,
        // Rand der Kapsel bleibt 1 Bildpunkt (Referenz, auch bei 400 %).
        lineWidth: devicePixel ?? hairline,
      );
      paintText(canvas, tp, pill.center - Offset(tp.width / 2, tp.height / 2));
      return;
    }
    if (b.collapsed) {
      // Zähler-Badge: umrandetes Polster „+n" in Astfarbe.
      final label = b.hiddenCount > 99 ? '+99' : '+${b.hiddenCount}';
      final tp = texts.get(
        label,
        TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: look.branch,
          fontFeatures: kTabularFigures,
          height: 1,
        ),
        100,
      );
      final w = math.max(18.0, tp.width + 10);
      // Bei Badges links vom Thema nach außen verschieben.
      final dx = switch (b.childArrangement) {
        BranchSide.left => -(w / 2 - 9),
        BranchSide.right || BranchSide.none => w / 2 - 9,
        _ => 0.0,
      };
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c + Offset(dx, 0), width: w, height: 18),
        const Radius.circular(9),
      );
      canvas.drawRRect(
        pill,
        Paint()
          ..color = hot
              ? Color.alphaBlend(look.branch.withValues(alpha: 0.14), _bg)
              : _bg,
      );
      canvas.drawRRect(
        pill.deflate(0.7),
        Paint()
          ..color = look.branch
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      paintText(canvas, tp, pill.center - Offset(tp.width / 2, tp.height / 2));
      return;
    }
    // Immer sichtbar: kleiner Kreis mit „−" auf der Linie; dezent, bei
    // Hover/Auswahl kräftiger.
    final strong = selected || hovered || hot;
    final r = strong ? 7.0 : 5.5;
    canvas.drawCircle(c, r + 0.5, Paint()..color = _bg);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = look.branch.withValues(alpha: hot ? 1 : (strong ? 0.85 : 0.45))
        ..style = PaintingStyle.stroke
        ..strokeWidth = strong ? 1.4 : 1.1,
    );
    canvas.drawLine(
      c - Offset(r * 0.45, 0),
      c + Offset(r * 0.45, 0),
      Paint()
        ..color = look.branch.withValues(alpha: strong ? 1 : 0.6)
        ..strokeWidth = strong ? 1.6 : 1.2
        ..strokeCap = StrokeCap.round,
    );
  }
}
