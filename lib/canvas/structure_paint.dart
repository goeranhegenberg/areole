// Zeichnen der Struktur-Elemente: Verbindungen (Stricharten, Pfeilenden,
// Beschriftung, Anfasser), Linienformen zu Unterzweigen (Referenz:
// Gerade, Bogen, Kurve, Winkel …), Werkzeug-Vorschau, Ziehpunkt der
// Hauptzweige. Optik INTSODE: Anfasser in Signalblau statt der
// roten Punkte und gelben Rauten der Referenz (Verhalten wie die Referenz).

import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import '../design/areole_theme.dart';
import '../design/tokens.dart';
import '../layout/geometry.dart';
import '../layout/map_layout.dart';
import '../layout/structure_geometry.dart';
import '../layout/text_measurer.dart';
import '../model/mind_map.dart';
import 'canvas_controller.dart';
import 'dependency_icon.dart';
import 'map_design.dart';
import 'map_painter.dart';
import 'structure_state.dart';
import '../render/vector/recording_canvas.dart' show paintText;

// ---------------------------------------------------------------------------
// Stricharten
// ---------------------------------------------------------------------------

/// Strich- und Lückenlängen je Strichart (in Vielfachen der Strichbreite).
List<double>? dashPattern(LineDash d) => switch (d) {
      LineDash.solid => null,
      LineDash.roundDot => const [0.01, 2.4],
      LineDash.squareDot => const [1, 1.4],
      LineDash.dash => const [4, 2.6],
      LineDash.dashDot => const [4, 2, 0.01, 2],
      LineDash.longDash => const [8, 3],
      LineDash.longDashDot => const [8, 2.5, 0.01, 2.5],
      LineDash.longDashDotDot => const [8, 2.5, 0.01, 2, 0.01, 2.5],
    };

/// Zeichnet [path] in der Strichart [dash].
void strokeDashed(Canvas canvas, Path path, Paint paint, LineDash dash) {
  final pattern = dashPattern(dash);
  if (pattern == null) {
    canvas.drawPath(path, paint);
    return;
  }
  final w = math.max(1.0, paint.strokeWidth);
  if (dash == LineDash.roundDot || dash == LineDash.squareDot) {
    paint.strokeCap =
        dash == LineDash.roundDot ? StrokeCap.round : StrokeCap.square;
  }
  for (final m in path.computeMetrics()) {
    var d = 0.0, i = 0;
    while (d < m.length) {
      final len = pattern[i % pattern.length] * w;
      if (i.isEven) {
        canvas.drawPath(m.extractPath(d, math.min(d + len, m.length)), paint);
      }
      d += len;
      i++;
    }
  }
}

// ---------------------------------------------------------------------------
// Linien zu Unterzweigen
// ---------------------------------------------------------------------------

/// Gerade Linien (Referenz): letztes, waagerechtes Stück vor dem Kind.
const kStraightEnd = 5.5;

/// Verbindungslinie Eltern → Kind in einer Linienform der Referenz.
///
/// Mit [midX] (klassische Darstellung) liegt der senkrechte Sammelstrich
/// aller Geschwister bei x = [midX]: das Linienstück vom Elternzweig trifft
/// ihn rechtwinklig, nur der Bogen zum Kind ist gerundet (Radius bis
/// [maxRadius]).
void paintBranchLine(
  Canvas canvas,
  BranchLineStyle style,
  Offset start,
  Offset to,
  Color color, {
  double width = 1.4,
  double t = 1,
  double? midX,
  double maxRadius = 8,
}) {
  if (style == BranchLineStyle.none) return;
  final path = Path()..moveTo(start.dx, start.dy);
  final fanned = midX != null &&
      style != BranchLineStyle.elbow &&
      style != BranchLineStyle.roundedElbow;
  // Referenz: alle Formen fächern erst am Ende des Linienstücks auf (dort
  // liegt sonst der Sammelstrich).
  final from = fanned ? Offset(midX, start.dy) : start;
  if (fanned) path.lineTo(from.dx, from.dy);
  final dx = to.dx - from.dx;
  switch (style) {
    case BranchLineStyle.straight:
      if (fanned) {
        // Gerade bis kurz vor das Kind, das letzte Stück waagerecht.
        final end = to.dx - dx.sign * math.min(kStraightEnd, dx.abs() / 3);
        path.lineTo(end, to.dy);
      }
      path.lineTo(to.dx, to.dy);
    case BranchLineStyle.arc:
      path.quadraticBezierTo(from.dx, to.dy, to.dx, to.dy);
    case BranchLineStyle.curve:
      path.cubicTo(
          from.dx + dx * 0.5, from.dy, to.dx - dx * 0.5, to.dy, to.dx, to.dy);
    case BranchLineStyle.elbow:
    case BranchLineStyle.roundedElbow:
      final rounded = style == BranchLineStyle.roundedElbow;
      if (midX != null) {
        final dy = to.dy - from.dy;
        final sx = (to.dx - midX).sign, sy = dy.sign;
        final r = rounded
            ? math.min(maxRadius, math.min(dy.abs(), (to.dx - midX).abs()))
            : 0.0;
        path.lineTo(midX, from.dy);
        if (dy.abs() < 0.5) {
          path.lineTo(to.dx, to.dy);
          break;
        }
        path.lineTo(midX, to.dy - sy * r);
        if (r > 0) {
          // Viertelkreis (Kubik-Näherung) in die Waagerechte zum Kind.
          const k = 0.5523;
          path.cubicTo(midX, to.dy - sy * r * (1 - k),
              midX + sx * r * (1 - k), to.dy, midX + sx * r, to.dy);
        }
        path.lineTo(to.dx, to.dy);
        break;
      }
      final mx = from.dx + dx * 0.4;
      final r = rounded
          ? math.min(8.0, math.min(dx.abs() * 0.3, (to.dy - from.dy).abs() / 2))
          : 0.0;
      final sx = dx.sign, sy = (to.dy - from.dy).sign;
      path.lineTo(mx - sx * r, from.dy);
      if (r > 0) {
        path.quadraticBezierTo(mx, from.dy, mx, from.dy + sy * r);
      }
      path.lineTo(mx, to.dy - sy * r);
      if (r > 0) {
        path.quadraticBezierTo(mx, to.dy, mx + sx * r, to.dy);
      }
      path.lineTo(to.dx, to.dy);
    case BranchLineStyle.shearedElbow:
      final mx = from.dx + dx * 0.3;
      path
        ..lineTo(mx, from.dy)
        ..lineTo(mx + dx * 0.15, to.dy)
        ..lineTo(to.dx, to.dy);
    case BranchLineStyle.angle:
      final mx = from.dx + dx * 0.45;
      path
        ..lineTo(mx, to.dy)
        ..lineTo(to.dx, to.dy);
    case BranchLineStyle.none:
      return;
  }
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  if (t < 1) {
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  } else {
    canvas.drawPath(path, paint);
  }
}

// ---------------------------------------------------------------------------
// Verbindungen
// ---------------------------------------------------------------------------

double _headLength(ArrowHead h, double w) => switch (h) {
      ArrowHead.none => 0,
      ArrowHead.oval => 3.2 + w,
      ArrowHead.diamond => 9 + w,
      _ => 8.5 + w * 1.5,
    };

void _paintHead(
  Canvas canvas,
  ArrowHead h,
  Offset tip,
  Offset dir,
  Color color,
  double w,
) {
  if (h == ArrowHead.none) return;
  final d = unit(dir);
  final n = Offset(-d.dy, d.dx);
  final len = 10 + w * 1.6, half = 4.6 + w * 0.9;
  final fill = Paint()..color = color;
  switch (h) {
    case ArrowHead.arrow:
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo((tip - d * len + n * half).dx, (tip - d * len + n * half).dy)
          ..lineTo((tip - d * len - n * half).dx, (tip - d * len - n * half).dy)
          ..close(),
        fill,
      );
    case ArrowHead.stealth:
      final back = tip - d * (len * 0.72);
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo((tip - d * len + n * half).dx, (tip - d * len + n * half).dy)
          ..lineTo(back.dx, back.dy)
          ..lineTo((tip - d * len - n * half).dx, (tip - d * len - n * half).dy)
          ..close(),
        fill,
      );
    case ArrowHead.openArrow:
      canvas.drawPath(
        Path()
          ..moveTo((tip - d * len + n * half).dx, (tip - d * len + n * half).dy)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo((tip - d * len - n * half).dx, (tip - d * len - n * half).dy),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.4, w)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    case ArrowHead.diamond:
      final m = tip - d * (len * 0.5);
      final e = tip - d * len;
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo((m + n * half * 0.8).dx, (m + n * half * 0.8).dy)
          ..lineTo(e.dx, e.dy)
          ..lineTo((m - n * half * 0.8).dx, (m - n * half * 0.8).dy)
          ..close(),
        fill,
      );
    case ArrowHead.oval:
      canvas.drawCircle(tip - d * (2.6 + w * 0.5), 2.6 + w * 0.6, fill);
    case ArrowHead.none:
      break;
  }
}

/// Zeichnet eine Verbindung inkl. Pfeilen, Beschriftung und Auswahl.
void paintRelationship(
  Canvas canvas,
  RelationshipGeometry g, {
  required AreolePalette palette,
  required MapDesign design,
  required TextPainterCache texts,
  required bool selected,
  required bool editingLabel,
  required double scale,
  bool handles = true,
}) {
  final p = palette;
  final rel = g.relationship;
  final color = rel.color != null ? p.adaptText(Color(rel.color!)) : p.relationship;
  final w = rel.lineWidth != null ? (rel.lineWidth! * 1.33).clamp(0.8, 8.0) : 2.0;
  final start = g.partial ? ArrowHead.none : (rel.startArrow ?? design.relationshipStart);
  final end = rel.endArrow ?? design.relationshipEnd;
  final dash = rel.dash ?? design.relationshipDash;

  if (selected) {
    // Leuchtender Saum unter der Linie.
    canvas.drawPath(
      g.path,
      Paint()
        ..color = p.selection.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w + 7
        ..strokeCap = StrokeCap.round,
    );
  }
  // Linie bis kurz vor die Pfeilspitzen.
  final metrics = g.path.computeMetrics().toList();
  final total = metrics.fold<double>(0, (a, m) => a + m.length);
  final cutStart = _headLength(start, w) * 0.8;
  final cutEnd = _headLength(end, w) * 0.8;
  final trimmed = Path();
  var acc = 0.0;
  for (final m in metrics) {
    final a = math.max(0.0, cutStart - acc);
    final b = math.min(m.length, total - cutEnd - acc);
    if (b > a) trimmed.addPath(m.extractPath(a, b), Offset.zero);
    acc += m.length;
  }
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  if (g.partial) {
    strokeDashed(canvas, trimmed, paint, LineDash.dash);
  } else if (rel.dependency != null && rel.label.isEmpty) {
    // Referenz: die Linie setzt rund um das Abhängigkeits-Symbol aus.
    final icon = dependencyIconRect(g.mid, g.p0, g.p3).inflate(3.5);
    strokeDashed(canvas, _cutOut(trimmed, icon), paint, dash);
  } else {
    strokeDashed(canvas, trimmed, paint, dash);
  }
  _paintHead(canvas, end, g.p3, g.endDir, color, w);
  _paintHead(canvas, start, g.p0, -g.startDir, color, w);
  // Areole-Designs markieren den Anfang mit einem Punkt; die Referenz nicht.
  if (start == ArrowHead.none && !g.partial && !design.isClassic) {
    canvas.drawCircle(g.p0, 2.2 + w * 0.3, Paint()..color = color);
  }

  if (rel.label.isNotEmpty && !editingLabel && design.isClassic) {
    _paintClassicLabel(canvas, g, design, texts, selected: selected);
  } else if (rel.label.isNotEmpty && !editingLabel) {
    final tp = texts.get(
      rel.label,
      TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        fontStyle: FontStyle.italic,
        color: color,
      ),
      160,
    );
    final box = Rect.fromCenter(
      center: g.mid,
      width: tp.width + 14,
      height: tp.height + 6,
    );
    final rr = RRect.fromRectAndRadius(box, Radius.circular(box.height / 2));
    canvas.drawRRect(rr, Paint()..color = p.canvas);
    canvas.drawRRect(
      rr,
      Paint()
        ..color = color.withValues(alpha: selected ? 0.8 : 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    paintText(canvas, tp, box.center - Offset(tp.width / 2, tp.height / 2));
  }

  // Aufgaben-Abhängigkeit: Symbol an der Kurvenmitte (Referenz 17).
  final dep = rel.dependency;
  if (dep != null && rel.label.isEmpty && !g.partial) {
    final r = dependencyIconRect(g.mid, g.p0, g.p3);
    if (selected) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.inflate(3), const Radius.circular(3)),
        Paint()..color = p.selection.withValues(alpha: 0.22),
      );
    }
    paintDependencyIcon(canvas, r, dep);
  }

  if (handles && selected && !g.partial) {
    _paintRelationshipHandles(canvas, g, p, scale);
  }
}

/// [path] ohne die Stücke innerhalb von [r] (abgetastet in 1-px-Schritten).
Path _cutOut(Path path, Rect r) {
  final out = Path();
  for (final m in path.computeMetrics()) {
    double? from;
    for (var d = 0.0;; d = math.min(d + 1, m.length)) {
      final p = m.getTangentForOffset(d)?.position;
      final inside = p != null && r.contains(p);
      if (!inside && from == null) from = d;
      if ((inside || d >= m.length) && from != null) {
        if (d > from) out.addPath(m.extractPath(from, d), Offset.zero);
        from = null;
      }
      if (d >= m.length) break;
    }
  }
  return out;
}

/// Anfasser einer ausgewählten Verbindung (über den Zweigen gezeichnet).
void paintRelationshipHandles(
  Canvas canvas,
  RelationshipGeometry g,
  AreolePalette palette,
  double scale,
) {
  if (!g.partial) _paintRelationshipHandles(canvas, g, palette, scale);
}

/// Beschriftung wie die Referenz: Kasten im Anmerkungs-Format der Datei
/// (Standard: Hellbeige, Rand Ocker, Schrift Segoe UI 10 pt dunkelbraun).
void _paintClassicLabel(
  Canvas canvas,
  RelationshipGeometry g,
  MapDesign design,
  TextPainterCache texts, {
  required bool selected,
}) {
  final callout = design.layout.topicStyles?.callout;
  Color c(int? v, int fallback) =>
      Color(v == null || (v >> 24) == 0 ? fallback : v);
  final fill = c(callout?.fillColor, 0xFFF4F3EB);
  final line = c(callout?.lineColor, 0xFFC4A224);
  final ink = c(callout?.fontColor, 0xFF332B09);
  final tp = texts.get(
    g.relationship.label,
    TextStyle(
      fontFamily:
          renderFamily(
            callout?.fontFamily ?? design.layout.fontFamily ?? 'Segoe UI',
          ) ??
          kAreoleFont,
      fontFamilyFallback: const [kAreoleFont],
      fontSize: (callout?.fontSize ?? 10) * 4 / 3,
      fontWeight: callout?.bold == true ? FontWeight.w700 : FontWeight.w400,
      fontStyle:
          callout?.italic == true ? FontStyle.italic : FontStyle.normal,
      color: ink,
      height: 1.33,
    ),
    200,
  );
  final box = Rect.fromCenter(
    center: g.mid,
    // Ränder gemessen an Referenz 17 (200 %).
    width: tp.width + 30,
    height: tp.height + 18,
  );
  final rr = RRect.fromRectAndRadius(box, const Radius.circular(4));
  canvas.drawRRect(rr, Paint()..color = fill);
  canvas.drawRRect(
    rr.deflate(0.5),
    Paint()
      ..color = selected ? line : line.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
  paintText(canvas, tp, box.center - Offset(tp.width / 2, tp.height / 2));
}

void _paintRelationshipHandles(
  Canvas canvas,
  RelationshipGeometry g,
  AreolePalette p,
  double scale,
) {
  final s = 1 / scale.clamp(0.5, 2.0);
  final tangent = Paint()
    ..color = p.selection.withValues(alpha: 0.55)
    ..strokeWidth = 1.1 * s;
  final showControls = g.shape != RelationshipLineShape.straight;
  if (showControls) {
    canvas.drawLine(g.p0, g.h1, tangent);
    canvas.drawLine(g.p3, g.h2, tangent);
  }
  // Endpunkte: Ring (Anschluss am Zweig), Kontrollpunkte: gefüllte Raute.
  for (final e in [g.p0, g.p3]) {
    canvas.drawCircle(e, 6 * s, Paint()..color = p.canvas);
    canvas.drawCircle(
      e,
      5 * s,
      Paint()
        ..color = p.selection
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s,
    );
  }
  if (!showControls) return;
  for (final c in [g.h1, g.h2]) {
    final r = 5.5 * s;
    final diamond = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, c.dy)
      ..close();
    canvas.drawPath(diamond, Paint()..color = p.selection);
    canvas.drawPath(
      diamond,
      Paint()
        ..color = p.canvas
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * s,
    );
  }
}

// ---------------------------------------------------------------------------
// Overlay: Werkzeug, Ziehpunkt, Vorschau
// ---------------------------------------------------------------------------

void paintStructureOverlay(
  Canvas canvas, {
  required MapCanvasController controller,
  required AreolePalette palette,
  required MapDesign design,
  required double scale,
}) {
  final p = palette;
  final st = controller.structure;
  final layout = controller.layout;
  final s = 1 / scale.clamp(0.5, 2.0);

  // Ziehpunkt am ausgewählten Hauptzweig.
  final pin = st.mainPinHandle();
  if (pin != null && st.drag == null) {
    final b = layout[controller.document.selection.single]!;
    _paintPin(canvas, pin.center, b, p, s);
  }

  // Vorschau beim freien Verschieben eines Hauptzweigs.
  final ghost = st.previewMainRect();
  if (ghost != null) {
    final rr = RRect.fromRectAndRadius(ghost, const Radius.circular(10));
    canvas.drawRRect(rr, Paint()..color = p.accent.withValues(alpha: 0.10));
    strokeDashed(
      canvas,
      Path()..addRRect(rr),
      Paint()
        ..color = p.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * s,
      LineDash.dash,
    );
  }

  // Endpunkt einer Verbindung wird auf ein anderes Thema gezogen.
  final d = st.drag;
  if (d != null && d.retargetId != null) {
    final t = layout[d.retargetId!];
    if (t != null) {
      final ring = RRect.fromRectAndRadius(
        t.rect.inflate(5),
        const Radius.circular(12),
      );
      canvas.drawRRect(
        ring,
        Paint()
          ..color = p.selection
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s,
      );
    }
  }

  // Werkzeug „Verbindung einfügen": Anfang markiert, Linie zum Zeiger.
  if (st.toolActive) {
    final from = st.toolFromId == null ? null : layout[st.toolFromId!];
    final hover = controller.hoverId == null ? null : layout[controller.hoverId!];
    if (hover != null && hover != from) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(hover.rect.inflate(5), const Radius.circular(12)),
        Paint()
          ..color = p.relationship.withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * s,
      );
    }
    if (from != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(from.rect.inflate(5), const Radius.circular(12)),
        Paint()
          ..color = p.relationship
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s,
      );
      final ptr = st.toolPointer;
      if (ptr != null) {
        final target = hover != null && hover != from ? hover.rect.center : ptr;
        final a = rectEdgePoint(from.rect.inflate(4), target);
        final dir = target - a;
        final n = unit(Offset(-dir.dy, dir.dx)) * math.min(60, dir.distance * 0.3);
        final path = Path()
          ..moveTo(a.dx, a.dy)
          ..cubicTo(
            (a + dir * 0.25 + n).dx,
            (a + dir * 0.25 + n).dy,
            (a + dir * 0.75 + n).dx,
            (a + dir * 0.75 + n).dy,
            target.dx,
            target.dy,
          );
        strokeDashed(
          canvas,
          path,
          Paint()
            ..color = p.relationship
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
          design.relationshipDash,
        );
        canvas.drawCircle(target, 3.5, Paint()..color = p.relationship);
      }
    }
  }
}

void _paintPin(Canvas canvas, Offset c, TopicBox b, AreolePalette p, double s) {
  // Dreieck außen an der oberen inneren Ecke, Spitze zeigt auf den Zweig;
  // gefüllt dunkel = frei positioniert (Referenz: Ziehpunkt schwarz).
  final left = b.side == BranchSide.left;
  final r = 10 * s;
  final sx = left ? 1.0 : -1.0;
  // Rechter Winkel außen, Hypotenuse zur Ecke des Zweigs.
  final outer = c + Offset(sx * r * 0.45, -r * 0.45);
  final tri = Path()
    ..moveTo(outer.dx, outer.dy)
    ..lineTo(outer.dx - sx * r, outer.dy)
    ..lineTo(outer.dx, outer.dy + r)
    ..close();
  final pinned = b.topic.offsetPinned;
  canvas.drawPath(
    tri,
    Paint()
      ..color = p.canvas
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * s
      ..strokeJoin = StrokeJoin.round,
  );
  canvas.drawPath(tri, Paint()..color = pinned ? p.text : p.selection);
}

/// Hilfsfunktion für Tests/Werkzeuge: Mittelpunkt des Ziehpunkts.
Offset pinCenterFor(TopicBox b) => StructureState.mainPinCenter(b);
