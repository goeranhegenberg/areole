// Bildmarke „Areole": ein Polster (Kreis) mit austreibenden Stacheln,
// an den Spitzen Knoten – dasselbe Motiv wie das App-Icon.
// Gezeichnet, nicht als Bild – skaliert in jeder Größe scharf.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'tokens.dart';

class AreoleMark extends StatelessWidget {
  const AreoleMark({super.key, this.size = 24, this.color, this.spineColor});
  final double size;
  final Color? color;
  final Color? spineColor;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(
        color ?? AreoleColors.signal,
        spineColor ?? (dark ? const Color(0xFFF1F4F6) : AreoleColors.ink),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color, this.spine);
  final Color color;
  final Color spine;

  /// Stacheln wie im App-Icon (`tool/icon/make_icon.py`): Winkel in Grad
  /// (0 = rechts, im Uhrzeigersinn) und relative Länge.
  static const _spines = [
    (-90.0, 1.0),
    (-38.0, 0.86),
    (8.0, 0.96),
    (55.0, 0.8),
    (125.0, 0.9),
    (172.0, 0.84),
    (-140.0, 0.92),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final area = size.width / 2 * 0.97;
    // Unter ~20 px nur Stacheln ohne Knoten (wie die kleinen Icon-Größen).
    final small = size.width < 20;
    final cushionR = area * (small ? 0.40 : 0.32);
    final tipR = small ? 0.0 : area * 0.105;
    final spineW = area * (small ? 0.15 : 0.085);
    final spinePaint = Paint()..color = spine;
    final tipPaint = Paint()..color = color;
    for (final (deg, length) in _spines) {
      final a = deg * math.pi / 180;
      final d = Offset(math.cos(a), math.sin(a));
      final n = Offset(-d.dy, d.dx);
      final p0 = c + d * cushionR * 0.6;
      final p1 = c + d * (area * length - tipR * 0.9);
      final w0 = spineW * 0.75, w1 = spineW * 0.42;
      canvas.drawPath(
        Path()
          ..moveTo((p0 + n * w0).dx, (p0 + n * w0).dy)
          ..lineTo((p1 + n * w1).dx, (p1 + n * w1).dy)
          ..lineTo((p1 - n * w1).dx, (p1 - n * w1).dy)
          ..lineTo((p0 - n * w0).dx, (p0 - n * w0).dy)
          ..close(),
        spinePaint,
      );
      canvas.drawCircle(p1, w1, spinePaint);
      if (!small) canvas.drawCircle(c + d * area * length, tipR, tipPaint);
    }
    canvas.drawCircle(c, cushionR, Paint()..color = color);
    if (!small) {
      canvas.drawCircle(
        c + Offset(-cushionR * 0.3, -cushionR * 0.3),
        cushionR * 0.28,
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.color != color || old.spine != spine;
}
