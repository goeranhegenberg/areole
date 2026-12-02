// Öffnen/Speichern einer .mmap auf der Platte - der Dienst für die UI-Schicht.
//
//   final file = await MmapFile.open(path);        // liest, prüft Lock, schreibt eigenen Lock
//   if (file.lockedByOther) zeigeHinweis(file.lockInfo!.userName);
//   await file.save(file.map, previewPng: png);    // Sicherung + atomar speichern
//   await file.close();                            // eigenen Lock entfernen
//
// Speichern ist atomar (Temp-Datei im selben Ordner + rename) und legt vorher
// eine Sicherung unter `<appSupport>/backups/` an (höchstens 20 je Datei).
// Fremde Locks (`~$<datei>.~$lock`, XML mit `LockOwner UserName`)
// werden erkannt, aber nie als Sperre behandelt - es gibt verwaiste Locks.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'format_ids.dart';
import 'mmap_reader.dart';
import 'mmap_writer.dart';

/// Inhalt einer Lock-Datei des Referenzprogramms.
class MmapLockInfo {
  const MmapLockInfo({
    required this.userName,
    this.userEmail = '',
    this.since,
  });

  /// Wer die Datei geöffnet hat (`LockOwner UserName`).
  final String userName;
  final String userEmail;

  /// Zeitpunkt der Lock-Datei (Änderungsdatum), falls bekannt.
  final DateTime? since;

  /// Lock-XML im Format von Referenz 17.
  String toXml() {
    String esc(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('"', '&quot;')
        .replaceAll('<', '&lt;');
    return '<?xml version="1.0" encoding="UTF-8" standalone="no"?>\r\n'
        '<Lock xmlns="$lockNs">'
        '<LockOwner UserEmail="${esc(userEmail)}" UserName="${esc(userName)}"/>'
        '</Lock>';
  }

  /// Liest Lock-XML; null, wenn der Inhalt kein Lock des Referenzprogramms ist.
  static MmapLockInfo? parse(String xml, {DateTime? since}) {
    try {
      final doc = XmlDocument.parse(xml.trim());
      final owner = doc.descendantElements
          .where((e) => e.name.local == 'LockOwner')
          .firstOrNull;
      if (owner == null) return null;
      return MmapLockInfo(
        userName: owner.getAttribute('UserName') ?? '',
        userEmail: owner.getAttribute('UserEmail') ?? '',
        since: since,
      );
    } on XmlException {
      return null;
    }
  }
}

/// Einstellungen für [MmapFile].
class MmapFileConfig {
  const MmapFileConfig({
    required this.backupDir,
    required this.userName,
    this.userEmail = '',
    this.maxBackups = 20,
    this.writeLock = true,
  });

  /// Ordner für Sicherungen (`<appSupport>/backups`).
  final Directory backupDir;

  /// Name für Lock und `LastModificator` (Windows: Anmeldename wie bei der Referenz).
  final String userName;
  final String userEmail;

  /// Höchstzahl der Sicherungen je Dateiname.
  final int maxBackups;

  /// Beim Öffnen einen eigenen Lock schreiben.
  final bool writeLock;

  /// Standard: App-Support-Ordner und Anmeldename des Betriebssystems.
  static Future<MmapFileConfig> platformDefault() async {
    final support = await getApplicationSupportDirectory();
    return MmapFileConfig(
      backupDir: Directory(p.join(support.path, 'backups')),
      userName: osUserName(),
    );
  }

  /// Anmeldename (USERNAME/USER), wie die Referenz ihn in Locks schreibt.
  static String osUserName() =>
      Platform.environment['USERNAME'] ??
      Platform.environment['USER'] ??
      'Areole';
}

/// Eine geöffnete .mmap-Datei.
class MmapFile {
  MmapFile._(this.path, this.map, this.config, this.lockInfo);

  /// Pfad der Datei.
  String path;

  /// Das gelesene Modell (die UI arbeitet direkt darauf).
  MindMap map;
  final MmapFileConfig config;

  /// Lock, der beim Öffnen schon existierte (null = keiner). Kann verwaist
  /// sein - nur als Hinweis „im Referenzprogramm geöffnet?" anzeigen.
  MmapLockInfo? lockInfo;

  /// Wurde die Datei beim Öffnen von jemand anderem gesperrt?
  bool get lockedByOther => lockInfo != null;

  /// Inhalt des eigenen Locks (null = keiner geschrieben).
  String? _ownLock;
  DateTime? _knownModified;
  bool _closed = false;

  /// Pfad der Lock-Datei: `~$<name>.~$lock` im selben Ordner.
  static String lockPathFor(String mmapPath) => p.join(
      p.dirname(mmapPath), '~\$${p.basename(mmapPath)}.~\$lock');

  /// Liest einen vorhandenen Lock zu [mmapPath] (null = keiner/unlesbar).
  static Future<MmapLockInfo?> readLock(String mmapPath) async {
    final f = File(lockPathFor(mmapPath));
    if (!await f.exists()) return null;
    try {
      final bytes = await f.readAsBytes();
      return MmapLockInfo.parse(
            utf8.decode(bytes, allowMalformed: true),
            since: await f.lastModified(),
          ) ??
          MmapLockInfo(userName: '', since: await f.lastModified());
    } on FileSystemException {
      // Lock existiert, ist aber nicht lesbar (vom Referenzprogramm geöffnet).
      return const MmapLockInfo(userName: '');
    }
  }

  /// Öffnet [path]: liest die Map, erkennt fremde Locks, schreibt eigenen Lock.
  ///
  /// Wirft [FileSystemException] (Datei fehlt/nicht lesbar) oder
  /// [FormatException] (keine gültige .mmap).
  static Future<MmapFile> open(String path, {MmapFileConfig? config}) async {
    final cfg = config ?? await MmapFileConfig.platformDefault();
    final file = File(path);
    final bytes = await file.readAsBytes();
    final map = MmapReader.read(bytes);
    final lock = await readLock(path);
    final f = MmapFile._(path, map, cfg, lock)
      .._knownModified = await file.lastModified();
    if (lock == null && cfg.writeLock) await f._writeLock();
    return f;
  }

  /// Legt eine neue Datei an [path] an (z. B. „Neue Map" → „Speichern unter").
  static Future<MmapFile> create(String path, MindMap map,
      {MmapFileConfig? config, Uint8List? previewPng}) async {
    final cfg = config ?? await MmapFileConfig.platformDefault();
    final lock = await readLock(path);
    final f = MmapFile._(path, map, cfg, lock);
    await f.save(map, previewPng: previewPng);
    if (lock == null && cfg.writeLock) await f._writeLock();
    return f;
  }

  /// Speichert [map] (Standard: das geöffnete Modell).
  ///
  /// Ablauf: Sicherung der bisherigen Datei → in Temp-Datei schreiben →
  /// atomar umbenennen. [previewPng] ersetzt `Preview.png`, sonst bleibt die
  /// alte Vorschau.
  Future<void> save(MindMap map, {Uint8List? previewPng}) async {
    _checkOpen();
    final now = DateTime.now();
    final bytes = MmapWriter.write(
      map,
      MmapWriteOptions(
        previewPng: previewPng,
        userName: config.userName,
        userEmail: config.userEmail,
        now: now,
      ),
    );
    final target = File(path);
    if (await target.exists()) await _backup(target, now);
    await writeFileAtomic(path, bytes);
    this.map = map;
    // Quellen der geschriebenen Datei übernehmen: neue Themen behalten ihre
    // OIds/Elemente, das Paket kennt neue Bins und die neue Vorschau.
    MmapReader.adoptSources(map, MmapReader.read(bytes));
    map.metadata.modified = DateTime(
        now.year, now.month, now.day, now.hour, now.minute, now.second);
    _knownModified = await target.lastModified();
  }

  /// Speichert unter neuem Namen; der Lock wandert mit.
  Future<void> saveAs(String newPath, MindMap map,
      {Uint8List? previewPng}) async {
    _checkOpen();
    await _removeOwnLock();
    path = newPath;
    lockInfo = await readLock(newPath);
    await save(map, previewPng: previewPng);
    if (lockInfo == null && config.writeLock) await _writeLock();
  }

  /// Wurde die Datei seit dem Öffnen/Speichern von außen verändert?
  Future<bool> changedOnDisk() async {
    final f = File(path);
    if (!await f.exists()) return true;
    return (await f.lastModified()) != _knownModified;
  }

  /// Schließt die Datei und entfernt den eigenen Lock.
  Future<void> close() async {
    if (_closed) return;
    await _removeOwnLock();
    _closed = true;
  }

  void _checkOpen() {
    if (_closed) {
      throw StateError('MmapFile "$path" ist bereits geschlossen.');
    }
  }

  Future<void> _writeLock() async {
    final content = MmapLockInfo(
      userName: config.userName,
      userEmail: config.userEmail,
    ).toXml();
    final lockPath = lockPathFor(path);
    try {
      await File(lockPath).writeAsString(content, flush: true);
      _ownLock = content;
      if (Platform.isWindows) {
        // Die Referenz legt Locks versteckt an.
        await Process.run('attrib', ['+h', lockPath]);
      }
    } on FileSystemException {
      // Ordner schreibgeschützt o. ä. - ohne Lock weiterarbeiten.
      _ownLock = null;
    }
  }

  Future<void> _removeOwnLock() async {
    final own = _ownLock;
    if (own == null) return;
    _ownLock = null;
    final f = File(lockPathFor(path));
    try {
      if (!await f.exists()) return;
      // Nur löschen, wenn es noch unser Lock ist.
      final current = utf8.decode(await f.readAsBytes(), allowMalformed: true);
      if (current == own) await f.delete();
    } on FileSystemException {
      // Lock gerade von anderem Programm geöffnet - liegen lassen.
    }
  }

  Future<void> _backup(File target, DateTime now) =>
      backupFile(target, config, now);

  /// Sicherung von [target] nach
  /// `<backupDir>/<name>.<zeit>.<ordner><endung>` (höchstens `maxBackups` je
  /// Datei) – für alle Dateiformate. `<ordner>` unterscheidet gleichnamige
  /// Dateien aus verschiedenen Ordnern (eigener Vorrat je Datei).
  static Future<void> backupFile(
      File target, MmapFileConfig config, DateTime now) async {
    final dir = config.backupDir;
    await dir.create(recursive: true);
    final base = p.basenameWithoutExtension(target.path);
    final ext = p.extension(target.path);
    final tag = folderTag(target.path);
    await target
        .copy(p.join(dir.path, '$base.${backupStamp(now)}.$tag$ext'));
    await pruneBackups(dir, base, ext, config.maxBackups, tag: tag);
  }

  /// Zeitstempel im Namen einer Sicherung (`JJJJMMTT_hhmmss_mmm`).
  static String backupStamp(DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}_'
        '${now.millisecond.toString().padLeft(3, '0')}';
  }

  /// Kurzkennung des Ordners von [pathOrUri] (8 Hex-Zeichen, FNV-1a über den
  /// Ordnerpfad, unter Windows ohne Groß/Klein).
  static String folderTag(String pathOrUri) {
    final i = pathOrUri.lastIndexOf(RegExp(r'[\\/]'));
    var folder = i < 0 ? '' : pathOrUri.substring(0, i);
    if (!pathOrUri.contains('://') && Platform.isWindows) {
      folder = folder.replaceAll('/', r'\').toLowerCase();
    }
    var h = 0x811c9dc5;
    for (final b in utf8.encode(folder)) {
      h = ((h ^ b) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  /// Löscht die ältesten Sicherungen von [base] (aus dem Ordner [tag]) über
  /// [keep] hinaus.
  static Future<void> pruneBackups(
      Directory dir, String base, String ext, int keep, {String? tag}) async {
    final pattern = RegExp('^${RegExp.escape(base)}'
        r'\.\d{8}_\d{6}_\d{3}'
        '${tag == null ? '' : '\\.${RegExp.escape(tag)}'}'
        '${RegExp.escape(ext)}\$');
    final backups = <File>[
      await for (final e in dir.list())
        if (e is File && pattern.hasMatch(p.basename(e.path))) e,
    ]..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    for (var i = 0; i < backups.length - keep; i++) {
      await backups[i].delete();
    }
  }
}

/// Schreibt [bytes] atomar nach [path]: erst Temp-Datei im selben Ordner,
/// dann umbenennen. Bei Fehlern bleibt die alte Datei unverändert.
Future<void> writeFileAtomic(String path, List<int> bytes) async {
  final tmp = File(p.join(
      p.dirname(path), '~\$${p.basename(path)}.~\$areole-$pid.tmp'));
  try {
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(path);
  } on FileSystemException catch (e) {
    if (await tmp.exists()) await tmp.delete();
    throw FileSystemException(
      'Speichern fehlgeschlagen - die bisherige Datei ist unverändert. '
      'Ist sie in einem anderen Programm geöffnet oder schreibgeschützt? '
      '(${e.message})',
      path,
      e.osError,
    );
  }
}
