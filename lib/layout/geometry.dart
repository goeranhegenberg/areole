// Geometrie-Hilfen: konvexe Hülle (Boundaries), gerundete Polygone,
// Rand-Schnittpunkte (Relationships).

import 'dart:math' as math;
import 'dart:ui';

/// Konvexe Hülle (Andrew's Monotone Chain), gegen den Uhrzeigersinn.
List<Offset> convexHull(List<Offset> points) {
  if (points.length < 3) return List.of(points);
  final pts = List.of(
    points,
  )..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
  double cross(Offset o, Offset a, Offset b) =>
      (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
  final lower = <Offset>[];
  for (final p in pts) {
    while (lower.length >= 2 &&
        cross(lower[lower.length - 2], lower.last, p) <= 0) {
      lower.removeLast();
    }
    lower.add(p);
  }
  final upper = <Offset>[];
  for (final p in pts.reversed) {
    while (upper.length >= 2 &&
        cross(upper[upper.length - 2], upper.last, p) <= 0) {
      upper.removeLast();
    }
    upper.add(p);
  }
  lower.removeLast();
  upper.removeLast();
  return [...lower, ...upper];
}

/// Geschlossener Pfad durch [poly] mit gerundeten Ecken (Radius [r]).
Path roundedPolygon(List<Offset> poly, double r) {
  final path = Path();
  final n = poly.length;
  if (n < 3) return path;
  for (var i = 0; i < n; i++) {
    final prev = poly[(i - 1 + n) % n];
    final cur = poly[i];
    final next = poly[(i + 1) % n];
    final d1 = prev - cur;
    final d2 = next - cur;
    final l1 = d1.distance, l2 = d2.distance;
    final rr = math.min(r, math.min(l1, l2) / 2);
    final a = cur + d1 / l1 * rr;
    final b = cur + d2 / l2 * rr;
    if (i == 0) {
      path.moveTo(a.dx, a.dy);
    } else {
      path.lineTo(a.dx, a.dy);
    }
    path.quadraticBezierTo(cur.dx, cur.dy, b.dx, b.dy);
  }
  path.close();
  return path;
}

/// Punkt auf dem Rand von [r] in Richtung [toward] (vom Mittelpunkt aus).
Offset rectEdgePoint(Rect r, Offset toward) {
  final c = r.center;
  final d = toward - c;
  if (d.dx == 0 && d.dy == 0) return c;
  final sx = d.dx == 0 ? double.infinity : (r.width / 2) / d.dx.abs();
  final sy = d.dy == 0 ? double.infinity : (r.height / 2) / d.dy.abs();
  final s = math.min(sx, sy);
  return c + d * s;
}

/// Normierter Vektor.
Offset unit(Offset o) {
  final d = o.distance;
  return d == 0 ? Offset.zero : o / d;
}
