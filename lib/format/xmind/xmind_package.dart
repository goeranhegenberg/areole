// Paketdaten einer gelesenen .xmind-Datei (liegt in `MindMap.package`) und
// zugleich ihr Medienspeicher. Reines Dart.
//
// Medien-IDs sind die Dateinamen unter `resources/` ohne Endung (XMind benennt
// Ressourcen nach ihrem SHA-256, `9afc…ee6.jpeg` → ID `9afc…ee6`). Neue Medien
// (GUIDs) landen als `resources/<GUID>.<endung>` – so bleiben IDs beim
// Speichern stabil und `adopt` passt ohne Umbenennen.

import 'dart:typed_data';

import '../../model/mind_map.dart';

class XmindPackage extends MemoryMedia {
  XmindPackage({
    Map<String, Uint8List>? entries,
    this.metadata,
    this.manifest,
    List<Object?>? sheets,
    this.legacy = false,
    Map<String, String>? resourcePaths,
  })  : entries = entries ?? {},
        sheets = sheets ?? [],
        resourcePaths = resourcePaths ?? {};

  /// Alle ZIP-Einträge der Datei beim Lesen (unbekannte werden mitgeschrieben).
  final Map<String, Uint8List> entries;

  /// `metadata.json` (Datenstruktur-Version, Erzeuger …), null = fehlte.
  Map<String, Object?>? metadata;

  /// `manifest.json`, null = fehlte.
  Map<String, Object?>? manifest;

  /// Alle Blätter aus `content.json` (roh). Bearbeitet wird Blatt 1, die
  /// übrigen werden unverändert zurückgeschrieben.
  final List<Object?> sheets;

  /// Aus dem alten XMind-8-Format (`content.xml`) gelesen – geschrieben wird
  /// dann das neue Format.
  final bool legacy;

  /// Medien-ID → Pfad im ZIP (`resources/9afc….jpeg`).
  final Map<String, String> resourcePaths;

  /// Angaben aus `meta.xml` alter XMind-8-Dateien (`author`, `created`).
  final Map<String, String> legacyMeta = {};

  /// Hinweise beim Öffnen („2 weitere Blätter bleiben erhalten" …).
  final List<String> openNotes = [];

  /// Datenstruktur-Version der Datei (`2`, `3`; null = XMind Zen ohne
  /// Angabe bzw. XMind 8).
  String? get dataStructureVersion {
    final v = metadata?['dataStructureVersion'];
    return v == null ? null : '$v';
  }

  /// Anzahl der Blätter, die Areole nicht anzeigt.
  int get hiddenSheets => sheets.length > 1 ? sheets.length - 1 : 0;
}

/// Ressourcen unter `resources/` als Medien registrieren: ID = Dateiname
/// ohne Endung (bei Doppelten der ganze Name).
void registerResources(XmindPackage pkg, Map<String, Uint8List> entries,
    {String folder = 'resources/'}) {
  final used = <String>{};
  for (final e in entries.entries) {
    final path = e.key;
    if (!path.startsWith(folder) || path.length == folder.length) continue;
    final file = path.substring(folder.length);
    if (file.contains('/')) continue;
    final dot = file.lastIndexOf('.');
    var id = dot > 0 ? file.substring(0, dot) : file;
    if (!isSafeMediaId(id) || used.contains(id)) id = file;
    if (!isSafeMediaId(id) || used.contains(id)) id = newMediaId();
    used.add(id);
    pkg.resourcePaths[id] = path;
    pkg.items[id] = MediaItem(e.value, mimeType: _mimeOf(file, e.value), name: file);
  }
}

String _mimeOf(String file, Uint8List bytes) {
  final sniffed = sniffMediaType(bytes);
  if (sniffed != 'application/octet-stream') return sniffed;
  final ext = file.contains('.') ? file.split('.').last.toLowerCase() : '';
  return switch (ext) {
    'svg' => 'image/svg+xml',
    'txt' => 'text/plain',
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'jpeg' || 'jpg' => 'image/jpeg',
    _ => sniffed,
  };
}
