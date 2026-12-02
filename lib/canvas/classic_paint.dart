// Zeichnen in der klassischen Darstellung (Map-Design „Klassisch"):
// Formen mit 1-px-Rand, „Linie" als Unterstrich (mit hinterlegter Fläche,
// wenn der Zweig eine Füllung hat), Winkellinien mit gemeinsamem
// Sammelstrich, Ein-/Ausklapp-Kreis. Gemeinsam für die Map-Fläche
// (`MapPainter`) und den Vektor-Export (`SceneBuilder` über
// `RecordingCanvas`) – beide sehen dadurch gleich aus.
//
// Maße gemessen an Exporten der Referenz 17 (`tool/ref_render.ps1`,
// Vergleich `build/shots/optik_vergleich_*.png`).

import 'dart:math' as math;
import 'dart:ui';

import '../layout/map_layout.dart';
import '../layout/flow_shapes.dart';
import '../model/mind_map.dart';
import 'structure_paint.dart';
import 'topic_look.dart';

/// Strichstärke der Formränder, Unterstriche und Verbindungslinien in
/// Bildpunkten. Die Referenz zeichnet sie unabhängig vom Zoom 1 px breit
/// (Haarlinie); die Fläche rechnet deshalb `1 / Zoom` in Map-Einheiten um.
const kClassicLineWidth = 1.0;

/// Untergrenze dieser Haarlinie in Map-Einheiten: ab 200 % Zoom werden die
/// Linien breiter (Referenz: 1 px bei 200 %, 2 px bei 400 %).
const kRefMinLineWidth = 0.5;

/// Größter Radius des Bogens vom Sammelstrich zum Kind.
const kClassicElbowRadius = 18.9; // 5 mm, bei 400 % gemessen

/// Umriss einer Form in Referenz-Optik.
Path classicShapePath(Rect r, TopicShape shape, double radius) {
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
      return Path()..addRect(r);
    case TopicShape.hexagon:
      final i = math.min(r.height / 2, r.width / 4);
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
        // Radius nie größer als die halbe Kante (winzige Vorschauen).
        ..addRRect(RRect.fromRectAndRadius(
            r,
            Radius.circular(math.max(
                0, math.min(radius, math.min(r.height, r.width) / 2)))));
  }
}

/// Form eines Zweigs: Füllung + Rand bzw. (Linie) Fläche + Unterstrich.
void paintClassicBody(
  Canvas canvas,
  TopicBox b,
  TopicLook look, {
  double lineWidth = kClassicLineWidth,
}) {
  // Nur die Form – Tags/Aufgabeninfo hängen als eigene Kästen darunter.
  final r = b.shapeRect;
  if (b.shape == TopicShape.line || b.shape == TopicShape.none) {
    // Die Referenz legt die Füllung einer „Linie" als Rechteck hinter Text und
    // Unterstrich; die Form der Ebene bleibt.
    if (look.fill != null) canvas.drawRect(r, Paint()..color = look.fill!);
    if (b.shape == TopicShape.line) {
      final y = r.bottom - lineWidth / 2;
      canvas.drawLine(
        Offset(r.left, y),
        Offset(r.right, y),
        Paint()
          ..color = look.branch
          ..strokeWidth = lineWidth,
      );
    }
    return;
  }
  final path =
      classicShapePath(r.deflate(lineWidth / 2), b.shape, look.radius);
  if (look.fill != null) canvas.drawPath(path, Paint()..color = look.fill!);
  if (look.border != null) {
    canvas.drawPath(
      path,
      Paint()
        ..color = look.border!
        ..style = PaintingStyle.stroke
        ..strokeWidth = lineWidth,
    );
  }
}

/// Verbindungslinie Elternzweig → Kind in der Linienfarbe des Kindes.
/// [t] < 1 zeichnet nur den Anfang (Austreiben-Animation).
void paintClassicConnector(
  Canvas canvas,
  Connector c,
  Color color, {
  double t = 1,
  double lineWidth = kClassicLineWidth,
}) {
  final style = c.lineStyle ?? BranchLineStyle.roundedElbow;
  switch (c.style) {
    case ConnectorStyle.curve:
      paintBranchLine(
        canvas,
        style,
        c.from,
        c.to,
        color,
        width: lineWidth,
        t: t,
        midX: c.elbowX,
        maxRadius: kClassicElbowRadius,
      );
      // Stück bis zum Sammelstrich in der Farbe des Elternzweigs.
      final stub = c.stubArgb;
      if (stub != null && c.elbowX != null && t >= 1) {
        canvas.drawLine(
          c.from,
          Offset(c.elbowX!, c.from.dy),
          Paint()
            ..color = Color(stub)
            ..strokeWidth = lineWidth,
        );
      }
    case ConnectorStyle.elbow:
      // Baum/Organigramm: rechtwinklig mit kleinen Rundungen.
      final path = Path()..moveTo(c.from.dx, c.from.dy);
      const r = 6.0;
      if (c.elbowX != null) {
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
        ..strokeWidth = lineWidth;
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
          ..strokeWidth = lineWidth,
      );
  }
}

/// Ein-/Ausklapp-Kreis wie die Referenz: kleiner weißer Kreis mit grauem Rand
/// und „−" auf der Linie direkt außerhalb des Zweigs. [strong] = Hover/
/// Auswahl (kräftiger), [hot] = Zeiger direkt darauf.
void paintClassicToggle(
  Canvas canvas,
  Offset c,
  Color background, {
  bool strong = false,
  bool hot = false,
}) {
  const r = 5.5;
  final rim = hot
      ? const Color(0xFF3170AF)
      : (strong ? const Color(0xFF6E6E6E) : const Color(0xFFA6A6A6));
  canvas.drawCircle(c, r, Paint()..color = background);
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..color = rim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
  canvas.drawLine(
    c - const Offset(2.8, 0),
    c + const Offset(2.8, 0),
    Paint()
      ..color = strong || hot ? rim : const Color(0xFF7F7F7F)
      ..strokeWidth = 1.2,
  );
}

/// Eingeklappt: Kapsel mit der Zahl der versteckten Unterzweige (Rahmen
/// [pill], Text zeichnet der Aufrufer).
void paintClassicCountPill(
  Canvas canvas,
  RRect pill,
  Color background,
  Color rim, {
  double lineWidth = 1,
}) {
  canvas.drawRRect(pill, Paint()..color = background);
  canvas.drawRRect(
    pill.deflate(lineWidth / 2),
    Paint()
      ..color = rim
      ..style = PaintingStyle.stroke
      ..strokeWidth = lineWidth,
  );
}
