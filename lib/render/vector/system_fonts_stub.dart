// Ohne Dateisystem (Web): keine Systemschriften.

import 'dart:typed_data';
import 'dart:ui' show FontWeight;

import 'system_fonts.dart';

SystemFontFinder platformFinder() => _NoFonts();

class _NoFonts implements SystemFontFinder {
  @override
  Future<Uint8List?> load(String family, FontWeight weight, bool italic) async =>
      null;
}
