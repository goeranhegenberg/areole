// Kleine Hilfen für das SimpleMind-Paket: Zahlen, Farben, Maße, SHA-1,
// Bildgröße. Reines Dart.

import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/map_media.dart';

/// SimpleMind rechnet in Punkten bei 100 % Zoom (1 pt = 1 px bei 96 dpi);
/// Areole-Offsets sind mm.
const smmxPxPerMm = 96 / 25.4;

/// Bilder: Anzeige in px = natürliche Größe × `scale` ÷ [smmxImageUnit]
/// (gemessen an SimpleMind 2.10.1: 400×200 px bei `scale="1"` ≈ 213×106;
/// `scale="1.88"` ist die natürliche Größe und SimpleMinds Standard).
const smmxImageUnit = 1.88;

/// Zahl mit höchstens [digits] Nachkommastellen, ohne `-0`.
double roundTo(double v, [int digits = 2]) {
  final f = switch (digits) {
    0 => 1.0,
    1 => 10.0,
    2 => 100.0,
    3 => 1000.0,
    _ => 10000.0,
  };
  final r = (v * f).roundToDouble() / f;
  return r == 0 ? 0.0 : r;
}

/// Koordinate wie SimpleMind (`123.45`).
String fmtCoord(double v) => roundTo(v).toStringAsFixed(2);

/// Zahl kurz (`1`, `1.5`, `1.88`).
String fmtShort(double v, [int digits = 2]) {
  final s = roundTo(v, digits).toStringAsFixed(digits);
  if (!s.contains('.')) return s;
  var t = s.replaceFirst(RegExp(r'0+$'), '');
  if (t.endsWith('.')) t = t.substring(0, t.length - 1);
  return t;
}

double? parseNum(String? s) => s == null ? null : double.tryParse(s.trim());

bool smTrue(String? s) => s != null && s.toLowerCase() == 'true';

/// Farbe aus `<x r="" g="" b=""/>` als ARGB, null = keine bzw. `none`.
int? readRgb(XmlElement? e) {
  if (e == null || smTrue(e.getAttribute('none'))) return null;
  final r = int.tryParse(e.getAttribute('r') ?? '');
  final g = int.tryParse(e.getAttribute('g') ?? '');
  final b = int.tryParse(e.getAttribute('b') ?? '');
  if (r == null || g == null || b == null) return null;
  return 0xff000000 |
      (r.clamp(0, 255) << 16) |
      (g.clamp(0, 255) << 8) |
      b.clamp(0, 255);
}

/// Element `<name r g b/>` für eine ARGB-Farbe. SimpleMind kennt keine
/// Deckkraft: halbtransparente Farben werden auf Weiß gemischt.
XmlElement rgbElement(String name, int argb) {
  final a = (argb >> 24) & 0xff;
  int ch(int shift) {
    final v = (argb >> shift) & 0xff;
    return a == 0xff ? v : ((v * a + 255 * (255 - a)) / 255).round();
  }

  return XmlElement(XmlName.qualified(name), [
    XmlAttribute(XmlName.qualified('r'), '${ch(16)}'),
    XmlAttribute(XmlName.qualified('g'), '${ch(8)}'),
    XmlAttribute(XmlName.qualified('b'), '${ch(0)}'),
  ]);
}

/// Natürliche Größe eines Bildes in px (PNG, JPEG, GIF, BMP), null = unbekannt.
/// Weiterleitung auf [imagePixelSize] (model/map_media.dart).
(int, int)? imageSize(Uint8List b) {
  final s = imagePixelSize(b);
  return s == null ? null : (s.w, s.h);
}

/// SHA-1 als 40 Hex-Zeichen (SimpleMind benennt Bilder so).
String sha1Hex(List<int> data) {
  final ml = data.length * 8;
  final msg = Uint8List(((data.length + 9 + 63) ~/ 64) * 64)
    ..setRange(0, data.length, data);
  msg[data.length] = 0x80;
  final bd = ByteData.sublistView(msg);
  bd.setUint32(msg.length - 8, (ml ~/ 0x100000000) & 0xffffffff);
  bd.setUint32(msg.length - 4, ml & 0xffffffff);
  var h0 = 0x67452301,
      h1 = 0xEFCDAB89,
      h2 = 0x98BADCFE,
      h3 = 0x10325476,
      h4 = 0xC3D2E1F0;
  final w = List<int>.filled(80, 0);
  int rotl(int x, int n) => ((x << n) | (x >> (32 - n))) & 0xffffffff;
  for (var chunk = 0; chunk < msg.length; chunk += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = bd.getUint32(chunk + i * 4);
    }
    for (var i = 16; i < 80; i++) {
      w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }
    var a = h0, b = h1, c = h2, d = h3, e = h4;
    for (var i = 0; i < 80; i++) {
      int f, k;
      if (i < 20) {
        f = (b & c) | ((~b & 0xffffffff) & d);
        k = 0x5A827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ED9EBA1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8F1BBCDC;
      } else {
        f = b ^ c ^ d;
        k = 0xCA62C1D6;
      }
      final t = (rotl(a, 5) + f + e + k + w[i]) & 0xffffffff;
      e = d;
      d = c;
      c = rotl(b, 30);
      b = a;
      a = t;
    }
    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
  }
  return [
    h0,
    h1,
    h2,
    h3,
    h4,
  ].map((v) => v.toRadixString(16).padLeft(8, '0')).join();
}
