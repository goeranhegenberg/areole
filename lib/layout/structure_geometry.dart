// Geometrie der Struktur-Elemente: Verbindungslinien in allen Formen der
// Referenz (Bézier, Gerade, Gekrümmt, Winklig, Rechtwinklig), Umrandungen
// (gerade, gekrümmt, Zickzack, Wolke, Wellen, Rechteck, Klammern) und die
// Nummerierung (1. / 1.1 / A / I …) wie die Referenz.

import 'dart:math' as math;
import 'dart:ui';

import '../model/mind_map.dart';
import 'geometry.dart';

// ---------------------------------------------------------------------------
// Verbindungen
// ---------------------------------------------------------------------------

/// Pfad einer Verbindung. [p0]/[p3] = Endpunkte am Thema, [c1]/[c2] =
/// Bézier-Kontrollpunkte (bei anderen Formen Wegpunkte-Hinweise).
({Path path, Offset startDir, Offset endDir}) relationshipPath(
  RelationshipLineShape shape,
  Offset p0,
  Offset c1,
  Offset c2,
  Offset p3,
) {
  switch (shape) {
    case RelationshipLineShape.bezier:
      return (
        path: Path()
          ..moveTo(p0.dx, p0.dy)
          ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p3.dx, p3.dy),
        startDir: unit(c1 - p0),
        endDir: unit(p3 - c2),
      );
    case RelationshipLineShape.curved:
      // Ein gemeinsamer Scheitel: weichere, flachere Kurve als Bézier.
      final m = (c1 + c2) / 2;
      final q = Offset.lerp((p0 + p3) / 2, m, 0.75)!;
      return (
        path: Path()
          ..moveTo(p0.dx, p0.dy)
          ..quadraticBezierTo(q.dx, q.dy, p3.dx, p3.dy),
        startDir: unit(q - p0),
        endDir: unit(p3 - q),
      );
    case RelationshipLineShape.straight:
      return (
        path: Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(p3.dx, p3.dy),
        startDir: unit(p3 - p0),
        endDir: unit(p3 - p0),
      );
    case RelationshipLineShape.angled:
      final m = Offset.lerp((p0 + p3) / 2, (c1 + c2) / 2, 0.75)!;
      return (
        path: Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(m.dx, m.dy)
          ..lineTo(p3.dx, p3.dy),
        startDir: unit(m - p0),
        endDir: unit(p3 - m),
      );
    case RelationshipLineShape.rightAngle:
      // Waagerecht – senkrecht – waagerecht mit runden Ecken.
      final mx = (c1.dx + c2.dx) / 2;
      final path = Path()..moveTo(p0.dx, p0.dy);
      _roundedPolyline(path, [
        p0,
        Offset(mx, p0.dy),
        Offset(mx, p3.dy),
        p3,
      ], 10);
      final endDir = p3.dx == mx
          ? Offset(0, (p3.dy - p0.dy).sign)
          : Offset((p3.dx - mx).sign, 0);
      return (
        path: path,
        startDir: mx == p0.dx
            ? Offset(0, (p3.dy - p0.dy).sign)
            : Offset((mx - p0.dx).sign, 0),
        endDir: endDir,
      );
  }
}

/// Hängt eine Polylinie mit gerundeten Ecken an [path] (Start schon gesetzt).
void _roundedPolyline(Path path, List<Offset> pts, double r) {
  for (var i = 1; i < pts.length; i++) {
    final cur = pts[i];
    if (i == pts.length - 1) {
      path.lineTo(cur.dx, cur.dy);
      break;
    }
    final prev = pts[i - 1], next = pts[i + 1];
    final l1 = (cur - prev).distance, l2 = (next - cur).distance;
    final rr = math.min(r, math.min(l1, l2) / 2);
    if (rr <= 0.5) {
      path.lineTo(cur.dx, cur.dy);
      continue;
    }
    final a = cur + unit(prev - cur) * rr;
    final b = cur + unit(next - cur) * rr;
    path
      ..lineTo(a.dx, a.dy)
      ..quadraticBezierTo(cur.dx, cur.dy, b.dx, b.dy);
  }
}

/// Abstand von [p] zu [path] (abgetastet), für Treffer auf Linien.
double distanceToPath(Path path, Offset p, {double step = 4}) {
  var best = double.infinity;
  for (final m in path.computeMetrics()) {
    for (var d = 0.0; d <= m.length; d += step) {
      final t = m.getTangentForOffset(d);
      if (t == null) continue;
      final dist = (t.position - p).distance;
      if (dist < best) best = dist;
    }
  }
  return best;
}

/// Mittelpunkt entlang des Pfads (Beschriftung).
Offset pathMidpoint(Path path) {
  final metrics = path.computeMetrics().toList();
  final total = metrics.fold<double>(0, (a, m) => a + m.length);
  var rest = total / 2;
  for (final m in metrics) {
    if (rest <= m.length) {
      return m.getTangentForOffset(rest)?.position ?? Offset.zero;
    }
    rest -= m.length;
  }
  return Offset.zero;
}

// ---------------------------------------------------------------------------
// Umrandungen
// ---------------------------------------------------------------------------

/// Umriss einer gruppierenden Umrandung in der Form [shape] um die Punkte
/// [pts] (Ecken aller Themen des Teilbaums, schon mit Rand). [radius] =
/// Eckenrundung der gekrümmten Formen.
Path boundaryOutline(BoundaryShape shape, List<Offset> pts,
    {double radius = 18}) {
  final hull = convexHull(pts);
  if (hull.length < 3) return Path();
  switch (shape) {
    case BoundaryShape.lines:
      return roundedPolygon(hull, 0.01);
    case BoundaryShape.rectangle:
      return Path()..addRect(_boundsOf(pts));
    case BoundaryShape.curvedRectangle:
      return Path()
        ..addRRect(RRect.fromRectAndRadius(_boundsOf(pts), const Radius.circular(16)));
    case BoundaryShape.zigzag:
    case BoundaryShape.waves:
    case BoundaryShape.scallops:
      return _decorated(roundedPolygon(hull, 12), hull, shape);
    case BoundaryShape.curvedLine:
    case BoundaryShape.summaryShearedElbow:
    case BoundaryShape.summaryElbow:
    case BoundaryShape.summaryArc:
    case BoundaryShape.summaryCurve:
      return roundedPolygon(hull, radius);
  }
}

Rect _boundsOf(List<Offset> pts) {
  var r = Rect.fromPoints(pts.first, pts.first);
  for (final p in pts) {
    r = r.expandToInclude(Rect.fromPoints(p, p));
  }
  return r;
}

/// Zickzack, Wellen oder Wolke entlang eines geschlossenen Umrisses.
Path _decorated(Path base, List<Offset> hull, BoundaryShape shape) {
  final center = hull.fold<Offset>(Offset.zero, (a, p) => a + p) / hull.length.toDouble();
  final out = Path();
  for (final m in base.computeMetrics()) {
    final len = m.length;
    final period = switch (shape) {
      BoundaryShape.scallops => 26.0,
      BoundaryShape.waves => 22.0,
      _ => 12.0,
    };
    final n = math.max(8, (len / period).round());
    final seg = len / n;
    Offset normalAt(double d) {
      final t = m.getTangentForOffset(d)!;
      var nrm = Offset(-t.vector.dy, t.vector.dx);
      // Nach außen (weg vom Schwerpunkt).
      if ((t.position + nrm - center).distance <
          (t.position - center).distance) {
        nrm = -nrm;
      }
      return nrm;
    }

    final start = m.getTangentForOffset(0)!.position;
    out.moveTo(start.dx, start.dy);
    for (var i = 0; i < n; i++) {
      final d0 = i * seg, d1 = (i + 1) * seg, dm = (d0 + d1) / 2;
      final p1 = m.getTangentForOffset(d1 % len)!.position;
      final pm = m.getTangentForOffset(dm)!.position;
      final nrm = normalAt(dm);
      switch (shape) {
        case BoundaryShape.zigzag:
          final peak = pm + nrm * (i.isEven ? 4.5 : -4.5);
          out
            ..lineTo(peak.dx, peak.dy)
            ..lineTo(p1.dx, p1.dy);
        case BoundaryShape.waves:
          final c = pm + nrm * (i.isEven ? 9 : -9);
          out.quadraticBezierTo(c.dx, c.dy, p1.dx, p1.dy);
        default:
          // Wolke: jeder Abschnitt ein Bogen nach außen.
          final c = pm + nrm * 13;
          out.quadraticBezierTo(c.dx, c.dy, p1.dx, p1.dy);
      }
    }
    out.close();
  }
  return out;
}

/// Klammer einer zusammenfassenden Umrandung rechts (bzw. links bei
/// [leftSide]) neben [area] (= Hülle des Teilbaums ohne Rand). Maße bei
/// 400 % an Referenz 17 gemessen (px bei 100 %): Abstand 7, Höhe = Teilbaum
/// ± 2. `SummaryElbow` = eckige Klammer mit Stiel zur Zusammenfassung,
/// `SummaryShearedElbow` = Winkel mit Spitze, `SummaryArc` = geschweifte
/// Klammer, `SummaryCurve` = einfacher Bogen.
Path summaryBracket(BoundaryShape shape, Rect area, {required bool leftSide}) {
  final s = leftSide ? -1.0 : 1.0;
  final x0 = (leftSide ? area.left : area.right) + s * _bracketGap;
  double x(double d) => x0 + s * d;
  final top = area.top - 2, bottom = area.bottom + 2, mid = (top + bottom) / 2;
  final p = Path();
  switch (shape) {
    case BoundaryShape.summaryElbow:
      p
        ..moveTo(x(0), top)
        ..lineTo(x(10), top)
        ..lineTo(x(10), bottom)
        ..lineTo(x(0), bottom)
        ..moveTo(x(10), mid)
        ..lineTo(x(21), mid);
    case BoundaryShape.summaryShearedElbow:
      p
        ..moveTo(x(0), top)
        ..lineTo(x(11), top + 8)
        ..lineTo(x(11), mid - 6)
        ..lineTo(x(21), mid)
        ..lineTo(x(11), mid + 6)
        ..lineTo(x(11), bottom - 8)
        ..lineTo(x(0), bottom);
    case BoundaryShape.summaryArc:
      // Geschweifte Klammer: Haken oben/unten, Spitze in der Mitte.
      const r = 7.0;
      p
        ..moveTo(x(0), top)
        ..quadraticBezierTo(x(r), top, x(r), top + r)
        ..lineTo(x(r), mid - r)
        ..quadraticBezierTo(x(r), mid, x(17), mid)
        ..quadraticBezierTo(x(r), mid, x(r), mid + r)
        ..lineTo(x(r), bottom - r)
        ..quadraticBezierTo(x(r), bottom, x(0), bottom);
    default:
      // Einfacher Bogen (`SummaryCurve`).
      p
        ..moveTo(x(0), top)
        ..cubicTo(x(20), top + (mid - top) * 0.45, x(20),
            bottom - (bottom - mid) * 0.45, x(0), bottom);
  }
  return p;
}

/// Abstand der Klammer zum Teilbaum (px).
const _bracketGap = 7.0;

/// Spitze der Klammer (äußerster Punkt auf halber Höhe), an der die
/// Zusammenfassung hängt – passend zu [summaryBracket].
Offset summaryBracketTip(BoundaryShape shape, Rect area,
    {required bool leftSide}) {
  final depth = switch (shape) {
    BoundaryShape.summaryElbow || BoundaryShape.summaryShearedElbow => 21.0,
    BoundaryShape.summaryArc => 17.0,
    _ => 15.0,
  };
  final x0 = leftSide ? area.left - _bracketGap : area.right + _bracketGap;
  return Offset(x0 + (leftSide ? -depth : depth), area.center.dy);
}

/// Abstand der Zusammenfassung zur Spitze der Klammer (Referenz 17, px).
double summaryTopicGap(BoundaryShape shape) => switch (shape) {
      BoundaryShape.summaryElbow => 7.4,
      BoundaryShape.summaryShearedElbow => 8.5,
      BoundaryShape.summaryArc => 5.7,
      _ => 13.0,
    };

/// Die Referenz setzt die Zusammenfassung 7 px über die Spitze (Mitte der
/// Zusammenfassung über der Mitte der Klammer).
const summaryTopicRaise = 7.4;

// ---------------------------------------------------------------------------
// Nummerierung
// ---------------------------------------------------------------------------

String _letters(int n, {required bool upper}) {
  var v = n, s = '';
  while (v > 0) {
    v--;
    s = String.fromCharCode((upper ? 65 : 97) + v % 26) + s;
    v ~/= 26;
  }
  return s;
}

String _roman(int n, {required bool upper}) {
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const symbols = [
    'M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I', //
  ];
  var v = n, s = '';
  for (var i = 0; i < values.length; i++) {
    while (v >= values[i]) {
      s += symbols[i];
      v -= values[i];
    }
  }
  return upper ? s : s.toLowerCase();
}

/// Eine Zahl im Format [style] (`1`, `A`, `a`, `I`, `i`, leer = keine).
String formatNumber(int n, String style) => switch (style) {
      '1' => '$n',
      'A' => _letters(n, upper: true),
      'a' => _letters(n, upper: false),
      'I' => _roman(n, upper: true),
      'i' => _roman(n, upper: false),
      _ => '',
    };

/// Nummern aller nummerierten Themen der Map (Themen-ID → Präfix).
///
/// Wie die Referenz: ein Zweig mit Nummerierung nummeriert seine Unterzweige
/// bis zur Tiefe `depth`; bei `repeat == 3` steht die volle Nummer (1.2.3),
/// sonst nur die eigene Ebene.
Map<String, String> numberLabels(MindMap map) {
  final labels = <String, String>{};
  void number(Topic owner, TopicNumbering n) {
    void walk(Topic t, int level, List<int> path) {
      if (level > n.depth || level > 5) return;
      for (var i = 0; i < t.children.length; i++) {
        final c = t.children[i];
        final p = [...path, i + 1];
        final buf = StringBuffer();
        final text = level - 1 < n.levelTexts.length ? n.levelTexts[level - 1] : '';
        if (text.isNotEmpty) buf.write('$text ');
        final from = n.repeat == 3 ? 0 : level - 1;
        for (var k = from; k < level; k++) {
          final style = k < n.styles.length ? n.styles[k] : '1';
          final num = formatNumber(p[k], style);
          if (num.isEmpty) continue;
          buf.write(num);
          final sep = k < n.separators.length ? n.separators[k] : '';
          // Zwischen den Ebenen mindestens ein Punkt, damit 1.1 lesbar bleibt.
          buf.write(sep.isEmpty && k < level - 1 ? '.' : sep);
        }
        final label = buf.toString().trim();
        if (label.isNotEmpty) labels[c.id] = label;
        walk(c, level + 1, p);
      }
    }

    walk(owner, 1, const []);
  }

  void scan(Topic t) {
    if (t.numbering != null) number(t, t.numbering!);
    t.children.forEach(scan);
  }

  scan(map.root);
  map.floatingTopics.forEach(scan);
  return labels;
}

// ---------------------------------------------------------------------------
// Aufgaben-Abhängigkeiten
// ---------------------------------------------------------------------------

/// Kantenlänge des Abhängigkeits-Symbols (Referenz 17: ≈ 14 px bei 100 %).
const double dependencyIconSize = 14;

/// Lage des Abhängigkeits-Symbols einer Verbindung: wie in Referenz 17 an
/// der Kurvenmitte (dort, wo sonst die Beschriftung sitzt), leicht nach außen
/// gerückt (bei 400 % gemessen: Mitte 10,5 px außerhalb, die Linie setzt am
/// Symbol aus).
Rect dependencyIconRect(Offset mid, Offset p0, Offset p3) {
  final away = mid - (p0 + p3) / 2;
  final dir = away.distance < 0.5 ? const Offset(1, 0) : away / away.distance;
  return Rect.fromCenter(
    center: mid + dir * (dependencyIconSize / 2 + 3.5),
    width: dependencyIconSize,
    height: dependencyIconSize,
  );
}
