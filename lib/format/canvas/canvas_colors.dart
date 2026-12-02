// Farben in JSON Canvas: `"1"`–`"6"` (Voreinstellungen, Werte bestimmt die
// App) oder `#rrggbb`. Die Werte der Voreinstellungen sind die von Obsidian
// (helles Design). Reines Dart.

import '../../model/mind_map.dart';

/// Obsidian-Voreinstellungen: 1 rot, 2 orange, 3 gelb, 4 grün, 5 türkis,
/// 6 lila.
const canvasPresetColors = <String, Argb>{
  '1': 0xffe93147,
  '2': 0xffec7500,
  '3': 0xffe0ac00,
  '4': 0xff08b94e,
  '5': 0xff00bfbc,
  '6': 0xff7852ee,
};

/// Farbe aus einem Canvas-Wert, null = keine oder ungültig.
Argb? canvasColorToArgb(Object? v) {
  if (v is! String) return null;
  final preset = canvasPresetColors[v.trim()];
  if (preset != null) return preset;
  var s = v.trim();
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
  if (s.length != 6) return null;
  final rgb = int.tryParse(s, radix: 16);
  return rgb == null ? null : 0xff000000 | rgb;
}

/// Canvas-Wert einer Farbe: eine Voreinstellung, wenn sie genau passt, sonst
/// `#rrggbb` (Alpha fällt weg).
String argbToCanvasColor(Argb argb) {
  final rgb = argb & 0xffffff;
  for (final e in canvasPresetColors.entries) {
    if (e.value & 0xffffff == rgb) return e.key;
  }
  return '#${rgb.toRadixString(16).padLeft(6, '0')}';
}

/// Helle Füllung zu einer Linienfarbe (wie Obsidian Knoten einfärbt).
Argb canvasTint(Argb argb) {
  int mix(int shift) {
    final c = (argb >> shift) & 0xff;
    return (c + (255 - c) * 0.85).round() & 0xff;
  }

  return 0xff000000 | (mix(16) << 16) | (mix(8) << 8) | mix(0);
}

/// Durchscheinende Füllung einer Gruppe (Umrandung) zu ihrer Farbe.
Argb canvasGroupFill(Argb argb) => (argb & 0xffffff) | 0x33000000;
