// PNG aus gezeichneten Bildern: `ui.Image` bzw. eine Aufnahme
// (`PictureRecorder`) kodieren, Zwischenobjekte immer freigeben.

import 'dart:typed_data';
import 'dart:ui' as ui;

/// PNG-Bytes von [image] (gibt [image] nicht frei).
Future<Uint8List> encodePng(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) {
    throw StateError('Bild konnte nicht als PNG kodiert werden.');
  }
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// Beendet [recorder] und liefert [width] × [height] Pixel als PNG.
Future<Uint8List> recordingToPng(
  ui.PictureRecorder recorder,
  int width,
  int height,
) async {
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  try {
    return await encodePng(image);
  } finally {
    image.dispose();
  }
}
