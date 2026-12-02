// Schwarzweiß-Fassungen der Symbole, die sich nur durch ihre Farbe
// unterscheiden (Teil von stock_icons.dart): Flaggen und Markierer. Im
// Schwarzweiß-Druck (StockIcons.monochrome) trägt jede Farbe ein eigenes
// Muster; die Legende des Drucks nennt die Farbe dazu.

part of 'stock_icons.dart';

/// Farbe eines farbcodierten Symbols und ihr Druckmuster.
enum ColorCode {
  black('schwarz'),
  red('rot'),
  orange('orange'),
  yellow('gelb'),
  green('grün'),
  blue('blau'),
  purple('lila');

  const ColorCode(this.label);
  final String label;
}

/// Form eines farbcodierten Symbols.
enum ColorCodedShape { flag, marker }

final Map<String, (ColorCodedShape, ColorCode)> _colorCodes = {
  StockIcons.flagBlack: (ColorCodedShape.flag, ColorCode.black),
  StockIcons.flagRed: (ColorCodedShape.flag, ColorCode.red),
  StockIcons.flagOrange: (ColorCodedShape.flag, ColorCode.orange),
  StockIcons.flagYellow: (ColorCodedShape.flag, ColorCode.yellow),
  StockIcons.flagGreen: (ColorCodedShape.flag, ColorCode.green),
  StockIcons.flagBlue: (ColorCodedShape.flag, ColorCode.blue),
  StockIcons.flagPurple: (ColorCodedShape.flag, ColorCode.purple),
  StockIcons.marker1: (ColorCodedShape.marker, ColorCode.blue),
  StockIcons.marker2: (ColorCodedShape.marker, ColorCode.red),
  StockIcons.marker3: (ColorCodedShape.marker, ColorCode.yellow),
  StockIcons.marker4: (ColorCodedShape.marker, ColorCode.green),
  StockIcons.marker5: (ColorCodedShape.marker, ColorCode.orange),
  StockIcons.marker6: (ColorCodedShape.marker, ColorCode.purple),
  StockIcons.marker7: (ColorCodedShape.marker, ColorCode.black),
};

const _monoInk = Color(0xFF000000);
const _monoPaper = Color(0xFFFFFFFF);

/// Schwarzweiß-Symbol im 16er-Raster.
void _monoIcon(Canvas c, (ColorCodedShape, ColorCode) cc) {
  final (shape, code) = cc;
  switch (shape) {
    case ColorCodedShape.flag:
      c.drawLine(const Offset(3.4, 2.0), const Offset(3.4, 14.6),
          _stroke(_monoInk, 1.5));
      const cloth = Rect.fromLTRB(4.4, 2.4, 14.6, 9.8);
      _monoPattern(c, cloth, code);
      c.drawRect(cloth, _stroke(_monoInk, 0.9)..strokeCap = StrokeCap.square);
    case ColorCodedShape.marker:
      final outline = Path()
        ..moveTo(1.0, 3.4)
        ..lineTo(10.6, 3.4)
        ..lineTo(15.2, 8.0)
        ..lineTo(10.6, 12.6)
        ..lineTo(1.0, 12.6)
        ..close();
      c.drawPath(outline, _fill(_monoPaper));
      _monoPattern(c, const Rect.fromLTRB(1.0, 3.4, 10.6, 12.6), code);
      c.drawPath(outline, _stroke(_monoInk, 0.9));
  }
}

/// Muster je Farbe in [r] (16er-Raster): schwarz voll, rot „/", orange „\",
/// gelb Punkte, grün senkrecht, blau waagerecht, lila kariert.
void _monoPattern(Canvas c, Rect r, ColorCode code) {
  c.drawRect(r, _fill(code == ColorCode.black ? _monoInk : _monoPaper));
  final line = _stroke(_monoInk, 0.75)..strokeCap = StrokeCap.butt;
  void hatch(Offset dir, double gap) {
    // Parallele Linien in Richtung [dir], im Abstand [gap], auf [r] beschnitten.
    final n = Offset(-dir.dy, dir.dx);
    final diag = r.longestSide * 2;
    final center = r.center;
    for (var k = -diag; k <= diag; k += gap) {
      final base = center + n * k;
      final seg = _clipToRect(base - dir * diag, base + dir * diag, r);
      if (seg != null) c.drawLine(seg.$1, seg.$2, line);
    }
  }

  const d = 0.70710678;
  switch (code) {
    case ColorCode.black:
      break;
    case ColorCode.red:
      hatch(const Offset(d, -d), 1.9);
    case ColorCode.orange:
      hatch(const Offset(d, d), 1.9);
    case ColorCode.yellow:
      final dot = _fill(_monoInk);
      for (var y = r.top + 1.4; y < r.bottom - 0.6; y += 2.1) {
        for (var x = r.left + 1.4; x < r.right - 0.6; x += 2.1) {
          c.drawCircle(Offset(x, y), 0.55, dot);
        }
      }
    case ColorCode.green:
      hatch(const Offset(0, 1), 1.8);
    case ColorCode.blue:
      hatch(const Offset(1, 0), 1.7);
    case ColorCode.purple:
      hatch(const Offset(0, 1), 2.4);
      hatch(const Offset(1, 0), 2.4);
  }
}

/// Strecke [a]–[b] auf [r] beschnitten (Liang-Barsky), null = außerhalb.
(Offset, Offset)? _clipToRect(Offset a, Offset b, Rect r) {
  var t0 = 0.0, t1 = 1.0;
  final dx = b.dx - a.dx, dy = b.dy - a.dy;
  bool clip(double p, double q) {
    if (p == 0) return q >= 0;
    final t = q / p;
    if (p < 0) {
      if (t > t1) return false;
      if (t > t0) t0 = t;
    } else {
      if (t < t0) return false;
      if (t < t1) t1 = t;
    }
    return true;
  }

  if (!clip(-dx, a.dx - r.left) ||
      !clip(dx, r.right - a.dx) ||
      !clip(-dy, a.dy - r.top) ||
      !clip(dy, r.bottom - a.dy)) {
    return null;
  }
  if (t1 - t0 < 1e-6) return null;
  return (Offset(a.dx + t0 * dx, a.dy + t0 * dy),
      Offset(a.dx + t1 * dx, a.dy + t1 * dy));
}
