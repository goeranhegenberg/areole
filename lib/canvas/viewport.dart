// Sichtfenster der Map-Fläche: Zoom und Verschiebung.
//
// Bildschirm = Map * scale + offset.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

class CanvasViewport extends ChangeNotifier {
  static const minScale = 0.1;
  static const maxScale = 4.0;

  double _scale = 1;
  Offset _offset = Offset.zero;

  /// Größe der Fläche; vom Widget bei jedem Layout gesetzt (ohne Benachrichtigung).
  Size size = Size.zero;

  double get scale => _scale;
  Offset get offset => _offset;
  bool get hasSize => size.width > 0 && size.height > 0;

  Offset toScreen(Offset map) => map * _scale + _offset;
  Offset toMap(Offset screen) => (screen - _offset) / _scale;
  Rect toScreenRect(Rect r) =>
      Rect.fromPoints(toScreen(r.topLeft), toScreen(r.bottomRight));

  Rect get visibleMapRect => Rect.fromPoints(
    toMap(Offset.zero),
    toMap(Offset(size.width, size.height)),
  );

  void set(double scale, Offset offset) {
    _scale = scale.clamp(minScale, maxScale);
    _offset = offset;
    notifyListeners();
  }

  void panBy(Offset delta) {
    if (delta == Offset.zero) return;
    _offset += delta;
    notifyListeners();
  }

  /// Zoomt um [factor], wobei der Bildschirmpunkt [focal] fest bleibt.
  void zoomAt(Offset focal, double factor) {
    final target = (_scale * factor).clamp(minScale, maxScale);
    final mapPoint = toMap(focal);
    _scale = target;
    _offset = focal - mapPoint * _scale;
    notifyListeners();
  }

  /// Setzt den Zoom absolut, Mittelpunkt der Ansicht bleibt fest.
  void setScale(double s, {Offset? focal}) {
    final f = focal ?? Offset(size.width / 2, size.height / 2);
    final mapPoint = toMap(f);
    _scale = s.clamp(minScale, maxScale);
    _offset = f - mapPoint * _scale;
    notifyListeners();
  }

  /// Passt [bounds] ins Sichtfenster ein (höchstens [maxFitScale]).
  void fit(
    Rect bounds, {
    EdgeInsets padding = const EdgeInsets.all(48),
    double maxFitScale = 1.0,
  }) {
    if (!hasSize || bounds.isEmpty) return;
    final w = math.max(1.0, size.width - padding.horizontal);
    final h = math.max(1.0, size.height - padding.vertical);
    final s = math
        .min(maxFitScale, math.min(w / bounds.width, h / bounds.height))
        .clamp(minScale, maxScale);
    _scale = s;
    final viewCenter = Offset(padding.left + w / 2, padding.top + h / 2);
    _offset = viewCenter - bounds.center * s;
    notifyListeners();
  }

  void centerOn(Offset mapPoint) {
    _offset = Offset(size.width / 2, size.height / 2) - mapPoint * _scale;
    notifyListeners();
  }

  /// Verschiebt minimal, sodass [mapRect] mit Rand [margin] sichtbar ist.
  void ensureVisible(Rect mapRect, {double margin = 48}) {
    if (!hasSize) return;
    final r = toScreenRect(mapRect);
    var dx = 0.0, dy = 0.0;
    if (r.width + 2 * margin > size.width) {
      dx = size.width / 2 - r.center.dx;
    } else if (r.left < margin) {
      dx = margin - r.left;
    } else if (r.right > size.width - margin) {
      dx = size.width - margin - r.right;
    }
    if (r.height + 2 * margin > size.height) {
      dy = size.height / 2 - r.center.dy;
    } else if (r.top < margin) {
      dy = margin - r.top;
    } else if (r.bottom > size.height - margin) {
      dy = size.height - margin - r.bottom;
    }
    panBy(Offset(dx, dy));
  }
}
