// Bildexport in weitere Pixelformate wie „Als Bild" der Referenz: JPEG, BMP,
// GIF aus dem gerenderten PNG (Paket `image`, reines Dart – läuft auch auf
// Android und im Web). JPEG und BMP kennen keine Transparenz: durchsichtige
// Stellen werden auf [background] gelegt.

import 'dart:typed_data';

import 'package:image/image.dart' as img;

enum RasterType { png, jpeg, bmp, gif }

/// Wandelt [png] in [type] um. [jpegQuality] 1–100.
Uint8List encodeRaster(
  Uint8List png,
  RasterType type, {
  int jpegQuality = 90,
  int background = 0xFFFFFFFF,
}) {
  if (type == RasterType.png) return png;
  final decoded = img.decodePng(png);
  if (decoded == null) {
    throw const FormatException('Das gerenderte Bild ist kein gültiges PNG.');
  }
  switch (type) {
    case RasterType.png:
      return png;
    case RasterType.jpeg:
      return img.encodeJpg(_flatten(decoded, background), quality: jpegQuality.clamp(1, 100));
    case RasterType.bmp:
      return img.encodeBmp(_flatten(decoded, background));
    case RasterType.gif:
      // GIF: 256 Farben (NeuQuant); Transparenz bleibt als eine Farbe erhalten.
      final hasAlpha = decoded.hasAlpha && _anyTransparent(decoded);
      return img.encodeGif(hasAlpha ? decoded : _flatten(decoded, background));
  }
}

bool _anyTransparent(img.Image im) {
  for (final p in im) {
    if (p.a < p.maxChannelValue) return true;
  }
  return false;
}

/// Bild ohne Alphakanal: halbtransparente Pixel über [background] gemischt.
img.Image _flatten(img.Image src, int background) {
  final out = img.Image(width: src.width, height: src.height, numChannels: 3);
  final br = (background >> 16) & 0xFF, bg = (background >> 8) & 0xFF, bb = background & 0xFF;
  for (final p in src) {
    final a = src.hasAlpha ? p.aNormalized.toDouble() : 1.0;
    out.setPixelRgb(
      p.x,
      p.y,
      (p.r * a + br * (1 - a)).round(),
      (p.g * a + bg * (1 - a)).round(),
      (p.b * a + bb * (1 - a)).round(),
    );
  }
  return out;
}
