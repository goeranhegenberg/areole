// Rendert eine Map offscreen als PNG – gleiche Optik wie die Map-Fläche
// (MapPainter), aber ohne Auswahl, Hover, Raster und Animation.
//
//   final png = await renderMapPng(map, maxSize: const Size(320, 220));
//
// Verwendet für `Preview.png` beim Speichern (die Referenz zeigt sie im
// Datei-Dialog) und als Grundlage für den Bild-Export.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../canvas/canvas_controller.dart';
import '../canvas/map_painter.dart';
import '../canvas/viewport.dart';
import '../design/areole_theme.dart';
import '../design/icons/custom_icons.dart';
import '../document/map_document.dart';
import '../layout/layout_config.dart';
import '../layout/text_measurer.dart';
import '../model/mind_map.dart';

/// Größe der Dateivorschau (`Preview.png`): höchstens 320×220.
const kPreviewMaxSize = Size(320, 220);

/// Kleinste erlaubte Bildkante (der .mmap-Writer verlangt ≥ 16 px).
const kMinImageEdge = 16.0;

/// Rendert [map] als PNG, eingepasst in [maxSize] (Seitenverhältnis der Map
/// bleibt erhalten, mindestens 16×16 px).
///
/// [padding] ist der Rand um die Map in Bildpixeln. [maxScale] begrenzt die
/// Vergrößerung kleiner Maps (1.0 = höchstens Originalgröße wie bei 100 %).
/// [pixelRatio] vervielfacht die Auflösung (z. B. 2 für scharfe Exporte).
/// [dark] zeichnet mit der Dunkelmodus-Palette. [imageResolver] liefert Bilder
/// an Zweigen (sonst Platzhalter). [transparent] lässt den Hintergrund weg.
Future<Uint8List> renderMapPng(
  MindMap map, {
  Size maxSize = kPreviewMaxSize,
  bool dark = false,
  double padding = 8,
  double maxScale = 1.0,
  double pixelRatio = 1.0,
  TopicImageResolver? imageResolver,
  TextMeasurer? measurer,
  LayoutConfig config = const LayoutConfig(),
  bool transparent = false,
}) async {
  final image = await renderMapImage(
    map,
    maxSize: maxSize,
    dark: dark,
    padding: padding,
    maxScale: maxScale,
    pixelRatio: pixelRatio,
    imageResolver: imageResolver,
    measurer: measurer,
    config: config,
    transparent: transparent,
  );
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw StateError('Map-Bild konnte nicht als PNG kodiert werden.');
    }
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}

/// Wie [renderMapPng], liefert aber das `ui.Image` (Aufrufer gibt es frei).
Future<ui.Image> renderMapImage(
  MindMap map, {
  Size maxSize = kPreviewMaxSize,
  bool dark = false,
  double padding = 8,
  double maxScale = 1.0,
  double pixelRatio = 1.0,
  TopicImageResolver? imageResolver,
  TextMeasurer? measurer,
  LayoutConfig config = const LayoutConfig(),
  bool transparent = false,
}) async {
  // Eigene Symbole vorher dekodieren (sonst fehlen sie im Bild).
  await CustomIcons.ready(map.customIcons);
  // Eigenes Wegwerf-Dokument: keine Auswahl, kein Hover, keine Animation.
  final doc = MapDocument(map: map);
  final controller =
      MapCanvasController(document: doc, measurer: measurer, config: config)
        ..sproutEnabled = false
        ..showGrid = false
        ..showCollapseButtons = false;
  final texts = TextPainterCache();
  try {
    doc.takeFreshTopics();
    final bounds = controller.layout.bounds;
    final mapW = math.max(1.0, bounds.width);
    final mapH = math.max(1.0, bounds.height);
    final availW = math.max(1.0, maxSize.width - 2 * padding);
    final availH = math.max(1.0, maxSize.height - 2 * padding);
    final scale = math.min(maxScale, math.min(availW / mapW, availH / mapH));
    final width = (mapW * scale + 2 * padding)
        .ceilToDouble()
        .clamp(kMinImageEdge, math.max(kMinImageEdge, maxSize.width))
        .toDouble();
    final height = (mapH * scale + 2 * padding)
        .ceilToDouble()
        .clamp(kMinImageEdge, math.max(kMinImageEdge, maxSize.height))
        .toDouble();
    final size = Size(width, height);

    // Das Sichtfenster kennt nur Zoom ≥ 10 %; kleinere Vorschauen zeichnen
    // auf einer größeren Fläche und verkleinern die Leinwand selbst.
    final vpScale = math.max(scale, CanvasViewport.minScale);
    final shrink = scale / vpScale;
    final paintSize = size / shrink;
    controller.lineDeviceScale = pixelRatio * shrink;
    final vp = controller.viewport..size = paintSize;
    vp.set(vpScale, paintSize.center(Offset.zero) - bounds.center * vpScale);

    final palette = dark ? AreolePalette.dark : AreolePalette.light;
    final painter = MapPainter(
      controller: controller,
      palette: palette,
      texts: texts,
      imageResolver: imageResolver,
      paintBackground: !transparent,
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(pixelRatio * shrink);
    painter.paint(canvas, paintSize);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        (size.width * pixelRatio).round(),
        (size.height * pixelRatio).round(),
      );
    } finally {
      picture.dispose();
    }
  } finally {
    texts.clear();
    controller.dispose();
    doc.dispose();
  }
}
