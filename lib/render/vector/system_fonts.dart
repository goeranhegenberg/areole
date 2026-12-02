// Systemschriften für den PDF-Export finden (Segoe UI, Georgia … aus den
// .mmap-Dateien). Das PDF bettet die Schrift ein, mit der die Fläche
// zeichnet – Flutter nimmt dieselbe Systemschrift per Familienname.
//
// Auf Plattformen mit Dateisystem (`dart:io`) werden die üblichen
// Schriftordner einmal durchsucht (Name-Tabelle jeder TrueType-Datei); im Web
// gibt es keine Systemschriften (Inter bleibt).

import 'dart:typed_data';
import 'dart:ui' show FontWeight;

import 'system_fonts_stub.dart'
    if (dart.library.io) 'system_fonts_io.dart' as impl;

/// Ein Schnitt einer Schriftfamilie.
class SystemFontFace {
  const SystemFontFace({
    required this.path,
    required this.family,
    required this.weight,
    required this.italic,
  });

  final String path;
  final String family;

  /// `usWeightClass` (100–900).
  final int weight;
  final bool italic;

  @override
  String toString() => '$family $weight${italic ? ' italic' : ''} ($path)';
}

/// Findet Schriftdateien nach Familienname, Stärke und Lage.
abstract class SystemFontFinder {
  /// Bytes des passendsten Schnitts von [family], null = nicht installiert
  /// (oder nicht einbettbar).
  Future<Uint8List?> load(String family, FontWeight weight, bool italic);

  /// Plattform-Standard (Schriftordner des Systems und des Nutzers).
  static SystemFontFinder get platform => impl.platformFinder();
}

/// Wählt aus [faces] den Schnitt, der [weight]/[italic] am nächsten kommt
/// (Lage zuerst, dann Stärke – wie die Schriftauswahl von Flutter/CSS).
SystemFontFace? bestFace(
    List<SystemFontFace> faces, FontWeight weight, bool italic) {
  if (faces.isEmpty) return null;
  final want = weight.value;
  SystemFontFace? best;
  var bestScore = 1 << 30;
  for (final f in faces) {
    final d = (f.weight - want).abs();
    // Bei gleichem Abstand: ab 500 lieber schwerer, darunter lieber leichter.
    final bias = (want >= 500) == (f.weight >= want) ? 0 : 1;
    final score = (f.italic == italic ? 0 : 100000) + d * 2 + bias;
    if (score < bestScore) {
      bestScore = score;
      best = f;
    }
  }
  return best;
}
