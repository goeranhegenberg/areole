// Baut aus einem berechneten Layout eine [VectorScene] – über denselben
// Maler wie die Map-Fläche (`MapItemPainter` auf einem `RecordingCanvas`),
// nur ohne Bedien-Elemente (Auswahl, Hover, Raster, „+"-Knöpfe). Formen,
// Linien, Symbole, Tags, Aufgabeninfo, Eigenschaften, Zeichenformat pro Wort,
// Bilder, Verbindungen und Umrandungen sehen dadurch in PNG/SVG/PDF/Vorschau
// genau wie auf der Fläche aus. Gedruckt/exportiert wird wie in der Referenz
// der angezeigte Zustand: eingeklappte Zweige bleiben eingeklappt.

import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../../canvas/background_paint.dart';
import '../../canvas/map_design.dart';
import '../../canvas/map_item_painter.dart';
import '../../canvas/map_painter.dart' show TextPainterCache;
import '../../canvas/structure_paint.dart';
import '../../canvas/topic_look.dart';
import '../../design/areole_theme.dart';
import '../../layout/layout_config.dart';
import '../../layout/layout_engine.dart';
import '../../layout/map_layout.dart';
import '../../layout/text_measurer.dart';
import '../../model/mind_map.dart';
import '../../model/task_rollup.dart';
import 'recording_canvas.dart';
import 'vector_scene.dart';

/// Liefert die Bilddaten (`bin/<id>.bin`) eines Themas, sonst null.
typedef TopicImageBytes = Uint8List? Function(Topic topic);

/// Hintergrund des Exports.
enum SceneBackground {
  /// Map-Hintergrund (Dateifarbe oder Areole-Fläche).
  map,

  /// Reines Weiß (Papier).
  white,

  /// Durchsichtig (PNG/SVG).
  transparent,
}

/// Layout einer Map wie auf der Fläche (`MapCanvasController.layout`):
/// Formen/Linien des Map-Designs, lange Texte nicht gekürzt (Export).
MapLayout layoutMap(
  MindMap map, {
  TextMeasurer? measurer,
  LayoutConfig config = const LayoutConfig(),
}) {
  final engine = LayoutEngine(
    measurer: measurer ?? PainterTextMeasurer(),
    config: config,
  )..style = resolveDesign(map).layout;
  return engine.layout(map);
}

class SceneBuilder {
  SceneBuilder({
    required this.palette,
    this.imageBytes,
    this.background = SceneBackground.map,
    this.margin = 32,
    this.highlights = const {},
    this.hairline = 1,
    this.showRollup = true,
    this.onItems,
  });

  /// Grundpalette (hell/dunkel); die Map-Farben kommen vom Map-Design.
  final AreolePalette palette;
  final TopicImageBytes? imageBytes;
  final SceneBackground background;
  final double margin;

  /// Zusätzliche farbige Markierung einzelner Themen (Vergleichsansicht):
  /// Rahmen in der Farbe um das Thema.
  final Map<String, Color> highlights;

  /// Strichstärke der Haarlinien der Referenz in Map-Einheiten (1 = 1 px bei
  /// 100 %, wie die Fläche bei Zoom 1).
  final double hairline;

  /// Fortschritt der Elternzweige aus den Unterzweigen (wie die Fläche mit
  /// Ansicht → „Fortschritt zusammenfassen").
  final bool showRollup;

  /// Meldet, welche Elemente der Szene (Index von/bis) zu welchem Map-Teil
  /// gehören: `boundary`/`axis` (Zweig-ID), `connector` (Unterzweig-ID),
  /// `pointer` (Anmerkungs-ID), `rel` (Verbindungs-ID), `topic` (Zweig-ID).
  /// Für Exporte, die Teile einzeln bewegen (interaktive HTML-Map).
  final void Function(String kind, String id, int start, int end)? onItems;

  /// Palette des Map-Designs (in [build] gesetzt, wie im `MapPainter`).
  late AreolePalette p;
  late MapDesign design;

  final TextPainterCache _texts = TextPainterCache();

  VectorScene build(MapLayout layout, MindMap map, {String? title}) {
    design = resolveDesign(map);
    p = design.palette(palette);
    final items = <VItem>[];
    final canvas = RecordingCanvas(items);
    final mapBg = mapBackground(map, p);
    final bg = switch (background) {
      SceneBackground.transparent => null,
      SceneBackground.white => const Color(0xFFFFFFFF),
      SceneBackground.map => mapBg,
    };
    final rollup = TaskRollup.of(map);
    final painter = MapItemPainter(
      p: p,
      design: design,
      texts: _texts,
      background: bg ?? mapBg,
      hairline: hairline,
      imagePainter: _image,
      progressOf: (t) => rollup.displayed(t, show: showRollup),
      showCollapseButtons: false,
      hideCollapseSign: map.style?.hideCollapseSign == true,
      tagColors: map.tagColors,
    );
    void mark(String kind, String id, void Function() paint) {
      final s = items.length;
      paint();
      onItems?.call(kind, id, s, items.length);
    }

    try {
      // Hintergrundbild (nur mit Map-Hintergrund, nicht durchsichtig).
      final bgImage = map.backgroundImage;
      final bgBytes = bgImage == null || background != SceneBackground.map
          ? null
          : imageBytes?.call(backgroundImageProxy(bgImage.binId));
      final bgSize = bgBytes == null ? null : imageSizeOf(bgBytes);
      if (bgImage != null && bgBytes != null && bgSize != null) {
        final area = layout.bounds.inflate(margin);
        for (final t in backgroundPlacements(bgImage, bgSize,
            mapBounds: layout.bounds, view: area)) {
          if (!t.rect.overlaps(area)) continue;
          canvas.recordImage(t.rect,
              bgBytes,
              opacity: backgroundOpacity(bgImage),
              fit: bgImage.tile == BackgroundTile.stretchFit
                  ? BoxFit.fill
                  : BoxFit.cover);
        }
      }
      for (final b in layout.boundaries) {
        mark('boundary', b.boundary.topicId, () => painter.boundary(canvas, b));
      }
      for (final a in layout.axes) {
        mark('axis', a.topicId, () => painter.axis(canvas, a));
      }
      for (final c in layout.connectors) {
        mark('connector', c.childId, () => painter.connector(canvas, c));
      }
      void pointers({required bool afterTopics}) {
        for (final cp in layout.callouts) {
          final cb = layout[cp.calloutId];
          if (cb != null &&
              MapItemPainter.pointerAfterTopics(cb) == afterTopics) {
            mark('pointer', cp.calloutId, () => painter.calloutPointer(canvas, cb, cp.tip));
          }
        }
      }

      pointers(afterTopics: false);
      // Verbindungen unter den Zweigen – dieselbe Reihenfolge wie die Fläche.
      for (final r in layout.relationships) {
        mark('rel', r.relationship.id, () => paintRelationship(
              canvas,
              r,
              palette: p,
              design: design,
              texts: _texts,
              selected: false,
              editingLabel: false,
              scale: 1,
            ));
      }
      for (final b in layout.paintOrder) {
        final look = resolveLook(b, p, design: design);
        mark('topic', b.id, () {
          _highlight(items, b, look);
          painter
            ..body(canvas, b, look)
            ..content(canvas, b, look)
            ..toggle(canvas, b, look);
        });
      }
      pointers(afterTopics: true);
    } finally {
      _texts.clear();
    }
    final bounds = layout.bounds.isEmpty
        ? const Rect.fromLTWH(0, 0, 100, 60)
        : layout.bounds;
    return VectorScene(
      bounds: bounds.inflate(margin),
      items: items,
      background: bg,
      title: title ?? map.root.text,
    );
  }

  /// Rahmen der Vergleichsansicht um ein Thema.
  void _highlight(List<VItem> out, TopicBox b, TopicLook look) {
    final hl = highlights[b.id];
    if (hl == null) return;
    final isLine = b.shape == TopicShape.line || b.shape == TopicShape.none;
    final ring = b.rect.inflate(isLine ? 4 : 5);
    out.add(VShape(VPath.rrect(ring, isLine ? 7 : look.radius + 5),
        fill: hl.withValues(alpha: 0.16), stroke: hl, strokeWidth: 2.2));
  }

  /// Bild als eingebettete Bytes (Platzhalter zeichnet der Maler).
  bool _image(Canvas canvas, TopicBox b, Rect r) {
    final bytes = imageBytes?.call(b.topic);
    if (bytes == null || bytes.isEmpty || canvas is! RecordingCanvas) {
      return false;
    }
    canvas.recordImage(r, bytes, radius: 6);
    return true;
  }

  /// Text als Zeilen ([VText]), so umbrochen wie auf der Map-Fläche.
  static List<VText> textLines(String text, TopicTextStyle style, Color color,
      double maxWidth, Offset topLeft) {
    if (text.trim().isEmpty) return const [];
    final tp = TextPainter(
      text: TextSpan(text: text, style: style.toTextStyle(color)),
      textDirection: TextDirection.ltr,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth);
    final out = <VItem>[];
    RecordingCanvas(out).recordText(tp, topLeft);
    tp.dispose();
    return out.cast<VText>();
  }
}
