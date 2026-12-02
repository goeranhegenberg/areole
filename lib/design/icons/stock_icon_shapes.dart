// Zeichnungen der Stock-Icons (Teil von stock_icons.dart).
//
// 16er-Raster, weiche Rundungen, flache Flächen mit dezentem Glanz - eigene
// Vektoren mit gleicher Bedeutung und Farbcodierung wie die Referenz, keine
// Kopie der Bitmaps der Referenz.

part of 'stock_icons.dart';

// ---------------------------------------------------------------- Hilfen

Paint _fill(Color c) => Paint()
  ..color = c
  ..isAntiAlias = true;

Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..isAntiAlias = true;

Color _darker(Color c, [double f = 0.22]) {
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness - f).clamp(0.0, 1.0)).toColor();
}

const _white = Color(0xFFFFFFFF);
const _ink = Color(0xFF101820);

// ---------------------------------------------------------------- Icons

void _flag(Canvas c, Color color) {
  // Fahnenmast
  c.drawLine(
    const Offset(3.4, 2.2),
    const Offset(3.4, 14.4),
    _stroke(const Color(0xFF4A4F54), 1.7),
  );
  // Wehendes Tuch mit weicher Welle
  final path = Path()
    ..moveTo(4, 2.6)
    ..cubicTo(6.5, 1.4, 8.6, 3.6, 11, 2.8)
    ..cubicTo(12.4, 2.4, 13.4, 2.2, 14, 2.4)
    ..lineTo(14, 9.2)
    ..cubicTo(12.4, 8.6, 11.4, 9.8, 9.6, 9.8)
    ..cubicTo(7.6, 9.8, 6.2, 8.4, 4, 9.2)
    ..close();
  c.drawPath(path, _fill(color));
  if (color.computeLuminance() < 0.08) {
    // Sehr dunkle Flagge: feine helle Kante, damit sie auch dunkel trägt.
    c.drawPath(path, _stroke(const Color(0x66B7C0C6), 0.6));
  }
  // Glanzkante oben
  final shine = Path()
    ..moveTo(4.6, 3.4)
    ..cubicTo(6.6, 2.6, 8.4, 4.2, 10.6, 3.7);
  c.drawPath(shine, _stroke(_white.withValues(alpha: 0.45), 0.8));
  c.drawCircle(const Offset(3.4, 2.0), 1.0, _fill(const Color(0xFF4A4F54)));
}

void _badgeGlyph(Canvas c, Color color, void Function(Canvas) glyph) {
  c.drawCircle(const Offset(8, 8), 7, _fill(color));
  c.drawCircle(
    const Offset(8, 8),
    6.4,
    _stroke(_white.withValues(alpha: 0.18), 0.8),
  );
  glyph(c);
}

void _question(Canvas c) {
  final p = Path()
    ..moveTo(5.6, 6.1)
    ..cubicTo(5.6, 4.4, 6.8, 3.6, 8.1, 3.6)
    ..cubicTo(9.6, 3.6, 10.6, 4.6, 10.6, 5.8)
    ..cubicTo(10.6, 7.4, 8.2, 7.6, 8.2, 9.4);
  c.drawPath(p, _stroke(_white, 1.7));
  c.drawCircle(const Offset(8.2, 11.9), 1.05, _fill(_white));
}

void _dollarGlyph(Canvas c) {
  final p = Path()
    ..moveTo(10.4, 5.6)
    ..cubicTo(10.0, 4.6, 9.1, 4.3, 8.0, 4.3)
    ..cubicTo(6.6, 4.3, 5.7, 5.0, 5.7, 6.0)
    ..cubicTo(5.7, 8.3, 10.5, 7.3, 10.5, 9.9)
    ..cubicTo(10.5, 11.0, 9.4, 11.7, 8.0, 11.7)
    ..cubicTo(6.8, 11.7, 5.8, 11.2, 5.5, 10.2);
  c.drawPath(p, _stroke(_white, 1.45));
  c.drawLine(const Offset(8, 2.9), const Offset(8, 13.1), _stroke(_white, 1.2));
}

void _thumb(Canvas c, {required bool up}) {
  final color = up ? const Color(0xFF2E9E6A) : const Color(0xFFE5484D);
  c.save();
  if (!up) {
    c.translate(16, 16);
    c.rotate(math.pi);
  }
  // Manschette
  final cuff = RRect.fromRectAndRadius(
    const Rect.fromLTWH(1.6, 7.0, 3.2, 7.4),
    const Radius.circular(1.0),
  );
  c.drawRRect(cuff, _fill(_darker(color, 0.12)));
  // Hand mit Daumen
  final hand = Path()
    ..moveTo(5.4, 7.2)
    ..lineTo(8.2, 2.6)
    ..cubicTo(8.6, 1.9, 9.9, 2.0, 10.0, 3.0)
    ..lineTo(9.6, 6.2)
    ..lineTo(13.0, 6.2)
    ..cubicTo(14.2, 6.2, 14.8, 7.2, 14.5, 8.2)
    ..lineTo(13.2, 13.0)
    ..cubicTo(13.0, 13.9, 12.3, 14.4, 11.4, 14.4)
    ..lineTo(5.4, 14.4)
    ..close();
  c.drawPath(hand, _fill(color));
  c.drawLine(
    const Offset(9.6, 9.0),
    const Offset(13.8, 9.0),
    _stroke(_white.withValues(alpha: 0.5), 0.7),
  );
  c.drawLine(
    const Offset(9.4, 11.6),
    const Offset(13.2, 11.6),
    _stroke(_white.withValues(alpha: 0.5), 0.7),
  );
  c.restore();
}

void _smiley(Canvas c, int mood) {
  // Kräftiges Gelb mit goldenem Rand, dunkles Gesicht (wie die Referenz).
  const face = Color(0xFFFFE01A);
  c.drawCircle(const Offset(8, 8), 7, _fill(face));
  c.drawCircle(const Offset(8, 8), 7, _stroke(const Color(0xFFC79A00), 0.9));
  final eye = _fill(const Color(0xFF2A2410));
  c.drawOval(
    Rect.fromCenter(center: const Offset(5.7, 6.4), width: 1.4, height: 1.9),
    eye,
  );
  c.drawOval(
    Rect.fromCenter(center: const Offset(10.3, 6.4), width: 1.4, height: 1.9),
    eye,
  );
  final mouth = _stroke(const Color(0xFF2A2410), 1.1);
  if (mood > 0) {
    c.drawPath(
      Path()
        ..moveTo(4.8, 9.4)
        ..quadraticBezierTo(8, 12.9, 11.2, 9.4),
      mouth,
    );
  } else if (mood == 0) {
    c.drawLine(const Offset(5.4, 10.6), const Offset(10.6, 10.6), mouth);
  } else {
    c.drawPath(
      Path()
        ..moveTo(5.0, 11.6)
        ..quadraticBezierTo(8, 8.8, 11.0, 11.6),
      mouth,
    );
  }
}

void _hammer(Canvas c) {
  const wood = Color(0xFFA0683A);
  const head = Color(0xFF7A4A24);
  // Sockel
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(1.6, 12.4, 7.4, 2.2),
      const Radius.circular(0.8),
    ),
    _fill(head),
  );
  c.save();
  c.translate(9.4, 6.8);
  c.rotate(-math.pi / 4);
  // Stiel
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(-0.7, -0.6, 7.6, 1.6),
      const Radius.circular(0.8),
    ),
    _fill(wood),
  );
  // Kopf
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(-2.6, -3.6, 4.0, 7.4),
      const Radius.circular(1.0),
    ),
    _fill(head),
  );
  c.drawLine(
    const Offset(-2.6, -1.8),
    const Offset(1.4, -1.8),
    _stroke(const Color(0xFFD7A576), 0.7),
  );
  c.drawLine(
    const Offset(-2.6, 2.0),
    const Offset(1.4, 2.0),
    _stroke(const Color(0xFFD7A576), 0.7),
  );
  c.restore();
}

void _emergency(Canvas c) {
  // Rundumleuchte
  const red = Color(0xFFE5484D);
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(3.0, 12.0, 10.0, 2.6),
      const Radius.circular(0.9),
    ),
    _fill(const Color(0xFF2E3338)),
  );
  final dome = Path()
    ..moveTo(4.4, 12.0)
    ..lineTo(4.4, 8.6)
    ..cubicTo(4.4, 6.4, 6.0, 5.0, 8.0, 5.0)
    ..cubicTo(10.0, 5.0, 11.6, 6.4, 11.6, 8.6)
    ..lineTo(11.6, 12.0)
    ..close();
  c.drawPath(dome, _fill(red));
  c.drawPath(
    Path()
      ..moveTo(6.2, 11.2)
      ..lineTo(6.2, 8.8)
      ..cubicTo(6.2, 7.6, 6.9, 6.9, 7.6, 6.7),
    _stroke(_white.withValues(alpha: 0.6), 1.0),
  );
  final ray = _stroke(red, 1.2);
  c.drawLine(const Offset(8, 1.2), const Offset(8, 2.8), ray);
  c.drawLine(const Offset(2.6, 3.4), const Offset(3.7, 4.5), ray);
  c.drawLine(const Offset(13.4, 3.4), const Offset(12.3, 4.5), ray);
  c.drawLine(const Offset(0.9, 8.0), const Offset(2.4, 8.0), ray);
  c.drawLine(const Offset(15.1, 8.0), const Offset(13.6, 8.0), ray);
}

void _calendar(Canvas c) {
  const blue = Color(0xFF009FE3);
  final body = RRect.fromRectAndRadius(
    const Rect.fromLTWH(1.6, 2.8, 12.8, 11.8),
    const Radius.circular(2.0),
  );
  c.drawRRect(body, _fill(_white));
  c.drawRRect(body, _stroke(const Color(0xFF6B7378), 1.0));
  c.save();
  c.clipRRect(body);
  c.drawRect(const Rect.fromLTWH(1.6, 2.8, 12.8, 3.4), _fill(blue));
  c.restore();
  c.drawLine(const Offset(5, 1.6), const Offset(5, 4.0), _stroke(_ink, 1.3));
  c.drawLine(const Offset(11, 1.6), const Offset(11, 4.0), _stroke(_ink, 1.3));
  final dot = _fill(const Color(0xFF6B7378));
  for (var y = 0; y < 2; y++) {
    for (var x = 0; x < 3; x++) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(3.6 + x * 3.2, 7.6 + y * 3.1, 2.0, 1.8),
          const Radius.circular(0.4),
        ),
        (x == 2 && y == 1) ? _fill(const Color(0xFFFF7600)) : dot,
      );
    }
  }
}

void _arrow(Canvas c, double angle) {
  const blue = Color(0xFF009FE3);
  c.drawCircle(const Offset(8, 8), 7, _fill(blue));
  c.save();
  c.translate(8, 8);
  c.rotate(angle);
  final p = _stroke(_white, 1.7);
  c.drawLine(const Offset(-3.6, 0), const Offset(3.4, 0), p);
  c.drawPath(
    Path()
      ..moveTo(0.4, -3.0)
      ..lineTo(3.6, 0)
      ..lineTo(0.4, 3.0),
    p,
  );
  c.restore();
}

void _note(Canvas c) {
  const paper = Color(0xFFFFF4C2);
  final sheet = Path()
    ..moveTo(2.4, 1.6)
    ..lineTo(10.6, 1.6)
    ..lineTo(13.6, 4.6)
    ..lineTo(13.6, 14.4)
    ..lineTo(2.4, 14.4)
    ..close();
  c.drawPath(sheet, _fill(paper));
  c.drawPath(sheet, _stroke(const Color(0xFFC9A227), 0.9));
  c.drawPath(
    Path()
      ..moveTo(10.6, 1.6)
      ..lineTo(10.6, 4.6)
      ..lineTo(13.6, 4.6),
    _stroke(const Color(0xFFC9A227), 0.9),
  );
  final l = _stroke(const Color(0xFF8C7A3A), 0.9);
  c.drawLine(const Offset(4.4, 7.0), const Offset(11.6, 7.0), l);
  c.drawLine(const Offset(4.4, 9.4), const Offset(11.6, 9.4), l);
  c.drawLine(const Offset(4.4, 11.8), const Offset(9.0, 11.8), l);
}

void _phone(Canvas c) {
  final body = RRect.fromRectAndRadius(
    const Rect.fromLTWH(4.0, 1.2, 8.0, 13.6),
    const Radius.circular(2.0),
  );
  c.drawRRect(body, _fill(const Color(0xFF2E3338)));
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(5.0, 3.0, 6.0, 9.0),
      const Radius.circular(0.8),
    ),
    _fill(const Color(0xFF7CCDF0)),
  );
  c.drawLine(
    const Offset(7.0, 2.1),
    const Offset(9.0, 2.1),
    _stroke(const Color(0xFF6B7378), 0.6),
  );
  c.drawCircle(const Offset(8, 13.3), 0.7, _fill(const Color(0xFF6B7378)));
}

void _unknown(Canvas c, String urn) {
  final r = RRect.fromRectAndRadius(
    const Rect.fromLTWH(1.5, 1.5, 13, 13),
    const Radius.circular(4),
  );
  c.drawRRect(r, _fill(const Color(0xFFE3E7EA)));
  c.drawRRect(r, _stroke(const Color(0xFF6B7378), 0.8));
  final name = urn.split(':').last;
  final initials = name.replaceAll(RegExp('[^A-Z]'), '');
  final t = TextPainter(
    text: TextSpan(
      text: (initials.isEmpty ? name : initials).substring(
        0,
        math.min(2, math.max(1, initials.length)),
      ),
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 7,
        fontWeight: FontWeight.w700,
        color: Color(0xFF2E3338),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  paintText(c, t, Offset(8 - t.width / 2, 8 - t.height / 2));
  t.dispose();
}
