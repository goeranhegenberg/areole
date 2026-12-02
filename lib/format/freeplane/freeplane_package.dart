// Medien und Nachbardateien einer .mm-Map. Reines Dart.
//
// FreeMind/Freeplane betten keine Bilder ein: ein Bild ist ein Verweis
// (`<hook NAME="ExternalObject" URI="bild.png"/>`) auf eine Datei neben der
// Map. Das Format arbeitet nur mit Bytes; Nachbardateien liest und schreibt
// die App über [SidecarFiles] (`codec/sidecar_files.dart`, Desktop). Ohne
// sie (Android, Web) bleiben Bild-Verweise einer gelesenen Datei unverändert
// stehen, neue Bilder aus Areole gehen beim Speichern verloren und stehen auf
// der Verlustliste.

import '../../model/mind_map.dart';

export '../codec/sidecar_files.dart';

/// Paket einer gelesenen .mm (liegt in `MindMap.package`): Medienspeicher
/// plus die Verweise, die beim Lesen nicht geladen werden konnten.
class FreeplanePackage extends MemoryMedia {
  FreeplanePackage({Map<String, MediaItem>? items, Set<String>? unloadedImages})
      : unloadedImages = unloadedImages ?? {},
        super(items);

  /// Freeplane-IDs der Knoten, deren Bild beim Lesen nicht geladen wurde
  /// (keine Nachbardateien oder Datei fehlt). Ihr Verweis bleibt beim
  /// Schreiben unverändert stehen.
  final Set<String> unloadedImages;
}

/// Ein Bild-Verweis, wie er in der Datei stand (Quelle von `TopicImage`).
class FpImageRef {
  const FpImageRef(this.uri, this.size);
  final String uri;
  final String? size;
}
