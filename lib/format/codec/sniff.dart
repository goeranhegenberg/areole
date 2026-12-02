// Blick in eine Datei, ohne sie ganz zu lesen: ZIP-Einträge, Textanfang,
// XML-Wurzel, JSON-Schlüssel. Formate nutzen das in `MapFormat.sniff`.
// Das Ergebnis wird je Byte-Puffer zwischengespeichert, damit nicht jedes
// Format das ZIP neu auspackt. Reines Dart.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Was sich über eine Datei sagen lässt (alles faul berechnet).
class SniffInfo {
  SniffInfo._(this.bytes);

  static final _cache = Expando<SniffInfo>('sniff');

  /// Informationen zu [bytes] (zwischengespeichert je Puffer).
  static SniffInfo of(Uint8List bytes) => _cache[bytes] ??= SniffInfo._(bytes);

  final Uint8List bytes;

  /// Beginnt mit der ZIP-Signatur `PK\x03\x04` (oder leerem Archiv)?
  late final bool isZip = bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
          (bytes[2] == 0x05 && bytes[3] == 0x06));

  Archive? _archive;
  bool _archiveTried = false;

  Archive? get _zip {
    if (!_archiveTried) {
      _archiveTried = true;
      if (isZip) {
        try {
          _archive = ZipDecoder().decodeBytes(bytes);
        } on Object {
          _archive = null;
        }
      }
    }
    return _archive;
  }

  /// Namen aller ZIP-Einträge (leer, wenn kein ZIP).
  late final Set<String> zipNames = {
    for (final f in _zip?.files ?? const <ArchiveFile>[]) f.name,
  };

  /// Inhalt eines ZIP-Eintrags (null = fehlt oder kein ZIP).
  Uint8List? zipEntry(String name) {
    final f = _zip?.find(name);
    if (f == null || !f.isFile) return null;
    return f.readBytes();
  }

  /// Text eines ZIP-Eintrags (UTF-8, BOM entfernt), höchstens [max] Zeichen.
  String? zipText(String name, {int max = 1 << 20}) {
    final b = zipEntry(name);
    if (b == null) return null;
    final s = decodeText(b);
    return s.length > max ? s.substring(0, max) : s;
  }

  /// Sieht der Inhalt wie Text aus (kein ZIP, keine Nullbytes und kaum
  /// Steuerzeichen im Anfang)?
  late final bool isText = !isZip && _looksLikeText(_head(4096));

  static bool _looksLikeText(Uint8List head) {
    if (head.contains(0)) return false;
    var control = 0;
    for (final b in head) {
      // Tab, Zeilenumbrüche, Seitenvorschub und ESC sind in Texten üblich.
      if (b < 0x20 && b != 9 && b != 10 && b != 13 && b != 12 && b != 27) {
        control++;
      }
    }
    return control * 20 <= head.length;
  }

  /// Textanfang (höchstens 64 KB, UTF-8 sonst Latin-1, ohne BOM); leer bei
  /// Binärdateien.
  late final String textHead =
      isText ? decodeText(_head(64 * 1024)) : '';

  Uint8List _head(int n) =>
      bytes.length <= n ? bytes : Uint8List.sublistView(bytes, 0, n);

  /// Lokaler Name des ersten XML-Elements (z. B. `opml`, `map`) oder null.
  late final String? xmlRoot = rootElementName(textHead);

  /// Attribute des ersten XML-Elements (einfach gelesen) oder leer.
  late final Map<String, String> xmlRootAttributes = _rootAttributes(textHead);

  /// Schlüssel des obersten JSON-Objekts (leer, wenn kein JSON-Objekt).
  late final Set<String> jsonKeys = _jsonKeys();

  Set<String> _jsonKeys() {
    if (!isText || !textHead.trimLeft().startsWith('{')) return const {};
    try {
      final v = jsonDecode(decodeText(bytes));
      return v is Map ? {for (final k in v.keys) '$k'} : const {};
    } on FormatException {
      return const {};
    }
  }

  /// Erste nicht leere Zeile des Textes (ohne Rand-Leerzeichen).
  late final String firstLine = textHead
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
}

/// Text aus Bytes: UTF-8 (BOM entfernt), sonst Latin-1.
String decodeText(Uint8List bytes) {
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
  }
  final view = Uint8List.sublistView(bytes, start);
  try {
    return utf8.decode(view);
  } on FormatException {
    return latin1.decode(view);
  }
}

final _rootTag = RegExp(r'<([A-Za-z_][\w.\-]*:)?([A-Za-z_][\w.\-]*)([^>]*)>');

/// Lokaler Name des ersten Elements (Deklaration, Kommentare, DOCTYPE
/// übersprungen) oder null.
String? rootElementName(String text) {
  final m = _firstElement(text);
  return m?.group(2);
}

Match? _firstElement(String text) {
  var s = text.trimLeft();
  while (true) {
    if (s.startsWith('<?')) {
      final end = s.indexOf('?>');
      if (end < 0) return null;
      s = s.substring(end + 2).trimLeft();
    } else if (s.startsWith('<!--')) {
      final end = s.indexOf('-->');
      if (end < 0) return null;
      s = s.substring(end + 3).trimLeft();
    } else if (s.startsWith('<!')) {
      final end = s.indexOf('>');
      if (end < 0) return null;
      s = s.substring(end + 1).trimLeft();
    } else {
      break;
    }
  }
  if (!s.startsWith('<')) return null;
  return _rootTag.matchAsPrefix(s);
}

Map<String, String> _rootAttributes(String text) {
  final m = _firstElement(text);
  if (m == null) return const {};
  final out = <String, String>{};
  for (final a in RegExp(r'''([\w:.\-]+)\s*=\s*("([^"]*)"|'([^']*)')''')
      .allMatches(m.group(3) ?? '')) {
    out[a.group(1)!] = a.group(3) ?? a.group(4) ?? '';
  }
  return out;
}

/// Endung von [fileName] ohne Punkt, klein (leer = keine).
String extensionOf(String? fileName) {
  if (fileName == null) return '';
  final name = fileName.split(RegExp(r'[\\/#]')).last;
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}
