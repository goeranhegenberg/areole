// Farbmodus für Druck und Export: farbig, Graustufen oder Schwarzweiß mit
// hohem Kontrast. Umgerechnet wird die fertige [VectorScene] – dieselbe für
// Druck, PDF, SVG, EMF, Pixelbilder und Vorschau.
//
// Schwarzweiß (hoher Kontrast) ist auf Lesbarkeit ausgelegt:
// - Schrift und Linien schwarz, Flächen weiß bis sehr hellgrau (Schrift steht
//   immer schwarz auf hell, auch beim dunklen Hauptthema),
// - Symbole ([SceneMarks.glyphs]) hart schwarz/weiß, damit Ziffern und Haken in
//   Symbolen lesbar bleiben,
// - Farbcodes ohne Form (Flaggen, Markierer) zeichnet der SceneBuilder mit
//   Mustern, Aufgaben-Hervorhebungen als Rahmen; beides erklärt eine Legende,
// - Bilder in Graustufen.
// Graustufen rechnet nur jede Farbe in ihre Helligkeit um (wie ein
// Schwarzweiß-Drucker).

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import 'vector_scene.dart';

enum PrintColorMode {
  color('Farbig'),
  grayscale('Graustufen'),
  highContrast('Schwarzweiß (hoher Kontrast)');

  const PrintColorMode(this.label);
  final String label;
}

/// Was der SceneBuilder für die Umrechnung markiert.
class SceneMarks {
  /// Symbole (Marker, Indikatoren): hart schwarz/weiß statt aufgehellt.
  final Set<VItem> glyphs = Set.identity();

  /// Feste Farben (Muster, Legende, Hervorhebungen) – bleiben, wie sie sind.
  final Set<VItem> fixed = Set.identity();

  /// Füllungen mit vorgegebener Ersatzfarbe (z. B. erledigte Aufgaben).
  final Map<VItem, Color> fill = Map.identity();
}

const _black = Color(0xFF000000);
const _white = Color(0xFFFFFFFF);

/// Szene im Farbmodus [mode] ([marks] nur für Schwarzweiß).
VectorScene applyPrintColors(VectorScene scene, PrintColorMode mode,
    {SceneMarks? marks}) {
  if (mode == PrintColorMode.color) return scene;
  final m = marks ?? SceneMarks();
  final mono = mode == PrintColorMode.highContrast;
  final images = <Uint8List, Uint8List>{};
  Uint8List gray(Uint8List b) => images[b] ??= grayscaleImage(b);
  final items = <VItem>[
    for (final it in scene.items)
      switch (it) {
        VShape() => _shape(it, mono, m),
        VText() => _copyText(it,
            mono ? _text(it.color, glyph: m.glyphs.contains(it), fixed: m.fixed.contains(it)) : _gray(it.color)),
        VImage() => VImage(
            rect: it.rect,
            bytes: gray(it.bytes),
            radius: it.radius,
            opacity: it.opacity,
            fit: it.fit),
      },
  ];
  return VectorScene(
    bounds: scene.bounds,
    items: items,
    background: scene.background == null
        ? null
        : (mono ? _white : _gray(scene.background!)),
    title: scene.title,
  );
}

VShape _shape(VShape s, bool mono, SceneMarks m) {
  Color? fill = s.fill, stroke = s.stroke;
  var width = s.strokeWidth;
  if (!mono) {
    fill = fill == null ? null : _gray(fill);
    stroke = stroke == null ? null : _gray(stroke);
  } else if (m.fixed.contains(s)) {
    // Muster/Legende: schon schwarzweiß gezeichnet.
  } else if (m.glyphs.contains(s)) {
    fill = fill == null ? null : _threshold(fill, 0.72);
    stroke = stroke == null ? null : _threshold(stroke, 0.72);
  } else {
    fill = m.fill[s] ?? (fill == null ? null : _tint(fill));
    if (stroke != null) {
      stroke = _line(stroke);
      // Haarlinien sollen auf Papier sichtbar bleiben.
      if (width < 0.75) width = 0.75;
    }
  }
  return VShape(s.path,
      fill: fill,
      stroke: stroke,
      strokeWidth: width,
      dash: s.dash,
      cap: s.cap,
      join: s.join);
}

VText _copyText(VText t, Color color) => VText(
      text: t.text,
      origin: t.origin,
      fontSize: t.fontSize,
      color: color,
      width: t.width,
      weight: t.weight,
      italic: t.italic,
      underline: t.underline,
      strikethrough: t.strikethrough,
      family: t.family,
      letterSpacing: t.letterSpacing,
    );

/// Helligkeit auf weißem Papier (Deckkraft eingerechnet), 0 … 1.
double paperLuminance(Color c) {
  final l = c.computeLuminance();
  return c.a * l + (1 - c.a);
}

Color _gray(Color c) {
  final l = c.computeLuminance();
  // sRGB-Wert passend zur Helligkeit (Gamma), damit Grau so hell wirkt wie
  // die Farbe.
  final v = (l <= 0.0031308 ? l * 12.92 : 1.055 * math.pow(l, 1 / 2.4) - 0.055)
      .clamp(0.0, 1.0);
  return Color.from(alpha: c.a, red: v, green: v, blue: v);
}

/// Text: immer schwarz (in Symbolen hell bleibt hell, z. B. Ziffer im Kreis).
Color _text(Color c, {required bool glyph, required bool fixed}) {
  if (fixed) return c;
  if (glyph) return _threshold(c, 0.5);
  return _black;
}

/// Symbole: schwarz oder weiß.
Color _threshold(Color c, double limit) {
  if (c.a < 0.12) return c.withValues(red: 1, green: 1, blue: 1);
  return paperLuminance(c) < limit ? _black : _white;
}

/// Flächen: weiß bis sehr hellgrau, Deckkraft bleibt (Schatten, Umrandungen).
Color _tint(Color c) {
  final l = c.computeLuminance();
  if (l > 0.93) return Color.from(alpha: c.a, red: 1, green: 1, blue: 1);
  final v = 1 - (1 - l) * 0.16; // 0.84 … 0.99
  return Color.from(alpha: c.a, red: v, green: v, blue: v);
}

/// Linien: schwarz; ganz helle oder fast durchsichtige werden mittelgrau.
Color _line(Color c) {
  if (c.a < 0.15 || paperLuminance(c) > 0.9) return const Color(0xFF8C8C8C);
  return _black;
}

/// Bild in Graustufen (PNG); unlesbare Daten bleiben unverändert.
Uint8List grayscaleImage(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;
    return img.encodePng(img.grayscale(decoded));
  } catch (_) {
    return bytes;
  }
}
