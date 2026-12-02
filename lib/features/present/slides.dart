// Folgen der Präsentation (reines Dart): Übersicht, dann Zweig für Zweig in
// Dokumentreihenfolge – jeder Hauptzweig und jeder Unterzweig, der selbst
// Unterzweige hat (bis [maxDepth]), am Ende wieder die Übersicht.

import 'dart:math' as math;

import '../../model/mind_map.dart';
import '../views/projection.dart' show pathTo;

class PresentationSlide {
  const PresentationSlide({
    required this.topicId,
    required this.title,
    required this.path,
    this.overview = false,
  });

  /// Thema im Fokus (bei der Übersicht das Hauptthema).
  final String topicId;
  final String title;

  /// Titel der Vorfahren (für die Kopfzeile), ohne den eigenen.
  final List<String> path;
  final bool overview;
}

List<PresentationSlide> buildSlides(MindMap map, {int maxDepth = 3}) {
  final root = map.root;
  final slides = <PresentationSlide>[
    PresentationSlide(
      topicId: root.id,
      title: _title(root),
      path: const [],
      overview: true,
    ),
  ];
  void walk(Topic t, int depth, List<String> path) {
    slides.add(PresentationSlide(topicId: t.id, title: _title(t), path: path));
    if (depth >= maxDepth) return;
    for (final c in t.children) {
      if (c.children.isNotEmpty) walk(c, depth + 1, [...path, _title(t)]);
    }
  }

  for (final c in root.children) {
    walk(c, 1, [_title(root)]);
  }
  if (slides.length > 1) {
    slides.add(
      PresentationSlide(
        topicId: root.id,
        title: _title(root),
        path: const [],
        overview: true,
      ),
    );
  }
  return slides;
}

/// Folgen aus den eigenen Folien der Map (Folienansicht, Referenz 17:
/// „Präsentation abspielen" zeigt die Folien in ihrer Reihenfolge). Folien,
/// deren Zweig es in [map] nicht gibt, entfallen.
List<PresentationSlide> slidesFromMap(MindMap map, List<MapSlide> custom) {
  final out = <PresentationSlide>[];
  for (final s in custom) {
    final id = s.topicId ?? map.root.id;
    final path = pathTo(map, id);
    if (path.isEmpty) continue;
    out.add(
      PresentationSlide(
        topicId: id,
        title: s.name.trim().isEmpty ? _title(path.last) : s.name.trim(),
        path: [for (final p in path.take(path.length - 1)) _title(p)],
        overview: id == map.root.id,
      ),
    );
  }
  return out;
}

String _title(Topic t) {
  final s = t.text.replaceAll('\n', ' ').trim();
  return s.isEmpty ? 'Ohne Titel' : s;
}

/// Kamerafahrt nach van Wijk & Nuij („Smooth and efficient zooming and
/// panning", 2003): bei weiten Wegen erst heraus-, dann hineinzoomen – wirkt
/// ruhig und zeigt, wo man hinfährt. Mittelpunkte in Map-Koordinaten,
/// Breiten = sichtbare Map-Breite.
class CameraPath {
  CameraPath(this.c0, this.w0, this.c1, this.w1, {this.rho = 1.42}) {
    final dx = c1.$1 - c0.$1, dy = c1.$2 - c0.$2;
    _u1 = math.sqrt(dx * dx + dy * dy);
    if (_u1 < 1e-6) {
      _flat = true;
      length = (math.log(w1 / w0)).abs() / rho;
      return;
    }
    double b(int i) {
      final wi = i == 0 ? w0 : w1;
      final sign = i == 0 ? 1 : -1;
      return (w1 * w1 - w0 * w0 + sign * math.pow(rho, 4) * _u1 * _u1) /
          (2 * wi * rho * rho * _u1);
    }

    double r(int i) {
      final bi = b(i);
      return math.log(-bi + math.sqrt(bi * bi + 1));
    }

    _r0 = r(0);
    length = (r(1) - _r0) / rho;
  }

  final (double, double) c0;
  final double w0;
  final (double, double) c1;
  final double w1;
  final double rho;

  late final double length;
  bool _flat = false;
  double _u1 = 0;
  double _r0 = 0;

  static double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
  static double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
  static double _tanh(double x) => _sinh(x) / _cosh(x);

  /// Mittelpunkt und sichtbare Breite bei Fortschritt [t] (0…1).
  ((double, double), double) at(double t) {
    t = t.clamp(0.0, 1.0);
    if (t >= 1) return (c1, w1);
    final s = t * length;
    if (_flat) {
      final k = w1 >= w0 ? 1 : -1;
      return (c0, w0 * math.exp(k * rho * s));
    }
    final u =
        w0 / (rho * rho) * _cosh(_r0) * _tanh(rho * s + _r0) -
        w0 / (rho * rho) * _sinh(_r0);
    final w = w0 * _cosh(_r0) / _cosh(rho * s + _r0);
    final f = u / _u1;
    return ((c0.$1 + (c1.$1 - c0.$1) * f, c0.$2 + (c1.$2 - c0.$2) * f), w);
  }
}
