// Eigene Symbole (Custom Icons) der Referenz: Bilddaten aus der Datei
// (`ico/<CRC32>-….ico`, meist PNG), gezeichnet statt eines Vektor-Symbols.
//
// Die Bilder werden einmal je Signatur dekodiert (asynchron); bis dahin
// steht ein neutrales Polster da. [CustomIcons.revision] meldet fertig
// dekodierte Bilder, damit Flächen neu zeichnen.

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../model/mind_map.dart';

abstract final class CustomIcons {
  static final Map<String, Uint8List> _bytes = {};
  static final Map<String, ui.Image> _images = {};
  static final Map<String, Future<void>> _pending = {};

  /// Zählt hoch, sobald die Bilder eines [register]-Aufrufs dekodiert sind.
  static final revision = ValueNotifier<int>(0);

  /// Bilddaten eines eigenen Symbols (null = unbekannt).
  static Uint8List? bytesOf(String signature) => _bytes[signature];

  /// Meldet die Symbole einer Map an (neue Signaturen werden dekodiert).
  static void register(Map<String, List<int>> images) {
    final started = <Future<void>>[];
    for (final e in images.entries) {
      if (_bytes.containsKey(e.key)) continue;
      final bytes = e.value is Uint8List
          ? e.value as Uint8List
          : Uint8List.fromList(e.value);
      _bytes[e.key] = bytes;
      started.add(_pending[e.key] = _decode(e.key, bytes));
    }
    // Einmal neu zeichnen, wenn alle neuen Symbole fertig sind.
    if (started.isNotEmpty) {
      Future.wait(started).then((_) => revision.value++);
    }
  }

  /// Wartet, bis alle Symbole von [images] dekodiert sind (Bild-Export).
  static Future<void> ready(Map<String, List<int>> images) async {
    register(images);
    await Future.wait([
      for (final k in images.keys)
        if (_pending[k] != null) _pending[k]!,
    ]);
  }

  static Future<void> _decode(String signature, Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      _images[signature] = frame.image;
    } on Object {
      // Unlesbar (z. B. echtes .ico mit Formaten, die Flutter nicht kennt):
      // es bleibt das Polster.
    }
  }

  /// Zeichnet das eigene Symbol [icon] (`custom:<Signatur>`) in [rect].
  static void paint(Canvas canvas, Rect rect, String icon) {
    final img = _images[customIconSignature(icon)];
    if (img != null) {
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      );
      return;
    }
    final r = RRect.fromRectAndRadius(
      rect.deflate(rect.width * 0.08),
      Radius.circular(rect.width * 0.2),
    );
    canvas.drawRRect(r, Paint()..color = const Color(0xFFE3E7EA));
    canvas.drawRRect(
      r,
      Paint()
        ..color = const Color(0xFF6B7378)
        ..style = PaintingStyle.stroke
        ..strokeWidth = rect.width / 16,
    );
  }

  @visibleForTesting
  static void clear() {
    _bytes.clear();
    _images.clear();
    _pending.clear();
  }
}
