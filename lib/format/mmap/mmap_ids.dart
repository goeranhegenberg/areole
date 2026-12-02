// Kennungen im Stil des .mmap-Formats.

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

final _random = Random.secure();

/// Zufällige GUID (Version 4). [windowsLayout]: Bytes wie eine Windows-`GUID`
/// im Speicher (Data1-3 little-endian, Versions-Nibble in Byte 7) - so stehen
/// die OIds in .mmap-Dateien.
Uint8List _guidBytes({required bool windowsLayout}) {
  final b = Uint8List(16);
  for (var i = 0; i < 16; i++) {
    b[i] = _random.nextInt(256);
  }
  final v = windowsLayout ? 7 : 6;
  b[v] = (b[v] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  return b;
}

/// Neue `OId` = Base64 einer zufälligen GUID (`FNIOEO5Czk+tp3ZBVAikoQ==`).
String newMmapId() => base64.encode(_guidBytes(windowsLayout: true));

/// Neue GUID in Großbuchstaben mit Bindestrichen
/// (`13B0432C-70F2-458F-B552-BEB4E6C557C3`), wie für `bin/<GUID>.bin`.
String newGuidString() {
  final h = _guidBytes(windowsLayout: false)
      .map((v) => v.toRadixString(16).padLeft(2, '0'))
      .join()
      .toUpperCase();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}'
      '-${h.substring(16, 20)}-${h.substring(20)}';
}
