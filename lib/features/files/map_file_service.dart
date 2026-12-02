// Datei-Dienst: verbindet die Format-Schicht (Registry `MapFormats`, MmapFile,
// FormatFile) mit den Hooks des Dokument-Controllers (MapFileHooks).
//
// Öffnen erkennt das Format am Inhalt. Pro geöffneter Datei hält der Dienst
// ein MmapFile (.mmap: Lock, Sicherung, atomar) bzw. ein FormatFile (alle
// anderen schreibbaren Formate: Sicherung, atomar) und merkt sich das Format –
// Strg+S schreibt in dasselbe Format zurück. Nur lesbare Formate (Vorlagen)
// öffnen als neue Map. Fremde Locks (Referenz) und Änderungen von außen zeigt
// die Shell als Banner an (`file_banners.dart`).

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../../format/formats.dart';
import '../../format/mmap/mmap_file.dart';
import '../../model/mind_map.dart';
import 'bin_images.dart';
import 'disk_sidecars.dart';
import 'format_file.dart';

/// Endungen, die der Öffnen-Dialog anbietet (ohne Punkt): alle lesbaren
/// Formate der Registry.
List<String> get kOpenExtensions => MapFormats.instance.readableExtensions;

/// Erzeugt die Vorschau (`Preview.png`) beim Speichern.
typedef PreviewRenderer = Future<Uint8List?> Function(MindMap map);

class MapFileService extends ChangeNotifier {
  MapFileService({this._config, PreviewRenderer? preview, this._formats})
    : _preview = preview ?? _defaultPreview;

  MmapFileConfig? _config;
  final PreviewRenderer _preview;
  final MapFormats? _formats;

  /// Registry der Formate (Standard: alle registrierten).
  MapFormats get formats => _formats ?? MapFormats.instance;

  /// Geöffnete .mmap-Dateien je normalisiertem Pfad.
  final Map<String, MmapFile> _files = {};

  /// Geöffnete Dateien anderer Formate je normalisiertem Pfad.
  final Map<String, FormatFile> _others = {};

  /// Erkanntes Format je normalisiertem Pfad (auch Android/Web).
  final Map<String, String> _formatIds = {};

  /// Dateien, die sich außerhalb von Areole geändert haben.
  final Set<String> _changedOutside = {};

  /// Weggeklickte Hinweise: Lock-Banner bzw. Änderungsstand der Datei.
  final Set<String> _lockDismissed = {};

  /// Hinweise beim Öffnen je Datei (`MapFormat.openNotes`) und weggeklickte.
  final Map<String, List<String>> _openNotes = {};
  final Set<String> _notesDismissed = {};

  /// „Areole-Zusatzdaten als Kommentar mitschreiben" je Dokument (gewählt im
  /// Format-Dialog von „Speichern unter"; Standard an).
  final Expando<bool> _textExtras = Expando('textExtras');
  final Map<String, DateTime> _changeIgnored = {};

  static Future<Uint8List?> _defaultPreview(MindMap map) =>
      renderPreviewPng(map);

  /// Schlüssel für Pfadvergleiche (Windows: ohne Groß/Klein; Web/Android: der
  /// Schein-Pfad bzw. die URI selbst).
  static String keyFor(String path) {
    if (kIsWeb || path.contains('://')) return path;
    final n = p.normalize(p.absolute(path));
    return Platform.isWindows ? n.toLowerCase() : n;
  }

  Future<MmapFileConfig> config() async =>
      _config ??= await MmapFileConfig.platformDefault();

  /// Setzt alle Hooks auf diesen Dienst.
  void install() {
    MapFileHooks.onOpenRequested = open;
    MapFileHooks.onSaveRequested = save;
    MapFileHooks.onCloseRequested = close;
    MapFileHooks.onPickSavePath = pickSavePath;
    MapFileHooks.openExtensions = kOpenExtensions;
    MapFileHooks.nativeExtensions = formats.writableExtensions;
    MapFileHooks.saveInPlace = canSaveInPlace;
    MapFileHooks.defaultSaveExtension = defaultSaveExtension;
  }

  // ------------------------------------------------------------ Abfragen

  /// Offene .mmap-Datei zu [path] oder null.
  MmapFile? fileFor(String? path) => path == null ? null : _files[keyFor(path)];

  /// Format der Datei [path]: erkannt beim Öffnen bzw. gewählt beim Speichern,
  /// sonst nach Endung. null = unbekannt.
  MapFormat? formatOf(String? path) {
    if (path == null) return null;
    final id = _formatIds[keyFor(path)];
    return (id == null ? null : formats.byId(id)) ?? formats.forFileName(path);
  }

  /// Merkt sich das Format von [path] (Unterklassen für Android/Web).
  @protected
  void rememberFormat(String path, MapFormat format) =>
      _formatIds[keyFor(path)] = format.id;

  /// Darf Strg+S die Datei [path] direkt in ihr Format zurückschreiben?
  bool canSaveInPlace(String path) {
    final f = formatOf(path);
    return f != null && f.canWrite && f.saveInPlace;
  }

  /// Endung beim ersten Speichern: bei schreibbarem Format dessen Endung,
  /// sonst das eigene Format (.areole).
  String defaultSaveExtension(MapDocument doc) {
    final f = formatOf(doc.path);
    if (doc.path != null && f != null && f.canWrite && f.saveInPlace) {
      return f.extensions.first;
    }
    return formats.native.extensions.first;
  }

  /// Gibt es auf dieser Plattform Dateien neben der Map (Freeplane-Bilder)?
  /// Desktop ja; Android und Web nein (Unterklassen).
  bool get supportsSidecars =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Nachbardateien für eine Map unter [path] (null = keine).
  SidecarFiles? sidecarsFor(String? path) {
    if (!supportsSidecars) return null;
    if (path != null && path.contains('://')) return null;
    return DiskSidecars(path ?? 'Neue Map');
  }

  /// Zusatzdaten-Schalter der Text-Formate für [doc] (Standard an).
  bool textExtrasFor(MapDocument doc) => _textExtras[doc] ?? true;

  void setTextExtras(MapDocument doc, bool value) => _textExtras[doc] = value;

  /// Schreib-Angaben, die die Verlustliste beeinflussen.
  MapWriteOptions lossOptionsFor(MapDocument doc, String? path) =>
      MapWriteOptions(
          sidecars: sidecarsFor(path), textExtras: textExtrasFor(doc));

  /// Was beim Speichern von [doc] nach [path] verloren ginge.
  List<FormatLoss> lossesFor(MapDocument doc, String path) {
    final f = (path == doc.path ? formatOf(path) : null) ??
        formats.writableFor(path);
    if (f == null) return const [];
    return f.losses(doc.map, options: lossOptionsFor(doc, path));
  }

  /// Hinweise beim Öffnen von [path] (was das Format erhält, aber nicht
  /// anzeigt) – leer, wenn keine oder weggeklickt.
  List<String> openNotesFor(String? path) {
    if (path == null) return const [];
    final key = keyFor(path);
    if (_notesDismissed.contains(key)) return const [];
    return _openNotes[key] ?? const [];
  }

  void dismissOpenNotes(String path) {
    _notesDismissed.add(keyFor(path));
    notifyListeners();
  }

  /// Merkt sich die Hinweise von [format] zur eben gelesenen [map].
  @protected
  void rememberOpenNotes(String path, MapFormat format, MindMap map) {
    final key = keyFor(path);
    _notesDismissed.remove(key);
    List<String> notes;
    try {
      notes = format.openNotes(map);
    } catch (_) {
      notes = const [];
    }
    if (notes.isEmpty) {
      _openNotes.remove(key);
    } else {
      _openNotes[key] = List.unmodifiable(notes);
    }
  }

  /// Fremder Lock (z. B. Referenzprogramm) beim Öffnen – null, wenn keiner oder
  /// der Hinweis weggeklickt wurde.
  MmapLockInfo? lockNotice(String? path) {
    if (path == null || _lockDismissed.contains(keyFor(path))) return null;
    return fileFor(path)?.lockInfo;
  }

  void dismissLock(String path) {
    _lockDismissed.add(keyFor(path));
    notifyListeners();
  }

  /// Wurde [path] außerhalb von Areole geändert (und nicht ignoriert)?
  bool changedOutside(String? path) =>
      path != null && _changedOutside.contains(keyFor(path));

  /// Wurde [path] seit dem Öffnen bzw. letzten Speichern außerhalb von
  /// Areole geändert (ohne dass der Nutzer die Änderung ignoriert hat)?
  /// Grundlage der Rückfrage vor Strg+S. Nur für Dateien im Dateisystem:
  /// Web-Schein-Pfade und URIs (Android-SAF) kennen kein `File` – dort
  /// liefert die Basis false, Unterklassen prüfen auf ihre Art.
  Future<bool> changedSinceOpen(String path) async {
    if (kIsWeb || path.contains('://')) return false;
    final key = keyFor(path);
    final check = _files[key]?.changedOnDisk ?? _others[key]?.changedOnDisk;
    if (check == null) return false;
    try {
      if (!await check()) return false;
      final ignored = _changeIgnored[key];
      if (ignored != null && await File(path).lastModified() == ignored) {
        return false;
      }
    } on FileSystemException {
      // Datei gelöscht/nicht lesbar: Speichern legt sie neu an – nachfragen.
    }
    return true;
  }

  /// Freier Name für „Als Kopie speichern" neben [path]:
  /// `Name (Kopie).mmap`, `Name (Kopie 2).mmap` …
  static String copyPathFor(String path) {
    final dir = p.dirname(path);
    final base = p.basenameWithoutExtension(path);
    final ext = p.extension(path);
    for (var i = 1;; i++) {
      final name = i == 1 ? '$base (Kopie)$ext' : '$base (Kopie $i)$ext';
      final candidate = p.join(dir, name);
      if (kIsWeb || !File(candidate).existsSync()) return candidate;
    }
  }

  /// Aktuelle Änderung von außen ignorieren (bis zur nächsten).
  Future<void> ignoreChange(String path) async {
    final key = keyFor(path);
    _changedOutside.remove(key);
    try {
      _changeIgnored[key] = await File(path).lastModified();
    } on FileSystemException {
      _changeIgnored[key] = DateTime.now();
    }
    notifyListeners();
  }

  /// Prüft alle offenen Dateien auf Änderungen von außen (beim Fokuswechsel).
  /// Liefert die Pfade, die neu als geändert gelten.
  Future<List<String>> checkDiskChanges() async {
    final fresh = <String>[];
    final open = <String, (String, Future<bool> Function())>{
      for (final e in _files.entries) e.key: (e.value.path, e.value.changedOnDisk),
      for (final e in _others.entries) e.key: (e.value.path, e.value.changedOnDisk),
    };
    for (final e in open.entries) {
      final key = e.key;
      final (path, check) = e.value;
      bool changed;
      try {
        changed = await check();
      } on FileSystemException {
        changed = false;
      }
      if (!changed) {
        _changedOutside.remove(key);
        continue;
      }
      final ignored = _changeIgnored[key];
      if (ignored != null) {
        try {
          final now = await File(path).lastModified();
          if (now == ignored) continue;
        } on FileSystemException {
          continue;
        }
      }
      if (_changedOutside.add(key)) fresh.add(path);
    }
    if (fresh.isNotEmpty) notifyListeners();
    return fresh;
  }

  // ------------------------------------------------------------ Hooks

  /// Öffnen-Hook: Format am Inhalt erkennen; .mmap mit Lock/Sicherung,
  /// andere schreibbare Formate mit Sicherung, nur lesbare als Import.
  Future<MindMap> open(String path) async {
    final bytes = await File(path).readAsBytes();
    final format = detectFormat(bytes, fileName: path);
    final key = keyFor(path);
    final title = p.basenameWithoutExtension(path);
    // Neu laden: alte Instanz schließen, damit ihr Lock verschwindet.
    await _files.remove(key)?.close();
    _others.remove(key);
    _formatIds[key] = format.id;
    final MindMap map;
    if (!format.saveInPlace) {
      map = FormatFile.readAt(path, format, bytes,
          title: title, sidecars: sidecarsFor(path));
    } else if (format.id == 'mmap') {
      final file = await MmapFile.open(path, config: await config());
      _files[key] = file;
      map = file.map;
    } else {
      final (file, m) = await FormatFile.open(path, format, bytes,
          config: await config(), title: title, sidecars: supportsSidecars);
      _others[key] = file;
      map = m;
    }
    _changedOutside.remove(key);
    _changeIgnored.remove(key);
    rememberOpenNotes(path, format, map);
    notifyListeners();
    try {
      await BinImageCache.preload(map);
    } catch (_) {
      // Bilder sind Beiwerk – die Map öffnet trotzdem.
    }
    return map;
  }

  /// Speichern-Hook: [path] = Ziel (gleich oder neu = „Speichern unter").
  /// Format: beim gleichen Pfad das der Datei, sonst nach Endung des Ziels.
  Future<void> save(MapDocument doc, String path) async {
    final key = keyFor(path);
    final oldKey = doc.path == null ? null : keyFor(doc.path!);
    final format = (oldKey == key ? formatOf(path) : null) ??
        formats.writableFor(path);
    if (format == null || !format.canWrite) {
      throw UnsupportedFormatException(
          'Speichern als „${p.extension(path)}" geht nicht. Möglich sind: '
          '${formats.writable.map((f) => f.label).join(', ')}.');
    }
    final preview = await _safePreview(doc.map);
    final currentMmap = oldKey == null ? null : _files[oldKey];
    final currentOther = oldKey == null ? null : _others[oldKey];
    if (format.id == 'mmap') {
      if (currentMmap != null && oldKey == key) {
        await currentMmap.save(doc.map, previewPng: preview);
      } else if (currentMmap != null) {
        await currentMmap.saveAs(path, doc.map, previewPng: preview);
        _files.remove(oldKey);
        await _files.remove(key)?.close();
        _files[key] = currentMmap;
      } else {
        await _files.remove(key)?.close();
        _files[key] = await MmapFile.create(
          path,
          doc.map,
          config: await config(),
          previewPng: preview,
        );
      }
      if (oldKey != key) _others.remove(oldKey);
      _others.remove(key);
    } else {
      final extras = textExtrasFor(doc);
      if (currentOther != null &&
          oldKey == key &&
          currentOther.format.id == format.id) {
        await currentOther.save(doc.map,
            previewPng: preview, textExtras: extras);
      } else {
        final file = await FormatFile.create(path, format, doc.map,
            config: await config(),
            previewPng: preview,
            sidecars: supportsSidecars,
            copyFrom: currentOther?.sidecars,
            textExtras: extras);
        _others.remove(oldKey);
        _others[key] = file;
      }
      // Von .mmap weg: deren Lock freigeben.
      if (currentMmap != null) {
        _files.remove(oldKey);
        await currentMmap.close();
      }
      await _files.remove(key)?.close();
    }
    _formatIds[key] = format.id;
    _changedOutside.remove(key);
    _changeIgnored.remove(key);
    notifyListeners();
  }

  /// Schließen-Hook: Lock freigeben.
  Future<void> close(MapDocument doc) async {
    final path = doc.path;
    if (path == null) return;
    final key = keyFor(path);
    final file = _files.remove(key);
    _others.remove(key);
    _changedOutside.remove(key);
    _lockDismissed.remove(key);
    _openNotes.remove(key);
    _notesDismissed.remove(key);
    _changeIgnored.remove(key);
    await file?.close();
    notifyListeners();
  }

  /// Alle Locks freigeben (Programmende).
  Future<void> closeAll() async {
    final files = _files.values.toList();
    _files.clear();
    _others.clear();
    for (final f in files) {
      await f.close();
    }
  }

  /// Bytes von [map] im Format der Endung von [name] (für Dialoge, die die
  /// Datei selbst schreiben, und Downloads).
  /// Ohne Nachbardateien: die schreibt erst [save] an den endgültigen Ort.
  Future<Uint8List> bytesFor(MindMap map, String name,
      {DateTime? now, String userName = 'Areole', bool textExtras = true}) async {
    final format = formats.writableFor(name);
    if (format == null) {
      throw UnsupportedFormatException('Speichern als „$name" geht nicht.');
    }
    return format.write(map,
        options: MapWriteOptions(
            previewPng: await _safePreview(map),
            userName: userName,
            now: now,
            textExtras: textExtras));
  }

  /// „Speichern unter": nativer Dialog. file_picker schreibt die Datei
  /// selbst – wir geben ihm gleich den echten Inhalt (im Format der Endung),
  /// damit am Ziel nie eine leere Datei liegt; danach speichert [save] noch
  /// einmal atomar mit Lock und Sicherung.
  Future<String?> pickSavePath(MapDocument doc, String suggestedName) async {
    var name = suggestedName.replaceAll(RegExp(r'[<>:/\\|?*"]'), '_');
    if (formats.writableFor(name) == null) {
      name = '$name.${formats.native.extensions.first}';
    }
    final ext = MapFileHooks.fileExtension(name);
    final bytes =
        await bytesFor(doc.map, name, textExtras: textExtrasFor(doc));
    final current = doc.path;
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Map speichern unter',
      fileName: name,
      bytes: bytes,
      initialDirectory:
          current == null || current.contains('://') ? null : p.dirname(current),
    );
    if (uri == null) return null;
    var path = uri.isScheme('file') ? uri.toFilePath() : uri.toString();
    if (formats.writableFor(path) == null) {
      path = '$path.$ext';
    }
    return path;
  }

  Future<Uint8List?> _safePreview(MindMap map) async {
    try {
      return await _preview(map);
    } catch (_) {
      // Ohne neue Vorschau bleibt die alte (bzw. der Platzhalter).
      return null;
    }
  }
}
