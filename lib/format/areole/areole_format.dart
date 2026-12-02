// Areoles eigenes Dateiformat `.areole` – offen, dokumentiert, verlustfrei für
// alle Funktionen von Areole. Spezifikation: `docs/format/areole_format.md`.
//
// Aufbau (ZIP):
//   mimetype      erster Eintrag, unkomprimiert: application/vnd.intsode.areole+zip
//   areole.json   Format-Version + vollständiges Map-Modell (sortierte Schlüssel)
//   meta.json     optional, abgeleitet: Titel, Zahl der Zweige, Änderungsdatum
//   preview.png   optional: Vorschaubild
//   media/<id>.<ext>  Bilder und Anhänge (Verzeichnis in areole.json „media")
//   icons/<n>.<ext>   Bilder eigener Symbole (Verzeichnis „map.customIcons")
// Unbekannte ZIP-Einträge und JSON-Schlüssel bleiben beim Speichern erhalten.
// Reines Dart.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import '../mmap/mmap_package.dart';
import 'areole_json.dart';

export 'areole_json.dart' show areoleFormatId, areoleFormatVersion;

/// MIME-Typ von .areole (Inhalt des Eintrags `mimetype`).
const areoleMimeType = 'application/vnd.intsode.areole+zip';

/// Endung von .areole (ohne Punkt).
const areoleExtension = 'areole';

/// Paketdaten einer gelesenen .areole (liegt in `MindMap.package`) und
/// zugleich ihr Medienspeicher.
class AreolePackage extends MemoryMedia {
  AreolePackage({
    Map<String, MediaItem>? items,
    Map<String, Uint8List>? extraEntries,
    this.preview,
    Set<String>? unreferencedAtRead,
  })  : extraEntries = extraEntries ?? {},
        unreferencedAtRead = unreferencedAtRead ?? {},
        super(items);

  /// ZIP-Einträge, die diese Version nicht kennt (werden mitgeschrieben).
  final Map<String, Uint8List> extraEntries;

  /// Vorschau der Datei (bleibt, wenn beim Speichern keine neue kommt).
  Uint8List? preview;

  /// Medien, auf die beim Lesen kein bekanntes Feld verwies – sie gehören zu
  /// unbekannten Daten und bleiben erhalten.
  final Set<String> unreferencedAtRead;
}

/// Version aus `"1.0"` → (major, minor); null bei Unsinn.
({int major, int minor})? parseAreoleVersion(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^(\d+)\.(\d+)$').firstMatch(v.trim());
  if (m == null) return null;
  return (major: int.parse(m.group(1)!), minor: int.parse(m.group(2)!));
}

class AreoleFormat extends MapFormat {
  const AreoleFormat();

  @override
  String get id => areoleFormatId;

  @override
  String get name => 'Areole';

  @override
  List<String> get extensions => const [areoleExtension];

  @override
  List<String> get mimeTypes => const [areoleMimeType];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  @override
  Set<MapFeature> get writableFeatures => MapFeature.all;

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    if (!info.isZip) return SniffScore.none;
    final names = info.zipNames;
    if (names.contains('areole.json')) return SniffScore.certain;
    if (names.contains('mimetype') &&
        info.zipText('mimetype')?.trim() == areoleMimeType) {
      return SniffScore.certain;
    }
    return SniffScore.none;
  }

  // ------------------------------------------------------------ Lesen

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object catch (e) {
      throw FormatException('Die Datei ist kein gültiges .areole-Archiv ($e).');
    }
    final entries = <String, Uint8List>{
      for (final f in archive.files)
        if (f.isFile) f.name: f.readBytes() ?? Uint8List(0),
    };
    final jsonBytes = entries['areole.json'];
    if (jsonBytes == null) {
      throw const FormatException(
          'In der Datei fehlt areole.json – ist das wirklich eine .areole-Map?');
    }
    final Object? doc;
    try {
      doc = jsonDecode(decodeText(jsonBytes));
    } on FormatException catch (e) {
      throw FormatException('areole.json ist kein gültiges JSON: ${e.message}');
    }
    if (doc is! Map) {
      throw const FormatException('areole.json enthält kein JSON-Objekt.');
    }
    final version = parseAreoleVersion(doc['version']);
    if (doc['format'] != areoleFormatId || version == null) {
      throw const FormatException(
          'areole.json hat keine gültige Kennung („format": "areole", '
          '„version": "1.0").');
    }
    if (version.major > areoleFormatVersion.major) {
      throw FormatException(
          'Die Map stammt aus einer neueren Areole-Version (Format '
          '${doc['version']}). Bitte Areole aktualisieren – diese Version liest '
          'Format ${areoleFormatVersion.major}.x.');
    }
    final mapJson = doc['map'];
    if (mapJson is! Map) {
      throw const FormatException('areole.json enthält keine Map („map").');
    }
    final map = mapFromJson(
      {for (final e in mapJson.entries) '${e.key}': e.value},
      fallbackTitle: title,
    )..source = ForeignSource(areoleFormatId, doc);

    // Medien.
    final media = doc['media'] is Map ? doc['media'] as Map : const {};
    final pkg = AreolePackage(preview: entries['preview.png']);
    final known = <String>{'mimetype', 'areole.json', 'meta.json', 'preview.png'};
    // Eigene Symbole: Signatur → Bilddatei im ZIP.
    final icons = mapJson['customIcons'];
    if (icons is Map) {
      for (final e in icons.entries) {
        final info = e.value is Map ? e.value as Map : const {};
        final path = info['path'];
        if (path is! String) continue;
        known.add(path);
        final data = entries[path];
        if (data != null) map.customIcons['${e.key}'] = data;
      }
    }
    for (final e in media.entries) {
      final id = '${e.key}';
      final info = e.value is Map ? e.value as Map : const {};
      final path = info['path'] is String ? info['path'] as String : null;
      final data = path == null ? null : entries[path];
      if (path != null) known.add(path);
      if (data == null || !isSafeMediaId(id)) continue;
      pkg.items[id] = MediaItem(
        data,
        mimeType: info['type'] is String ? info['type'] as String : null,
        name: info['name'] is String ? info['name'] as String : null,
      );
    }
    for (final e in entries.entries) {
      if (!known.contains(e.key)) pkg.extraEntries[e.key] = e.value;
    }
    final referenced = map.referencedMediaIds;
    pkg.unreferencedAtRead
        .addAll(pkg.items.keys.where((id) => !referenced.contains(id)));
    map.package = pkg;
    return map;
  }

  // ------------------------------------------------------------ Schreiben

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) {
    final now = options.now;
    final doc = encodeDocument(map, options: options);
    final json = utf8.encode(encodeSortedJson(doc.json));

    final archive = Archive();
    final time = _zipTime(now ?? map.metadata.modified);
    void add(String name, List<int> data, {bool store = false}) {
      final f = ArchiveFile.bytes(name, Uint8List.fromList(data))
        ..lastModTime = time
        ..compression = store ? CompressionType.none : CompressionType.deflate;
      archive.add(f);
    }

    add('mimetype', ascii.encode(areoleMimeType), store: true);
    add('areole.json', json);
    add('meta.json', utf8.encode(encodeSortedJson(_meta(map, doc.version, now))));
    final preview = options.previewPng ?? _previewOf(map);
    if (preview != null) add('preview.png', preview, store: true);
    for (final m in doc.media) {
      add(m.path, m.bytes, store: _isCompressed(m.mime));
    }
    final pkg = map.package;
    if (pkg is AreolePackage) {
      final extra = pkg.extraEntries.keys.toList()..sort();
      for (final name in extra) {
        if (archive.find(name) == null) add(name, pkg.extraEntries[name]!);
      }
    }
    return ZipEncoder().encodeBytes(archive, level: 6);
  }

  /// `areole.json` als Objekt samt Medien, die ins ZIP gehören.
  static ({
    Map<String, Object?> json,
    String version,
    List<({String id, String path, String mime, Uint8List bytes})> media,
  }) encodeDocument(MindMap map,
      {MapWriteOptions options = const MapWriteOptions()}) {
    final raw = sourceOf(map.source, areoleFormatId);
    final fileVersion = raw is Map ? parseAreoleVersion(raw['version']) : null;
    // Gleiche Hauptversion, höhere Unterversion: unbekannte Felder bleiben
    // erhalten, also auch die Versionsangabe.
    final minor = fileVersion != null &&
            fileVersion.major == areoleFormatVersion.major &&
            fileVersion.minor > areoleFormatVersion.minor
        ? fileVersion.minor
        : areoleFormatVersion.minor;
    final version = '${areoleFormatVersion.major}.$minor';

    final mapJson = mapToJson(map);
    final icons = _customIcons(map);
    if (icons.isNotEmpty) {
      mapJson['customIcons'] = {
        for (final i in icons) i.id: {'path': i.path, 'type': i.mime},
      };
    }
    final now = options.now;
    if (now != null) {
      final md = (mapJson['metadata'] as Map<String, Object?>?) ?? {};
      md['modified'] = dateToJson(_seconds(now));
      mapJson['metadata'] = md;
    }

    final store = map.media;
    final pkg = map.package;
    final ids = <String>{
      ...map.referencedMediaIds,
      if (pkg is AreolePackage) ...pkg.unreferencedAtRead,
    }.toList()
      ..sort();
    final mediaJson = <String, Object?>{};
    final media = <({String id, String path, String mime, Uint8List bytes})>[];
    for (final id in ids) {
      final bytes = store?.read(id);
      if (bytes == null || !isSafeMediaId(id)) continue;
      final mime = store!.mimeTypeOf(id) ?? sniffMediaType(bytes);
      final path = 'media/$id.${extensionForMediaType(mime)}';
      final name = store is MemoryMedia ? store.items[id]?.name : null;
      mediaJson[id] = {
        'path': path,
        'type': mime,
        if (name != null && name.isNotEmpty) 'name': name,
      };
      media.add((id: id, path: path, mime: mime, bytes: bytes));
    }

    media.addAll(icons);
    final fresh = <String, Object?>{
      'format': areoleFormatId,
      'version': version,
      'generator': options.generator ?? 'Areole',
      'map': mapJson,
      if (mediaJson.isNotEmpty) 'media': mediaJson,
    };
    return (
      json: mergeUnknown(fresh, raw, documentSpec),
      version: version,
      media: media,
    );
  }

  /// Bilder der eigenen Symbole als ZIP-Einträge `icons/<n>.<endung>`, nach
  /// Signatur sortiert (gleiche Map, gleiche Datei). `id` = Signatur.
  static List<({String id, String path, String mime, Uint8List bytes})>
      _customIcons(MindMap map) {
    final sigs = map.customIcons.keys.toList()..sort();
    return [
      for (var i = 0; i < sigs.length; i++)
        if (Uint8List.fromList(map.customIcons[sigs[i]]!) case final bytes)
          if (sniffMediaType(bytes) case final mime)
            (
              id: sigs[i],
              path: 'icons/${i + 1}.${extensionForMediaType(mime)}',
              mime: mime,
              bytes: bytes,
            ),
    ];
  }

  /// `areole.json` als Text (für Tests, Diffs und Werkzeuge).
  static String encodeJson(MindMap map,
          {MapWriteOptions options = const MapWriteOptions()}) =>
      encodeSortedJson(encodeDocument(map, options: options).json);

  static Map<String, Object?> _meta(MindMap map, String version, DateTime? now) {
    final modified = now ?? map.metadata.modified;
    return {
      'format': areoleFormatId,
      'version': version,
      'title': (map.metadata.title?.isNotEmpty ?? false)
          ? map.metadata.title
          : map.root.text,
      'topics': map.allTopicsDeep.length,
      if (modified != null) 'modified': dateToJson(_seconds(modified)),
    };
  }

  static Uint8List? _previewOf(MindMap map) {
    final pkg = map.package;
    if (pkg is AreolePackage) return pkg.preview;
    if (pkg is MmapPackage) return pkg.entry(MmapPackage.previewEntry)?.bytes;
    return null;
  }

  static bool _isCompressed(String mime) =>
      mime == 'image/png' ||
      mime == 'image/jpeg' ||
      mime == 'image/gif' ||
      mime == 'image/webp' ||
      mime == 'application/zip';

  static DateTime _seconds(DateTime d) => d.isUtc
      ? DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second)
      : DateTime(d.year, d.month, d.day, d.hour, d.minute, d.second);

  /// ZIP-Zeit (Sekunden, vom Encoder als Ortszeit gedeutet); ohne Datum der
  /// 01.01.2000, damit gleiche Maps gleiche Bytes ergeben.
  static int _zipTime(DateTime? d) {
    final t = d ?? DateTime(2000);
    return DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second)
            .millisecondsSinceEpoch ~/
        1000;
  }
}
