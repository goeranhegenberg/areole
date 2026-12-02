// Hintergrundbild der Map wie Referenz 17 (Entwurf → Map-Hintergrund),
// gemessen an Exporten der Referenz:
//  * Mittig: einmal in Originalgröße (1 Bildpunkt = 1 px bei 100 %), Mitte
//    auf der Mitte des Hauptthemas.
//  * Strecken: auf die ganze Map (Begrenzungsrechteck) gezogen.
//  * Kacheln (auch gespiegelt): Originalgröße, ab der Mitte des Hauptthemas
//    wiederholt, gespiegelte Varianten wechseln die Richtung je Kachel.
//  * Wasserzeichen: fest in der rechten unteren Ecke der Ansicht (zoomt und
//    scrollt nicht mit), höchstens 40 % der Ansicht. Die Referenz legt es im
//    Export an die rechte untere Ecke (dort teils abgeschnitten) – Areole
//    zeigt es ganz.
// Durchsichtigkeit wie in der Datei (Prozent).

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../model/mind_map.dart';

/// Eine Kachel des Hintergrundbilds in Map-Koordinaten.
typedef BackgroundTilePlacement = ({Rect rect, bool flipX, bool flipY});

/// Sichtbare Deckkraft des Bilds (0..1).
double backgroundOpacity(MapBackgroundImage bg) {
  // Wie die Referenz: ohne Angabe deckend (auch das Wasserzeichen).
  final t = bg.transparency ?? 0;
  return (1 - t.clamp(0, 100) / 100).toDouble();
}

/// Lage(n) des Bilds der Größe [image] (px) für die Map mit den Grenzen
/// [mapBounds]; [view] = sichtbarer Ausschnitt in Map-Koordinaten, [scale] =
/// Zoom der Ansicht (für das Wasserzeichen). Höchstens [maxTiles] Kacheln.
List<BackgroundTilePlacement> backgroundPlacements(
  MapBackgroundImage bg,
  Size image, {
  required Rect mapBounds,
  required Rect view,
  double scale = 1,
  int maxTiles = 400,
}) {
  if (image.isEmpty) return const [];
  switch (bg.tile) {
    case BackgroundTile.center:
      return [
        (
          rect: Rect.fromCenter(
              center: Offset.zero, width: image.width, height: image.height),
          flipX: false,
          flipY: false,
        ),
      ];
    case BackgroundTile.stretchFit:
      return [(rect: mapBounds, flipX: false, flipY: false)];
    case BackgroundTile.watermark:
      // Feste Bildschirmgröße: Bildpunkte / Zoom, höchstens 40 % der Ansicht.
      var w = image.width / scale, h = image.height / scale;
      final f = math.min(1.0,
          math.min(view.width * 0.4 / w, view.height * 0.4 / h));
      w *= f;
      h *= f;
      final margin = 16 / scale;
      return [
        (
          rect: Rect.fromLTWH(view.right - margin - w, view.bottom - margin - h,
              w, h),
          flipX: false,
          flipY: false,
        ),
      ];
    case BackgroundTile.noFlip:
    case BackgroundTile.flipX:
    case BackgroundTile.flipY:
    case BackgroundTile.flipXY:
      final area = view.intersect(mapBounds.expandToInclude(view));
      final w = image.width, h = image.height;
      // Anker: Mitte des Hauptthemas ist die Mitte einer Kachel.
      final x0 = ((area.left + w / 2) / w).floor();
      final x1 = ((area.right + w / 2) / w).ceil();
      final y0 = ((area.top + h / 2) / h).floor();
      final y1 = ((area.bottom + h / 2) / h).ceil();
      if ((x1 - x0) * (y1 - y0) > maxTiles) return const [];
      final mx = bg.tile == BackgroundTile.flipX || bg.tile == BackgroundTile.flipXY;
      final my = bg.tile == BackgroundTile.flipY || bg.tile == BackgroundTile.flipXY;
      return [
        for (var y = y0; y < y1; y++)
          for (var x = x0; x < x1; x++)
            (
              rect: Rect.fromLTWH(x * w - w / 2, y * h - h / 2, w, h),
              flipX: mx && x.isOdd,
              flipY: my && y.isOdd,
            ),
      ];
  }
}

/// Zeichnet [img] als Hintergrund (Canvas in Map-Koordinaten).
void paintBackgroundImage(
  Canvas canvas,
  ui.Image img,
  MapBackgroundImage bg, {
  required Rect mapBounds,
  required Rect view,
  double scale = 1,
}) {
  final size = Size(img.width.toDouble(), img.height.toDouble());
  final paint = Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(0, 0, 0, backgroundOpacity(bg));
  final src = Offset.zero & size;
  for (final t in backgroundPlacements(bg, size,
      mapBounds: mapBounds, view: view, scale: scale)) {
    if (!t.rect.overlaps(view)) continue;
    if (!t.flipX && !t.flipY) {
      canvas.drawImageRect(img, src, t.rect, paint);
      continue;
    }
    canvas.save();
    canvas.translate(t.rect.center.dx, t.rect.center.dy);
    canvas.scale(t.flipX ? -1 : 1, t.flipY ? -1 : 1);
    canvas.drawImageRect(img, src,
        Rect.fromCenter(center: Offset.zero, width: t.rect.width, height: t.rect.height),
        paint);
    canvas.restore();
  }
}

/// Stellvertreter-Thema, über das die Bild-Resolver der Fläche (die je Thema
/// ein dekodiertes Bild liefern) auch das Hintergrundbild finden.
Topic backgroundImageProxy(String binId) =>
    _proxies[binId] ??= Topic(id: '#background', text: '')
      ..image = TopicImage(binId: binId);

final Map<String, Topic> _proxies = {};

/// Pixelgröße eines PNG/JPEG/GIF/BMP aus dem Dateikopf (ohne Dekodieren),
/// null = unbekannt ([imagePixelSize] als [Size]).
Size? imageSizeOf(List<int> b) {
  final s = imagePixelSize(b);
  return s == null ? null : Size(s.w.toDouble(), s.h.toDouble());
}
