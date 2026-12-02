// Baut aus einem berechneten Layout eine [VectorScene] – über denselben
// Maler wie die Map-Fläche (`MapItemPainter` auf einem `RecordingCanvas`),
// nur ohne Bedien-Elemente (Auswahl, Hover, Raster, „+"-Knöpfe). Formen,
// Linien, Symbole, Tags, Aufgabeninfo, Eigenschaften, Zeichenformat pro Wort,
// Bilder, Verbindungen und Umrandungen sehen dadurch in PNG/SVG/PDF/Vorschau
// genau wie auf der Fläche aus. Gedruckt/exportiert wird wie in der Referenz
// der angezeigte Zustand: eingeklappte Zweige bleiben eingeklappt.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../../canvas/background_paint.dart';
import '../../canvas/map_design.dart';
import '../../canvas/map_item_painter.dart';
import '../../canvas/map_painter.dart' show TextPainterCache;
import '../../canvas/structure_paint.dart';
import '../../canvas/topic_look.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/tokens.dart' show kAreoleFont;
import '../../layout/layout_config.dart';
import '../../layout/layout_engine.dart';
import '../../layout/map_layout.dart';
import '../../layout/text_measurer.dart';
import '../../model/mind_map.dart';
import '../../model/task_rollup.dart';
import 'print_colors.dart';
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
    this.colorMode = PrintColorMode.color,
  });

  /// Farbmodus (Druck/Export): farbig, Graustufen oder Schwarzweiß mit hohem
  /// Kontrast (print_colors.dart). Schwarzweiß zeichnet Farbcodes als Muster,
  /// Aufgaben-Hervorhebungen als Rahmen und hängt eine Legende an.
  final PrintColorMode colorMode;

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
    final mono = colorMode == PrintColorMode.highContrast;
    final marks = mono ? SceneMarks() : null;
    final canvas = RecordingCanvas(items, marks: marks);
    final usedHighlights = <TaskHighlightKind>{};
    final monoBefore = StockIcons.monochrome;
    StockIcons.monochrome = mono;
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
          final bodyStart = items.length;
          painter.body(canvas, b, look);
          if (marks != null) {
            final kind = _monoHighlight(items, bodyStart, b, look, marks);
            if (kind != null) usedHighlights.add(kind);
          }
          painter
            ..content(canvas, b, look)
            ..toggle(canvas, b, look);
        });
      }
      pointers(afterTopics: true);
    } finally {
      _texts.clear();
      StockIcons.monochrome = monoBefore;
    }
    var bounds = layout.bounds.isEmpty
        ? const Rect.fromLTWH(0, 0, 100, 60)
        : layout.bounds;
    if (marks != null) {
      // Legende mit denselben Mustern wie in der Map.
      StockIcons.monochrome = true;
      try {
        final legend = _legend(canvas, layout, bounds, usedHighlights, marks);
        if (legend != null) bounds = bounds.expandToInclude(legend);
      } finally {
        StockIcons.monochrome = monoBefore;
      }
    }
    return applyPrintColors(
      VectorScene(
        bounds: bounds.inflate(margin),
        items: items,
        background: bg,
        title: title ?? map.root.text,
      ),
      colorMode,
      marks: marks,
    );
  }

  /// Schwarzweiß: Aufgaben-Hervorhebung ohne Farbe. Die Füllung wird weiß
  /// (erledigt: hellgrau), überfällig bekommt einen kräftigen, gefährdet einen
  /// gestrichelten Rahmen – Schrift bleibt schwarz auf hell.
  TaskHighlightKind? _monoHighlight(List<VItem> items, int bodyStart,
      TopicBox b, TopicLook look, SceneMarks marks) {
    final h = b.content.highlight;
    final kind = h?.kind;
    if (h == null || kind == null || h.fill == null) return null;
    final fill = Color(h.fill!);
    for (var i = bodyStart; i < items.length; i++) {
      final it = items[i];
      if (it is VShape && it.fill?.toARGB32() == fill.toARGB32()) {
        marks.fill[it] = kind == TaskHighlightKind.completed
            ? const Color(0xFFE0E0E0)
            : const Color(0xFFFFFFFF);
      }
    }
    if (kind == TaskHighlightKind.completed) return kind;
    final ring = VShape(
      VPath.rrect(b.shapeRect.inflate(2.5), look.radius + 2.5),
      stroke: const Color(0xFF000000),
      strokeWidth: kind == TaskHighlightKind.pastDue ? 2.6 : 2.0,
      dash: kind == TaskHighlightKind.atRisk ? const [5, 3] : null,
      join: VJoin.round,
    );
    items.add(ring);
    marks.fixed.add(ring);
    return kind;
  }

  /// Schwarzweiß: Legende unter der Map für Farbcodes (Flaggen, Markierer)
  /// und Aufgaben-Hervorhebungen, die in der Map vorkommen. Liefert ihren
  /// Bereich, null = nichts zu erklären.
  Rect? _legend(RecordingCanvas canvas, MapLayout layout, Rect mapBounds,
      Set<TaskHighlightKind> highlights, SceneMarks marks) {
    final icons = <String>{};
    for (final b in layout.paintOrder) {
      if (b.hidden) continue;
      for (final (urn, _) in b.content.iconRects) {
        if (StockIcons.colorCodeOf(urn) != null) icons.add(urn);
      }
    }
    if (icons.isEmpty && highlights.isEmpty) return null;
    final order = StockIcons.catalog.map((i) => i.urn).toList();
    final sorted = icons.toList()
      ..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
    const ink = Color(0xFF000000);
    TextPainter label(String s, {bool bold = false}) => TextPainter(
          text: TextSpan(
              text: s,
              style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 11,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
                  color: ink)),
          textDirection: TextDirection.ltr,
        )..layout();
    // Einträge: (Muster zeichnen, Text).
    final entries = <(void Function(Rect), String)>[
      for (final urn in sorted)
        ((r) => StockIcons.paint(canvas, r, urn),
            StockIcons.info(urn)?.label ?? urn),
      for (final k in TaskHighlightKind.values)
        if (highlights.contains(k))
          ((r) {
            final box = Rect.fromCenter(center: r.center, width: 22, height: 13);
            final rr = RRect.fromRectAndRadius(box, const Radius.circular(3));
            canvas.drawRRect(
                rr,
                Paint()
                  ..color = k == TaskHighlightKind.completed
                      ? const Color(0xFFE0E0E0)
                      : const Color(0xFFFFFFFF));
            if (k == TaskHighlightKind.completed) {
              canvas.drawRRect(
                  rr,
                  Paint()
                    ..color = const Color(0xFF8C8C8C)
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 0.75);
            } else {
              canvas.items.add(VShape(VPath()..addRRect(rr),
                  stroke: ink,
                  strokeWidth: k == TaskHighlightKind.pastDue ? 2.6 : 2.0,
                  dash: k == TaskHighlightKind.atRisk ? const [5, 3] : null));
            }
          }, switch (k) {
            TaskHighlightKind.pastDue => 'Aufgabe überfällig',
            TaskHighlightKind.atRisk => 'Aufgabe gefährdet',
            TaskHighlightKind.completed => 'Aufgabe erledigt',
          }),
    ];
    final maxWidth = math.max(mapBounds.width, 420.0);
    final top = mapBounds.bottom + 28;
    var x = mapBounds.left, y = top + 20;
    var right = x;
    canvas.mark(() {
      final title = label('Legende', bold: true);
      paintText(canvas, title, Offset(mapBounds.left, top));
      right = mapBounds.left + title.width;
      title.dispose();
      for (final (paintSample, text) in entries) {
        final tp = label(text);
        const sample = 26.0;
        final w = sample + 6 + tp.width;
        if (x > mapBounds.left && x + w > mapBounds.left + maxWidth) {
          x = mapBounds.left;
          y += 22;
        }
        paintSample(Rect.fromLTWH(x, y, sample, 18));
        paintText(canvas, tp, Offset(x + sample + 6, y + 9 - tp.height / 2));
        right = math.max(right, x + w);
        x += w + 20;
        tp.dispose();
      }
    }, fixed: true);
    return Rect.fromLTRB(mapBounds.left, top, right, y + 18);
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
