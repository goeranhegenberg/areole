// Verknüpfte Maps (Referenz-Ansicht „Verknüpfte Maps"): Links an Zweigen,
// die auf andere `.mmap`-Dateien zeigen – auch auf einen Zweig darin
// (`andere.mmap#xpointer(/descendant-or-self::ap:Topic[@OId='…'])`).
// Öffnen geschieht in Areole (neuer Tab), mit Rücksprung zur Ausgangs-Map.

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../format/mmap/mmap_package.dart';
import '../../format/mmap/mmap_reader.dart';
import '../../model/mind_map.dart';
import '../content/link_target.dart';

/// Ein Link auf eine andere Map.
class MapLink {
  MapLink({
    required this.topicId,
    required this.topicText,
    required this.path,
    this.targetTopicId,
    this.level = 1,
    this.viaPath,
  });

  /// Zweig, der den Link trägt (in der Map, aus der er stammt).
  final String topicId;
  final String topicText;

  /// Absoluter Pfad der Ziel-Map.
  final String path;

  /// Zweig in der Ziel-Map, null = ganze Map.
  final String? targetTopicId;

  /// 1 = direkt verknüpft, 2 = über eine verknüpfte Map …
  final int level;

  /// Map, die den Link enthält (bei Ebene ≥ 2).
  final String? viaPath;

  bool get exists {
    if (path.contains('://')) return false;
    try {
      return File(path).existsSync();
    } on FileSystemException {
      return false;
    }
  }
  String get name => p.basenameWithoutExtension(path);

  Uint8List? _preview;
  bool _read = false;

  /// `Preview.png` der Ziel-Map (null = keine/unlesbar).
  Uint8List? get preview {
    if (_read) return _preview;
    _read = true;
    try {
      _preview = MmapPackage.decode(File(path).readAsBytesSync())
          .entry(MmapPackage.previewEntry)
          ?.bytes;
    } catch (_) {
      _preview = null;
    }
    return _preview;
  }
}

/// Teilt eine Link-URL in Dateipfad und Zweig-ID (`#xpointer…`/`#oid=…`).
(String, String?) splitMapUrl(String url) {
  final hash = url.indexOf('#');
  if (hash < 0) return (url, null);
  final file = url.substring(0, hash);
  final id = LinkTarget.topicIdOf(url.substring(hash));
  return (file, id);
}

/// Ist [url] ein Link auf eine .mmap-Datei?
bool isMapUrl(String url) {
  final (file, _) = splitMapUrl(url.trim());
  final ext = p.extension(file).toLowerCase();
  return !LinkTarget.isWeb(url) && (ext == '.mmap' || ext == '.mmat');
}

abstract final class LinkedMaps {
  /// Links in [map] auf andere Maps; Pfade relativ zu [mapPath] aufgelöst.
  static List<MapLink> direct(MindMap map, String? mapPath, {int level = 1}) {
    final out = <MapLink>[];
    for (final t in map.allTopics) {
      final url = t.hyperlink?.url;
      if (url == null || !isMapUrl(url)) continue;
      final (file, id) = splitMapUrl(url);
      out.add(MapLink(
        topicId: t.id,
        topicText: t.text,
        path: LinkTarget.resolvePath(file, mapPath: mapPath),
        targetTopicId: id,
        level: level,
        viaPath: level > 1 ? mapPath : null,
      ));
    }
    return out;
  }

  /// Links bis Ebene [depth] (verknüpfte Maps der verknüpften Maps …);
  /// jede Map nur einmal, höchstens [limit] Einträge.
  static List<MapLink> collect(
    MindMap map,
    String? mapPath, {
    int depth = 1,
    int limit = 60,
  }) {
    final seen = <String>{if (mapPath != null) p.normalize(mapPath).toLowerCase()};
    final out = <MapLink>[];
    var frontier = <(MindMap, String?)>[(map, mapPath)];
    for (var level = 1; level <= depth && frontier.isNotEmpty; level++) {
      final next = <(MindMap, String?)>[];
      for (final (m, path) in frontier) {
        for (final l in direct(m, path, level: level)) {
          final key = p.normalize(l.path).toLowerCase();
          if (!seen.add(key)) continue;
          out.add(l);
          if (out.length >= limit) return out;
          if (level < depth && l.exists) {
            try {
              next.add((MmapReader.read(File(l.path).readAsBytesSync()), l.path));
            } catch (_) {
              // Unlesbare Map: bleibt als Kachel stehen, nur ohne Unterebene.
            }
          }
        }
      }
      frontier = next;
    }
    return out;
  }
}
