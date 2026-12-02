// Datei-Dienst für Android: Maps hinter content://-URIs (Storage Access
// Framework) öffnen und in dieselbe URI zurückspeichern.
//
// Unterschiede zum Desktop (`MapFileService`):
// - Kein Referenz-Lock: SAF kann keine Geschwisterdatei `~$<name>.~$lock`
//   anlegen (nur die gewählte Datei ist freigegeben). Lokale Kopien im
//   App-Speicher bekommen ebenfalls keinen Lock – dort öffnet sie niemand
//   anderes. Daher `MmapFileConfig.writeLock = false`.
// - Nicht atomar: Eine URI lässt sich nicht per „temp + rename" ersetzen.
//   Deshalb erst Sicherung der alten Fassung im App-Speicher
//   (`<appSupport>/backups`), dann überschreiben (Modus „wt") und zur
//   Kontrolle wieder lesen.
// - „Außerhalb geändert" über das Änderungsdatum des Anbieters (falls er eins
//   liefert), geprüft beim Zurückkehren in die App.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../../format/formats.dart';
import '../../format/mmap/mmap_file.dart';
import '../../model/mind_map.dart';
import '../files/bin_images.dart';
import '../files/map_file_service.dart';
import 'android_files.dart';
import 'saf_path.dart';

/// Geöffnete Datei hinter einer URI.
class _SafEntry {
  _SafEntry(this.path);
  SafPath path;

  /// Änderungsdatum nach dem letzten Öffnen/Speichern (null = unbekannt).
  DateTime? known;

  /// Weggeklickte Änderung von außen.
  DateTime? ignored;

  /// Bytes beim Öffnen bzw. letzten Speichern (für den Writer des Formats).
  Uint8List? original;
}

class AndroidMapFileService extends MapFileService {
  AndroidMapFileService({
    AndroidFiles? files,
    super.config,
    super.preview,
    Future<Directory> Function()? inboxDir,
  }) : files = files ?? AndroidFiles(),
       _androidConfig = config,
       _render = preview ?? _defaultPreview,
       _inboxDir = inboxDir ?? _defaultInbox;

  final AndroidFiles files;
  MmapFileConfig? _androidConfig;
  final PreviewRenderer _render;
  final Future<Directory> Function() _inboxDir;

  final Map<String, _SafEntry> _saf = {};
  final Set<String> _safChanged = {};

  static Future<Uint8List?> _defaultPreview(MindMap map) =>
      renderPreviewPng(map);

  static Future<Directory> _defaultInbox() async => Directory(
    p.join((await getApplicationDocumentsDirectory()).path, 'Eingang'),
  );

  /// Sicherungen im App-Speicher, ohne Lock-Dateien (siehe Kopf).
  @override
  Future<MmapFileConfig> config() async {
    final c = _androidConfig;
    if (c != null) return c;
    final support = await getApplicationSupportDirectory();
    return _androidConfig = MmapFileConfig(
      backupDir: Directory(p.join(support.path, 'backups')),
      userName: 'Areole',
      writeLock: false,
    );
  }

  /// SAF gibt keinen Zugriff auf Dateien neben der Map: Freeplane-Bilder
  /// stehen auf der Verlustliste.
  @override
  bool get supportsSidecars => false;

  /// Offene URIs (für das Aufräumen dauerhafter Berechtigungen).
  Iterable<String> get openUris => _saf.keys;

  // ------------------------------------------------------------ Öffnen

  @override
  Future<MindMap> open(String path) async {
    final saf = SafPath.tryParse(path);
    if (saf == null) return super.open(path);
    final bytes = await _read(saf);
    final format = detectFormat(bytes, fileName: saf.name);
    rememberFormat(path, format);
    final map = format.read(bytes, title: p.basenameWithoutExtension(saf.name));
    rememberOpenNotes(path, format, map);
    if (!format.saveInPlace) return map;
    final entry = _saf[saf.uri] = _SafEntry(saf)..original = bytes;
    _safChanged.remove(saf.uri);
    entry.known = await _modified(saf.uri);
    notifyListeners();
    try {
      await BinImageCache.preload(map);
    } catch (_) {
      // Bilder sind Beiwerk – die Map öffnet trotzdem.
    }
    return map;
  }

  Future<Uint8List> _read(SafPath saf) async {
    try {
      return await files.read(saf.uri);
    } on PlatformException catch (e) {
      throw FileSystemException(
        'Kein Zugriff mehr auf „${saf.name}" (${e.message}). Bitte die Datei '
        'über „Öffnen …" neu auswählen – Android gibt Freigaben mancher Apps '
        'nur vorübergehend.',
        saf.uri,
      );
    }
  }

  Future<DateTime?> _modified(String uri) async {
    try {
      return (await files.describe(uri)).modified;
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------ Speichern

  @override
  Future<void> save(MapDocument doc, String path) async {
    final target = SafPath.tryParse(path);
    if (target == null) return super.save(doc, path);
    final same =
        doc.path != null && SafPath.tryParse(doc.path)?.uri == target.uri;
    final format =
        (same ? formatOf(doc.path) : null) ?? formats.writableFor(target.name);
    if (format == null || !format.canWrite) {
      throw UnsupportedFormatException(
        'Speichern als „${target.name}" geht nicht. Möglich sind: '
        '${formats.writable.map((f) => f.label).join(', ')}.',
      );
    }
    final cfg = await config();
    final now = DateTime.now();
    final preview = await _safePreview(doc.map);
    final original = same ? _saf[target.uri]?.original : null;
    final bytes = format.write(
      doc.map,
      original: original,
      options: MapWriteOptions(
        previewPng: preview,
        userName: cfg.userName,
        userEmail: cfg.userEmail,
        now: now,
        textExtras: textExtrasFor(doc),
      ),
    );
    await _backup(target, cfg, now);
    await files.write(target.uri, bytes);
    // Kontrolle: Manche Anbieter kürzen beim Überschreiben nicht.
    final check = await files.read(target.uri);
    if (check.length != bytes.length) {
      throw FileSystemException(
        'Die Datei wurde nicht vollständig geschrieben (${check.length} statt '
        '${bytes.length} Bytes). Die vorige Fassung liegt als Sicherung in '
        'Areole; bitte „Speichern unter" an einen anderen Ort nutzen.',
        target.uri,
      );
    }
    format.adopt(doc.map, bytes);
    doc.map.metadata.modified = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );

    // Vorher lokale Datei („Speichern unter" einer Kopie): deren Eintrag lösen.
    final old = doc.path;
    if (old != null && !SafPath.isSaf(old)) await super.close(doc);
    final oldSaf = SafPath.tryParse(old);
    if (oldSaf != null && oldSaf.uri != target.uri) _saf.remove(oldSaf.uri);

    rememberFormat(target.path, format);
    final entry = _saf[target.uri] ??= _SafEntry(target);
    entry
      ..path = target
      ..original = bytes
      ..ignored = null
      ..known = await _modified(target.uri);
    _safChanged.remove(target.uri);
    notifyListeners();
  }

  /// Sicherung der bisherigen Fassung (leere neue Dateien überspringen).
  Future<void> _backup(SafPath target, MmapFileConfig cfg, DateTime now) async {
    Uint8List old;
    try {
      old = await files.read(target.uri);
    } catch (_) {
      return;
    }
    if (old.isEmpty) return;
    final dir = cfg.backupDir;
    await dir.create(recursive: true);
    final base = p.basenameWithoutExtension(target.name);
    final ext = p.extension(target.name);
    final tag = MmapFile.folderTag(target.uri);
    await File(p.join(dir.path, '$base.${MmapFile.backupStamp(now)}.$tag$ext'))
        .writeAsBytes(old);
    await MmapFile.pruneBackups(dir, base, ext, cfg.maxBackups, tag: tag);
  }

  Future<Uint8List?> _safePreview(MindMap map) async {
    try {
      return await _render(map);
    } catch (_) {
      return null;
    }
  }

  /// „Speichern unter": System-Dialog legt die Datei an (noch leer).
  @override
  Future<String?> pickSavePath(MapDocument doc, String suggestedName) async {
    var name = suggestedName.replaceAll(RegExp(r'[<>:/\\|?*"]'), '_');
    if (formats.writableFor(name) == null) {
      name = '$name.${formats.native.extensions.first}';
    }
    final ext = p.extension(name);
    final d = await files.pickSave(name);
    if (d == null) return null;
    var chosen = d.name ?? name;
    // Manche Anbieter hängen eigene Endungen an oder lassen sie weg.
    if (formats.writableFor(chosen) == null) chosen = '$chosen$ext';
    return SafPath(d.uri, chosen).path;
  }

  // ------------------------------------------------------------ Schließen

  @override
  Future<void> close(MapDocument doc) async {
    final saf = SafPath.tryParse(doc.path);
    if (saf == null) return super.close(doc);
    _saf.remove(saf.uri);
    _safChanged.remove(saf.uri);
    notifyListeners();
  }

  @override
  Future<void> closeAll() async {
    _saf.clear();
    _safChanged.clear();
    await super.closeAll();
  }

  // ------------------------------------------------------------ Änderungen von außen

  @override
  bool changedOutside(String? path) {
    final saf = SafPath.tryParse(path);
    if (saf == null) return super.changedOutside(path);
    return _safChanged.contains(saf.uri);
  }

  /// SAF: Änderungsdatum der URI statt `File.lastModified` (wie
  /// [checkDiskChanges]); ohne Datum vom Anbieter keine Rückfrage.
  @override
  Future<bool> changedSinceOpen(String path) async {
    final saf = SafPath.tryParse(path);
    if (saf == null) return super.changedSinceOpen(path);
    final e = _saf[saf.uri];
    final known = e?.known;
    if (e == null || known == null) return false;
    final now = await _modified(saf.uri);
    return now != null && now != known && now != e.ignored;
  }

  @override
  Future<void> ignoreChange(String path) async {
    final saf = SafPath.tryParse(path);
    if (saf == null) return super.ignoreChange(path);
    _safChanged.remove(saf.uri);
    _saf[saf.uri]?.ignored = await _modified(saf.uri) ?? DateTime.now();
    notifyListeners();
  }

  @override
  Future<List<String>> checkDiskChanges() async {
    final fresh = await super.checkDiskChanges();
    var changed = false;
    for (final e in _saf.values.toList()) {
      final now = await _modified(e.path.uri);
      if (now == null || e.known == null) continue;
      if (now == e.known) {
        changed |= _safChanged.remove(e.path.uri);
        continue;
      }
      if (e.ignored == now) continue;
      if (_safChanged.add(e.path.uri)) {
        fresh.add(e.path.path);
        changed = true;
      }
    }
    if (changed) notifyListeners();
    return fresh;
  }

  // ------------------------------------------------------------ Eingang

  /// Pfad für eine per Dialog, „Öffnen mit" oder Teilen gelieferte Datei.
  ///
  /// Beschreibbar → SAF-Adresse (zurückspeichern in dieselbe URI). Nur
  /// lesbar (typisch für Mail-/Messenger-Anhänge) → Kopie im App-Speicher
  /// (`Eingang/`); [readOnlyCopy] meldet das. Wirft [FormatException], wenn
  /// der Inhalt keine Map ist.
  Future<String> resolve(
    SafDocument d, {
    void Function(String name)? readOnlyCopy,
  }) async {
    final bytes = await files.read(d.uri);
    final name = fileNameFor(d, bytes);
    if (d.writable) return SafPath(d.uri, name).path;
    final dir = await _inboxDir();
    await dir.create(recursive: true);
    final target = await _uniqueCopy(dir, name, bytes);
    readOnlyCopy?.call(p.basename(target));
    return target;
  }

  /// Anzeigename mit passender Endung: Das Format wird am Inhalt erkannt;
  /// fehlt die Endung oder passt sie nicht (Messenger, Mail), bekommt der Name
  /// die des Formats (ZIP mit `Document.xml` → `.mmap`, `.areole` …).
  static String fileNameFor(SafDocument d, Uint8List bytes) {
    var name = (d.name ?? '').trim();
    if (name.isEmpty) name = SafPath.tryParse(d.uri)?.name ?? 'Map';
    final formats = MapFormats.instance;
    final format = formats.detect(bytes, fileName: name);
    if (format == null || !format.canRead) {
      final known = formats.forFileName(name);
      throw FormatException(
        known != null && known.canRead
            ? '„$name" ist keine gültige ${known.label}-Datei.'
            : '„$name" ist keine Mindmap, die Areole kennt – Areole öffnet '
                  '${formats.readable.map((f) => '.${f.extensions.first}').join(', ')}.',
      );
    }
    if (format.extensions.contains(MapFileHooks.fileExtension(name))) {
      return name;
    }
    // Falsche oder fremde Endung (z. B. „IMG.jpg") durch die des Formats
    // ersetzen.
    final base = p.extension(name).isEmpty ? name : p.basenameWithoutExtension(name);
    return '$base.${format.extensions.first}';
  }

  /// ZIP mit `Document.xml` (so beginnt jede .mmap).
  static bool looksLikeMmap(Uint8List bytes) {
    if (bytes.length < 30 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      return false;
    }
    const needle = 'Document.xml';
    final codes = needle.codeUnits;
    outer:
    for (var i = 0; i <= bytes.length - codes.length; i++) {
      for (var j = 0; j < codes.length; j++) {
        if (bytes[i + j] != codes[j]) continue outer;
      }
      return true;
    }
    return false;
  }

  /// Legt [bytes] als [name] in [dir] ab; gleicher Inhalt wird wiederverwendet,
  /// sonst „name (2).mmap" usw. – nie überschreiben.
  static Future<String> _uniqueCopy(
    Directory dir,
    String name,
    Uint8List bytes,
  ) async {
    final base = p.basenameWithoutExtension(name);
    final ext = p.extension(name);
    for (var i = 1; ; i++) {
      final candidate = p.join(dir.path, i == 1 ? name : '$base ($i)$ext');
      final f = File(candidate);
      if (!f.existsSync()) {
        await f.writeAsBytes(bytes, flush: true);
        return candidate;
      }
      if (listEquals(await f.readAsBytes(), bytes)) return candidate;
    }
  }
}
