// Abhängigkeits-Symbol an Verbindungen (Referenz 17, Gantt-Abhängigkeit):
// zwei Gantt-Balken und ein roter Pfeil an der Kante, die die Abhängigkeit
// verknüpft – Ende → Anfang, Anfang → Anfang, Ende → Ende, Anfang → Ende.
// Nachgezeichnet nach Exporten der Referenz 17 (COM, 400 %).

import 'dart:ui';

import '../model/mind_map.dart';

const _barFill = Color(0xFFF7CF6E);
const _barLine = Color(0xFFB98A2E);
const _barArrow = Color(0xFF5E5340);
const _red = Color(0xFFD91A1A);

/// Zeichnet das Symbol für [type] in [r] (Raster 16 × 16).
void paintDependencyIcon(Canvas canvas, Rect r, TaskDependency type) {
  final k = r.width / 16;
  Offset p(double x, double y) => r.topLeft + Offset(x * k, y * k);
  Rect box(double l, double t, double w, double h) =>
      Rect.fromPoints(p(l, t), p(l + w, t + h));

  // Balken oben (Vorgänger) und unten (Nachfolger), roter Pfeil bei x.
  final (Rect top, Rect bottom, double x) = switch (type) {
    TaskDependency.finishToStart => (box(0.5, 1, 8.5, 6), box(6.5, 8, 9, 6), 8.4),
    TaskDependency.startToFinish => (box(6.5, 1, 9, 6), box(0.5, 8, 8.5, 6), 7.6),
    TaskDependency.startToStart => (box(3, 1, 12.5, 6), box(3, 8, 12.5, 6), 2),
    TaskDependency.finishToFinish => (box(0.5, 1, 12.5, 6), box(0.5, 8, 12.5, 6), 14),
  };
  final fill = Paint()..color = _barFill;
  final line = Paint()
    ..color = _barLine
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8 * k;
  final arrow = Paint()
    ..color = _barArrow
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9 * k
    ..strokeCap = StrokeCap.round;
  for (final b in [top, bottom]) {
    canvas.drawRect(b, fill);
    canvas.drawRect(b, line);
    // Kleiner Pfeil im Balken (Zeitrichtung).
    final y = b.center.dy;
    final x0 = b.left + b.width * 0.22, x1 = b.right - b.width * 0.18;
    canvas.drawLine(Offset(x0, y), Offset(x1, y), arrow);
    canvas.drawPath(
      Path()
        ..moveTo(x1 - 2 * k, y - 1.6 * k)
        ..lineTo(x1, y)
        ..lineTo(x1 - 2 * k, y + 1.6 * k),
      arrow,
    );
  }
  // Roter Pfeil nach unten über beide Balken.
  final red = Paint()
    ..color = _red
    ..strokeWidth = 1.2 * k
    ..strokeCap = StrokeCap.butt;
  canvas.drawLine(p(x, 0), p(x, 12.6), red);
  canvas.drawPath(
    Path()
      ..moveTo(p(x - 2.4, 12).dx, p(x - 2.4, 12).dy)
      ..lineTo(p(x + 2.4, 12).dx, p(x + 2.4, 12).dy)
      ..lineTo(p(x, 15.6).dx, p(x, 15.6).dy)
      ..close(),
    Paint()..color = _red,
  );
}
