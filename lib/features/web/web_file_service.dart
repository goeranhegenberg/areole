// Datei-Dienst für die Web-App: Maps als Bytes statt Pfade.
//
// Unterschiede zum Desktop (`MapFileService`):
// - Öffnen = Dateiauswahl des Browsers, Drag & Drop oder Start der
//   installierten Web-App mit einer Datei; die Bytes liegen in [BrowserFiles]
//   unter `browser://<nr>/<Name>` (siehe browser_files.dart). Das Format
//   erkennt die Registry am Inhalt.
// - Speichern: In Chromium mit File System Access echt in die gewählte Datei
//   zurück (Handle aus „Öffnen …" bzw. „Speichern unter …"), sonst als Download
//   (der Browser legt die Datei in den Download-Ordner bzw. fragt nach dem
//   Ort). Die Bytes bleiben im Speicher, damit „Speichern" und „Zuletzt
//   geöffnet" in derselben Sitzung weiter funktionieren.
// - Keine Locks, keine Sicherungen, keine Prüfung auf Änderungen von außen.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../../format/browser_files.dart';
import '../../format/formats.dart';
import '../../model/mind_map.dart';
import '../files/bin_images.dart';
import '../files/map_file_service.dart';
import 'browser_bridge.dart' as bridge;

/// Gibt [bytes] als Datei [name] an den Browser (Download).
typedef BytesDownload = Future<void> Function(
  String name,
  Uint8List bytes,
  String mimeType,
);

/// Lässt eine Datei auswählen: (Name, Bytes) oder null bei Abbruch.
typedef BytesPick = Future<(String, Uint8List)?> Function(
  List<String> extensions,
);

/// Zugriff auf echte Dateien im Browser (File System Access, Chromium).
/// Tests setzen eine Nachbildung ein; ohne API ist [available] false.
class WebFileAccess {
  const WebFileAccess({
    required this.available,
    required this.pickOpen,
    required this.pickSave,
    required this.write,
  });

  /// Die API des Browsers (falls vorhanden).
  factory WebFileAccess.browser() => WebFileAccess(
        available: bridge.canUseFileSystemAccess,
        pickOpen: bridge.pickFileWithHandle,
        pickSave: (name, {required description, required mimeType, required extensions}) =>
            bridge.pickSaveHandle(name,
                description: description, mimeType: mimeType, extensions: extensions),
        write: bridge.writeToHandle,
      );

  /// Ohne File System Access (Firefox, Safari, Tests): nur Downloads.
  static const none = WebFileAccess(
    available: false,
    pickOpen: _noOpen,
    pickSave: _noSave,
    write: _noWrite,
  );

  final bool available;
  final Future<bridge.HandleFile?> Function(Map<String, List<String>> accept,
      {String description}) pickOpen;
  final Future<({String name, Object handle})?> Function(String suggestedName,
      {required String description,
      required String mimeType,
      required List<String> extensions}) pickSave;
  final Future<void> Function(Object handle, Uint8List bytes) write;

  static Future<bridge.HandleFile?> _noOpen(Map<String, List<String>> accept,
          {String description = ''}) async =>
      null;
  static Future<({String name, Object handle})?> _noSave(String suggestedName,
          {required String description,
          required String mimeType,
          required List<String> extensions}) async =>
      null;
  static Future<void> _noWrite(Object handle, Uint8List bytes) async {}
}

class WebMapFileService extends MapFileService {
  WebMapFileService({
    BrowserFiles? files,
    BytesDownload? download,
    BytesPick? pick,
    WebFileAccess? access,
    super.preview,
  }) : files = files ?? BrowserFiles.instance,
       _download = download ?? downloadWithBrowser,
       _pick = pick ?? pickWithBrowser,
       access = access ??
           (download == null && pick == null
               ? WebFileAccess.browser()
               : WebFileAccess.none),
       _render = preview ?? _defaultPreview;

  final BrowserFiles files;
  final BytesDownload _download;
  final BytesPick _pick;

  /// File System Access (Chromium) – sonst Download.
  final WebFileAccess access;
  final PreviewRenderer _render;

  /// Schreib-Handles je Schein-Pfad (nur mit File System Access).
  final Map<String, Object> _handles = {};

  static Future<Uint8List?> _defaultPreview(MindMap map) =>
      renderPreviewPng(map);

  /// Standard-Download über file_picker (Web: Blob + `<a download>`).
  static Future<void> downloadWithBrowser(
    String name,
    Uint8List bytes,
    String mimeType,
  ) async {
    await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: mimeType);
  }

  /// Standard-Auswahl über file_picker (Web: `<input type=file>`).
  static Future<(String, Uint8List)?> pickWithBrowser(
    List<String> extensions,
  ) async {
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'Map öffnen',
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (picked.isEmpty) return null;
    final f = picked.first;
    return (f.name, await f.readAsBytes());
  }

  @override
  void install() {
    super.install();
    MapFileHooks.onPickOpenPath = pickOpenPath;
  }

  /// Schreibt Strg+S in die Datei selbst zurück (statt Download)?
  bool writesBack(String path) => _handles.containsKey(path);

  /// „Öffnen …": Datei wählen, in den Speicher legen, Schein-Pfad liefern.
  /// Mit File System Access bleibt das Schreib-Handle erhalten.
  Future<String?> pickOpenPath({String? initialDirectory}) async {
    if (access.available) {
      final f = await access.pickOpen(
          {'application/octet-stream': [for (final e in MapFileHooks.openExtensions) '.$e']});
      if (f == null) return null;
      return addFile(f.name, f.bytes, handle: f.handle);
    }
    final r = await _pick(MapFileHooks.openExtensions);
    if (r == null) return null;
    return files.add(r.$1, r.$2);
  }

  /// Legt eine gezogene/übergebene Datei ab und liefert ihren Pfad;
  /// [handle] = Schreib-Zugriff auf die echte Datei (File System Access).
  String addFile(String name, Uint8List bytes, {Object? handle}) {
    final path = files.add(name, bytes);
    if (handle != null) _handles[path] = handle;
    return path;
  }

  /// Der Browser gibt keinen Zugriff auf Dateien neben der Map:
  /// Freeplane-Bilder stehen auf der Verlustliste.
  @override
  bool get supportsSidecars => false;

  // ------------------------------------------------------------ Öffnen

  @override
  Future<MindMap> open(String path) async {
    if (!BrowserFiles.isBrowserPath(path)) {
      throw UnsupportedError(
        'Im Browser lassen sich nur ausgewählte oder hereingezogene Dateien '
        'öffnen.',
      );
    }
    final bytes = files.read(path);
    final name = BrowserFiles.nameOf(path);
    final format = detectFormat(bytes, fileName: name);
    rememberFormat(path, format);
    final map = format.read(bytes, title: p.basenameWithoutExtension(name));
    rememberOpenNotes(path, format, map);
    try {
      await BinImageCache.preload(map);
    } catch (_) {
      // Bilder sind Beiwerk – die Map öffnet trotzdem.
    }
    return map;
  }

  // ------------------------------------------------------------ Speichern

  @override
  Future<void> save(MapDocument doc, String path) async {
    final target = BrowserFiles.isBrowserPath(path)
        ? path
        : files.newPath(p.basename(path));
    final name = BrowserFiles.nameOf(target);
    final format = (target == doc.path ? formatOf(target) : null) ??
        formats.writableFor(name);
    if (format == null || !format.canWrite) {
      throw UnsupportedFormatException('Speichern als „$name" geht nicht.');
    }
    final now = DateTime.now();
    Uint8List? preview;
    try {
      preview = await _render(doc.map);
    } catch (_) {
      preview = null; // alte Vorschau bleibt
    }
    final original = files.contains(target) ? files.read(target) : null;
    final bytes = format.write(
      doc.map,
      original: original == null || original.isEmpty ? null : original,
      options: MapWriteOptions(
          previewPng: preview,
          userName: 'Areole',
          now: now,
          textExtras: textExtrasFor(doc)),
    );
    // Geschriebene Quellen übernehmen, damit neue Zweige ihre IDs behalten
    // und das nächste Speichern gleich bleibt.
    format.adopt(doc.map, bytes);
    doc.map.metadata.modified = DateTime(
        now.year, now.month, now.day, now.hour, now.minute, now.second);
    files.write(target, bytes);
    rememberFormat(target, format);
    final handle = _handles[target];
    if (handle != null) {
      await access.write(handle, bytes);
    } else {
      await _download(name, bytes, mimeTypeForName(name));
    }
    notifyListeners();
  }

  /// „Speichern unter": Mit File System Access fragt der Browser nach Ort und
  /// Namen (danach schreibt Strg+S dorthin zurück); sonst neuer Schein-Pfad
  /// mit dem vorgeschlagenen Namen – Ort und endgültigen Namen bestimmt der
  /// Browser beim Download.
  @override
  Future<String?> pickSavePath(MapDocument doc, String suggestedName) async {
    var name = BrowserFiles.cleanName(suggestedName);
    if (formats.writableFor(name) == null) {
      name = '$name.${formats.native.extensions.first}';
    }
    if (access.available) {
      final format = formats.writableFor(name)!;
      final chosen = await access.pickSave(
        name,
        description: format.label,
        mimeType: format.mimeTypes.first,
        extensions: [for (final e in format.extensions) '.$e'],
      );
      if (chosen == null) return null;
      final path = files.newPath(BrowserFiles.cleanName(chosen.name));
      _handles[path] = chosen.handle;
      return path;
    }
    return files.newPath(name);
  }

  @override
  Future<void> close(MapDocument doc) async {
    // Bytes bleiben für „Zuletzt geöffnet" in dieser Sitzung.
    notifyListeners();
  }

  @override
  Future<void> closeAll() async {}

  @override
  Future<List<String>> checkDiskChanges() async => const [];

  /// Im Browser ändert niemand die Datei von außen (Bytes im Speicher bzw.
  /// File-System-Access-Handle) – keine Rückfrage vor dem Speichern.
  @override
  Future<bool> changedSinceOpen(String path) async => false;

  @override
  Future<void> ignoreChange(String path) async {}
}
