// Systemschriften über das Dateisystem: Schriftordner einmal durchsuchen,
// je TrueType-Datei Familie (Name-ID 16, sonst 1), Stärke und Lage aus
// `name`/`OS/2` lesen. Nur Dateien mit `glyf`-Umrissen (das pdf-Paket kann
// keine CFF-Schriften und keine Sammlungen .ttc) und ohne Einbettungsverbot.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show FontWeight;

import 'system_fonts.dart';

SystemFontFinder platformFinder() => IoSystemFontFinder();

/// Übliche Schriftordner der Plattform.
List<String> defaultFontDirs() {
  final env = Platform.environment;
  if (Platform.isWindows) {
    final win = env['WINDIR'] ?? env['SystemRoot'] ?? r'C:\Windows';
    final local = env['LOCALAPPDATA'];
    return [
      '$win\\Fonts',
      if (local != null) '$local\\Microsoft\\Windows\\Fonts',
    ];
  }
  final home = env['HOME'];
  if (Platform.isMacOS) {
    return [
      '/System/Library/Fonts',
      '/Library/Fonts',
      if (home != null) '$home/Library/Fonts',
    ];
  }
  if (Platform.isAndroid) return ['/system/fonts'];
  return [
    '/usr/share/fonts',
    '/usr/local/share/fonts',
    if (home != null) '$home/.fonts',
    if (home != null) '$home/.local/share/fonts',
  ];
}

class IoSystemFontFinder implements SystemFontFinder {
  IoSystemFontFinder({List<String>? dirs}) : dirs = dirs ?? defaultFontDirs();

  final List<String> dirs;

  /// Index je Ordnerliste (einmal pro Prozess aufgebaut).
  static final Map<String, Future<Map<String, List<SystemFontFace>>>> _indexes =
      {};

  Future<Map<String, List<SystemFontFace>>> get index =>
      _indexes[dirs.join('|')] ??= _build(dirs);

  @override
  Future<Uint8List?> load(String family, FontWeight weight, bool italic) async {
    final faces = (await index)[family.trim().toLowerCase()];
    final face = bestFace(faces ?? const [], weight, italic);
    if (face == null) return null;
    try {
      return await File(face.path).readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  /// Alle Schnitte von [family] (Tests, Diagnose).
  Future<List<SystemFontFace>> faces(String family) async =>
      (await index)[family.trim().toLowerCase()] ?? const [];

  static Future<Map<String, List<SystemFontFace>>> _build(
      List<String> dirs) async {
    final out = <String, List<SystemFontFace>>{};
    for (final d in dirs) {
      final dir = Directory(d);
      if (!dir.existsSync()) continue;
      final List<FileSystemEntity> files;
      try {
        files = dir.listSync(recursive: !Platform.isWindows);
      } on FileSystemException {
        continue;
      }
      for (final f in files) {
        if (f is! File) continue;
        final name = f.path.toLowerCase();
        if (!name.endsWith('.ttf') && !name.endsWith('.otf')) continue;
        final info = await readFontFaces(f.path);
        for (final (family, face) in info) {
          (out[family.toLowerCase()] ??= []).add(face);
        }
      }
    }
    return out;
  }
}

/// Liest Familie(n), Stärke und Lage einer TrueType-Datei; leer, wenn sie
/// nicht taugt (keine `glyf`-Umrisse, Einbetten verboten, kaputt).
Future<List<(String, SystemFontFace)>> readFontFaces(String path) async {
  RandomAccessFile? raf;
  try {
    raf = await File(path).open();
    final head = ByteData.sublistView(await raf.read(12));
    if (head.lengthInBytes < 12) return const [];
    final version = head.getUint32(0);
    if (version != 0x00010000 && version != 0x74727565) return const []; // 'true'
    final numTables = head.getUint16(4);
    final dirBytes = ByteData.sublistView(await raf.read(numTables * 16));
    final tables = <String, (int, int)>{};
    for (var i = 0; i < numTables; i++) {
      final o = i * 16;
      if (o + 16 > dirBytes.lengthInBytes) break;
      final tag = String.fromCharCodes([
        for (var k = 0; k < 4; k++) dirBytes.getUint8(o + k),
      ]);
      tables[tag] = (dirBytes.getUint32(o + 8), dirBytes.getUint32(o + 12));
    }
    if (!tables.containsKey('glyf') ||
        !tables.containsKey('name') ||
        !tables.containsKey('cmap')) {
      return const [];
    }
    final file = raf;
    Future<ByteData> table(String tag, [int? max]) async {
      final (off, len) = tables[tag]!;
      await file.setPosition(off);
      final n = max == null || len < max ? len : max;
      return ByteData.sublistView(await file.read(n));
    }

    var weight = 400;
    var italic = false;
    if (tables.containsKey('OS/2')) {
      final os2 = await table('OS/2', 64);
      if (os2.lengthInBytes >= 10) {
        weight = os2.getUint16(4);
        final fsType = os2.getUint16(8);
        // Bit 1 = „Restricted License": nicht einbetten.
        if (fsType & 0x000F == 0x0002) return const [];
      }
      if (os2.lengthInBytes >= 64) italic = os2.getUint16(62) & 0x0001 != 0;
    }
    if (!italic && tables.containsKey('head')) {
      final h = await table('head', 54);
      if (h.lengthInBytes >= 46) italic = h.getUint16(44) & 0x0002 != 0;
    }
    final names = _names(await table('name'));
    final families = {
      if (names[16] != null) names[16]!,
      if (names[1] != null) names[1]!,
    };
    if (families.isEmpty) return const [];
    final face = SystemFontFace(
      path: path,
      family: names[16] ?? names[1]!,
      weight: weight.clamp(1, 1000),
      italic: italic,
    );
    return [for (final f in families) (f, face)];
  } catch (_) {
    return const [];
  } finally {
    await raf?.close();
  }
}

/// Name-Tabelle: Name-ID → Text (Windows/Unicode Englisch bevorzugt).
Map<int, String> _names(ByteData t) {
  final out = <int, String>{};
  final rank = <int, int>{};
  if (t.lengthInBytes < 6) return out;
  final count = t.getUint16(2);
  final strings = t.getUint16(4);
  for (var i = 0; i < count; i++) {
    final r = 6 + i * 12;
    if (r + 12 > t.lengthInBytes) break;
    final platform = t.getUint16(r);
    final encoding = t.getUint16(r + 2);
    final language = t.getUint16(r + 4);
    final id = t.getUint16(r + 6);
    if (id != 1 && id != 2 && id != 16 && id != 17) continue;
    final len = t.getUint16(r + 8);
    final off = strings + t.getUint16(r + 10);
    if (off + len > t.lengthInBytes) continue;
    String? text;
    int score;
    if (platform == 3 && (encoding == 1 || encoding == 10)) {
      final units = [
        for (var k = 0; k + 1 < len; k += 2) t.getUint16(off + k),
      ];
      text = String.fromCharCodes(units);
      score = language == 0x409 ? 3 : 2;
    } else if (platform == 0) {
      final units = [
        for (var k = 0; k + 1 < len; k += 2) t.getUint16(off + k),
      ];
      text = String.fromCharCodes(units);
      score = 2;
    } else if (platform == 1 && encoding == 0) {
      text = String.fromCharCodes([
        for (var k = 0; k < len; k++) t.getUint8(off + k),
      ]);
      score = language == 0 ? 1 : 0;
    } else {
      continue;
    }
    if (text.trim().isEmpty) continue;
    if ((rank[id] ?? -1) < score) {
      rank[id] = score;
      out[id] = text.trim();
    }
  }
  return out;
}
