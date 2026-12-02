// Nachbardateien einer Map: Dateien, die neben der Map liegen und zu ihr
// gehören (Freeplane-Bilder). Reines Dart – das Format liest und schreibt sie
// nur über diese Schnittstelle, die App setzt sie um (Desktop:
// `DiskSidecars` in `lib/features/files/disk_sidecars.dart`, Bilder in
// `<map>_dateien/`). Android und Web haben keine Nachbardateien: dort gibt
// die App keine an, und das Format meldet die Bilder als Verlust.
//
//   final map = format.read(bytes, title: 'x', sidecars: files);
//   format.write(map, options: MapWriteOptions(sidecars: files));
//   format.losses(map, options: MapWriteOptions(sidecars: files));

import 'dart:typed_data';

/// Zugriff auf Dateien neben der Map.
abstract interface class SidecarFiles {
  /// Bytes der Datei [uri] (relativ zum Ordner der Map, `file:`-URI oder
  /// absoluter Pfad); null = nicht erreichbar.
  Uint8List? read(String uri);

  /// Legt [bytes] neben die Map. [suggestedName] ist ein Dateiname ohne
  /// Ordner (z. B. `bild-ID_123.png`); die App darf einen Unterordner
  /// wählen. Liefert die URI für die Datei (relativ zur Map, `/` als
  /// Trenner) oder null, wenn das nicht geht.
  String? write(String suggestedName, Uint8List bytes, {String? mimeType});
}
