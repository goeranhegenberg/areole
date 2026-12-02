// Rastert eine [VectorScene] zu PNG – für Pixelbild-Exporte, die nicht die
// farbige Map-Fläche zeigen (Graustufen/Schwarzweiß, print_colors.dart).

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'scene_painter.dart';
import 'vector_scene.dart';

/// Höchstens so viele Bildpunkte (wie der farbige PNG-Export).
const int kMaxScenePixels = 40000000;

/// [scene] als PNG mit [pixelRatio] (1 = 96 dpi); riesige Maps werden auf
/// [kMaxScenePixels] begrenzt. Bilder der Szene werden vorher dekodiert.
Future<Uint8List> rasterizeScene(VectorScene scene, double pixelRatio) async {
  final b = scene.bounds;
  final maxRatio =
      math.sqrt(kMaxScenePixels / math.max(1, b.width * b.height));
  final ratio = math.min(pixelRatio, maxRatio);
  final images = <VImage, ui.Image>{};
  final decoded = <Uint8List, ui.Image>{};
  try {
    for (final v in scene.items.whereType<VImage>()) {
      final known = decoded[v.bytes];
      if (known != null) {
        images[v] = known;
        continue;
      }
      try {
        final codec = await ui.instantiateImageCodec(v.bytes);
        final frame = await codec.getNextFrame();
        codec.dispose();
        decoded[v.bytes] = images[v] = frame.image;
      } catch (_) {
        // unlesbar: Platzhalter
      }
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..scale(ratio)
      ..translate(-b.left, -b.top);
    paintVectorScene(canvas, scene, images: images);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      math.max(1, (b.width * ratio).round()),
      math.max(1, (b.height * ratio).round()),
    );
    picture.dispose();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Bild konnte nicht kodiert werden.');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    for (final i in decoded.values) {
      i.dispose();
    }
  }
}
