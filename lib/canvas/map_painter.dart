// Zeichnet eine berechnete Map (MapLayout) auf die Fläche.
//
// Reihenfolge: Hintergrund + Punktraster → Umrandungen → Zeitachsen →
// Verbindungslinien → Callout-Zeiger → Themen → Beziehungspfeile →
// Drag-Vorschau / Rahmen-Auswahl. Alles außerhalb des Sichtfensters wird
// übersprungen.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../design/areole_theme.dart';
import '../design/icons/custom_icons.dart';
import '../design/tokens.dart';
import '../layout/map_layout.dart';
import '../layout/text_measurer.dart';
import '../model/mind_map.dart';
import 'background_paint.dart';
import 'canvas_controller.dart';
import 'drag_drop.dart';
import 'map_design.dart';
import 'map_item_painter.dart';
import 'classic_paint.dart' show kRefMinLineWidth;
import 'quick_add.dart';
import 'structure_paint.dart';
import 'topic_look.dart';

/// Liefert ein dekodiertes Bild zu einem Thema (Format-Schicht), sonst null.
typedef TopicImageResolver = ui.Image? Function(Topic topic);

/// Cache für Text-Layouts (bleibt über Frames erhalten).
class TextPainterCache {
  final Map<String, TextPainter> _cache = {};

  TextPainter get(String text, TextStyle style, double maxWidth) {
    final key = '${style.hashCode}|${maxWidth.toStringAsFixed(1)}|$text';
    final hit = _cache[key];
    if (hit != null) return hit;
    if (_cache.length > 6000) clear();
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth);
    _cache[key] = p;
    return p;
  }

  /// Wie [get], aber für formatierten Text; [key] muss die Formate enthalten.
  TextPainter getSpan(String key, InlineSpan span, double maxWidth) {
    final k = 'span|$key|${maxWidth.toStringAsFixed(1)}';
    final hit = _cache[k];
    if (hit != null) return hit;
    if (_cache.length > 6000) clear();
    final p = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth);
    _cache[k] = p;
    return p;
  }

  void clear() {
    for (final p in _cache.values) {
      p.dispose();
    }
    _cache.clear();
  }
}

/// Kapsel „n" (eingeklappter Zweig, wie die Referenz): Rahmen und Text.
(RRect, TextPainter) classicCountPill(TopicBox b, TextPainterCache texts) {
  final label = b.hiddenCount > 999 ? '999' : '${b.hiddenCount}';
  final tp = texts.get(
    label,
    TextStyle(
      fontFamily: renderFamily('Segoe UI') ?? kAreoleFont,
      fontFamilyFallback: const [kAreoleFont],
      fontSize: 11,
      color: const Color(0xFF000000),
      height: 1,
    ),
    100,
  );
  // Referenz (bei 400 % gemessen): Kapsel 20,75 × 11 px, beginnt 21,25 px
  // hinter der Form, mit dem Linienstück dorthin.
  final w = math.max(TopicBox.refPillMinWidth, tp.width + 14.5);
  const h = TopicBox.refPillHeight;
  final r = b.shapeRect;
  const gap = TopicBox.refPillGap;
  final center = switch (b.childArrangement) {
    BranchSide.left => Offset(r.left - gap - w / 2, b.anchorY),
    BranchSide.down => Offset(r.center.dx, r.bottom + gap + h / 2),
    BranchSide.up => Offset(r.center.dx, r.top - gap - h / 2),
    BranchSide.right || BranchSide.none => Offset(r.right + gap + w / 2, b.anchorY),
  };
  final pill = RRect.fromRectAndRadius(
    Rect.fromCenter(center: center, width: w, height: h),
    const Radius.circular(h / 2),
  );
  return (pill, tp);
}

class MapPainter extends CustomPainter {
  MapPainter({
    required this.controller,
    required this.palette,
    required this.texts,
    this.imageResolver,
    this.paintBackground = true,
  }) : super(
          repaint: Listenable.merge(
              [controller, controller.viewport, CustomIcons.revision]),
        );

  final MapCanvasController controller;
  final AreolePalette palette;
  final TextPainterCache texts;
  final TopicImageResolver? imageResolver;

  /// Hintergrund zeichnen (false = durchsichtig, z. B. PNG-Export).
  final bool paintBackground;

  /// Palette des Map-Designs (in [paint] gesetzt).
  late AreolePalette p;
  late MapDesign design;

  /// Gemeinsamer Maler der Map-Elemente (Fläche und Export, in [paint]).
  late MapItemPainter _items;

  double Function(String id)? get opacityOf => controller.opacityOf;

  static Color _alpha(double o) => Color.fromRGBO(0, 0, 0, o.clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final vp = controller.viewport;
    final layout = controller.layout;
    final doc = controller.document;
    CustomIcons.register(doc.map.customIcons);
    final scale = vp.scale;
    // Nie über die eigene Fläche hinaus malen (Befehlsleiste, Seitenleiste).
    canvas.clipRect(Offset.zero & size);
    design = controller.design;
    p = design.palette(palette);
    final st = controller.structure;

    // Hintergrund (Dateifarbe hat im hellen Modus Vorrang).
    final bg = mapBackground(doc.map, p);
    _items = MapItemPainter(
      p: p,
      design: design,
      texts: texts,
      background: bg,
      // Haarlinie: beim Herauszoomen dünner (mindestens 1 Bildpunkt,
      // dichteabhängig), ab 200 % wächst sie mit dem Zoom (Referenz bei
      // 400 % gemessen: 2 px).
      hairline: math.max(controller.hairlineWidth(scale), kRefMinLineWidth),
      devicePixel: controller.hairlineWidth(scale),
      imagePainter: _drawImage,
      progressOf: controller.displayedProgress,
      showCollapseButtons: controller.showCollapseButtons,
      hideCollapseSign: doc.map.style?.hideCollapseSign == true,
      hoverToggleId: controller.hoverToggleId,
      tagColors: doc.map.tagColors,
    );
    if (paintBackground) {
      canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    }
    if (controller.showGrid && design.grid) {
      _paintGrid(canvas, size, vp.offset, scale);
    }

    canvas.save();
    canvas.translate(vp.offset.dx, vp.offset.dy);
    canvas.scale(scale);
    final visible = vp.visibleMapRect.inflate(60);

    // Hintergrundbild der Map (Referenz: Map-Hintergrund, Wasserzeichen).
    final bgImage = doc.map.backgroundImage;
    if (bgImage != null && paintBackground) {
      final img = (imageResolver ?? controller.imageResolver)
          ?.call(backgroundImageProxy(bgImage.binId));
      if (img != null) {
        paintBackgroundImage(canvas, img, bgImage,
            mapBounds: layout.bounds, view: vp.visibleMapRect, scale: scale);
      }
    }

    for (final b in layout.boundaries) {
      if (b.bounds.overlaps(visible)) {
        _items.boundary(
          canvas,
          b,
          selected: st.selectedBoundaryTopicId == b.boundary.topicId,
          scale: scale,
        );
      }
    }
    for (final a in layout.axes) {
      _items.axis(canvas, a);
    }
    for (final c in layout.connectors) {
      final r = Rect.fromPoints(c.from, c.to).inflate(12);
      if (!r.overlaps(visible)) continue;
      final sprout = controller.sproutProgress(c.childId);
      final fade = opacityOf?.call(c.childId) ?? 1;
      if (fade < 1) canvas.saveLayer(r, Paint()..color = _alpha(fade));
      _items.connector(
        canvas,
        c,
        t: sprout == null
            ? 1
            : Curves.easeOutCubic.transform(sprout.clamp(0.0, 1.0)),
      );
      if (fade < 1) canvas.restore();
    }
    void pointers({required bool afterTopics}) {
      for (final cp in layout.callouts) {
        final cb = layout[cp.calloutId];
        if (cb != null &&
            MapItemPainter.pointerAfterTopics(cb) == afterTopics &&
            cb.rect.inflate(40).overlaps(visible)) {
          _items.calloutPointer(canvas, cb, cp.tip);
        }
      }
    }

    pointers(afterTopics: false);
    // Verbindungen unter den Zweigen (Referenz 17 zeichnet sie ebenso).
    final preview = st.previewRelationship();
    for (final r in layout.relationships) {
      if (!r.bounds.overlaps(visible)) continue;
      final dragging = preview?.relationship.id == r.relationship.id;
      _paintRelationship(
        canvas,
        dragging ? preview! : r,
        scale,
        selected: st.selectedRelationshipId == r.relationship.id,
        editingLabel: st.editingLabelId == r.relationship.id,
      );
    }
    final editing = doc.editingId;
    final selected = doc.selection.toSet();
    final dragging = controller.dragging.toSet();
    for (final b in layout.paintOrder) {
      if (!b.rect.inflate(24).overlaps(visible)) continue;
      final sprout = controller.sproutProgress(b.id);
      final fade = opacityOf?.call(b.id) ?? 1;
      if (fade < 1) {
        canvas.saveLayer(b.rect.inflate(30), Paint()..color = _alpha(fade));
      }
      if (sprout != null) {
        _paintSprouting(canvas, b, sprout, layout, selected, editing);
      } else {
        _paintTopic(
          canvas,
          b,
          selected: selected.contains(b.id),
          hovered: controller.hoverId == b.id,
          editing: editing == b.id,
          dimmed: dragging.contains(b.id),
          scale: scale,
        );
      }
      if (fade < 1) canvas.restore();
    }
    pointers(afterTopics: true);
    for (final o in controller.overlays) {
      o(canvas, layout, scale);
    }
    _paintQuickAdds(canvas);
    _paintImageHandle(canvas, scale);
    // Anfasser der gewählten Verbindung über den Zweigen.
    for (final r in layout.relationships) {
      if (st.selectedRelationshipId != r.relationship.id) continue;
      final g = preview?.relationship.id == r.relationship.id ? preview! : r;
      paintRelationshipHandles(canvas, g, p, scale);
    }
    paintStructureOverlay(
      canvas,
      controller: controller,
      palette: p,
      design: design,
      scale: scale,
    );
    final drop = controller.drop;
    if (drop != null) _paintDrop(canvas, drop, layout, scale);
    final band = controller.rubberBand;
    if (band != null) {
      canvas.drawRect(band, Paint()..color = p.accent.withValues(alpha: 0.08));
      canvas.drawRect(
        band,
        Paint()
          ..color = p.accent.withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / scale,
      );
    }
    canvas.restore();
    _paintHoverCard(canvas, size);
  }

  // ------------------------------------------------------------ Raster

  void _paintGrid(Canvas canvas, Size size, Offset offset, double scale) {
    var step = 24.0;
    while (step * scale < 14) {
      step *= 2;
    }
    final s = step * scale;
    final startX = offset.dx % s;
    final startY = offset.dy % s;
    final cols = (size.width / s).ceil() + 1;
    final rows = (size.height / s).ceil() + 1;
    if (cols * rows > 40000) return;
    final pts = Float32List(cols * rows * 2);
    var i = 0;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        pts[i++] = startX + x * s;
        pts[i++] = startY + y * s;
      }
    }
    canvas.drawRawPoints(
      ui.PointMode.points,
      pts,
      Paint()
        ..color = p.gridDot
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintTopic(
    Canvas canvas,
    TopicBox b, {
    required bool selected,
    required bool hovered,
    required bool editing,
    required bool dimmed,
    required double scale,
  }) {
    final look = resolveLook(b, p, design: design);
    final r = b.rect;
    final isLine = b.shape == TopicShape.line || b.shape == TopicShape.none;

    if (dimmed) {
      canvas.saveLayer(r.inflate(20), Paint()..color = const Color(0x66000000));
    }

    _items.body(canvas, b, look);

    // Auswahl / Hover
    if (selected || hovered) {
      final ring = isLine
          ? RRect.fromRectAndRadius(r.inflate(3), const Radius.circular(6))
          : RRect.fromRectAndRadius(
              r.inflate(3.5),
              Radius.circular(math.min(look.radius + 3.5, r.height / 2 + 3.5)),
            );
      if (selected) {
        if (isLine) {
          canvas.drawRRect(
            ring,
            Paint()..color = p.accent.withValues(alpha: 0.10),
          );
        }
        canvas.drawRRect(
          ring,
          Paint()
            ..color = p.selection
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(2, 1.6 / scale),
        );
      } else {
        canvas.drawRRect(
          ring,
          Paint()
            ..color = p.selection.withValues(alpha: 0.4)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.2, 1 / scale),
        );
      }
    }

    _items.content(canvas, b, look, editing: editing);
    _items.toggle(canvas, b, look, selected: selected, hovered: hovered);
    controller.topicDecorator?.call(canvas, b, p);
    if (dimmed) canvas.restore();
  }

  /// Rahmen und Anfasser zum Skalieren des Bildes am ausgewählten Zweig.
  void _paintImageHandle(Canvas canvas, double scale) {
    final h = controller.imageHandle;
    if (h == null) return;
    var r = h.image;
    final preview = controller.imageResizePreview;
    if (preview != null && preview.$1 == h.id) r = r.topLeft & preview.$2;
    final line = Paint()
      ..color = p.accent.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 / scale;
    if (preview != null) {
      _drawDashed(
        canvas,
        Path()..addRect(r),
        line,
        dash: 4 / scale,
        gap: 3 / scale,
      );
    } else {
      canvas.drawRect(r, line);
    }
    final s = 4.5 / scale;
    final handle = Rect.fromCenter(
      center: r.bottomRight,
      width: s * 2,
      height: s * 2,
    );
    final hr = RRect.fromRectAndRadius(handle, Radius.circular(2 / scale));
    canvas.drawRRect(hr, Paint()..color = p.accent);
    canvas.drawRRect(
      hr,
      Paint()
        ..color = p.canvas
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 / scale,
    );
  }

  /// Vorschau beim Überfahren eines Notiz-/Link-/Anhang-Symbols
  /// (Bildschirmkoordinaten, bleibt bei jedem Zoom lesbar).
  void _paintHoverCard(Canvas canvas, Size size) {
    final hi = controller.hoverIndicator;
    final provider = controller.indicatorPreview;
    if (hi == null || provider == null || controller.dragging.isNotEmpty) {
      return;
    }
    final b = controller.layout[hi.$1];
    if (b == null) return;
    Rect? anchor;
    for (final (k, r) in b.content.indicatorRects) {
      if (k == hi.$2) anchor = b.abs(r);
    }
    if (anchor == null) return;
    final info = provider(b.topic, hi.$2);
    if (info == null) return;
    const maxW = 300.0, pad = 12.0;
    final title = texts.get(
      info.title.toUpperCase(),
      TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: p.textMuted,
      ),
      maxW - pad * 2,
    );
    final bodyText = info.body.length > 600
        ? '${info.body.substring(0, 600)} …'
        : info.body;
    final body = TextPainter(
      text: TextSpan(
        text: bodyText,
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 13,
          height: 1.4,
          color: p.text,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 9,
      ellipsis: '…',
    )..layout(maxWidth: maxW - pad * 2);
    final w = math.max(title.width, body.width) + pad * 2 + 4;
    final h = title.height + 6 + body.height + pad * 2;
    final vp = controller.viewport;
    final a = Rect.fromPoints(
      vp.toScreen(anchor.topLeft),
      vp.toScreen(anchor.bottomRight),
    );
    var left = a.left - 10;
    var top = a.bottom + 8;
    if (left + w > size.width - 8) left = size.width - 8 - w;
    if (top + h > size.height - 8) top = a.top - 8 - h;
    left = math.max(8, left);
    top = math.max(8, top);
    final card = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, w, h),
      const Radius.circular(AreoleRadius.l),
    );
    canvas.drawShadow(
      Path()..addRRect(card),
      const Color(0xFF101820),
      8,
      false,
    );
    canvas.drawRRect(card, Paint()..color = p.chrome);
    canvas.drawRRect(
      card,
      Paint()
        ..color = p.chromeLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(left, top + 12, 3, h - 24),
        topRight: const Radius.circular(2),
        bottomRight: const Radius.circular(2),
      ),
      Paint()..color = p.accent,
    );
    title.paint(canvas, Offset(left + pad + 4, top + pad));
    body.paint(canvas, Offset(left + pad + 4, top + pad + title.height + 6));
    body.dispose();
  }

  /// Bild am Zweig über den Resolver (dekodiertes `ui.Image`).
  bool _drawImage(Canvas canvas, TopicBox b, Rect r) {
    final img = (imageResolver ?? controller.imageResolver)?.call(b.topic);
    if (img == null) return false;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)));
    paintImage(canvas: canvas, rect: r, image: img, fit: BoxFit.cover);
    canvas.restore();
    return true;
  }

  /// Austreiben: Linie wächst aus dem Elternpolster, Thema blüht auf.
  void _paintSprouting(
    Canvas canvas,
    TopicBox b,
    double t,
    MapLayout layout,
    Set<String> selected,
    String? editing,
  ) {
    // Das Thema folgt der wachsenden Linie leicht verzögert.
    final e = Curves.easeOut.transform(((t - 0.25) / 0.75).clamp(0.0, 1.0));
    final anchor = _sproutAnchor(b, layout);
    final s = 0.55 + 0.45 * Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
    canvas.saveLayer(
      b.rect.inflate(30),
      Paint()..color = Color.fromRGBO(0, 0, 0, e),
    );
    canvas.translate(anchor.dx, anchor.dy);
    canvas.scale(s);
    canvas.translate(-anchor.dx, -anchor.dy);
    _paintTopic(
      canvas,
      b,
      selected: selected.contains(b.id),
      hovered: false,
      editing: editing == b.id,
      dimmed: false,
      scale: controller.viewport.scale,
    );
    canvas.restore();
  }

  Offset _sproutAnchor(TopicBox b, MapLayout layout) {
    final r = b.rect;
    return switch (b.side) {
      BranchSide.right => Offset(r.left, b.anchorY),
      BranchSide.left => Offset(r.right, b.anchorY),
      BranchSide.down => Offset(r.center.dx, r.top),
      BranchSide.up => Offset(r.center.dx, r.bottom),
      BranchSide.none => r.center,
    };
  }

  // ------------------------------------------------------------ Schnell-Hinzufügen

  void _paintQuickAdds(Canvas canvas) {
    for (final h in controller.quickAdds) {
      const r = QuickAddHandle.radius;
      if (design.isClassic) {
        // Referenz 17: blaue Raute mit weißem „+" am Auswahlrahmen.
        Path diamond(double d) => Path()
          ..moveTo(h.center.dx, h.center.dy - d)
          ..lineTo(h.center.dx + d, h.center.dy)
          ..lineTo(h.center.dx, h.center.dy + d)
          ..lineTo(h.center.dx - d, h.center.dy)
          ..close();
        canvas.drawPath(diamond(r + 4), Paint()..color = p.canvas);
        canvas.drawPath(
          diamond(r + 2.5),
          Paint()
            ..color = p.accent
            ..strokeJoin = StrokeJoin.round,
        );
      } else {
        canvas.drawCircle(h.center, r + 1.5, Paint()..color = p.canvas);
        canvas.drawCircle(h.center, r, Paint()..color = p.accent);
      }
      final w = Paint()
        ..color = const Color(0xFFFFFFFF)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        h.center - const Offset(3.2, 0),
        h.center + const Offset(3.2, 0),
        w,
      );
      canvas.drawLine(
        h.center - const Offset(0, 3.2),
        h.center + const Offset(0, 3.2),
        w,
      );
    }
  }

  // ------------------------------------------------------------ Beziehungen

  void _paintRelationship(
    Canvas canvas,
    RelationshipGeometry g,
    double scale, {
    required bool selected,
    required bool editingLabel,
  }) {
    paintRelationship(
      canvas,
      g,
      palette: p,
      design: design,
      texts: texts,
      selected: selected,
      editingLabel: editingLabel,
      scale: scale,
      handles: false,
    );
  }

  // ------------------------------------------------------------ Drag & Drop

  void _paintDrop(
    Canvas canvas,
    DropPreview d,
    MapLayout layout,
    double scale,
  ) {
    final accent = p.accent;
    final target = d.targetId == null ? null : layout[d.targetId!];
    final linePaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    if (target != null) {
      final r = target.rect;
      switch (d.kind) {
        case DropKind.child:
          final ring = RRect.fromRectAndRadius(
            r.inflate(5),
            const Radius.circular(12),
          );
          canvas.drawRRect(
            ring,
            Paint()..color = accent.withValues(alpha: 0.10),
          );
          _drawDashed(
            canvas,
            Path()..addRRect(ring),
            linePaint,
            dash: 6,
            gap: 4,
          );
          final from = target.toggleCenter;
          final dx = d.pointer.dx - from.dx;
          canvas.drawPath(
            Path()
              ..moveTo(from.dx, from.dy)
              ..cubicTo(
                from.dx + dx * 0.5,
                from.dy,
                d.pointer.dx - dx * 0.5,
                d.pointer.dy,
                d.pointer.dx,
                d.pointer.dy,
              ),
            linePaint..color = accent.withValues(alpha: 0.7),
          );
        case DropKind.before:
        case DropKind.after:
          final before = d.kind == DropKind.before;
          final bar = target.siblingsHorizontal
              ? Rect.fromLTWH(
                  before ? r.left - 8 : r.right + 5,
                  r.top - 4,
                  3,
                  r.height + 8,
                )
              : Rect.fromLTWH(
                  r.left - 4,
                  before ? r.top - 7 : r.bottom + 4,
                  r.width + 8,
                  3,
                );
          canvas.drawRRect(
            RRect.fromRectAndRadius(bar, const Radius.circular(2)),
            Paint()..color = accent,
          );
          canvas.drawCircle(
            target.siblingsHorizontal ? bar.topCenter : bar.centerLeft,
            4,
            Paint()..color = accent,
          );
        case DropKind.floating:
          break;
      }
    }
    // Geist der gezogenen Themen am Zeiger.
    var y = 0.0;
    for (final id in controller.dragging.take(3)) {
      final b = layout[id];
      if (b == null) continue;
      final ghost = Rect.fromLTWH(
        d.pointer.dx + 14,
        d.pointer.dy + 10 + y,
        math.min(b.size.width, 220),
        math.min(b.size.height, 60),
      );
      final rr = RRect.fromRectAndRadius(ghost, const Radius.circular(9));
      canvas.drawRRect(rr, Paint()..color = p.chrome.withValues(alpha: 0.92));
      canvas.drawRRect(
        rr,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      final tp = texts.get(
        b.topic.text,
        b.content.textStyle.toTextStyle(p.text),
        ghost.width - 16,
      );
      canvas.save();
      canvas.clipRRect(rr);
      tp.paint(canvas, Offset(ghost.left + 8, ghost.center.dy - tp.height / 2));
      canvas.restore();
      y += ghost.height + 4;
    }
  }

  // ------------------------------------------------------------ Hilfen

  void _drawDashed(
    Canvas canvas,
    Path path,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        final e = math.min(d + dash, m.length);
        canvas.drawPath(m.extractPath(d, e), paint);
        d = e + gap;
      }
    }
  }

  @override
  bool shouldRepaint(MapPainter old) =>
      old.palette != palette ||
      old.controller != controller ||
      old.imageResolver != imageResolver;
}
