// Kleine Hilfen für das JSON-Format von XMind (ab 2020): Kennungen, Farben,
// Maßeinheiten, sicheres Lesen und Kopieren von JSON-Objekten. Reines Dart.

import 'dart:convert';
import 'dart:math';

import '../../model/mind_map.dart';

/// Kennung des Formats (steht in `ForeignSource.formatId`).
const xmindFormatId = 'xmind';

/// Anbieter der unsichtbaren Areole-Zusatzdaten in `extensions`.
const areoleExtensionProvider = 'com.intsode.areole';

/// Version der Areole-Zusatzdaten (Hauptversion; höhere werden ignoriert).
const areoleExtensionVersion = 1;

/// Datenstruktur-Version für neue Dateien: `2` öffnet jede XMind-Version ab
/// 2020 (XMind ab 26.02 schreibt `3`, ältere Versionen lehnen das ab).
const xmindNewDataStructureVersion = '2';

/// Layout-Engine passend zu Datenstruktur 2 (so schreibt es XMind 25).
const xmindNewLayoutEngineVersion = '3';

/// Präfix interner Ressourcen-Verweise (`xap:resources/<datei>`).
const xapPrefix = 'xap:';

final _random = Random.secure();

/// Neue Kennung wie XMind sie vergibt (UUID v4, klein geschrieben).
String newXmindId() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}'
      '-${h.substring(16, 20)}-${h.substring(20)}';
}

// ---------------------------------------------------------------- JSON lesen

/// [v] als JSON-Objekt mit Text-Schlüsseln, sonst null.
Map<String, Object?>? jObj(Object? v) =>
    v is Map ? {for (final e in v.entries) '${e.key}': e.value} : null;

/// [v] als Liste von JSON-Objekten (anderes wird übersprungen).
List<Map<String, Object?>> jObjs(Object? v) =>
    v is List ? [for (final e in v) ?jObj(e)] : const [];

String? jStr(Object? v) => v is String ? v : null;

double? jNum(Object? v) => v is num
    ? v.toDouble()
    : v is String
        ? double.tryParse(v.trim())
        : null;

/// Flache Kopie eines Objekts (verschachtelte Werte bleiben geteilt – wer sie
/// ändert, kopiert sie vorher selbst).
Map<String, Object?> jCopy(Map<String, Object?>? m) =>
    m == null ? <String, Object?>{} : Map<String, Object?>.of(m);

/// JSON mit sortierten Schlüsseln (stabil für Vergleiche).
String sortedJson(Object? v) {
  Object? sort(Object? v) {
    if (v is Map) {
      final keys = v.keys.map((k) => '$k').toList()..sort();
      return {for (final k in keys) k: sort(v[k])};
    }
    if (v is List) return [for (final e in v) sort(e)];
    return v;
  }

  return jsonEncode(sort(v));
}

/// Gleich als JSON (Reihenfolge der Schlüssel egal)?
bool jsonSame(Object? a, Object? b) => sortedJson(a) == sortedJson(b);

// ---------------------------------------------------------------- Werte

/// `#rgb`, `#rrggbb`, `#rrggbbaa` → ARGB; `none`, `inherited` … → null.
Argb? xmindColor(Object? v) {
  if (v is! String) return null;
  var s = v.trim();
  if (!s.startsWith('#')) return null;
  s = s.substring(1);
  if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
  if (s.length != 6 && s.length != 8) return null;
  final n = int.tryParse(s, radix: 16);
  if (n == null) return null;
  if (s.length == 6) return 0xff000000 | n;
  return ((n & 0xff) << 24) | (n >> 8);
}

/// ARGB → `#RRGGBB` (deckend) bzw. `#RRGGBBAA` wie XMind.
String xmindColorText(Argb argb) {
  String h(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  final a = (argb >> 24) & 0xff;
  final rgb = '#${h((argb >> 16) & 0xff)}${h((argb >> 8) & 0xff)}${h(argb & 0xff)}';
  return a == 0xff ? rgb : '$rgb${h(a)}';
}

/// `14pt`, `14`, `2px` → Zahl (Einheit wird ignoriert).
double? xmindPt(Object? v) {
  if (v is num) return v.toDouble();
  if (v is! String) return null;
  final m = RegExp(r'^\s*(-?\d+(?:\.\d+)?)').firstMatch(v);
  return m == null ? null : double.parse(m.group(1)!);
}

/// Zahl als XMind-Punktangabe (`14pt`, `1.5pt`).
String ptText(double v) => '${_num(v)}pt';

String _num(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// XMind rechnet in Bildschirm-Pixeln (96 dpi), Areole in mm.
double pxToMm(double px) => _round4(px * 25.4 / 96);
double mmToPx(double mm) => mm * 96 / 25.4;

double _round4(double v) => (v * 10000).roundToDouble() / 10000;

/// Zahl für JSON: ganze Werte ohne `.0`.
num jsonNum(double v) =>
    v == v.truncateToDouble() && v.abs() < 1e15 ? v.toInt() : v;
