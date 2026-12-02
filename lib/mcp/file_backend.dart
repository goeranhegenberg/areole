// Backend des Konsolen-Modus (`areole-mcp`, `areole --mcp`): arbeitet direkt
// auf Dateien, ohne Fenster. Reines Dart (kein Flutter, kein path_provider).
//
// Schutz der Dateien:
// - Sperrdatei `~$<datei>.~$lock` (Format der Referenz, auch von der App
//   geschrieben): liegt eine fremde Sperre, ist die Map nur lesbar – die
//   Datei ist vermutlich in Areole oder einem anderen Programm offen. Dort
//   arbeitet die KI besser über den eingebauten Server (HTTP).
// - Eigene Sperre ab der ersten Änderung bis zum Speichern bzw. Beenden.
// - Vor dem Speichern: Datei außerhalb geändert? → Abbruch mit Hinweis.
// - Speichern atomar (Temp-Datei + Umbenennen), vorher Sicherung in
//   `<App-Daten>/backups` (wie die App, höchstens 20 je Datei).

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../format/markdown/ai_markdown.dart';
import '../format/markdown/markdown_export.dart';
import '../format/markdown/markdown_import.dart';
import '../format/mmap/format_ids.dart';
import '../format/mmap/mmap_reader.dart';
import '../format/mmap/mmap_template.dart';
import '../format/mmap/mmap_writer.dart';
import '../format/opml/opml_format.dart';
import '../format/text/indented_text.dart';
import '../model/mind_map.dart';
import 'map_backend.dart';
import 'mcp_protocol.dart';

class _FileMap {
  _FileMap(this.id, this.map, this.path);
  final String id;
  MindMap map;
  String? path;
  String? title;
  bool dirty = false;

  /// Fremde Sperre beim Öffnen (null = keine).
  String? foreignLock;
  bool ignoreLock = false;
  String? ownLock;
  DateTime? knownModified;
}

class FileMapBackend implements MapBackend {
  FileMapBackend({String? dataDir, String? userName})
      : dataDir = dataDir ?? defaultDataDir(),
        userName = userName ??
            Platform.environment['USERNAME'] ??
            Platform.environment['USER'] ??
            'Areole';

  /// App-Datenordner (Sicherungen, „Zuletzt geöffnet" der App).
  final String dataDir;
  final String userName;
  final _maps = <_FileMap>[];
  var _next = 1;

  /// Gleicher Ordner wie `getApplicationSupportDirectory()` der App.
  static String defaultDataDir() {
    final env = Platform.environment;
    if (Platform.isWindows) {
      return p.join(env['APPDATA'] ?? p.join(env['USERPROFILE'] ?? '.', 'AppData', 'Roaming'),
          'INTSODE', 'Areole Mindmap');
    }
    if (Platform.isMacOS) {
      return p.join(env['HOME'] ?? '.', 'Library', 'Application Support', 'com.intsode.areole');
    }
    final xdg = env['XDG_DATA_HOME'];
    return p.join(xdg ?? p.join(env['HOME'] ?? '.', '.local', 'share'), 'com.intsode.areole');
  }

  _FileMap _get(String id) => _maps.firstWhere((m) => m.id == id,
      orElse: () => throw McpToolError('Map „$id" ist nicht (mehr) offen. Nächster '
          'Schritt: list_maps bzw. open_map(path).'));

  McpMapInfo _info(_FileMap m) => McpMapInfo(
        id: m.id,
        title: m.title ?? m.map.root.text,
        path: m.path,
        dirty: m.dirty,
        topics: m.map.allTopics.length,
        active: _maps.length == 1,
        lockNote: m.foreignLock != null && !m.ignoreLock
            ? 'nur lesen – ${m.foreignLock}'
            : null,
      );

  @override
  List<McpMapInfo> listMaps() => [for (final m in _maps) _info(m)];

  @override
  Future<List<String>> recentFiles() async {
    // „Zuletzt geöffnet" der App (shared_preferences), soweit lesbar.
    for (final name in ['shared_preferences.json']) {
      final f = File(p.join(dataDir, name));
      try {
        if (!await f.exists()) continue;
        final json = jsonDecode(await f.readAsString());
        final list = json is Map ? json['flutter.areole.recentFiles'] : null;
        if (list is List) {
          return [for (final e in list) if (e is String && !e.contains('://')) e];
        }
      } catch (_) {}
    }
    return [];
  }

  @override
  McpMapInfo resolve(String? ref) {
    if (_maps.isEmpty) {
      throw McpToolError('Keine Map offen. Nächster Schritt: open_map(path) mit einer '
          '.mmap-Datei (list_maps zeigt zuletzt verwendete) oder new_map(title).');
    }
    final r = ref?.trim() ?? '';
    if (r.isEmpty) {
      if (_maps.length == 1) return _info(_maps.single);
      throw McpToolError('Mehrere Maps offen (${_maps.map((m) => m.id).join(', ')}). '
          'Nächster Schritt: „map" mit der ID aus list_maps angeben.');
    }
    for (final m in _maps) {
      if (m.id == r) return _info(m);
    }
    final norm = _norm(r);
    for (final m in _maps) {
      if (m.path != null && _norm(m.path!) == norm) return _info(m);
    }
    final byTitle = _maps.where((m) => _info(m).title.toLowerCase() == r.toLowerCase()).toList();
    if (byTitle.length == 1) return _info(byTitle.single);
    throw McpToolError('Map „$r" ist nicht offen. Nächster Schritt: list_maps zeigt die '
        'offenen Maps; eine Datei öffnet open_map(path).');
  }

  String _norm(String path) {
    final n = p.normalize(p.absolute(path));
    return Platform.isWindows ? n.toLowerCase() : n;
  }

  @override
  MindMap read(String id) => _get(id).map;

  @override
  Future<McpMapInfo> open(String path, {bool ignoreLock = false, bool reload = false}) async {
    final abs = p.normalize(p.absolute(path));
    for (final m in _maps) {
      if (m.path != null && _norm(m.path!) == _norm(abs)) {
        if (!reload) {
          if (ignoreLock) m.ignoreLock = true;
          return _info(m);
        }
        await _releaseLock(m);
        _maps.remove(m);
        break;
      }
    }
    final file = File(abs);
    if (!await file.exists()) {
      throw McpToolError('Datei „$abs" gibt es nicht. Nächster Schritt: Pfad prüfen '
          '(list_maps zeigt zuletzt verwendete Dateien) oder new_map(title, path).');
    }
    final ext = p.extension(abs).toLowerCase();
    final bytes = await file.readAsBytes();
    final MindMap map;
    String? keepPath = abs;
    try {
      switch (ext) {
        case '.mmap':
          map = MmapReader.read(bytes);
        case '.md' || '.markdown':
          map = MarkdownImport.import(_text(bytes), fallbackTitle: p.basenameWithoutExtension(abs));
          keepPath = null;
        case '.opml':
          map = OpmlFormat.import(_text(bytes), fallbackTitle: p.basenameWithoutExtension(abs));
          keepPath = null;
        case '.txt':
          map = IndentedText.import(_text(bytes), fallbackTitle: p.basenameWithoutExtension(abs));
          keepPath = null;
        default:
          throw McpToolError('„$ext" kann Areole nicht öffnen. Möglich: .mmap, .md, .opml, .txt.');
      }
    } on FormatException catch (e) {
      throw McpToolError('„$abs" ist keine gültige Map (${e.message}). Nächster Schritt: '
          'Datei in Areole prüfen.');
    }
    final m = _FileMap('m${_next++}', map, keepPath)
      ..title = p.basenameWithoutExtension(abs)
      ..ignoreLock = ignoreLock
      ..dirty = keepPath == null
      ..knownModified = await file.lastModified();
    if (keepPath != null) m.foreignLock = await _readLock(abs);
    _maps.add(m);
    return _info(m);
  }

  static String _text(List<int> bytes) {
    try {
      final s = utf8.decode(bytes);
      return s.startsWith('﻿') ? s.substring(1) : s;
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  @override
  Future<McpMapInfo> create(String title) async {
    final m = _FileMap('m${_next++}', MmapTemplate.newMap(rootText: title, userName: userName), null)
      ..title = title
      ..dirty = true;
    _maps.add(m);
    return _info(m);
  }

  void _checkWritable(_FileMap m) {
    if (m.foreignLock != null && !m.ignoreLock) {
      throw McpToolError(
        '„${m.title}" ist gesperrt (${m.foreignLock}) – vermutlich in Areole oder einem '
        'anderen Programm geöffnet. Ursache: Sperrdatei neben der Map. Nächster Schritt: '
        'in Areole „KI-Zugriff (MCP)" einschalten und über den eingebauten Server '
        'arbeiten (Änderungen erscheinen dort sofort), oder die Datei dort schließen und '
        'open_map(path, reload: true) aufrufen. Nur bei verwaister Sperre: '
        'open_map(path, ignore_lock: true).',
      );
    }
  }

  @override
  Future<T> edit<T>(String id, String label, T Function(MindMap map) change) async {
    final m = _get(id);
    _checkWritable(m);
    // Auf einer Kopie ausführen: scheitert die Änderung, bleibt die Map gleich.
    final copy = m.map.deepCopy();
    final r = change(copy);
    m.map = copy;
    m.dirty = true;
    if (m.path != null && m.ownLock == null) await _writeLock(m);
    return r;
  }

  @override
  Future<String> save(String id, {String? path}) async {
    final m = _get(id);
    final target = path == null || path.trim().isEmpty ? m.path : p.normalize(p.absolute(path));
    if (target == null) {
      throw McpToolError('„${m.title}" hat noch keine Datei. Nächster Schritt: '
          'save_map(path: "…/Name.mmap").');
    }
    if (p.extension(target).toLowerCase() != '.mmap') {
      throw McpToolError('Gespeichert wird als .mmap („$target"). Für andere Formate: export_map.');
    }
    final same = m.path != null && _norm(target) == _norm(m.path!);
    final file = File(target);
    if (same) {
      _checkWritable(m);
      if (m.knownModified != null && await file.exists() &&
          (await file.lastModified()) != m.knownModified) {
        throw McpToolError('„$target" wurde außerhalb geändert, seit die KI sie geöffnet hat. '
            'Nicht gespeichert, damit nichts verloren geht. Nächster Schritt: '
            'open_map(path, reload: true) lädt den neuen Stand (Änderungen der KI '
            'verwerfen) – oder unter anderem Namen speichern (save_map path).');
      }
    } else {
      if (await file.exists()) {
        throw McpToolError('„$target" gibt es schon. Nächster Schritt: anderen Namen wählen '
            '(überschrieben wird nur die eigene Datei der Map).');
      }
      if (!await file.parent.exists()) {
        throw McpToolError('Ordner „${file.parent.path}" gibt es nicht.');
      }
      final lock = await _readLock(target);
      if (lock != null) throw McpToolError('„$target" ist gesperrt ($lock).');
    }
    final now = DateTime.now();
    final bytes = MmapWriter.write(
      m.map,
      MmapWriteOptions(userName: userName, now: now),
    );
    if (await file.exists()) await _backup(file, now);
    await _writeAtomic(target, bytes);
    MmapReader.adoptSources(m.map, MmapReader.read(bytes));
    if (!same) {
      await _releaseLock(m);
      m
        ..path = target
        ..title = p.basenameWithoutExtension(target)
        ..foreignLock = null;
    }
    m
      ..dirty = false
      ..knownModified = await file.lastModified();
    await _releaseLock(m);
    return target;
  }

  @override
  McpExportFormats get exportFormats => const {
        'md': 'Markdown für KI (vollständig, mit Zweig-IDs)',
        'markdown': 'Markdown (einfache Gliederung)',
        'opml': 'OPML',
        'txt': 'Text (eingerückt)',
        'mmap': 'Kopie als .mmap',
      };

  @override
  Future<String> export(String id, String format, String path, {bool overwrite = false}) async {
    final m = _get(id);
    final target = p.normalize(p.absolute(path));
    final file = File(target);
    if (await file.exists() && !overwrite) {
      throw McpToolError('„$target" gibt es schon. Nächster Schritt: overwrite=true oder '
          'anderen Pfad.');
    }
    if (m.path != null && _norm(target) == _norm(m.path!)) {
      throw McpToolError('Export würde die Map-Datei selbst überschreiben. Nächster Schritt: '
          'save_map zum Speichern, für den Export einen anderen Pfad.');
    }
    if (!await file.parent.exists()) {
      throw McpToolError('Ordner „${file.parent.path}" gibt es nicht.');
    }
    final List<int> bytes = switch (format) {
      'md' => utf8.encode(AiMarkdownExport.export(m.map,
          title: m.title, options: const AiMarkdownOptions(includeIds: true))),
      'markdown' => utf8.encode(MarkdownExport.export(m.map)),
      'opml' => utf8.encode(OpmlFormat.export(m.map)),
      'txt' => utf8.encode(IndentedText.export(m.map)),
      'mmap' => MmapWriter.write(m.map, MmapWriteOptions(userName: userName)),
      _ => throw McpToolError('Format „$format" gibt es nicht.'),
    };
    await _writeAtomic(target, bytes);
    return target;
  }

  /// Gibt alle eigenen Sperren frei (beim Beenden).
  Future<void> close() async {
    for (final m in _maps) {
      await _releaseLock(m);
    }
  }

  // ------------------------------------------------------------ Dateien

  static String lockPathFor(String path) =>
      p.join(p.dirname(path), '~\$${p.basename(path)}.~\$lock');

  /// Beschreibung einer vorhandenen Sperre, null = keine.
  Future<String?> _readLock(String path) async {
    final f = File(lockPathFor(path));
    if (!await f.exists()) return null;
    var who = '';
    try {
      final doc = XmlDocument.parse(utf8.decode(await f.readAsBytes(), allowMalformed: true).trim());
      who = doc.descendantElements
              .where((e) => e.name.local == 'LockOwner')
              .firstOrNull
              ?.getAttribute('UserName') ??
          '';
    } catch (_) {}
    final since = await f.lastModified();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'Sperrdatei${who.isEmpty ? '' : ' von $who'} seit '
        '${two(since.day)}.${two(since.month)}.${since.year} ${two(since.hour)}:${two(since.minute)}';
  }

  Future<void> _writeLock(_FileMap m) async {
    final path = m.path!;
    String esc(String v) =>
        v.replaceAll('&', '&amp;').replaceAll('"', '&quot;').replaceAll('<', '&lt;');
    final content = '<?xml version="1.0" encoding="UTF-8" standalone="no"?>\r\n'
        '<Lock xmlns="$lockNs"><LockOwner UserEmail="" UserName="${esc(userName)}"/></Lock>';
    final lockPath = lockPathFor(path);
    if (await File(lockPath).exists()) return;
    try {
      await File(lockPath).writeAsString(content, flush: true);
      m.ownLock = content;
      if (Platform.isWindows) await Process.run('attrib', ['+h', lockPath]);
    } on FileSystemException {
      m.ownLock = null;
    }
  }

  Future<void> _releaseLock(_FileMap m) async {
    final own = m.ownLock;
    final path = m.path;
    m.ownLock = null;
    if (own == null || path == null) return;
    final f = File(lockPathFor(path));
    try {
      if (await f.exists() && utf8.decode(await f.readAsBytes(), allowMalformed: true) == own) {
        await f.delete();
      }
    } on FileSystemException {
      // Lock gerade anderweitig geöffnet – liegen lassen.
    }
  }

  Future<void> _backup(File target, DateTime now) async {
    final dir = Directory(p.join(dataDir, 'backups'));
    await dir.create(recursive: true);
    final base = p.basenameWithoutExtension(target.path);
    final ext = p.extension(target.path);
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}_'
        '${now.millisecond.toString().padLeft(3, '0')}';
    await target.copy(p.join(dir.path, '$base.$stamp$ext'));
    final pattern = RegExp('^${RegExp.escape(base)}'
        r'\.\d{8}_\d{6}_\d{3}'
        '${RegExp.escape(ext)}\$');
    final backups = <File>[
      await for (final e in dir.list())
        if (e is File && pattern.hasMatch(p.basename(e.path))) e,
    ]..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    for (var i = 0; i < backups.length - 20; i++) {
      await backups[i].delete();
    }
  }

  static Future<void> _writeAtomic(String path, List<int> bytes) async {
    final tmp = File(p.join(p.dirname(path), '~\$${p.basename(path)}.~\$areole-$pid.tmp'));
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(path);
    } on FileSystemException catch (e) {
      if (await tmp.exists()) await tmp.delete();
      throw McpToolError('Speichern von „$path" fehlgeschlagen (${e.message}); die bisherige '
          'Datei ist unverändert. Ist sie in einem anderen Programm geöffnet oder '
          'schreibgeschützt?');
    }
  }
}
