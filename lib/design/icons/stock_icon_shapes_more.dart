// Weitere Stock-Icons (Teil von stock_icons.dart): alles, was über die in den
// Packlisten benutzten Symbole hinausgeht - zusammen alle 71 Werte des Formats.

part of 'stock_icons.dart';

const _red = Color(0xFFE5484D);
const _green = Color(0xFF2E9E6A);
const _blue = Color(0xFF009FE3);
const _deepBlue = Color(0xFF0B6E99);
const _yellow = Color(0xFFF2C230);
const _orange = Color(0xFFFF8A1F);
const _grey = Color(0xFF6B7378);
const _dark = Color(0xFF2E3338);
const _paper = Color(0xFFF7F9FA);
const _gold = Color(0xFFE0A526);
const _skin = Color(0xFFF2C7A5);

/// Zeichen in Inter mittig auf (8, 8).
void _glyph(Canvas c, String text, Color color, double size, {double dy = 0}) {
  final t = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  paintText(c, t, Offset(8 - t.width / 2, 8 - t.height / 2 + dy));
  t.dispose();
}

void _infoGlyph(Canvas c) {
  c.drawCircle(const Offset(8, 4.6), 1.15, _fill(_white));
  c.drawLine(const Offset(8, 7.2), const Offset(8, 11.8), _stroke(_white, 1.9));
}

void _euroGlyph(Canvas c) {
  final p = Path()
    ..moveTo(10.8, 5.0)
    ..cubicTo(10.2, 4.2, 9.3, 3.8, 8.4, 3.8)
    ..cubicTo(6.3, 3.8, 5.0, 5.7, 5.0, 8.0)
    ..cubicTo(5.0, 10.3, 6.3, 12.2, 8.4, 12.2)
    ..cubicTo(9.3, 12.2, 10.2, 11.8, 10.8, 11.0);
  c.drawPath(p, _stroke(_white, 1.45));
  final bar = _stroke(_white, 1.1);
  c.drawLine(const Offset(3.6, 7.1), const Offset(8.6, 7.1), bar);
  c.drawLine(const Offset(3.6, 9.1), const Offset(8.6, 9.1), bar);
}

void _warnTriangle(Canvas c) {
  final tri = Path()
    ..moveTo(8, 1.6)
    ..cubicTo(8.6, 1.6, 9.0, 1.9, 9.3, 2.4)
    ..lineTo(14.8, 12.4)
    ..cubicTo(15.3, 13.4, 14.7, 14.4, 13.6, 14.4)
    ..lineTo(2.4, 14.4)
    ..cubicTo(1.3, 14.4, 0.7, 13.4, 1.2, 12.4)
    ..lineTo(6.7, 2.4)
    ..cubicTo(7.0, 1.9, 7.4, 1.6, 8, 1.6)
    ..close();
  c.drawPath(tri, _fill(_yellow));
  c.drawPath(tri, _stroke(_darker(_yellow, 0.18), 0.7));
  c.drawLine(const Offset(8, 5.6), const Offset(8, 9.6), _stroke(_dark, 1.7));
  c.drawCircle(const Offset(8, 12.0), 1.0, _fill(_dark));
}

void _faceBase(Canvas c, Color face) {
  c.drawCircle(const Offset(8, 8), 7, _fill(face));
  c.drawCircle(const Offset(8, 8), 7, _stroke(_darker(face, 0.16), 0.8));
}

void _smileyAngry(Canvas c) {
  _faceBase(c, const Color(0xFFFFA14A));
  const ink = Color(0xFF4A2410);
  final brow = _stroke(ink, 1.1);
  c.drawLine(const Offset(4.2, 4.6), const Offset(6.8, 5.9), brow);
  c.drawLine(const Offset(11.8, 4.6), const Offset(9.2, 5.9), brow);
  c.drawCircle(const Offset(5.9, 7.3), 0.85, _fill(ink));
  c.drawCircle(const Offset(10.1, 7.3), 0.85, _fill(ink));
  c.drawPath(
    Path()
      ..moveTo(5.2, 11.8)
      ..quadraticBezierTo(8, 9.4, 10.8, 11.8),
    _stroke(ink, 1.2),
  );
}

void _smileyScreaming(Canvas c) {
  _faceBase(c, const Color(0xFFFF8A65));
  const ink = Color(0xFF4A1A10);
  final brow = _stroke(ink, 1.0);
  c.drawLine(const Offset(4.4, 4.9), const Offset(6.6, 4.0), brow);
  c.drawLine(const Offset(11.6, 4.9), const Offset(9.4, 4.0), brow);
  c.drawOval(
    Rect.fromCenter(center: const Offset(5.8, 6.7), width: 1.6, height: 2.0),
    _fill(ink),
  );
  c.drawOval(
    Rect.fromCenter(center: const Offset(10.2, 6.7), width: 1.6, height: 2.0),
    _fill(ink),
  );
  c.drawOval(
    Rect.fromCenter(center: const Offset(8, 11.0), width: 3.4, height: 4.0),
    _fill(ink),
  );
}

void _twoEndArrow(Canvas c) {
  c.drawCircle(const Offset(8, 8), 7, _fill(_blue));
  final p = _stroke(_white, 1.6);
  c.drawLine(const Offset(3.6, 8), const Offset(12.4, 8), p);
  c.drawPath(
    Path()
      ..moveTo(6.0, 5.4)
      ..lineTo(3.4, 8)
      ..lineTo(6.0, 10.6),
    p,
  );
  c.drawPath(
    Path()
      ..moveTo(10.0, 5.4)
      ..lineTo(12.6, 8)
      ..lineTo(10.0, 10.6),
    p,
  );
}

void _clock(Canvas c) {
  c.drawCircle(const Offset(8, 8), 7, _fill(_white));
  c.drawCircle(const Offset(8, 8), 6.6, _stroke(_dark, 1.3));
  final tick = _stroke(_grey, 0.9);
  for (var i = 0; i < 12; i += 3) {
    final a = i * math.pi / 6;
    c.drawLine(
      Offset(8 + math.sin(a) * 4.6, 8 - math.cos(a) * 4.6),
      Offset(8 + math.sin(a) * 5.6, 8 - math.cos(a) * 5.6),
      tick,
    );
  }
  c.drawLine(const Offset(8, 8), const Offset(8, 4.0), _stroke(_dark, 1.3));
  c.drawLine(const Offset(8, 8), const Offset(10.8, 9.6), _stroke(_blue, 1.3));
  c.drawCircle(const Offset(8, 8), 1.0, _fill(_blue));
}

void _letter(Canvas c) {
  const r = Rect.fromLTWH(1.4, 3.6, 13.2, 9.2);
  final rr = RRect.fromRectAndRadius(r, const Radius.circular(1.6));
  c.drawRRect(rr, _fill(_white));
  c.drawRRect(rr, _stroke(_grey, 0.9));
  c.drawPath(
    Path()
      ..moveTo(r.left + 0.6, r.top + 0.8)
      ..lineTo(r.center.dx, r.top + r.height * 0.58)
      ..lineTo(r.right - 0.6, r.top + 0.8),
    _stroke(_grey, 0.9),
  );
}

void _email(Canvas c) {
  c.drawCircle(const Offset(8, 8), 7, _fill(_blue));
  _glyph(c, '@', _white, 10.5, dy: -0.4);
}

void _mailbox(Canvas c) {
  c.drawRect(const Rect.fromLTWH(7.0, 9.0, 2.0, 6.0), _fill(_grey));
  final box = Path()
    ..moveTo(2.0, 10.0)
    ..lineTo(2.0, 6.0)
    ..cubicTo(2.0, 3.6, 3.6, 2.4, 6.0, 2.4)
    ..lineTo(10.4, 2.4)
    ..cubicTo(12.8, 2.4, 14.2, 3.8, 14.2, 6.0)
    ..lineTo(14.2, 10.0)
    ..close();
  c.drawPath(box, _fill(_deepBlue));
  c.drawPath(
    Path()
      ..moveTo(6.0, 10.0)
      ..lineTo(6.0, 6.0)
      ..cubicTo(6.0, 4.4, 5.0, 3.4, 4.0, 3.4),
    _stroke(_white.withValues(alpha: 0.35), 0.9),
  );
  c.drawLine(
    const Offset(11.6, 4.6),
    const Offset(11.6, 1.2),
    _stroke(_red, 1.1),
  );
  c.drawRect(const Rect.fromLTWH(11.6, 1.0, 2.6, 1.8), _fill(_red));
}

void _megaphone(Canvas c) {
  final cone = Path()
    ..moveTo(3.2, 6.0)
    ..lineTo(11.6, 2.2)
    ..cubicTo(12.6, 1.8, 13.4, 2.4, 13.4, 3.4)
    ..lineTo(13.4, 12.6)
    ..cubicTo(13.4, 13.6, 12.6, 14.2, 11.6, 13.8)
    ..lineTo(3.2, 10.0)
    ..close();
  c.drawPath(cone, _fill(_blue));
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(1.2, 5.6, 3.0, 4.8),
      const Radius.circular(1.0),
    ),
    _fill(_deepBlue),
  );
  c.drawPath(
    Path()
      ..moveTo(4.6, 10.4)
      ..lineTo(5.6, 13.8)
      ..lineTo(7.4, 13.8)
      ..lineTo(6.8, 11.2)
      ..close(),
    _fill(_deepBlue),
  );
  final wave = _stroke(_grey, 0.8);
  c.drawLine(const Offset(14.6, 6.2), const Offset(15.4, 5.6), wave);
  c.drawLine(const Offset(14.6, 9.8), const Offset(15.4, 10.4), wave);
}

void _house(Canvas c) {
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(3.2, 7.2, 9.6, 7.4),
      const Radius.circular(0.8),
    ),
    _fill(const Color(0xFFF4E7D3)),
  );
  c.drawPath(
    Path()
      ..moveTo(1.2, 8.2)
      ..lineTo(8, 1.8)
      ..lineTo(14.8, 8.2),
    _stroke(_red, 2.0),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(6.6, 10.0, 2.8, 4.6),
      const Radius.circular(0.6),
    ),
    _fill(const Color(0xFF9A6234)),
  );
  c.drawRect(const Rect.fromLTWH(10.0, 9.0, 1.8, 1.8), _fill(_blue));
}

void _rolodex(Canvas c) {
  final card = RRect.fromRectAndRadius(
    const Rect.fromLTWH(1.2, 3.4, 13.6, 10.0),
    const Radius.circular(1.6),
  );
  c.drawRRect(card, _fill(_paper));
  c.drawRRect(card, _stroke(_grey, 0.9));
  c.drawCircle(const Offset(5.0, 7.4), 1.6, _fill(_deepBlue));
  c.drawPath(
    Path()
      ..moveTo(2.6, 11.6)
      ..cubicTo(2.8, 9.8, 3.8, 9.2, 5.0, 9.2)
      ..cubicTo(6.2, 9.2, 7.2, 9.8, 7.4, 11.6)
      ..close(),
    _fill(_deepBlue),
  );
  final l = _stroke(_grey, 0.9);
  c.drawLine(const Offset(9.0, 6.6), const Offset(13.0, 6.6), l);
  c.drawLine(const Offset(9.0, 8.8), const Offset(13.0, 8.8), l);
  c.drawLine(const Offset(9.0, 11.0), const Offset(11.6, 11.0), l);
  final ring = _stroke(_dark, 1.1);
  c.drawLine(const Offset(5.0, 2.0), const Offset(5.0, 4.6), ring);
  c.drawLine(const Offset(11.0, 2.0), const Offset(11.0, 4.6), ring);
}

void _trafficLight(Canvas c) {
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(4.4, 0.8, 7.2, 14.4),
      const Radius.circular(2.4),
    ),
    _fill(_dark),
  );
  c.drawCircle(const Offset(8, 4.0), 2.0, _fill(_red));
  c.drawCircle(
    const Offset(7.4, 3.4),
    0.6,
    _fill(_white.withValues(alpha: 0.6)),
  );
  const off = Color(0xFF55595E);
  c.drawCircle(const Offset(8, 8.0), 1.8, _fill(off));
  c.drawCircle(const Offset(8, 12.0), 1.8, _fill(off));
}

/// Markierer (Etikett mit Spitze nach rechts), wie „Marker1…7" der Referenz.
void _tag(Canvas c, Color color, {bool outline = false}) {
  final p = Path()
    ..moveTo(2.4, 3.6)
    ..lineTo(10.2, 3.6)
    ..cubicTo(10.8, 3.6, 11.2, 3.8, 11.6, 4.2)
    ..lineTo(14.8, 7.4)
    ..cubicTo(15.1, 7.7, 15.1, 8.3, 14.8, 8.6)
    ..lineTo(11.6, 11.8)
    ..cubicTo(11.2, 12.2, 10.8, 12.4, 10.2, 12.4)
    ..lineTo(2.4, 12.4)
    ..cubicTo(1.6, 12.4, 1.0, 11.8, 1.0, 11.0)
    ..lineTo(1.0, 5.0)
    ..cubicTo(1.0, 4.2, 1.6, 3.6, 2.4, 3.6)
    ..close();
  c.drawPath(p, _fill(color));
  c.drawPath(
    p,
    _stroke(
      outline
          ? _grey
          : color.computeLuminance() < 0.08
          ? const Color(0x66B7C0C6)
          : _darker(color, 0.14),
      outline ? 1.0 : 0.6,
    ),
  );
  if (!outline) {
    c.drawLine(
      const Offset(2.4, 5.0),
      const Offset(9.8, 5.0),
      _stroke(_white.withValues(alpha: 0.35), 0.8),
    );
  }
  c.drawCircle(
    const Offset(11.6, 8),
    0.95,
    _fill(outline ? _grey : _white.withValues(alpha: 0.85)),
  );
}

void _person(Canvas c, Color shirt) {
  c.drawCircle(const Offset(8, 5.0), 3.1, _fill(_skin));
  c.drawPath(
    Path()
      ..moveTo(4.9, 4.8)
      ..cubicTo(4.9, 2.6, 6.4, 1.6, 8, 1.6)
      ..cubicTo(9.8, 1.6, 11.2, 2.6, 11.1, 4.6)
      ..cubicTo(10.2, 3.6, 8.8, 3.4, 7.4, 3.6)
      ..cubicTo(6.4, 3.8, 5.6, 4.2, 4.9, 4.8)
      ..close(),
    _fill(const Color(0xFF5A3A22)),
  );
  c.drawPath(
    Path()
      ..moveTo(1.8, 15.0)
      ..cubicTo(1.8, 11.0, 4.4, 9.0, 8, 9.0)
      ..cubicTo(11.6, 9.0, 14.2, 11.0, 14.2, 15.0)
      ..close(),
    _fill(shirt),
  );
}

void _padlock(Canvas c, {required bool locked}) {
  final shackle = Path();
  if (locked) {
    shackle
      ..moveTo(4.8, 7.6)
      ..lineTo(4.8, 5.0)
      ..cubicTo(4.8, 3.0, 6.2, 1.8, 8, 1.8)
      ..cubicTo(9.8, 1.8, 11.2, 3.0, 11.2, 5.0)
      ..lineTo(11.2, 7.6);
  } else {
    shackle
      ..moveTo(4.8, 7.6)
      ..lineTo(4.8, 4.2)
      ..cubicTo(4.8, 2.2, 6.2, 1.0, 8, 1.0)
      ..cubicTo(9.8, 1.0, 11.2, 2.2, 11.2, 4.2)
      ..lineTo(11.2, 4.8);
  }
  c.drawPath(shackle, _stroke(_grey, 1.7));
  final body = RRect.fromRectAndRadius(
    const Rect.fromLTWH(2.8, 7.0, 10.4, 7.8),
    const Radius.circular(1.8),
  );
  c.drawRRect(body, _fill(_gold));
  c.drawRRect(body, _stroke(_darker(_gold, 0.16), 0.7));
  const hole = Color(0xFF6E4B0A);
  c.drawCircle(const Offset(8, 10.2), 1.2, _fill(hole));
  c.drawLine(const Offset(8, 10.8), const Offset(8, 12.6), _stroke(hole, 1.0));
}

void _handset(Canvas c) {
  final p = Path()
    ..moveTo(3.2, 1.8)
    ..cubicTo(4.0, 1.4, 4.8, 1.6, 5.2, 2.4)
    ..lineTo(6.4, 4.8)
    ..cubicTo(6.8, 5.6, 6.6, 6.4, 5.8, 6.8)
    ..lineTo(5.0, 7.2)
    ..cubicTo(5.8, 9.0, 7.0, 10.2, 8.8, 11.0)
    ..lineTo(9.2, 10.2)
    ..cubicTo(9.6, 9.4, 10.4, 9.2, 11.2, 9.6)
    ..lineTo(13.6, 10.8)
    ..cubicTo(14.4, 11.2, 14.6, 12.0, 14.2, 12.8)
    ..lineTo(13.4, 14.0)
    ..cubicTo(12.8, 14.8, 11.8, 15.0, 10.8, 14.6)
    ..cubicTo(6.4, 13.0, 3.0, 9.6, 1.4, 5.2)
    ..cubicTo(1.0, 4.2, 1.2, 3.2, 2.0, 2.6)
    ..close();
  c.drawPath(p, _fill(_deepBlue));
  c.drawPath(
    Path()
      ..moveTo(2.6, 4.6)
      ..cubicTo(3.6, 7.6, 5.6, 10.0, 8.4, 11.8),
    _stroke(_white.withValues(alpha: 0.3), 0.8),
  );
}

void _camera(Canvas c) {
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(5.0, 2.6, 6.0, 3.0),
      const Radius.circular(1.0),
    ),
    _fill(_dark),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(1.0, 4.4, 14.0, 9.6),
      const Radius.circular(2.0),
    ),
    _fill(const Color(0xFF8A939A)),
  );
  c.drawCircle(const Offset(8, 9.2), 3.6, _fill(_dark));
  c.drawCircle(const Offset(8, 9.2), 2.4, _fill(const Color(0xFF3E7FA8)));
  c.drawCircle(
    const Offset(7.2, 8.4),
    0.8,
    _fill(_white.withValues(alpha: 0.7)),
  );
  c.drawCircle(const Offset(12.6, 6.4), 0.7, _fill(_orange));
}

void _fax(Canvas c) {
  const sheet = Rect.fromLTWH(4.6, 1.2, 6.8, 6.0);
  c.drawRect(sheet, _fill(_white));
  c.drawRect(sheet, _stroke(_grey, 0.7));
  final l = _stroke(const Color(0xFFB7C0C6), 0.7);
  c.drawLine(const Offset(5.8, 3.0), const Offset(10.2, 3.0), l);
  c.drawLine(const Offset(5.8, 4.6), const Offset(10.2, 4.6), l);
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(1.2, 6.4, 13.6, 8.2),
      const Radius.circular(1.8),
    ),
    _fill(const Color(0xFF8A939A)),
  );
  c.drawRect(const Rect.fromLTWH(3.2, 6.4, 9.6, 1.4), _fill(_dark));
  for (var y = 0; y < 2; y++) {
    for (var x = 0; x < 3; x++) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(7.0 + x * 2.2, 9.4 + y * 2.2, 1.6, 1.4),
          const Radius.circular(0.3),
        ),
        _fill(_white.withValues(alpha: 0.85)),
      );
    }
  }
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(2.6, 9.4, 3.2, 3.6),
      const Radius.circular(0.6),
    ),
    _fill(const Color(0xFF7CCDF0)),
  );
}

Path _octagon(double r) {
  final p = Path();
  for (var i = 0; i < 8; i++) {
    final a = math.pi / 8 + i * math.pi / 4;
    final o = Offset(8 + math.cos(a) * r, 8 + math.sin(a) * r);
    if (i == 0) {
      p.moveTo(o.dx, o.dy);
    } else {
      p.lineTo(o.dx, o.dy);
    }
  }
  return p..close();
}

void _stop(Canvas c) {
  c.drawPath(_octagon(7.4), _fill(_red));
  c.drawPath(_octagon(6.1), _stroke(_white, 0.8));
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(4.0, 6.9, 8.0, 2.2),
      const Radius.circular(0.6),
    ),
    _fill(_white),
  );
}

void _onHold(Canvas c) {
  c.drawCircle(const Offset(8, 8), 7, _fill(_orange));
  final bar = _fill(_white);
  for (final x in [5.2, 8.8]) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, 4.4, 2.0, 7.2),
        const Radius.circular(0.7),
      ),
      bar,
    );
  }
}

void _hourglass(Canvas c) {
  const wood = Color(0xFF7A4A24);
  for (final y in [1.0, 13.2]) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3.0, y, 10.0, 1.8),
        const Radius.circular(0.8),
      ),
      _fill(wood),
    );
  }
  final glass = Path()
    ..moveTo(4.4, 2.8)
    ..lineTo(11.6, 2.8)
    ..cubicTo(11.6, 5.6, 9.0, 7.0, 9.0, 8.0)
    ..cubicTo(9.0, 9.0, 11.6, 10.4, 11.6, 13.2)
    ..lineTo(4.4, 13.2)
    ..cubicTo(4.4, 10.4, 7.0, 9.0, 7.0, 8.0)
    ..cubicTo(7.0, 7.0, 4.4, 5.6, 4.4, 2.8)
    ..close();
  c.drawPath(glass, _fill(const Color(0xFFE2F4FD)));
  c.drawPath(glass, _stroke(const Color(0xFF8AB4C8), 0.7));
  c.drawPath(
    Path()
      ..moveTo(5.6, 4.6)
      ..lineTo(10.4, 4.6)
      ..cubicTo(9.6, 6.0, 8.4, 6.8, 8.0, 7.6)
      ..cubicTo(7.6, 6.8, 6.4, 6.0, 5.6, 4.6)
      ..close(),
    _fill(_gold),
  );
  c.drawPath(
    Path()
      ..moveTo(5.0, 13.2)
      ..cubicTo(5.6, 11.4, 7.0, 10.8, 8.0, 10.6)
      ..cubicTo(9.0, 10.8, 10.4, 11.4, 11.0, 13.2)
      ..close(),
    _fill(_gold),
  );
  c.drawLine(const Offset(8, 8.0), const Offset(8, 10.6), _stroke(_gold, 0.6));
}

void _noEntry(Canvas c) {
  c.drawCircle(const Offset(8, 8), 7, _fill(_white));
  c.drawCircle(const Offset(8, 8), 6.0, _stroke(_red, 2.0));
  c.drawLine(
    const Offset(3.8, 3.8),
    const Offset(12.2, 12.2),
    _stroke(_red, 2.0),
  );
}

void _bomb(Canvas c) {
  c.drawCircle(const Offset(7.0, 9.6), 5.4, _fill(_dark));
  c.drawCircle(
    const Offset(5.4, 8.0),
    1.4,
    _fill(_white.withValues(alpha: 0.28)),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(8.6, 3.0, 3.0, 2.6),
      const Radius.circular(0.6),
    ),
    _fill(_grey),
  );
  c.drawPath(
    Path()
      ..moveTo(10.4, 3.2)
      ..quadraticBezierTo(11.2, 1.0, 13.2, 1.6),
    _stroke(const Color(0xFF9A6234), 0.9),
  );
  final spark = _stroke(_orange, 0.9);
  c.drawLine(const Offset(13.6, 0.6), const Offset(13.6, 2.6), spark);
  c.drawLine(const Offset(12.6, 1.6), const Offset(14.6, 1.6), spark);
  c.drawCircle(const Offset(13.6, 1.6), 0.6, _fill(_yellow));
}

void _key(Canvas c) {
  final metal = _fill(_gold);
  c.save();
  c.translate(5.0, 5.6);
  c.rotate(math.pi / 4);
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(2.6, -0.9, 9.0, 1.8),
      const Radius.circular(0.6),
    ),
    metal,
  );
  c.drawRect(const Rect.fromLTWH(8.0, 0.6, 1.4, 2.0), metal);
  c.drawRect(const Rect.fromLTWH(10.2, 0.6, 1.4, 2.6), metal);
  c.restore();
  c.drawCircle(const Offset(5.0, 5.6), 3.8, metal);
  c.drawCircle(const Offset(5.0, 5.6), 3.8, _stroke(_darker(_gold, 0.16), 0.6));
  c.drawCircle(const Offset(4.4, 5.0), 1.3, _fill(_white));
}

void _glasses(Canvas c) {
  final frame = _stroke(_dark, 1.2);
  final lens = _fill(const Color(0xFFBFE6F7));
  for (final x in [4.6, 11.4]) {
    c.drawCircle(Offset(x, 9.0), 3.2, lens);
    c.drawCircle(Offset(x, 9.0), 3.2, frame);
  }
  c.drawPath(
    Path()
      ..moveTo(7.6, 8.6)
      ..quadraticBezierTo(8, 7.6, 8.4, 8.6),
    frame,
  );
  c.drawLine(const Offset(1.4, 8.4), const Offset(0.6, 5.6), frame);
  c.drawLine(const Offset(14.6, 8.4), const Offset(15.4, 5.6), frame);
  c.drawLine(
    const Offset(3.4, 8.0),
    const Offset(4.6, 6.8),
    _stroke(_white.withValues(alpha: 0.9), 0.8),
  );
}

void _rocket(Canvas c) {
  c.save();
  c.translate(8, 8);
  c.rotate(math.pi / 4);
  c.translate(-8, -8);
  c.drawPath(
    Path()
      ..moveTo(6.6, 13.0)
      ..quadraticBezierTo(8, 17.2, 9.4, 13.0)
      ..close(),
    _fill(_orange),
  );
  c.drawPath(
    Path()
      ..moveTo(5.6, 9.0)
      ..lineTo(3.4, 12.4)
      ..lineTo(5.8, 12.4)
      ..close(),
    _fill(_red),
  );
  c.drawPath(
    Path()
      ..moveTo(10.4, 9.0)
      ..lineTo(12.6, 12.4)
      ..lineTo(10.2, 12.4)
      ..close(),
    _fill(_red),
  );
  final body = Path()
    ..moveTo(8, 0.8)
    ..cubicTo(10.4, 2.6, 10.8, 6.0, 10.4, 13.0)
    ..lineTo(5.6, 13.0)
    ..cubicTo(5.2, 6.0, 5.6, 2.6, 8, 0.8)
    ..close();
  c.drawPath(body, _fill(_paper));
  c.drawPath(body, _stroke(_grey, 0.7));
  c.drawCircle(const Offset(8, 6.2), 1.5, _fill(_blue));
  c.drawCircle(const Offset(8, 6.2), 1.5, _stroke(_deepBlue, 0.6));
  c.restore();
}

void _scales(Canvas c) {
  const brass = Color(0xFFB8862B);
  c.drawLine(const Offset(8, 2.0), const Offset(8, 13.4), _stroke(brass, 1.3));
  c.drawLine(
    const Offset(2.4, 4.0),
    const Offset(13.6, 4.0),
    _stroke(brass, 1.1),
  );
  c.drawCircle(const Offset(8, 2.0), 1.0, _fill(brass));
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(4.6, 13.0, 6.8, 1.8),
      const Radius.circular(0.8),
    ),
    _fill(brass),
  );
  final thin = _stroke(brass, 0.6);
  for (final x in [3.0, 13.0]) {
    c.drawLine(Offset(x, 4.0), Offset(x - 2.0, 8.6), thin);
    c.drawLine(Offset(x, 4.0), Offset(x + 2.0, 8.6), thin);
    c.drawPath(
      Path()
        ..moveTo(x - 2.6, 8.6)
        ..quadraticBezierTo(x, 11.4, x + 2.6, 8.6)
        ..close(),
      _fill(_gold),
    );
  }
}

void _redo(Canvas c) {
  c.drawPath(
    Path()
      ..moveTo(12.2, 6.6)
      ..cubicTo(10.8, 4.0, 8.0, 3.0, 5.6, 4.2)
      ..cubicTo(2.4, 5.8, 1.8, 10.4, 4.6, 12.6)
      ..cubicTo(6.2, 13.8, 8.4, 13.8, 10.0, 12.8),
    _stroke(_blue, 2.0),
  );
  c.drawPath(
    Path()
      ..moveTo(13.6, 2.4)
      ..lineTo(13.0, 7.6)
      ..lineTo(8.0, 6.4)
      ..close(),
    _fill(_blue),
  );
}

void _lightbulb(Canvas c) {
  const glass = Color(0xFFFFD84D);
  final bulb = Path()
    ..moveTo(5.6, 10.6)
    ..cubicTo(5.6, 9.0, 3.2, 7.8, 3.2, 5.4)
    ..cubicTo(3.2, 2.8, 5.4, 0.8, 8, 0.8)
    ..cubicTo(10.6, 0.8, 12.8, 2.8, 12.8, 5.4)
    ..cubicTo(12.8, 7.8, 10.4, 9.0, 10.4, 10.6)
    ..close();
  c.drawPath(bulb, _fill(glass));
  c.drawPath(bulb, _stroke(_darker(glass, 0.2), 0.7));
  c.drawPath(
    Path()
      ..moveTo(5.0, 5.2)
      ..cubicTo(5.0, 3.6, 6.2, 2.6, 7.4, 2.4),
    _stroke(_white.withValues(alpha: 0.75), 1.0),
  );
  final base = _fill(_grey);
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(5.4, 11.0, 5.2, 1.6),
      const Radius.circular(0.6),
    ),
    base,
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(5.8, 12.9, 4.4, 1.5),
      const Radius.circular(0.6),
    ),
    base,
  );
  c.drawCircle(const Offset(8, 15.0), 0.9, _fill(_dark));
}

void _coffee(Canvas c) {
  final cup = Path()
    ..moveTo(2.2, 6.4)
    ..lineTo(11.8, 6.4)
    ..lineTo(11.0, 12.6)
    ..cubicTo(10.8, 13.8, 10.0, 14.6, 8.8, 14.6)
    ..lineTo(5.2, 14.6)
    ..cubicTo(4.0, 14.6, 3.2, 13.8, 3.0, 12.6)
    ..close();
  c.drawPath(
    Path()
      ..moveTo(11.6, 8.0)
      ..cubicTo(14.4, 7.6, 14.6, 11.6, 11.0, 11.4),
    _stroke(_grey, 1.1),
  );
  c.drawPath(cup, _fill(_paper));
  c.drawPath(cup, _stroke(_grey, 0.8));
  c.drawRect(
    const Rect.fromLTWH(2.7, 6.9, 8.6, 1.4),
    _fill(const Color(0xFF7A4A24)),
  );
  final steam = _stroke(_grey.withValues(alpha: 0.7), 0.8);
  for (final x in [5.4, 8.6]) {
    c.drawPath(
      Path()
        ..moveTo(x, 5.0)
        ..quadraticBezierTo(x - 1.0, 3.6, x + 0.2, 2.4)
        ..quadraticBezierTo(x + 1.2, 1.4, x + 0.4, 0.6),
      steam,
    );
  }
}

void _foot(Canvas c, Offset o, {bool mirror = false}) {
  c.save();
  c.translate(o.dx, o.dy);
  if (mirror) c.scale(-1, 1);
  final f = _fill(_deepBlue);
  c.drawOval(const Rect.fromLTWH(-1.8, 0, 3.6, 5.4), f);
  c.drawOval(const Rect.fromLTWH(-1.4, 5.8, 2.8, 2.6), f);
  c.restore();
}

void _feet(Canvas c) {
  _foot(c, const Offset(5.0, 1.0));
  _foot(c, const Offset(11.0, 6.2), mirror: true);
}

void _meeting(Canvas c) {
  void person(Offset head, Color shirt, double s) {
    c.drawCircle(head, 2.2 * s, _fill(_skin));
    c.drawPath(
      Path()
        ..moveTo(head.dx - 4.0 * s, 15.0)
        ..cubicTo(
          head.dx - 4.0 * s,
          head.dy + 4.0 * s,
          head.dx - 2.0 * s,
          head.dy + 3.0 * s,
          head.dx,
          head.dy + 3.0 * s,
        )
        ..cubicTo(
          head.dx + 2.0 * s,
          head.dy + 3.0 * s,
          head.dx + 4.0 * s,
          head.dy + 4.0 * s,
          head.dx + 4.0 * s,
          15.0,
        )
        ..close(),
      _fill(shirt),
    );
  }

  person(const Offset(10.6, 5.0), const Color(0xFFD9573B), 0.95);
  person(const Offset(5.4, 6.2), _deepBlue, 1.0);
}

void _check(Canvas c) {
  c.drawPath(
    Path()
      ..moveTo(1.8, 8.6)
      ..lineTo(5.8, 12.6)
      ..lineTo(14.2, 3.6),
    _stroke(_green, 2.8),
  );
}

void _book(Canvas c) {
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(2.6, 1.2, 11.0, 13.6),
      const Radius.circular(1.4),
    ),
    _fill(_deepBlue),
  );
  c.drawRect(const Rect.fromLTWH(4.4, 12.0, 9.2, 2.2), _fill(_paper));
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(2.6, 1.2, 2.4, 13.6),
      const Radius.circular(1.0),
    ),
    _fill(_darker(_deepBlue, 0.12)),
  );
  c.drawRect(
    const Rect.fromLTWH(6.6, 3.8, 5.2, 2.2),
    _fill(_white.withValues(alpha: 0.8)),
  );
}

void _magnifier(Canvas c) {
  c.drawLine(
    const Offset(10.0, 10.0),
    const Offset(14.4, 14.4),
    _stroke(_dark, 2.4),
  );
  c.drawCircle(const Offset(6.6, 6.6), 4.8, _fill(const Color(0xFFD7F0FB)));
  c.drawCircle(const Offset(6.6, 6.6), 4.8, _stroke(_grey, 1.6));
  c.drawPath(
    Path()
      ..moveTo(4.0, 6.2)
      ..cubicTo(4.0, 4.8, 5.0, 3.8, 6.4, 3.8),
    _stroke(_white, 1.0),
  );
}

void _broken(Canvas c) {
  final s = _stroke(_red, 2.6);
  c.drawLine(const Offset(3.0, 3.0), const Offset(13.0, 13.0), s);
  c.drawLine(const Offset(13.0, 3.0), const Offset(3.0, 13.0), s);
}

void _folder(Canvas c) {
  c.drawPath(
    Path()
      ..moveTo(1.2, 4.0)
      ..cubicTo(1.2, 3.2, 1.8, 2.6, 2.6, 2.6)
      ..lineTo(5.8, 2.6)
      ..lineTo(7.4, 4.2)
      ..lineTo(13.4, 4.2)
      ..cubicTo(14.2, 4.2, 14.8, 4.8, 14.8, 5.6)
      ..lineTo(14.8, 13.0)
      ..lineTo(1.2, 13.0)
      ..close(),
    _fill(_gold),
  );
  c.drawPath(
    Path()
      ..moveTo(1.2, 13.4)
      ..lineTo(2.6, 7.0)
      ..cubicTo(2.8, 6.4, 3.2, 6.0, 3.8, 6.0)
      ..lineTo(14.8, 6.0)
      ..cubicTo(15.4, 6.0, 15.8, 6.6, 15.6, 7.2)
      ..lineTo(14.4, 12.6)
      ..cubicTo(14.2, 13.2, 13.8, 13.4, 13.2, 13.4)
      ..close(),
    _fill(const Color(0xFFF5C451)),
  );
}
