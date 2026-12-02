// VectorScene → PDF-Vektorgrafik (Paket `pdf`).
//
// [PdfSceneWidget] ist ein pdf-Widget, das die Szene (oder einen Ausschnitt
// davon – Kacheln) in seine Box einpasst. Texte werden als echter Text
// (durchsuchbar, kopierbar) in der Schrift der Fläche geschrieben: die
// Systemschrift des Zweigs (z. B. Segoe UI) wird eingebettet (Teilmenge),
// fehlende Familien/Zeichen fallen auf Inter bzw. Ersatzschriften zurück.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color, FontWeight, Rect;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/rendering.dart' show BoxFit, Matrix4;

import 'system_fonts.dart';
import 'vector_scene.dart';

/// Schriften des PDF-Exports: Inter (gebündelt, alle Schnitte der App) und
/// die Systemschriften, mit denen die Fläche Texte zeichnet (Segoe UI aus
/// .mmap-Dateien, Schriftarten pro Wort …). Fehlt eine Familie oder ein
/// Zeichen darin, springt Inter ein – wie `fontFamilyFallback` der Fläche –
/// und danach eine der [fallbackFamilies].
class PdfFontSet {
  PdfFontSet({
    required this.regular,
    required this.italic,
    required this.medium,
    required this.semiBold,
    required this.bold,
    required this.boldItalic,
    this.system,
    this.assets,
  });

  /// Lädt Inter über [load] (z. B. `rootBundle.load`); Systemschriften kommen
  /// aus [system] (Standard: Schriftordner der Plattform).
  static Future<PdfFontSet> load(
    Future<ByteData> Function(String asset) load, {
    SystemFontFinder? system,
  }) async {
    Future<pw.Font> f(String name) async =>
        pw.Font.ttf(await load('assets/fonts/Inter-$name.ttf'));
    return PdfFontSet(
      regular: await f('Regular'),
      italic: await f('Italic'),
      medium: await f('Medium'),
      semiBold: await f('SemiBold'),
      bold: await f('Bold'),
      boldItalic: await f('BoldItalic'),
      system: system ?? SystemFontFinder.platform,
      assets: load,
    );
  }

  /// Lädt gebündelte Schriften (Selawik als Ersatz für Segoe UI).
  final Future<ByteData> Function(String asset)? assets;

  /// Gebündelte Schnitte der Selawik (keine Kursive; die Fläche neigt sie
  /// ebenfalls nur künstlich).
  static String _selawikAsset(FontWeight w) => w.value >= 700
      ? 'assets/fonts/Selawik-Bold.ttf'
      : w.value >= 600
      ? 'assets/fonts/Selawik-Semibold.ttf'
      : 'assets/fonts/Selawik-Regular.ttf';

  final pw.Font regular;
  final pw.Font italic;
  final pw.Font medium;
  final pw.Font semiBold;
  final pw.Font bold;
  final pw.Font boldItalic;

  /// Quelle der Systemschriften (null = nur Inter).
  final SystemFontFinder? system;

  /// Geladene Systemschnitte je `familie|stärke|kursiv` (null = fehlt).
  final Map<String, _Face?> _faces = {};
  final Map<pw.Font, TtfParser> _parsers = Map.identity();

  /// Systemschriften für Zeichen, die weder die Familie noch Inter hat.
  static const fallbackFamilies = [
    'Segoe UI',
    'Segoe UI Symbol',
    'Arial',
    'DejaVu Sans',
    'Noto Sans',
    'Noto Sans Symbols',
    'Noto Sans Symbols 2',
  ];

  static String _key(String family, FontWeight w, bool italic) =>
      '${family.trim().toLowerCase()}|${w.value}|${italic ? 1 : 0}';

  /// Inter im passenden Schnitt.
  pw.Font pick(FontWeight w, bool isItalic) {
    if (w.value >= 700) return isItalic ? boldItalic : bold;
    if (isItalic) return italic;
    if (w.value >= 600) return semiBold;
    if (w.value >= 500) return medium;
    return regular;
  }

  /// Lädt alle Schriften, die die Texte der [scenes] brauchen (vor dem
  /// Zeichnen, denn `paint` der pdf-Widgets ist synchron).
  Future<void> prepare(Iterable<VectorScene> scenes) async {
    final missing = <int>{};
    final styles = <(FontWeight, bool)>{};
    for (final scene in scenes) {
      for (final t in scene.texts) {
        final fam = t.family;
        styles.add((t.weight, t.italic));
        if (fam != null) await _load(fam, t.weight, t.italic);
        final primary = fam == null ? null : _faces[_key(fam, t.weight, t.italic)];
        final inter = _parser(pick(t.weight, t.italic));
        for (final r in t.text.runes) {
          if (r < 0x20) continue;
          if (primary?.parser.charToGlyphIndexMap.containsKey(r) ?? false) {
            continue;
          }
          if (inter.charToGlyphIndexMap.containsKey(r)) continue;
          missing.add(r);
        }
      }
    }
    if (missing.isEmpty || system == null) return;
    // Ersatzschriften nur laden, wenn Zeichen fehlen.
    for (final fam in fallbackFamilies) {
      for (final (w, it) in styles) {
        await _load(fam, w, it);
      }
    }
  }

  Future<void> _load(String family, FontWeight w, bool italic) async {
    final key = _key(family, w, italic);
    if (_faces.containsKey(key)) return;
    _faces[key] = null;
    var bytes = await system?.load(family, w, italic);
    if (bytes == null &&
        assets != null &&
        family.trim().toLowerCase() == 'selawik') {
      try {
        final data = await assets!(_selawikAsset(w));
        bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } catch (_) {
        // nicht gebündelt (Tests ohne Assets): Inter bleibt
      }
    }
    if (bytes == null) return;
    try {
      final data = ByteData.sublistView(bytes);
      final parser = TtfParser(data);
      if (parser.charToGlyphIndexMap.isEmpty) return;
      final font = pw.Font.ttf(data);
      _parsers[font] = parser;
      _faces[key] = _Face(font, parser);
    } catch (_) {
      // nicht lesbar: Inter bleibt
    }
  }

  TtfParser _parser(pw.Font f) =>
      _parsers[f] ??= TtfParser((f as pw.TtfFont).data);

  /// Eingebettete Schrift für [family] (null/fehlt = Inter).
  pw.Font font(String? family, FontWeight w, bool italic) =>
      (family == null ? null : _faces[_key(family, w, italic)])?.font ??
      pick(w, italic);

  /// Zerlegt [text] in Läufe je Schrift: [family], sonst Inter, sonst eine
  /// der [fallbackFamilies] (Umlaute, ß, € … stehen so immer mit echtem
  /// Glyph im PDF).
  List<(pw.Font, String)> runs(
      String text, String? family, FontWeight w, bool italic) {
    final own = family == null ? null : _faces[_key(family, w, italic)];
    final inter = pick(w, italic);
    final chain = <_Face>[
      ?own,
      _Face(inter, _parser(inter)),
      for (final fam in fallbackFamilies)
        ?_faces[_key(fam, w, italic)],
    ];
    final out = <(pw.Font, String)>[];
    final buf = StringBuffer();
    pw.Font? current;
    for (final r in text.runes) {
      var f = chain.first.font;
      for (final c in chain) {
        if (r < 0x20 || c.parser.charToGlyphIndexMap.containsKey(r)) {
          f = c.font;
          break;
        }
      }
      if (current != null && !identical(f, current)) {
        out.add((current, buf.toString()));
        buf.clear();
      }
      current = f;
      buf.writeCharCode(r);
    }
    if (current != null && buf.isNotEmpty) out.add((current, buf.toString()));
    return out;
  }

  pw.ThemeData get theme => pw.ThemeData.withFont(
        base: regular,
        bold: bold,
        italic: italic,
        boldItalic: boldItalic,
      );
}

class _Face {
  _Face(this.font, this.parser);
  final pw.Font font;
  final TtfParser parser;
}

/// Zeichnet [scene] (Ausschnitt [window] in Map-Koordinaten, Standard = ganze
/// Szene) eingepasst und zentriert in die verfügbare Fläche.
class PdfSceneWidget extends pw.Widget {
  PdfSceneWidget({
    required this.scene,
    required this.fonts,
    Rect? window,
    this.drawBackground = true,
  }) : window = window ?? scene.bounds;

  final VectorScene scene;
  final PdfFontSet fonts;
  final Rect window;
  final bool drawBackground;

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints,
      {bool parentUsesSize = false}) {
    final w = constraints.hasBoundedWidth ? constraints.maxWidth : window.width;
    final h =
        constraints.hasBoundedHeight ? constraints.maxHeight : window.height;
    box = PdfRect(0, 0, w, h);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    final b = box!;
    final s = math.min(b.width / window.width, b.height / window.height);
    final dx = b.left + (b.width - window.width * s) / 2;
    final dyTop = b.top - (b.height - window.height * s) / 2;
    final g = context.canvas;
    g.saveContext();
    // Ausschnitt begrenzen (Kacheln).
    g.drawRect(dx, dyTop - window.height * s, window.width * s, window.height * s);
    g.clipPath();
    // Map-Koordinaten (y nach unten) → PDF (y nach oben).
    g.setTransform(Matrix4.identity()
      ..translateByDouble(dx, dyTop, 0, 1)
      ..scaleByDouble(s, -s, 1, 1)
      ..translateByDouble(-window.left, -window.top, 0, 1));
    paintScene(context, g, scene, fonts,
        background: drawBackground ? scene.background : null, clip: window);
    g.restoreContext();
  }
}

/// Zeichnet alle Elemente; die Transformation muss bereits gesetzt sein
/// (Map-Koordinaten, y nach unten).
void paintScene(
  pw.Context context,
  PdfGraphics g,
  VectorScene scene,
  PdfFontSet fonts, {
  Color? background,
  Rect? clip,
}) {
  final area = clip ?? scene.bounds;
  if (background != null) {
    _withAlpha(g, background, null, () {
      g.setFillColor(_c(background));
      g.drawRect(area.left, area.top, area.width, area.height);
      g.fillPath();
    });
  }
  for (final item in scene.items) {
    switch (item) {
      case VShape():
        if (!item.path.bounds.inflate(item.strokeWidth + 2).overlaps(area)) {
          continue;
        }
        _shape(g, item);
      case VText():
        if (item.origin.dy < area.top - 40 || item.origin.dy > area.bottom + 40) {
          continue;
        }
        _text(context, g, item, fonts);
      case VImage():
        if (!item.rect.overlaps(area)) continue;
        _image(context, g, item);
    }
  }
}

void _path(PdfGraphics g, VPath path) {
  for (final c in path.cmds) {
    switch (c) {
      case VMove(:final p):
        g.moveTo(p.dx, p.dy);
      case VLine(:final p):
        g.lineTo(p.dx, p.dy);
      case VCubic(:final c1, :final c2, :final p):
        g.curveTo(c1.dx, c1.dy, c2.dx, c2.dy, p.dx, p.dy);
      case VClose():
        g.closePath();
    }
  }
}

void _shape(PdfGraphics g, VShape s) {
  if (s.fill != null) {
    _withAlpha(g, s.fill, null, () {
      g.setFillColor(_c(s.fill!));
      _path(g, s.path);
      g.fillPath();
    });
  }
  if (s.stroke != null) {
    _withAlpha(g, null, s.stroke, () {
      g
        ..setStrokeColor(_c(s.stroke!))
        ..setLineWidth(s.strokeWidth)
        ..setLineCap(switch (s.cap) {
          VCap.butt => PdfLineCap.butt,
          VCap.round => PdfLineCap.round,
          VCap.square => PdfLineCap.square,
        })
        ..setLineJoin(switch (s.join) {
          VJoin.miter => PdfLineJoin.miter,
          VJoin.round => PdfLineJoin.round,
          VJoin.bevel => PdfLineJoin.bevel,
        });
      if (s.dash != null) g.setLineDashPattern(s.dash!);
      _path(g, s.path);
      g.strokePath();
      if (s.dash != null) g.setLineDashPattern();
    });
  }
}

void _text(pw.Context context, PdfGraphics g, VText t, PdfFontSet fonts) {
  final runs = [
    for (final (f, s) in fonts.runs(t.text, t.family, t.weight, t.italic))
      (f.getFont(context), s),
  ];
  if (runs.isEmpty) return;
  // Flutter setzt mit Unterschneidung, das pdf-Paket ohne – die Differenz zur
  // gemessenen Breite gleicht der Zeichenabstand aus.
  final widths = [
    for (final (f, s) in runs) f.stringMetrics(s).advanceWidth * t.fontSize,
  ];
  final natural = widths.fold<double>(0, (a, b) => a + b);
  final gaps = t.text.runes.length - 1;
  final charSpace = gaps > 0 && t.width > 0 && (t.width - natural).abs() > 0.3
      ? (t.width - natural) / gaps
      : 0.0;
  _withAlpha(g, t.color, null, () {
    g.saveContext();
    g.setTransform(Matrix4.identity()
      ..translateByDouble(t.origin.dx, t.origin.dy, 0, 1)
      ..scaleByDouble(1, -1, 1, 1));
    g.setFillColor(_c(t.color));
    var x = 0.0;
    for (var i = 0; i < runs.length; i++) {
      final (font, s) = runs[i];
      g.drawString(font, t.fontSize, s, x, 0,
          charSpace: charSpace == 0 ? null : charSpace);
      x += widths[i] + charSpace * s.runes.length;
    }
    if (t.underline || t.strikethrough) {
      final w = t.width > 0 ? t.width : natural;
      g
        ..setStrokeColor(_c(t.color))
        ..setLineWidth(math.max(0.6, t.fontSize / 14));
      if (t.underline) {
        g.drawLine(0, -t.fontSize * 0.12, w, -t.fontSize * 0.12);
      }
      if (t.strikethrough) {
        g.drawLine(0, t.fontSize * 0.3, w, t.fontSize * 0.3);
      }
      g.strokePath();
    }
    g.restoreContext();
  });
}

void _image(pw.Context context, PdfGraphics g, VImage img) {
  final PdfImage pdfImage;
  try {
    pdfImage = pw.MemoryImage(img.bytes)
        .resolve(context, PdfPoint(img.rect.width, img.rect.height));
  } catch (_) {
    return; // unlesbares Bild: weglassen statt den Export abzubrechen
  }
  final r = img.rect;
  g.saveContext();
  if (img.opacity < 0.999) {
    g.setGraphicState(PdfGraphicState(fillOpacity: img.opacity));
  }
  if (img.radius > 0) {
    g.drawRRect(r.left, r.top, r.width, r.height, img.radius, img.radius);
    g.clipPath();
  }
  // Bild „cover" einpassen.
  final iw = pdfImage.width.toDouble(), ih = pdfImage.height.toDouble();
  final s = math.max(r.width / iw, r.height / ih);
  final fill = img.fit == BoxFit.fill;
  final w = fill ? r.width : iw * s, h = fill ? r.height : ih * s;
  final x = r.left + (r.width - w) / 2, y = r.top + (r.height - h) / 2;
  g.setTransform(Matrix4.identity()
    ..translateByDouble(x, y + h, 0, 1)
    ..scaleByDouble(1, -1, 1, 1));
  g.drawImage(pdfImage, 0, 0, w, h);
  g.restoreContext();
}

void _withAlpha(PdfGraphics g, Color? fill, Color? stroke, void Function() f) {
  final fa = fill == null ? 1.0 : fill.a;
  final sa = stroke == null ? 1.0 : stroke.a;
  if (fa >= 0.999 && sa >= 0.999) {
    f();
    return;
  }
  g.saveContext();
  g.setGraphicState(PdfGraphicState(
    fillOpacity: fill == null ? null : fa,
    strokeOpacity: stroke == null ? null : sa,
  ));
  f();
  g.restoreContext();
}

PdfColor _c(Color c) => PdfColor(c.r, c.g, c.b);
