// Bilddatei wählen und lesen – gemeinsam für Bild am Zweig, freies Bild,
// Map-Hintergrund und eigenes Symbol.

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Übliche Bildformate der Dateiauswahl.
const kImageFileExtensions = ['png', 'jpg', 'jpeg', 'gif', 'bmp'];

/// Gewählte Bilddatei: Dateiname (ohne Pfad) und Inhalt.
typedef PickedImage = ({String name, Uint8List bytes});

/// Lässt eine Bilddatei wählen und liest sie. null = abgebrochen oder Auswahl
/// nicht möglich (den Grund meldet dann [onError]).
Future<PickedImage?> pickImageFile({
  required String title,
  required void Function(String message) onError,
  List<String> extensions = kImageFileExtensions,
}) async {
  try {
    final f = await FilePicker.pickFile(
      dialogTitle: title,
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (f == null) return null;
    return (name: f.name, bytes: await f.readAsBytes());
  } catch (e) {
    onError('Dateiauswahl nicht möglich: $e');
    return null;
  }
}
