// Vereinfachte Miniatur einer Map (Rechtecke und Linien wie die Mini-Ansicht
// der Referenz): für die Mini-Ansicht und die Folien-Miniaturen.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../layout/map_layout.dart';

/// Abbildung Map → Miniatur (Map eingepasst, mit Rand [pad]).
class ThumbnailTransform {
  const ThumbnailTransform(this.scale, this.offset);
  final double scale;
  final Offset offset;

  static ThumbnailTransform? of(
    MapLayout layout,
    Size size, {
    double pad = 8,
    Rect? bounds,
  }) {
    final b = bounds ?? layout.bounds;
    if (layout.boxes.isEmpty || size.isEmpty || b.isEmpty) return null;
    final s = math.min(
      (size.width - 2 * pad) / b.width,
      (size.height - 2 * pad) / b.height,
    );
    final off = Offset(
      (size.width - b.width * s) / 2 - b.left * s,
      (size.height - b.height * s) / 2 - b.top * s,
    );
    return ThumbnailTransform(s, off);
  }

  Offset toMini(Offset m) => m * scale + offset;
  Offset toMap(Offset mini) => (mini - offset) / scale;
  Rect rect(Rect r) =>
      Rect.fromPoints(toMini(r.topLeft), toMini(r.bottomRight));
}

/// Zeichnet die Miniatur (Linien und Kästen). Der Sichtrahmen der
/// Mini-Ansicht ist eine eigene Ebene ([ThumbnailFramePainter]): Verschieben
/// der großen Fläche zeichnet dann nur den Rahmen neu, nicht die Map.
class MapThumbnailPainter extends CustomPainter {
  MapThumbnailPainter({
    required this.layout,
    required this.palette,
    this.transform,
    this.revision = 0,
  });

  final MapLayout layout;
  final AreolePalette palette;
  final ThumbnailTransform? transform;

  /// Ändert sich mit dem Dokument (neu zeichnen).
  final int revision;

  @override
  void paint(Canvas canvas, Size size) {
    final t = transform ?? ThumbnailTransform.of(layout, size);
    if (t == null) return;
    canvas.clipRect(Offset.zero & size);
    final line = Paint()
      ..color = palette.textMuted.withValues(alpha: 0.55)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;
    for (final c in layout.connectors) {
      canvas.drawLine(t.toMini(c.from), t.toMini(c.to), line);
    }
    // Ein Pinsel für alle Kästen, nur die Farbe wechselt.
    final fillPaint = Paint();
    final central = palette.accent.withValues(alpha: 0.9);
    final other = palette.textMuted.withValues(alpha: 0.45);
    for (final b in layout.paintOrder) {
      final r = t.rect(b.shapeRect);
      final fill = b.topic.fillColor;
      fillPaint.color = fill != null
          ? Color(fill)
          : (b.level == 0 ? central : other);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          r.width < 2 ? r.inflate(0.6) : r,
          const Radius.circular(1.5),
        ),
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(MapThumbnailPainter old) =>
      old.layout != layout ||
      old.palette != palette ||
      old.transform?.scale != transform?.scale ||
      old.transform?.offset != transform?.offset ||
      old.revision != revision;
}

/// Sichtbarer Bereich der großen Fläche als Rahmen über der Miniatur.
class ThumbnailFramePainter extends CustomPainter {
  ThumbnailFramePainter({required this.transform, required this.visible});

  final ThumbnailTransform transform;
  final Rect visible;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final r = transform.rect(visible);
    canvas.drawRect(
      r,
      Paint()..color = AreoleColors.signal.withValues(alpha: 0.08),
    );
    canvas.drawRect(
      r,
      Paint()
        ..color = AreoleColors.signal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(ThumbnailFramePainter old) =>
      old.visible != visible ||
      old.transform.scale != transform.scale ||
      old.transform.offset != transform.offset;
}
