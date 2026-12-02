// Layout-Engine: Modell → Rechtecke + Verbindungslinien.
//
// Reine Berechnung ohne Zeichnen. Ablauf:
// 1. Jedes sichtbare Thema wird gemessen ([TopicContent], gecacht pro Thema).
// 2. Bottom-up wird jeder Teilbaum in lokalen Koordinaten angeordnet
//    (Ursprung = linke obere Ecke des Themas, `bounds` = Hülle des Teilbaums).
// 3. Top-down werden absolute Positionen, Linien, Relationen, Umrandungen,
//    Callouts und Floating Topics berechnet.
//
// Das Layout eines Themas kommt aus `Topic.layout`; `TopicLayout.inherit`
// übernimmt die Anordnung des Elternthemas (am Zentralthema: Map).

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show EdgeInsets;

import '../design/icons/task_markers.dart';
import '../model/mind_map.dart';
import '../model/task_highlight.dart';
import '../model/task_rollup.dart';
import 'flow_shapes.dart';
import 'geometry.dart';
import 'layout_config.dart';
import 'layout_style.dart';
import 'map_layout.dart';
import 'property_card.dart';
import 'task_card.dart';
import 'rich_text.dart';
import 'structure_geometry.dart';
import 'text_measurer.dart';
import 'topic_style.dart';

/// Interne Anordnung der Unterthemen eines Themas.
enum _Arr {
  map,
  right,
  left,
  treeRight,
  treeLeft,
  treeUp,
  orgDown,
  orgUp,
  timeline,
}

class _N {
  _N({
    required this.topic,
    required this.kind,
    required this.level,
    required this.side,
    required this.branchIndex,
    required this.shape,
    required this.content,
    required this.arr,
    required this.line,
    this.branchLine,
    this.rs,
    this.family = TopicFamily.map,
    this.arrangement = TopicArrangement.normal,
    this.depth = 0,
  });

  final Topic topic;
  final TopicKind kind;
  final int level;
  BranchSide side;
  final int branchIndex;
  final TopicShape shape;
  final TopicContent content;

  /// Tatsächliche Anordnung der Kinder (nach Heuristiken).
  _Arr arr;
  final Argb? line;

  /// Linienform zu den Unterzweigen (geerbt), null = Map-Design.
  final BranchLineStyle? branchLine;

  /// Wirksamer Stil (klassische Darstellung), sonst null.
  final ResolvedTopicStyle? rs;
  final TopicFamily family;

  /// Organigramm/Zeitachse, in der das Thema liegt, und Tiefe darunter.
  final TopicArrangement arrangement;
  final int depth;
  final List<_N> kids = [];

  /// Liegt neben seinen Geschwistern (Organigramm, Zeitleiste).
  bool sibH = false;

  /// Position relativ zum Ursprung des Elternthemas.
  Offset pos = Offset.zero;

  /// Hülle des Teilbaums relativ zum eigenen Ursprung.
  Rect bounds = Rect.zero;
  int hidden = 0;

  /// Anmerkungen (Callouts) mit ihrer Lage relativ zum eigenen Ursprung –
  /// im Teilbaum reserviert, damit Geschwister Platz machen (wie die Referenz).
  final List<(_N, Offset)> calloutSlots = [];

  /// Zusammenfassung an der Klammer der Umrandung (Lage relativ zum eigenen
  /// Ursprung), null = keine.
  (_N, Offset)? summarySlot;

  /// Zeitachse (relativ): Start-x, End-x, y, Stiel-x.
  double? axisStart, axisEnd, axisY;
  final List<double> ticks = [];

  Size get size => content.size;
  Rect get own => Offset.zero & size;

  double get anchorY => shape == TopicShape.line || shape == TopicShape.none
      ? (content.shapeSize ?? size).height
      : (content.shapeSize ?? size).height / 2;
}

class LayoutEngine {
  LayoutEngine({required this.measurer, this.config = const LayoutConfig()});

  final TextMeasurer measurer;
  final LayoutConfig config;

  /// Vorgaben des Map-Designs (Formen, Verbindungs-/Umrandungsform).
  LayoutStyle style = LayoutStyle.standard;

  /// Stil je Ebene (nur klassische Darstellung, [LayoutStyle.topicStyles]).
  TopicStyleResolver? _resolver;

  /// Klassische Darstellung aktiv.
  bool get _classic => _resolver != null;

  /// Referenz-Maße (gemessen an Exporten der Referenz 17, 96 dpi):
  /// waagerechter Abstand Hauptthema → Hauptzweig bzw. Zweig → Unterzweig
  /// und Länge des Linienstücks bis zum senkrechten Sammelstrich.
  static const refRootGap = 47.0;
  static const refGap = 52.0;
  static const refRootStub = 7.0;

  /// Linienstück Zweig → Sammelstrich der Unterzweige (7 mm, bei 400 %
  /// gemessen: 26,5 px).
  static const refStub = 26.5;

  /// Umrandung (Referenz, bei 400 % gemessen): Abstand zu den Zweigen,
  /// Eckenrundung.
  static const refBoundaryMargin = 10.5;
  static const refBoundaryRadius = 12.0;

  /// Platz, den eine Umrandung oben und unten im Stapel zusätzlich belegt (mm).
  static const refBoundaryPadMm = 5.0;

  /// Anmerkung ohne Offset: Abstand unter dem Besitzer (mm, per COM gemessen).
  static const refCalloutGapMm = 2.0;

  /// Abstand einer ausweichenden freien Anmerkung zum frei positionierten
  /// Hauptzweig (mm, per COM gemessen).
  static const refFloatingGapMm = 4.0;

  /// Kästen unter der Form (Tags, Aufgabeninfo – Referenz 17, gemessen
  /// bei 200 %): Einrückung zur Form, Zeilenhöhe, Ränder, Symbol, Schrift.
  /// Ein Kasten je Art: alle Tags untereinander, ein Etikett-Symbol vorn.
  static const refBelowIndent = 6.5;
  static const refBoxRow = 15.5;
  static const refBoxPadTop = 4.0;
  static const refBoxPadBottom = 3.5;
  static const refBoxPadLeft = 7.0;
  static const refBoxPadRight = 6.0;
  static const refBoxIcon = 13.0;
  static const refBoxGap = 7.7;

  /// Schrift der Kästen: 8 pt (per Bildvergleich bei 400 % gemessen).
  static const refBoxFont = 8 * 4 / 3;

  /// Klassisch: Kästen überdecken die Unterkante der Form um 2 px.
  static const refBelowOverlap = 2.0;

  /// Hinterlegung des Tag-Namens (links/rechts neben dem Text).
  static const refTagInset = 1.5;

  /// Laufweite im klassischen Design (Anteil der Schriftgröße je Zeichen):
  /// das Referenzprogramm setzt Segoe UI gut 3 % weiter, als die Schrift-
  /// datei es vorgibt (Glyphen gleich breit, nur die Abstände größer – per
  /// Bildvergleich bei 400 % gemessen, alle Schriftgrößen gleich).
  static const refLetterSpacing = 0.0125;

  /// Textstil in diesen Kästen.
  static TopicTextStyle refBoxStyle(String? family) => TopicTextStyle(
        fontSize: refBoxFont,
        height: refBoxRow / refBoxFont,
        family: renderFamily(family),
        letterSpacing: refBoxFont * refLetterSpacing,
      );

  /// Klassisches Design: Verschiebung des linken/rechten Innenrands je
  /// Ebene gegenüber Rand + Innenabstand der Datei (px, gemessen).
  static (double, double) refTextInset(TopicKind kind, bool line) =>
      line
          ? (-2.0, 0.0)
          : switch (kind) {
              TopicKind.central => (-0.5, 2.5),
              TopicKind.main => (-1.0, 0.5),
              TopicKind.callout => (-2.0, 1.0),
              TopicKind.floating => (-1.0, 0.0),
              TopicKind.sub => (-0.5, 2.0),
            };

  /// Klassisches Design: Abstand vom Anfang des letzten Symbols vor dem Text
  /// bis zum Text (px) – auf Hauptzweigen deutlich größer.
  static double refIconAdvance(TopicKind kind, bool line) =>
      line ? 23.3 : (kind == TopicKind.main ? 27.2 : 23.6);

  /// Klassisches Design: Einzug der Symbolzeile, Abstand zwischen Symbolen.
  static const refIconInset = 2.3;
  static const refIconGap = 4.1;

  /// Klassisches Design: Notiz-/Link-/Anhang-Symbole stehen rechts neben der
  /// Form (Abstand zur Form, Raster je Symbol, Kantenlänge).
  static const refIndicatorGap = 6.0;
  static const refIndicatorStep = 20.0;
  static const refIndicatorSize = 16.0;

  /// Klassisches Design: Bild am Zweig (Einzug, Abstand zum Text, Zusatz
  /// rechts).
  static const refImageInset = 5.5;
  static const refImageGap = 3.0;
  static const refImageRight = 7.0;

  /// Klassisch: zusätzlicher Innenrand je Seite bei festen Zeilenumbrüchen.
  static const refLineBreakInset = 3.4;

  /// Platzhalter des Hauptthemas ohne Text (Referenzprogramm, deutsch).
  static const refPlaceholderText = 'Hauptthema';

  /// Größe eines Kastens mit [rows] Zeilen und Textbreite [textW].
  static Size refBoxSize(int rows, double textW) => Size(
        refBoxPadLeft + refBoxIcon + refBoxGap + textW + refBoxPadRight,
        refBoxPadTop + rows * refBoxRow + refBoxPadBottom,
      );
  /// Mindestabstand der Hauptzweig-Hülle vom Rand des Hauptthemas (mm).
  static const refMainMinGap = 4.0;

  /// Frei positionierter Hauptzweig: Abstand der inneren Formkante hinter
  /// dem Offset-Punkt (mm, Referenz 17 per COM-Export gemessen).
  static const mainPinInsetMm = 7.3;

  /// Mindestabstand zwischen Teilbäumen mit Unterzweigen (mm).
  static const refSubtreeGap = 7.0;

  /// Aufgaben-Hervorhebung der gerade gelayouteten Map (null = keine).
  TaskHighlighter? _highlighter;

  /// Map-Kalender (Werktage in der Aufgabeninfo-Karte).
  MapCalendar _calendar = MapCalendar.standard;

  /// Kantenlänge der Symbole vor dem Text in der Referenz.
  static const refIcon = 16.0;

  /// Lange Zweigtexte nach so vielen Zeilen mit „…" kürzen (Referenz 24,
  /// voller Text in der Hover-Karte), null = nie kürzen.
  int? maxTextLines;

  /// Zweig, der trotz [maxTextLines] voll angezeigt wird (gerade bearbeitet).
  String? fullTextId;

  /// Nummern der aktuellen Berechnung (Themen-ID → Präfix).
  Map<String, String> _numbers = const {};

  /// Umrandungsform je umrandetem Thema (Platz für den Rand schaffen).
  Map<String, BoundaryShape> _bounded = const {};

  /// Zusammenfassung je umrandetem Thema (nur Klammer-Formen).
  Map<String, Topic> _summaries = const {};

  /// Vorab angeordnete Anmerkungen je Callout-ID (aus [_reserveCallouts]).
  final Map<String, (_N, Offset)> _callouts = {};

  final Map<String, (String, TopicContent)> _contentCache = {};

  /// > 0: Anmerkungen beim Aufbau weglassen (Höhen für den Seitenausgleich).
  int _skipCallouts = 0;

  /// Leert den Inhalts-Cache (z. B. nach Schriftwechsel).
  void clearCache() => _contentCache.clear();

  /// Fortschritts-Rollup der gerade berechneten Map (Elternzweige ohne
  /// eigenen Fortschritt bekommen einen Ring, wenn Unterzweige einen haben).
  TaskRollup? _rollup;

  /// Ansicht → „Berechneten Fortschritt anzeigen": Elternzweige ohne eigenen
  /// Fortschritt bekommen ein Fortschrittssymbol mit dem berechneten Wert
  /// (alle Designs). Zweige, die die Datei als „aufgerollt" markiert
  /// (Referenz: Aufgabeninfo bis hierhin aufrollen), zeigen ihn immer.
  bool showRollup = true;

  /// Flussdiagramm/Konzept-Map (leeres Hauptthema unsichtbar).
  bool _flowchart = false;

  MapLayout layout(MindMap map) {
    _flowchart = map.style?.flowchart == true;
    _rollup = TaskRollup.of(map);
    _highlighter = TaskHighlighter.of(map);
    _calendar = map.workCalendar;
    final ts = style.topicStyles;
    _resolver = ts == null ? null : TopicStyleResolver(ts);
    _numbers = numberLabels(map);
    _callouts.clear();
    _bounded = {
      for (final b in map.boundaries) b.topicId: b.shape ?? style.boundaryShape,
    };
    _summaries = {
      for (final b in map.boundaries)
        if (b.summary != null &&
            (b.shape ?? style.boundaryShape).isSummary &&
            b.topicId != map.root.id)
          b.topicId: b.summary!,
    };
    final boxes = <String, TopicBox>{};
    final order = <TopicBox>[];
    final connectors = <Connector>[];
    final axes = <TimelineAxis>[];
    final calloutPointers = <CalloutPointer>[];
    final nodes = <String, _N>{};

    // --- Hauptbaum
    final root = _build(
      map.root,
      kind: TopicKind.central,
      level: 0,
      side: BranchSide.none,
      branchIndex: -1,
      inherited: _Arr.map,
      line: null,
      boxed: true,
    );
    final rootOrigin = Offset(-root.size.width / 2, -root.size.height / 2);
    _place(root, rootOrigin, null, boxes, order, connectors, axes, nodes);
    final rootCenter = Offset.zero;

    var bounds = root.bounds.shift(rootOrigin);

    // --- Floating Topics
    var autoY = bounds.bottom + config.floatingGap;
    for (final f in map.floatingTopics) {
      final n = _build(
        f,
        kind: TopicKind.floating,
        level: 0,
        side: BranchSide.none,
        branchIndex: -1,
        inherited: _Arr.right,
        line: null,
        boxed: true,
        family: TopicFamily.floating,
      );
      Offset origin;
      if (f.offsetX != null && f.offsetY != null) {
        // Die Referenz verankert freie Anmerkungen an der linken unteren
        // Ecke (per COM `SetOffset`/`GetBoundingRect` und Export gemessen).
        final c = rootCenter + Offset(f.offsetX!, f.offsetY!) * config.mmToPx;
        origin = c - Offset(0, n.size.height);
        if (_classic) origin = _avoidPinnedMain(origin, n.size, map, boxes);
      } else {
        origin = Offset(bounds.left - n.bounds.left, autoY - n.bounds.top);
        autoY += n.bounds.height + config.floatingGap / 2;
      }
      _place(n, origin, null, boxes, order, connectors, axes, nodes);
      bounds = bounds.expandToInclude(n.bounds.shift(origin));
    }

    // --- Callouts (an sichtbaren Themen)
    final owners = order.where((b) => b.topic.callouts.isNotEmpty).toList();
    for (final owner in owners) {
      var stack = 0.0;
      for (final c in owner.topic.callouts) {
        final slot = _callouts[c.id];
        if (slot != null) {
          final (sn, rel) = slot;
          final origin = owner.origin + rel;
          _place(sn, origin, null, boxes, order, connectors, axes, nodes);
          final cb = boxes[c.id]!;
          final r = owner.rect.deflate(2);
          calloutPointers.add(
            CalloutPointer(
              calloutId: c.id,
              ownerId: owner.id,
              tip: _calloutTip(owner, r, cb.rect),
            ),
          );
          bounds = bounds.expandToInclude(sn.bounds.shift(origin));
          continue;
        }
        final n = _build(
          c,
          kind: TopicKind.callout,
          level: 0,
          side: BranchSide.none,
          branchIndex: owner.branchIndex,
          inherited: _Arr.right,
          line: null,
          boxed: true,
          family: TopicFamily.callout,
        );
        Offset origin;
        if (c.offsetX != null && c.offsetY != null) {
          final cc =
              owner.rect.center +
              Offset(c.offsetX!, c.offsetY!) * config.mmToPx;
          origin = cc - Offset(n.size.width / 2, n.size.height / 2);
        } else {
          // Erste freie Position in wachsenden Ringen um das Thema; zuerst
          // nach außen (weg vom Elternthema), dann darüber/darunter.
          final r = owner.rect;
          final w = n.size.width, h = n.size.height;
          final o = owner.side == BranchSide.left ? -1.0 : 1.0;
          final dirs = [
            (o, 0.0),
            (o, -1.0),
            (0.0, -1.0),
            (0.0, 1.0),
            (o, 1.0),
            (-o, -1.0),
            (-o, 0.0),
            (-o, 1.0),
          ];
          bool free(Offset at) {
            final cr = (at & n.size).inflate(6);
            return !order.any((b) => b.rect.overlaps(cr));
          }

          Offset? found;
          for (final dist in const [24.0, 56.0, 96.0, 150.0, 220.0, 320.0]) {
            for (final (dx, dy) in dirs) {
              final cx = r.center.dx + dx * (r.width / 2 + w / 2 + dist);
              final cy =
                  r.center.dy +
                  dy * (r.height / 2 + h / 2 + dist * 0.5) -
                  (dy == 0 ? 8 : 0) -
                  stack;
              final at = Offset(cx - w / 2, cy - h / 2);
              if (free(at)) {
                found = at;
                break;
              }
            }
            if (found != null) break;
          }
          origin =
              found ??
              Offset(
                r.left + math.min(r.width * 0.55, 60),
                r.top - 22 - h - stack,
              );
          stack += n.bounds.height + 10;
        }
        _place(n, origin, null, boxes, order, connectors, axes, nodes);
        final cb = boxes[c.id]!;
        final r = owner.rect.deflate(2);
        calloutPointers.add(
          CalloutPointer(
            calloutId: c.id,
            ownerId: owner.id,
            tip: _calloutTip(owner, r, cb.rect),
          ),
        );
        bounds = bounds.expandToInclude(n.bounds.shift(origin));
      }
    }

    // --- Zusammenfassungen (an der Klammer sichtbarer Umrandungen)
    for (final owner in order.toList()) {
      final slot = nodes[owner.id]?.summarySlot;
      if (slot == null) continue;
      final (sn, rel) = slot;
      final origin = owner.origin + rel;
      _place(sn, origin, null, boxes, order, connectors, axes, nodes);
      bounds = bounds.expandToInclude(sn.bounds.shift(origin));
    }

    // --- Boundaries (vor den Verbindungen: Umrandungen sind Verbindungsenden)
    final hulls = <BoundaryGeometry>[];
    final anchors = <String, TopicBox>{};
    for (final b in map.boundaries) {
      final n = nodes[b.topicId];
      final box = boxes[b.topicId];
      if (n == null || box == null) continue;
      final pts = <Offset>[];
      final shape = b.shape ?? style.boundaryShape;
      if (_classic && !shape.isSummary) {
        pts.addAll(_refBoundaryPoints(n, box, boxes));
      } else {
        void collect(_N node) {
          // Klammer: eng am Teilbaum (Referenz), sonst mit Rand.
          final r = boxes[node.topic.id]!
              .rect
              .inflate(shape.isSummary ? 0 : (node == n ? 12 : 10));
          pts
            ..add(r.topLeft)
            ..add(r.topRight)
            ..add(r.bottomLeft)
            ..add(r.bottomRight);
          node.kids.forEach(collect);
        }

        collect(n);
      }
      var area = Rect.fromPoints(pts.first, pts.first);
      for (final p in pts) {
        area = area.expandToInclude(Rect.fromPoints(p, p));
      }
      final leftSide = box.side == BranchSide.left;
      final path = shape.isSummary
          ? summaryBracket(shape, area, leftSide: leftSide)
          : boundaryOutline(shape, pts,
              radius: _classic ? refBoundaryRadius : 18);
      final hb = path.getBounds().inflate(shape.isSummary ? 4 : 0);
      // Klammer: Fläche mit Rand wie bisher (Treffer, Auswahl).
      final tight = area;
      if (shape.isSummary) area = area.inflate(10);
      hulls.add(BoundaryGeometry(
        boundary: b,
        path: path,
        bounds: hb,
        shape: shape,
        area: area,
        topicLineArgb: box.lineArgb,
      ));
      bounds = bounds.expandToInclude(hb);
      if (b.id != null) {
        anchors[b.id!] =
            _anchorBox(b.id!, shape.isSummary ? hb : area, box.side);
      }
      // Linie von der Spitze der Klammer zur Zusammenfassung.
      final summary = shape.isSummary ? b.summary : null;
      final sbox = summary == null ? null : boxes[summary.id];
      if (sbox != null) {
        final tip =
            summaryBracketTip(shape, tight, leftSide: leftSide);
        final sr = sbox.shapeRect;
        final to = Offset(leftSide ? sr.right : sr.left, sbox.anchorY);
        connectors.add(Connector(
          parentId: b.topicId,
          childId: summary!.id,
          from: tip,
          to: to,
          style: ConnectorStyle.curve,
          side: leftSide ? BranchSide.left : BranchSide.right,
          depth: 1,
          branchIndex: box.branchIndex,
          lineArgb: sbox.lineArgb,
          elbowX: tip.dx,
          stubArgb: sbox.lineArgb,
        ));
      }
    }

    // --- Relationships
    final rels = <RelationshipGeometry>[];
    TopicBox? visibleAncestor(String id) {
      var t = map.findById(id);
      while (t != null) {
        final b = boxes[t.id];
        if (b != null) return b;
        t = map.parentOf(t);
      }
      return null;
    }

    // Verbindungen an Beschriftungen anderer Verbindungen kommen zuletzt
    // (die Beschriftung sitzt in der Mitte der fertigen Verbindung).
    final labelIds = {
      for (final r in map.relationships)
        if (r.labelId != null && r.label.isNotEmpty) r.labelId!,
    };
    bool viaLabel(Relationship r) =>
        labelIds.contains(r.fromId) || labelIds.contains(r.toId);
    final ordered = [
      ...map.relationships.where((r) => !viaLabel(r)),
      ...map.relationships.where(viaLabel),
    ];
    for (final r in ordered) {
      final a = boxes[r.fromId] ?? anchors[r.fromId];
      final b = boxes[r.toId] ?? anchors[r.toId];
      if (a == b && a != null) continue;
      if (a == null || b == null) {
        // Teilverbindung: Stummel vom sichtbaren Ende Richtung eingeklappten
        // Zweig (wie die Referenz).
        final seen = a ?? b;
        final hidden = visibleAncestor(a == null ? r.fromId : r.toId);
        if (seen == null || hidden == null || hidden == seen) continue;
        final dir = unit(hidden.rect.center - seen.rect.center);
        final p0 = rectEdgePoint(seen.rect.inflate(3), hidden.rect.center);
        final p3 = p0 + dir * 34;
        final g = RelationshipGeometry(
          relationship: r,
          p0: a == null ? p3 : p0,
          c1: Offset.lerp(p0, p3, 0.33)!,
          c2: Offset.lerp(p0, p3, 0.66)!,
          p3: a == null ? p0 : p3,
          shape: RelationshipLineShape.straight,
          fromCenter: (a ?? hidden).rect.center,
          toCenter: (b ?? hidden).rect.center,
          partial: true,
        );
        rels.add(g);
        continue;
      }
      final g = _relationship(r, a, b, order);
      rels.add(g);
      if (r.labelId != null && labelIds.contains(r.labelId)) {
        anchors[r.labelId!] = _anchorBox(
            r.labelId!, _labelRect(r.label, g.mid), BranchSide.none);
      }
      bounds = bounds.expandToInclude(g.bounds);
      if (r.dependency != null) {
        bounds = bounds.expandToInclude(
            dependencyIconRect(g.mid, g.p0, g.p3).inflate(2));
      }
    }

    return MapLayout(
      boxes: boxes,
      paintOrder: order,
      connectors: connectors,
      relationships: rels,
      boundaries: hulls,
      axes: axes,
      callouts: calloutPointers,
      bounds: bounds,
    );
  }

  // ------------------------------------------------------------ Aufbau

  _Arr _arrFor(TopicLayout l, BranchSide side, int level) => switch (l) {
    TopicLayout.map =>
      level == 0
          ? _Arr.map
          : (side == BranchSide.left ? _Arr.left : _Arr.right),
    TopicLayout.right => _Arr.right,
    TopicLayout.left => _Arr.left,
    TopicLayout.treeRight => _Arr.treeRight,
    TopicLayout.treeLeft => _Arr.treeLeft,
    TopicLayout.orgChartDown => _Arr.orgDown,
    TopicLayout.orgChartUp => _Arr.orgUp,
    TopicLayout.timeline => _Arr.timeline,
    TopicLayout.inherit => _Arr.right,
  };

  /// Form in den Areole-Designs: ausdrücklich gesetzt, sonst die der Ebene.
  /// Eine Füllung ändert die Form nicht (wie die Referenz: „Linie" mit
  /// Füllung bleibt Linie mit hinterlegter Fläche) – so sehen alle Zweige
  /// einer Ebene gleich aus.
  TopicShape _shape(Topic t, TopicKind kind, int level, bool boxed) {
    if (t.shape != TopicShape.inherit) return t.shape;
    final d = style.shapeFor(kind, level);
    if (d != null && d != TopicShape.inherit) {
      final thin = d == TopicShape.line || d == TopicShape.none;
      // Organigramm/Zeitleiste brauchen eine Box.
      if (thin && boxed && kind == TopicKind.sub) {
        return TopicShape.roundedRectangle;
      }
      return d;
    }
    if (kind == TopicKind.sub && !boxed) return TopicShape.line;
    return TopicShape.roundedRectangle;
  }

  _N _build(
    Topic t, {
    required TopicKind kind,
    required int level,
    required BranchSide side,
    required int branchIndex,
    required _Arr inherited,
    required Argb? line,
    required bool boxed,
    BranchLineStyle? branchLine,
    TopicFamily family = TopicFamily.map,
    TopicArrangement arrangement = TopicArrangement.normal,
    int depth = 0,
  }) {
    final hl = _highlighter?.highlightOf(t);
    final rs = _resolver?.resolve(t, kind, level,
        family: family, arrangement: arrangement, depth: depth, highlight: hl);
    final shape = rs?.shape ?? _shape(t, kind, level, boxed);
    var arr = t.layout == TopicLayout.inherit
        ? (inherited == _Arr.map && level > 0
              ? (side == BranchSide.left ? _Arr.left : _Arr.right)
              : inherited)
        : _arrFor(t.layout, side, level);
    if (arr == _Arr.map && level > 0) arr = _Arr.right;
    final n = _N(
      topic: t,
      kind: kind,
      level: level,
      side: side,
      branchIndex: branchIndex,
      shape: shape,
      content: _content(t, kind, shape, rs, hl),
      arr: arr,
      // Die Referenz vererbt keine Linienfarbe: jede Ebene hat ihre eigene.
      line: rs != null ? rs.line : t.lineColor ?? line,
      branchLine: rs?.branchLine ?? t.branchLine ?? branchLine,
      rs: rs,
      family: family,
      arrangement: arrangement,
      depth: depth,
    );
    if (t.children.isEmpty) {
      n.bounds = n.own;
      return _pad(n);
    }
    if (t.collapsed) {
      // Wie die Referenz: Zahl der verborgenen direkten Unterzweige.
      n.hidden = t.children.length;
      n.bounds = n.own;
      if (_classic && (arr == _Arr.right || arr == _Arr.left)) {
        // Die Kapsel „n" gehört zum Platz des Zweigs (Referenz).
        const w = TopicBox.refPillGap + TopicBox.refPillMinWidth;
        final o = n.own;
        n.bounds = arr == _Arr.left
            ? Rect.fromLTRB(o.left - w, o.top, o.right, o.bottom)
            : Rect.fromLTRB(o.left, o.top, o.right + w, o.bottom);
      }
      return _pad(n);
    }

    final childKind = kind == TopicKind.central
        ? TopicKind.main
        : TopicKind.sub;
    // Organigramm/Zeitachse: eigene Standardformate je Tiefe darunter.
    final (kidArrangement, kidDepth) = switch (arr) {
      _Arr.orgDown || _Arr.orgUp
          when arrangement != TopicArrangement.orgChart =>
        (TopicArrangement.orgChart, 1),
      _Arr.timeline => (TopicArrangement.timeline, 1),
      _ when arrangement != TopicArrangement.normal =>
        (arrangement, depth + 1),
      _ => (TopicArrangement.normal, 0),
    };
    _N child(Topic c, int i, BranchSide s, _Arr inh, {bool boxedKid = false}) =>
        _build(
          c,
          kind: childKind,
          level: level + 1,
          side: s,
          branchIndex: kind == TopicKind.central ? i : branchIndex,
          inherited: inh,
          line: n.line,
          boxed: boxedKid || childKind == TopicKind.main,
          branchLine: n.branchLine,
          family: family,
          arrangement: kidArrangement,
          depth: kidDepth,
        );

    switch (arr) {
      case _Arr.map:
        _arrangeMap(n, child);
      case _Arr.right:
      case _Arr.left:
        final s = arr == _Arr.right ? BranchSide.right : BranchSide.left;
        for (var i = 0; i < t.children.length; i++) {
          n.kids.add(child(t.children[i], i, s, arr));
        }
        _stackHorizontal(n, n.kids, arr == _Arr.right ? 1 : -1);
      case _Arr.treeRight:
      case _Arr.treeLeft:
      case _Arr.treeUp:
        final s = arr == _Arr.treeUp ? BranchSide.up : BranchSide.down;
        for (var i = 0; i < t.children.length; i++) {
          n.kids.add(child(t.children[i], i, s, arr));
        }
        _stackTree(n, arr);
      case _Arr.orgDown:
      case _Arr.orgUp:
        final down = arr == _Arr.orgDown;
        final leafGroup =
            level >= 1 &&
            t.children.length > 1 &&
            t.children.every((c) => c.children.isEmpty || c.collapsed);
        if (leafGroup) {
          // Kompaktes Organigramm: Blatt-Gruppen als Liste unter dem Thema.
          n.arr = down ? _Arr.treeRight : _Arr.treeUp;
          for (var i = 0; i < t.children.length; i++) {
            n.kids.add(
              child(
                t.children[i],
                i,
                down ? BranchSide.down : BranchSide.up,
                n.arr,
                boxedKid: true,
              ),
            );
          }
          _stackTree(n, n.arr);
        } else {
          for (var i = 0; i < t.children.length; i++) {
            n.kids.add(
              child(
                t.children[i],
                i,
                down ? BranchSide.down : BranchSide.up,
                arr,
                boxedKid: true,
              ),
            );
          }
          _stackOrg(n, down);
        }
      case _Arr.timeline:
        for (var i = 0; i < t.children.length; i++) {
          final above = i.isOdd;
          n.kids.add(
            child(
              t.children[i],
              i,
              above ? BranchSide.up : BranchSide.down,
              above ? _Arr.treeUp : _Arr.treeRight,
              boxedKid: true,
            ),
          );
        }
        _stackTimeline(n);
    }
    return _pad(n);
  }

  /// Umrandete Teilbäume bekommen Rand, damit Nachbarn nicht in die
  /// Umrandung ragen (die Referenz rückt sie ebenfalls ab).
  _N _pad(_N n) {
    _reserveCallouts(n);
    final shape = _bounded[n.topic.id];
    if (shape == null) return n;
    final b = n.bounds;
    final summary = _summaries[n.topic.id];
    if (shape.isSummary && summary != null) {
      _reserveSummary(n, summary, shape);
    } else if (shape.isSummary) {
      n.bounds = n.side == BranchSide.left
          ? Rect.fromLTRB(b.left - 30, b.top, b.right, b.bottom)
          : Rect.fromLTRB(b.left, b.top, b.right + 30, b.bottom);
    } else if (_classic) {
      // Referenz (per COM gemessen): eine Umrandung schiebt die Nachbarn
      // oben und unten je 5 mm weiter weg.
      final v = refBoundaryPadMm * config.mmToPx;
      n.bounds = Rect.fromLTRB(b.left - 9, b.top - v, b.right + 9, b.bottom + v);
    } else {
      final m = switch (shape) {
        BoundaryShape.scallops || BoundaryShape.waves => 16.0,
        BoundaryShape.zigzag => 12.0,
        _ => 9.0,
      };
      n.bounds = b.inflate(m);
    }
    return n;
  }

  /// Ordnet die Zusammenfassung hinter der Klammer an (Referenz 17: Format
  /// wie eine Anmerkung, Unterzweige wie deren Unterzweige, mittig zur
  /// Klammer, 11 px hinter ihrer Spitze) und nimmt sie in die Hülle auf.
  void _reserveSummary(_N n, Topic summary, BoundaryShape shape) {
    final left = n.side == BranchSide.left;
    final sn = _build(
      summary,
      kind: TopicKind.callout,
      level: 0,
      side: left ? BranchSide.left : BranchSide.right,
      branchIndex: n.branchIndex,
      inherited: left ? _Arr.left : _Arr.right,
      line: null,
      boxed: true,
      family: TopicFamily.callout,
    );
    // Klammer eng am Teilbaum (wie im Layout unten).
    final tip = summaryBracketTip(shape, n.bounds, leftSide: left);
    final gap = summaryTopicGap(shape);
    final x = left ? tip.dx - gap - sn.size.width : tip.dx + gap;
    final rel = Offset(x, tip.dy - summaryTopicRaise - sn.size.height / 2);
    n.summarySlot = (sn, rel);
    n.bounds = n.bounds.expandToInclude(sn.bounds.shift(rel));
  }

  /// Unsichtbares Verbindungsende (Umrandung, Beschriftung) als [TopicBox].
  TopicBox _anchorBox(String id, Rect r, BranchSide side) => TopicBox(
        topic: Topic(id: id),
        kind: TopicKind.sub,
        level: 1,
        side: side,
        branchIndex: -1,
        shape: TopicShape.rectangle,
        content: TopicContent(
          size: r.size,
          textRect: Rect.zero,
          textStyle: const TopicTextStyle(fontSize: 10),
          maxTextWidth: 0,
          firstLineHeight: 0,
        ),
        origin: r.topLeft,
      );

  /// Kasten der Verbindungs-Beschriftung (wie `structure_paint`: Text +
  /// 30 × 18 px Rand, Segoe UI 10 pt).
  Rect _labelRect(String label, Offset mid) {
    final size = measurer.measure(
      label,
      TopicTextStyle(
        fontSize: 10 * 4 / 3,
        height: 1.33,
        family: renderFamily('Segoe UI'),
      ),
      200,
    );
    return Rect.fromCenter(
        center: mid, width: size.width + 30, height: size.height + 18);
  }

  /// Ordnet die Anmerkungen eines Themas an und nimmt sie in die Hülle des
  /// Teilbaums auf. Ohne Offset sitzen sie über dem Thema (nach außen
  /// versetzt), mit Offset relativ zur Themenmitte.
  void _reserveCallouts(_N n) {
    final t = n.topic;
    if (t.callouts.isEmpty || _skipCallouts > 0) return;
    var top = 0.0;
    // Referenz: mittig unter dem Zweig, 2 mm Abstand. Die Referenz legt
    // mehrere Anmerkungen genau übereinander – Areole stapelt sie lesbar.
    var below = n.size.height + refCalloutGapMm * config.mmToPx;
    for (final c in t.callouts) {
      final cn = _build(
        c,
        kind: TopicKind.callout,
        level: 0,
        side: BranchSide.none,
        branchIndex: n.branchIndex,
        inherited: _Arr.right,
        line: null,
        boxed: true,
        family: TopicFamily.callout,
      );
      Offset rel;
      if (c.offsetX != null && c.offsetY != null) {
        final center = Offset(n.size.width / 2, n.size.height / 2) +
            Offset(c.offsetX!, c.offsetY!) * config.mmToPx;
        rel = center - Offset(cn.size.width / 2, cn.size.height / 2);
      } else if (_classic) {
        rel = Offset(
          n.size.width / 2 - cn.size.width / 2,
          below - cn.bounds.top,
        );
        below += cn.bounds.height + refCalloutGapMm * config.mmToPx;
      } else {
        // Über dem Thema, zur Außenseite versetzt; mehrere stapeln sich.
        final left = n.side == BranchSide.left;
        final x = left
            ? n.size.width * 0.75 - cn.size.width
            : n.size.width * 0.25;
        top -= config.calloutGap + cn.bounds.height;
        rel = Offset(x, top - cn.bounds.top);
      }
      n.calloutSlots.add((cn, rel));
      _callouts[c.id] = (cn, rel);
      // Referenz: die Anmerkung hält nur den Geschwisterabstand.
      n.bounds = n.bounds
          .expandToInclude(cn.bounds.shift(rel).inflate(n.rs != null ? 0 : 4));
    }
  }

  void _arrangeMap(
    _N n,
    _N Function(Topic, int, BranchSide, _Arr, {bool boxedKid}) child,
  ) {
    final kids = n.topic.children;
    // Frei positionierte Hauptzweige (Referenz: Ziehpunkt schwarz) stehen
    // an ihrem Offset; die übrigen verteilt das Auto-Layout.
    bool pinned(Topic k) =>
        k.offsetPinned && k.offsetX != null && k.offsetY != null;
    final free = [
      for (var i = 0; i < kids.length; i++)
        if (!pinned(kids[i])) i,
    ];
    final provisional = <int, _N>{};
    // Höhen für den Seitenausgleich ohne Anmerkungen: Wer eine Anmerkung
    // verschiebt, soll keinen Hauptzweig auf die andere Seite kippen.
    final heights = <int, double>{};
    for (final i in free) {
      if (_hasCallouts(kids[i])) {
        _skipCallouts++;
        heights[i] =
            child(kids[i], i, BranchSide.right, _Arr.right).bounds.height;
        _skipCallouts--;
      }
      provisional[i] = child(kids[i], i, BranchSide.right, _Arr.right);
      heights[i] ??= provisional[i]!.bounds.height;
    }
    // Seite je Hauptzweig wie die Referenz: das Vorzeichen von CX in der Datei
    // gibt sie vor (auch wenn alle Zweige auf einer Seite stehen). Zweige
    // ohne Offset füllen die leichtere Seite auf; ganz ohne Offsets gleicht
    // das Auto-Layout nach Teilbaum-Höhe aus (im Uhrzeigersinn).
    final rightSet = <int>{};
    final placed = [
      for (final i in free)
        if (kids[i].offsetX != null) i,
    ];
    if (placed.isEmpty) {
      final count = free.length;
      final hs = [for (final i in free) heights[i]!];
      final total = hs.fold<double>(0, (a, b) => a + b);
      var best = count, bestDiff = double.infinity, acc = 0.0;
      for (var k = 1; k <= count; k++) {
        acc += hs[k - 1];
        final diff = (acc - (total - acc)).abs();
        if (diff < bestDiff) {
          bestDiff = diff;
          best = k;
        }
      }
      if (count >= 2 && best == count) best = count - 1;
      for (var j = 0; j < best; j++) {
        rightSet.add(free[j]);
      }
    } else {
      var hr = 0.0, hl = 0.0;
      for (final i in placed) {
        if (kids[i].offsetX! >= 0) {
          rightSet.add(i);
          hr += heights[i]!;
        } else {
          hl += heights[i]!;
        }
      }
      for (final i in free) {
        if (kids[i].offsetX != null) continue;
        if (hr <= hl) {
          rightSet.add(i);
          hr += heights[i]!;
        } else {
          hl += heights[i]!;
        }
      }
    }
    final rights = <_N>[
      for (final i in free)
        if (rightSet.contains(i)) provisional[i]!,
    ];
    final lefts = <_N>[
      for (final i in free)
        if (!rightSet.contains(i))
          child(kids[i], i, BranchSide.left, _Arr.left),
    ];
    n.kids
      ..addAll(rights)
      ..addAll(lefts);
    // Rechts oben → unten, links unten → oben (Uhrzeigersinn).
    _stackHorizontal(n, rights, 1, setBounds: false);
    _stackHorizontal(n, lefts.reversed.toList(), -1, setBounds: false);

    // Frei positionierte Hauptzweige: Offset relativ zur Mitte des
    // Hauptthemas in mm; die Form beginnt [mainPinInsetMm] hinter dem Punkt
    // (zur Außenseite), ihre Unterkante liegt auf ihm (Referenz 17).
    final center = Offset(n.size.width / 2, n.size.height / 2);
    final pins = <_N>{};
    for (var i = 0; i < kids.length; i++) {
      final k = kids[i];
      if (!pinned(k)) continue;
      final right = k.offsetX! >= 0;
      final kn = child(k, i, right ? BranchSide.right : BranchSide.left,
          right ? _Arr.right : _Arr.left);
      final at = center + Offset(k.offsetX!, k.offsetY!) * config.mmToPx;
      final inset = mainPinInsetMm * config.mmToPx;
      kn.pos = Offset(
        right ? at.dx + inset : at.dx - inset - kn.size.width,
        at.dy - kn.size.height,
      );
      n.kids.add(kn);
      pins.add(kn);
    }
    if (pins.isNotEmpty) {
      final gap = math.max(_siblingGap(n), refSubtreeGap * config.mmToPx);
      final byIndex = {for (final k in n.kids) k.branchIndex: k};
      bool onRight(int i) => byIndex[i]!.side == BranchSide.right;
      // Reihenfolge von oben nach unten: rechts in Kind-Reihenfolge, links
      // umgekehrt (Uhrzeigersinn).
      final all = [for (var i = 0; i < kids.length; i++) i];
      _avoidPinned([
        for (final i in all)
          if (onRight(i)) byIndex[i]!,
      ], pins, gap);
      _avoidPinned([
        for (final i in all.reversed)
          if (!onRight(i)) byIndex[i]!,
      ], pins, gap);
    }
    _unionBounds(n);
  }

  /// Referenz: Auto-platzierte Hauptzweige weichen frei positionierten
  /// Hauptzweigen derselben Seite aus und behalten dabei ihre Reihenfolge –
  /// was vor einem frei positionierten Zweig steht, rückt darüber, was danach
  /// kommt, darunter (mit Referenz 17 per COM geprüft). Freie Anmerkungen
  /// verdrängen keine Zweige (die Referenz ebenso). [seq] = Hauptzweige einer
  /// Seite von oben nach unten.
  void _avoidPinned(List<_N> seq, Set<_N> pins, double gap) {
    Rect hull(_N k) => k.bounds.shift(k.pos);
    bool xOverlap(Rect a, Rect b) => a.left < b.right && b.left < a.right;
    for (var j = 0; j < seq.length; j++) {
      final p = seq[j];
      if (!pins.contains(p)) continue;
      final pr = hull(p);
      var up = 0.0, down = 0.0;
      for (var i = 0; i < seq.length; i++) {
        if (i == j || pins.contains(seq[i])) continue;
        final r = hull(seq[i]);
        if (!xOverlap(r, pr)) continue;
        if (i < j) {
          up = math.max(up, r.bottom + gap - pr.top);
        } else {
          down = math.max(down, pr.bottom + gap - r.top);
        }
      }
      for (var i = 0; i < seq.length; i++) {
        if (i == j || pins.contains(seq[i])) continue;
        if (i < j && up > 0) seq[i].pos = seq[i].pos.translate(0, -up);
        if (i > j && down > 0) seq[i].pos = seq[i].pos.translate(0, down);
      }
    }
  }

  /// Spitze des Anmerkungs-Zeigers am Besitzer: Referenz 17 zielt auf
  /// die Mitte des Besitzers und endet an dessen Rand; die Areole-Designs
  /// nehmen den nächsten Punkt des Besitzers.
  ///
  /// Referenz-Design (bei 400 % gemessen): die Spitze sitzt auf der Kante
  /// des Besitzers, die zur Anmerkung zeigt, über dem Punkt bei 38,5 % der
  /// Anmerkungsbreite (bzw. -höhe) – dort endet die gerade Seite des Zeigers.
  Offset _calloutTip(TopicBox owner, Rect r, Rect callout) {
    final cc = callout.center;
    if (owner.style == null) {
      return Offset(cc.dx.clamp(r.left, r.right), cc.dy.clamp(r.top, r.bottom));
    }
    final o = owner.rect;
    double along(double a, double b) => a + (b - a) * calloutPointerEnd;
    final x = along(callout.left, callout.right)
        .clamp(o.left + 1, math.max(o.left + 1, o.right - 1))
        .toDouble();
    final y = along(callout.top, callout.bottom)
        .clamp(o.top + 1, math.max(o.top + 1, o.bottom - 1))
        .toDouble();
    if (callout.top >= o.bottom) return Offset(x, o.bottom);
    if (callout.bottom <= o.top) return Offset(x, o.top);
    if (callout.left >= o.right) return Offset(o.right, y);
    if (callout.right <= o.left) return Offset(o.left, y);
    return rectEdgePoint(r, cc);
  }

  /// Zeiger der Anmerkung (Referenz): Fuß von 30 % bis 38,5 % der zugewandten
  /// Kante der Anmerkung.
  static const calloutPointerStart = 0.30;
  static const calloutPointerEnd = 0.385;

  /// Freie Anmerkung weicht frei positionierten Hauptzweigen senkrecht aus
  /// (Referenz per COM: liegt sie auf einem solchen Zweig, rückt sie mit 4 mm
  /// Abstand darüber bzw. darunter – je nachdem, wo ihre Mitte liegt).
  Offset _avoidPinnedMain(
    Offset origin,
    Size size,
    MindMap map,
    Map<String, TopicBox> boxes,
  ) {
    final gap = refFloatingGapMm * config.mmToPx;
    final inset = mainPinInsetMm * config.mmToPx;
    // Platz des Hauptzweigs beginnt am Offset-Punkt vor der Form.
    Rect space(TopicBox b) => b.side == BranchSide.left
        ? Rect.fromLTRB(b.rect.left, b.rect.top, b.rect.right + inset, b.rect.bottom)
        : Rect.fromLTRB(b.rect.left - inset, b.rect.top, b.rect.right, b.rect.bottom);
    final rects = [
      for (final k in map.root.children)
        if (k.offsetPinned && boxes[k.id] != null) space(boxes[k.id]!),
    ];
    var o = origin;
    for (var round = 0; round < 4; round++) {
      final fr = o & size;
      final hit = rects.where((r) => fr.overlaps(r.inflate(gap - 0.01)));
      if (hit.isEmpty) break;
      final r = hit.first;
      o = fr.center.dy <= r.center.dy
          ? Offset(o.dx, r.top - gap - size.height)
          : Offset(o.dx, r.bottom + gap);
    }
    return o;
  }

  /// Eckpunkte einer Umrandung wie in der Referenz: der umrandete Zweig mit
  /// Rand (Hauptzweige zur Innenseite zusätzlich bis zum Offset-Punkt, dort
  /// beginnt ihr Platz), dazu jeder Unterzweig mit Rand, nach außen bis zur
  /// äußersten Kante des Teilbaums verlängert – die Außenkante ist dadurch
  /// gerade, nur die Innenseite folgt der Treppe der Zweige.
  List<Offset> _refBoundaryPoints(
    _N n,
    TopicBox box,
    Map<String, TopicBox> boxes,
  ) {
    const m = refBoundaryMargin;
    final side = box.side;
    final horizontal = side == BranchSide.left || side == BranchSide.right;
    final left = side == BranchSide.left;
    final rects = <Rect>[];
    void collect(_N node) {
      for (final k in node.kids) {
        final b = boxes[k.topic.id];
        if (b == null) continue;
        rects.add(b.rect);
        collect(k);
      }
    }

    collect(n);
    var own = box.rect.inflate(m);
    if (box.level == 1 && box.kind == TopicKind.main && horizontal) {
      final inset = mainPinInsetMm * config.mmToPx;
      own = left
          ? Rect.fromLTRB(own.left, own.top, own.right + inset, own.bottom)
          : Rect.fromLTRB(own.left - inset, own.top, own.right, own.bottom);
    }
    var outer = left ? own.left : own.right;
    for (final r in rects) {
      outer = left ? math.min(outer, r.left - m) : math.max(outer, r.right + m);
    }
    final all = [
      own,
      for (final r in rects)
        if (!horizontal)
          r.inflate(m)
        else if (left)
          Rect.fromLTRB(outer, r.top - m, r.right + m, r.bottom + m)
        else
          Rect.fromLTRB(r.left - m, r.top - m, outer, r.bottom + m),
    ];
    return [
      for (final r in all) ...[
        r.topLeft,
        r.topRight,
        r.bottomLeft,
        r.bottomRight,
      ],
    ];
  }

  /// Hat der sichtbare Teilbaum Anmerkungen?
  bool _hasCallouts(Topic t) =>
      t.callouts.isNotEmpty || (!t.collapsed && t.children.any(_hasCallouts));

  /// Abstand zwischen den Unterzweigen von [n].
  double _siblingGap(_N n) {
    final rs = n.rs;
    return rs != null
        ? rs.siblingDistanceMm * config.mmToPx
        : n.topic.siblingSpacing != null
        ? n.topic.siblingSpacing! * config.mmToPx
        : config.siblingGap(n.level + 1);
  }

  void _stackHorizontal(_N n, List<_N> kids, int dir, {bool setBounds = true}) {
    if (kids.isEmpty) {
      if (setBounds) n.bounds = n.own;
      return;
    }
    final rs = n.rs;
    final gap = _siblingGap(n);
    final h = n.topic.childSpacing != null
        ? math.max(8.0, n.topic.childSpacing! * config.mmToPx)
        : rs != null
        ? (n.kind == TopicKind.central ? refRootGap : refGap)
        : n.kind == TopicKind.central
        ? config.rootGap
        : config.hGap(math.max(n.level, 1));
    // Referenz: Teilbäume mit eigenen Unterzweigen halten mindestens
    // 7 mm Abstand (gemessen; Blätter nur die Geschwister-Distanz).
    double gapAfter(int i) {
      if (rs == null) return gap;
      // Nur wenn beide Unterzweige haben (per COM: Teilbaum neben Blatt
      // hält nur die Geschwister-Distanz, 3,4 mm).
      if (kids[i].kids.isEmpty || kids[i + 1].kids.isEmpty) return gap;
      return math.max(gap, refSubtreeGap * config.mmToPx);
    }

    var total = 0.0;
    for (var i = 0; i < kids.length; i++) {
      total += kids[i].bounds.height + (i + 1 < kids.length ? gapAfter(i) : 0);
    }
    // Kinderblock mittig zum Anker (bei Linien-Form: zur Unterstreichung).
    var y = n.anchorY - total / 2;
    // Referenz 17 (per COM `GetBoundingRect` gemessen): Hauptzweige
    // beginnen 7,3 mm hinter max(|CX|, halbe Breite des Hauptthemas + 4 mm)
    // ab dessen Mitte – CX = ±30 der Packlisten rückt sie also weiter ab.
    final mainAt = rs != null && n.kind == TopicKind.central;
    for (var i = 0; i < kids.length; i++) {
      final k = kids[i];
      final double x;
      if (mainAt) {
        final half = n.size.width / 2;
        final cx = (k.topic.offsetX ?? 0).abs() * config.mmToPx;
        final edge = math.max(cx, half + refMainMinGap * config.mmToPx) +
            mainPinInsetMm * config.mmToPx;
        x = dir > 0 ? half + edge : half - edge - k.size.width;
      } else {
        x = dir > 0 ? n.size.width + h - k.bounds.left : -h - k.bounds.right;
      }
      k.pos = Offset(x, y - k.bounds.top);
      y += k.bounds.height + (i + 1 < kids.length ? gapAfter(i) : 0);
    }
    // Referenz: Sind alle Kinder Blätter, sitzt der Elternzweig mittig
    // zwischen den Anschlusspunkten des ersten und letzten Kindes (nicht
    // zwischen den Rändern – bei Linien-Formen ein Unterschied).
    if (rs != null && kids.every((k) => k.kids.isEmpty)) {
      final first = kids.first.pos.dy + kids.first.anchorY;
      final last = kids.last.pos.dy + kids.last.anchorY;
      final shift = n.anchorY - (first + last) / 2;
      for (final k in kids) {
        k.pos = k.pos.translate(0, shift);
      }
    }
    if (setBounds) _unionBounds(n);
  }

  void _stackTree(_N n, _Arr arr) {
    final gap = config.subSiblingGap + 4;
    if (arr == _Arr.treeUp) {
      var y = -config.treeLevelGap;
      for (final k in n.kids) {
        k.pos = Offset(config.treeIndent - k.bounds.left, y - k.bounds.bottom);
        y -= k.bounds.height + gap;
      }
    } else {
      var y = n.size.height + config.treeLevelGap;
      for (final k in n.kids) {
        final x = arr == _Arr.treeLeft
            ? n.size.width - config.treeIndent - k.bounds.right
            : config.treeIndent - k.bounds.left;
        k.pos = Offset(x, y - k.bounds.top);
        y += k.bounds.height + gap;
      }
    }
    _unionBounds(n);
  }

  void _stackOrg(_N n, bool down) {
    final gap = config.orgSiblingGap;
    final total =
        n.kids.fold<double>(0, (a, k) => a + k.bounds.width) +
        gap * (n.kids.length - 1);
    var x = n.size.width / 2 - total / 2;
    for (final k in n.kids) {
      k.sibH = true;
      final y = down
          ? n.size.height + config.orgLevelGap - k.bounds.top
          : -config.orgLevelGap - k.bounds.bottom;
      k.pos = Offset(x - k.bounds.left, y);
      x += k.bounds.width + gap;
    }
    _unionBounds(n);
  }

  void _stackTimeline(_N n) {
    final axisY = n.size.height / 2;
    final start = n.size.width + config.timelineGap;
    var top = start, bottom = start, last = start - 80;
    for (var i = 0; i < n.kids.length; i++) {
      final k = n.kids[i]..sibH = true;
      final above = i.isOdd;
      final x = math.max(above ? top : bottom, last + 70);
      k.pos = Offset(
        x - k.bounds.left,
        above
            ? axisY - config.timelineStem - k.bounds.bottom
            : axisY + config.timelineStem - k.bounds.top,
      );
      n.ticks.add(k.pos.dx + k.size.width / 2);
      final end = k.pos.dx + k.bounds.right + config.timelineGap;
      if (above) {
        top = end;
      } else {
        bottom = end;
      }
      last = x;
    }
    n.axisStart = n.size.width;
    n.axisEnd = math.max(top, bottom) + 8;
    n.axisY = axisY;
    _unionBounds(n);
    n.bounds = n.bounds.expandToInclude(
      Rect.fromLTRB(n.axisStart!, axisY - 6, n.axisEnd! + 12, axisY + 6),
    );
  }

  void _unionBounds(_N n) {
    var b = n.own;
    for (final k in n.kids) {
      b = b.expandToInclude(k.bounds.shift(k.pos));
    }
    n.bounds = b;
  }

  // ------------------------------------------------------------ Platzierung

  BranchSide _childArrangement(_Arr a) => switch (a) {
    _Arr.left => BranchSide.left,
    _Arr.orgDown || _Arr.treeRight || _Arr.treeLeft => BranchSide.down,
    _Arr.orgUp || _Arr.treeUp => BranchSide.up,
    _ => BranchSide.right,
  };

  void _place(
    _N n,
    Offset origin,
    TopicBox? parent,
    Map<String, TopicBox> boxes,
    List<TopicBox> order,
    List<Connector> connectors,
    List<TimelineAxis> axes,
    Map<String, _N> nodes,
  ) {
    final arrangement = _childArrangement(n.arr);
    final box = TopicBox(
      topic: n.topic,
      kind: n.kind,
      level: n.level,
      side: n.side,
      branchIndex: n.branchIndex,
      shape: n.shape,
      content: n.content,
      origin: origin,
      parentId: parent?.id,
      lineArgb: n.line,
      hiddenCount: n.hidden,
      hidden: _flowchart &&
          n.kind == TopicKind.central &&
          n.topic.children.isEmpty &&
          n.topic.text.trim().isEmpty,
      childArrangement: arrangement,
      siblingsHorizontal: n.sibH,
      style: n.rs,
      family: n.family,
    );
    boxes[n.topic.id] = box;
    nodes[n.topic.id] = n;
    order.add(box);
    if (n.axisStart != null) {
      axes.add(
        TimelineAxis(
          topicId: n.topic.id,
          start: origin + Offset(n.axisStart!, n.axisY!),
          end: origin + Offset(n.axisEnd!, n.axisY!),
          ticks: n.ticks.map((t) => t + origin.dx).toList(),
        ),
      );
    }
    for (final k in n.kids) {
      _place(k, origin + k.pos, box, boxes, order, connectors, axes, nodes);
      connectors.add(_connector(n, box, k, boxes[k.topic.id]!));
    }
  }

  Connector _connector(_N pn, TopicBox p, _N kn, TopicBox k) {
    final pr = p.lineRect, kr = k.lineRect;
    Offset from, to;
    var style = ConnectorStyle.curve;
    double? elbowX, elbowY;
    switch (pn.arr) {
      case _Arr.map:
      case _Arr.right:
      case _Arr.left:
        final right = kr.center.dx >= pr.center.dx;
        if (_classic) {
          // Referenz: Linie aus der Kante des Elternzweigs, waagerechtes
          // Stück bis zum gemeinsamen senkrechten Sammelstrich, von dort
          // (abgerundet) zum Kind.
          final stub = p.kind == TopicKind.central ? refRootStub : refStub;
          from = Offset(right ? pr.right : pr.left, p.anchorY);
          elbowX = right
              ? math.min(from.dx + stub, kr.left)
              : math.max(from.dx - stub, kr.right);
        } else if (p.kind == TopicKind.central) {
          // Hauptäste wachsen aus dem Polster heraus (unter der Füllung beginnen).
          final inset = math.min(pr.width * 0.28, 40.0);
          from = Offset(
            right ? pr.right - inset : pr.left + inset,
            pr.center.dy,
          );
        } else {
          from = Offset(right ? pr.right : pr.left, p.anchorY);
        }
        to = Offset(right ? kr.left : kr.right, k.anchorY);
      case _Arr.treeRight:
      case _Arr.treeLeft:
        style = ConnectorStyle.elbow;
        final left = pn.arr == _Arr.treeLeft;
        final sx = left
            ? pr.right - config.treeStem
            : pr.left + config.treeStem;
        from = Offset(sx, pr.bottom);
        to = Offset(left ? kr.right : kr.left, kr.center.dy);
        elbowX = sx;
      case _Arr.treeUp:
        style = ConnectorStyle.elbow;
        final sx = pr.left + config.treeStem;
        from = Offset(sx, pr.top);
        to = Offset(kr.left, kr.center.dy);
        elbowX = sx;
      case _Arr.orgDown:
        style = ConnectorStyle.elbow;
        from = Offset(pr.center.dx, pr.bottom);
        to = Offset(kr.center.dx, kr.top);
        elbowY = pr.bottom + config.orgLevelGap / 2;
      case _Arr.orgUp:
        style = ConnectorStyle.elbow;
        from = Offset(pr.center.dx, pr.top);
        to = Offset(kr.center.dx, kr.bottom);
        elbowY = pr.top - config.orgLevelGap / 2;
      case _Arr.timeline:
        style = ConnectorStyle.stem;
        final above = kr.center.dy < pr.center.dy;
        from = Offset(kr.center.dx, pr.center.dy);
        to = Offset(kr.center.dx, above ? kr.bottom : kr.top);
    }
    return Connector(
      parentId: p.id,
      childId: k.id,
      from: from,
      to: to,
      style: style,
      side: kn.side,
      depth: kn.level,
      branchIndex: kn.branchIndex,
      lineArgb: kn.line,
      elbowX: elbowX,
      elbowY: elbowY,
      lineStyle: pn.branchLine,
      // Am Hauptthema in der Farbe der Hauptzweige, sonst in der des
      // Elternzweigs (wie die Referenz).
      stubArgb: _classic && p.kind != TopicKind.central ? pn.line : null,
    );
  }

  /// Kontrollpunkte (mm relativ zu den Themenmitten) der automatischen
  /// Linienführung wie in der Referenz – per COM an 19 Verbindungen in
  /// allen Lagen ausgelesen (`GetControlPoints`):
  /// - beide Zweige auf derselben Seite: beide Punkte nach außen, 25 mm
  ///   (ab 30 mm Höhenunterschied 0,4 × Abstand, höchstens 45 mm), je 6 mm
  ///   aufeinander zu (unter 20 mm Höhenunterschied fest +3/−3 mm);
  /// - gegenüberliegende Seiten in derselben Hälfte (beide über oder beide
  ///   unter dem Hauptthema): Bogen nach außen (oben bzw. unten),
  ///   max(13 mm, 0,1 × waagerechter Abstand), 6 mm aufeinander zu;
  /// - sonst: max(13 mm, 0,1 × waagerechter Abstand) und 10 mm jeweils zum
  ///   anderen Zweig hin.
  static (Offset, Offset) refAutoControls(
    TopicBox a,
    TopicBox b,
    Offset rootCenter, {
    double mmToPx = 96 / 25.4,
  }) {
    final d = (b.shapeRect.center - a.shapeRect.center) / mmToPx;
    final sx = d.dx < 0 ? -1.0 : 1.0;
    final sy = d.dy < 0 ? -1.0 : 1.0;
    bool horizontal(BranchSide s) =>
        s == BranchSide.left || s == BranchSide.right;
    if (a.side == b.side && horizontal(a.side) && a.kind != TopicKind.central) {
      final out = a.side == BranchSide.left ? -1.0 : 1.0;
      final h = d.dy.abs();
      final x = out * (h >= 30 ? math.min(0.4 * h, 45.0) : 25.0);
      if (h < 20) return (Offset(x, 3), Offset(x, -3));
      return (Offset(x, 6 * sy), Offset(x, -6 * sy));
    }
    final m = math.max(13.0, 0.1 * d.dx.abs());
    final ya = a.shapeRect.center.dy - rootCenter.dy;
    final yb = b.shapeRect.center.dy - rootCenter.dy;
    if (a.kind != TopicKind.central &&
        b.kind != TopicKind.central &&
        ya * yb > 0) {
      final s = ya < 0 ? -1.0 : 1.0;
      return (Offset(6 * sx, s * m), Offset(-6 * sx, s * m));
    }
    return (Offset(sx * m, 10 * sy), Offset(-sx * m, -10 * sy));
  }

  RelationshipGeometry _relationship(
    Relationship r,
    TopicBox ba,
    TopicBox bb,
    List<TopicBox> obstacles,
  ) {
    // Referenz: Endpunkte an der Form (Aufgabeninfo/Tags darunter verdecken
    // die Linie, sie gehört nicht zum Umriss).
    final a = _classic ? ba.shapeRect : ba.rect, b = _classic ? bb.shapeRect : bb.rect;
    final shape = r.lineShape ?? style.relationshipShape;
    // Referenz: Linie beginnt am Rand, die Pfeilspitze endet knapp davor.
    final gap0 = _classic ? 0.0 : 3.0, gap3 = _classic ? 1.5 : 5.0;
    RelationshipGeometry make(Offset c1, Offset c2) {
      Offset p0, p3;
      switch (shape) {
        case RelationshipLineShape.straight:
          p0 = rectEdgePoint(a.inflate(gap0), b.center);
          p3 = rectEdgePoint(b.inflate(gap3), a.center);
        case RelationshipLineShape.rightAngle:
          // Waagerecht aus der Seitenkante, die zum anderen Thema zeigt.
          final right = b.center.dx >= a.center.dx;
          p0 = Offset(right ? a.right + gap0 : a.left - gap0, a.center.dy);
          p3 = Offset(right ? b.left - gap3 : b.right + gap3, b.center.dy);
        default:
          p0 = rectEdgePoint(a.inflate(gap0), c1);
          p3 = rectEdgePoint(b.inflate(gap3), c2);
      }
      if (_classic) {
        // Referenz: die Kontrollpunkte der Datei gelten ab dem Endpunkt am
        // Zweig (Richtung von der Themenmitte aus); der Scheitel der Kurve
        // erreicht genau diesen Punkt – die Bézier-Punkte liegen 4/3 so weit
        // draußen (am Referenzbild gemessen, z. B. Bogen nach unten 30 mm).
        return RelationshipGeometry.ref(
          relationship: r,
          p0: p0,
          handle1: p0 + (c1 - a.center),
          handle2: p3 + (c2 - b.center),
          p3: p3,
          shape: shape,
          fromCenter: a.center,
          toCenter: b.center,
        );
      }
      return RelationshipGeometry(
        relationship: r,
        p0: p0,
        c1: c1,
        c2: c2,
        p3: p3,
        shape: shape,
        fromCenter: a.center,
        toCenter: b.center,
      );
    }

    // Von Hand geformt: Kontrollpunkte (mm) relativ zu den Themenmitten
    // (Referenz-Design: relativ zu den Endpunkten).
    if (r.manualRoute) {
      return make(
        a.center + Offset(r.control1!.x, r.control1!.y) * config.mmToPx,
        b.center + Offset(r.control2!.x, r.control2!.y) * config.mmToPx,
      );
    }
    if (_classic) {
      final root = obstacles
          .where((o) => o.kind == TopicKind.central)
          .firstOrNull
          ?.rect
          .center;
      final (c1, c2) = refAutoControls(ba, bb, root ?? Offset.zero,
          mmToPx: config.mmToPx);
      return make(a.center + c1 * config.mmToPx, b.center + c2 * config.mmToPx);
    }

    final d = b.center - a.center;
    final len = d.distance;
    final n = unit(Offset(-d.dy, d.dx));
    final bulge = (len * 0.38).clamp(44.0, 180.0);
    // Kontrollpunkte außerhalb der Themen-Rechtecke ansetzen, damit die
    // Kurve nicht über die Texte läuft.
    double ext(Rect r) => r.width / 2 * n.dx.abs() + r.height / 2 * n.dy.abs();
    RelationshipGeometry build(double sign) => make(
          a.center + d * 0.25 + n * (bulge + ext(a)) * sign,
          a.center + d * 0.75 + n * (bulge + ext(b)) * sign,
        );

    // Seite mit weniger überdeckten Themen; bei Gleichstand weg vom
    // Zentralthema (Map-Ursprung), wo meist mehr Platz ist.
    int hits(RelationshipGeometry g) {
      var count = 0;
      for (final m in g.path.computeMetrics()) {
        for (var i = 2; i < 15; i++) {
          final pt = m.getTangentForOffset(m.length * i / 16)?.position;
          if (pt == null) continue;
          for (final o in obstacles) {
            if (o.rect != a && o.rect != b && o.rect.inflate(4).contains(pt)) {
              count++;
              break;
            }
          }
        }
      }
      return count;
    }

    final plus = build(1), minus = build(-1);
    final hp = hits(plus), hm = hits(minus);
    if (hp != hm) return hp < hm ? plus : minus;
    final mid = (a.center + b.center) / 2;
    return (mid + n * bulge).distance >= (mid - n * bulge).distance
        ? plus
        : minus;
  }

  // ------------------------------------------------------------ Inhalt

  /// Kürzt [text] an einer Wortgrenze mit „…", bis er höchstens [maxHeight]
  /// hoch ist (Binärsuche über die Zeichenzahl).
  String truncateToHeight(
    String text,
    TopicTextStyle style,
    double maxW,
    double maxHeight,
  ) {
    String cut(int n) {
      var s = text.substring(0, n);
      final sp = s.lastIndexOf(RegExp(r'\s'));
      if (sp > n * 0.6) s = s.substring(0, sp);
      return '${s.trimRight()} …';
    }

    var lo = 1, hi = text.length;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      if (measurer.measure(cut(mid), style, maxW).height <= maxHeight) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return cut(lo);
  }

  TopicContent _content(
    Topic t,
    TopicKind kind,
    TopicShape shape,
    ResolvedTopicStyle? rs,
    TaskHighlight? hl,
  ) {
    final f = t.font;
    final task = t.task;
    final img0 = t.image;
    // Berechneter Fortschritt an Elternzweigen ohne eigenen Wert (Areole-
    // Ergänzung „Berechneten Fortschritt anzeigen", auch klassisch; aufgerollte
    // Zweige der Referenz zeigen ihn immer).
    final rollupRing = (showRollup || task.rollup) &&
        task.percentage == null &&
        _rollup?.computed(t.id) != null;
    final card = hasTaskCard(task)
        ? taskCardLines(task, DateTime.now(),
            classic: rs != null, calendar: _calendar)
        : null;
    // Klassisch: gefährdet/überfällig → Warnsymbol vor dem Text.
    final alert = rs == null ? TaskAlert.none : classicTaskAlert(hl);
    final overdue = alert != TaskAlert.none;
    // Klassisch: Hauptthema ohne `ap:Text` zeigt den Platzhalter.
    final placeholder = rs != null &&
        kind == TopicKind.central &&
        t.text.isEmpty &&
        t.textMissing;
    final props = propertyCardLines(t);
    final sig =
        '${kind.index}|${shape.index}|${t.text}|${f.size}|${f.bold}|'
        '${f.italic}|${f.underline}|${f.strikethrough}|${f.family}|'
        '${style.fontFamily}|${t.icons.join(',')}|'
        '${task.percentage}|${task.priority}|${task.rollup}|'
        '${t.notesXhtml != null}|'
        '${t.hyperlink != null}|${t.attachments.length}|'
        '${t.moreLinks.length}|${t.comments.length}|${t.label != null}|'
        '${t.reminder != null && !t.reminder!.dismissed}|'
        '${img0?.width}x${img0?.height}|${img0 != null}|${t.imagePosition}|'
        '${t.tags.join('\u0001')}|${fontRangesKey(t.fontRanges)}|'
        '${t.width}|${_numbers[t.id]}|'
        '$rollupRing|${card?.map((l) => l.text).join('/')}|$alert|'
        '${hl?.cacheKey}|'
        '$placeholder|'
        '${t.id == fullTextId ? null : maxTextLines}|'
        '${props.map((l) => '${l.name}${l.value}${l.computed}').join('')}|'
        '${rs?.cacheKey}';
    final cached = _contentCache[t.id];
    if (cached != null && cached.$1 == sig) return cached.$2;

    final mm = config.mmToPx;
    final textStyle = rs != null
        ? TopicTextStyle(
            // Referenz: Punkt → Pixel bei 96 dpi, Zeilenhöhe der Schrift.
            fontSize: rs.fontSizePt * 4 / 3,
            weight: rs.bold ? FontWeight.w700 : FontWeight.w400,
            italic: rs.italic,
            underline: f.underline ?? false,
            strikethrough: f.strikethrough ?? false,
            height: 1.33,
            family: renderFamily(rs.fontFamily),
            letterSpacing: rs.fontSizePt * 4 / 3 * refLetterSpacing,
          )
        : config.textStyle(kind, f, designFamily: style.fontFamily);
    // Breite aus dem Zweig-Format (mm) begrenzt den Umbruch. Referenz 17
    // („Automatische Breite", per COM gemessen): Texte bis zur ≈ 1,3-fachen
    // Design-Breite bleiben einzeilig, längere brechen bei der Breite um;
    // eine am Zweig gesetzte Breite gilt fest.
    // Mit Zeichenformaten zählt die formatierte Breite (größere Wörter).
    final autoW = rs != null && t.width == null && !t.text.contains('\n')
        ? (t.fontRanges.isEmpty
                ? measurer.measure(
                    placeholder ? refPlaceholderText : t.text, textStyle, 4000)
                : measurer.measureRich(t.text, textStyle, t.fontRanges, 4000))
            .width
        : null;
    final maxW = rs != null
        ? (autoW != null && autoW <= rs.widthMm * mm * 1.3
                ? autoW + 1
                : rs.widthMm * mm)
            .clamp(40.0, 4000.0)
        : t.width != null
        ? (t.width! * mm).clamp(40.0, 640.0)
        : config.maxTextWidth(kind);
    var m = t.fontRanges.isEmpty
        ? measurer.measure(t.text, textStyle, maxW)
        : measurer.measureRich(t.text, textStyle, t.fontRanges, maxW);
    // Lange Texte kürzen (Wortgrenze + „…"), Formate entfallen dann.
    String? displayText;
    final lines = t.id == fullTextId ? null : maxTextLines;
    if (lines != null && lines > 0) {
      final limit = textStyle.fontSize * textStyle.height * lines + 0.5;
      if (m.height > limit) {
        displayText = truncateToHeight(t.text, textStyle, maxW, limit);
        m = measurer.measure(displayText, textStyle, maxW);
      }
    }
    if (placeholder) {
      displayText = refPlaceholderText;
      m = measurer.measure(refPlaceholderText, textStyle, maxW);
    }
    final number = _numbers[t.id];
    final numberSize = number == null
        ? null
        : measurer.measure(number, textStyle, 400);
    var (insetL, insetR) =
        rs == null ? (0.0, 0.0) : refTextInset(kind, rs.isLine);
    // Klassisch: Text mit festen Zeilenumbrüchen hat beidseitig mehr Luft.
    if (rs != null && t.text.contains('\n')) {
      insetL += refLineBreakInset;
      insetR += refLineBreakInset;
    }
    final imageRight = rs != null && img0 != null ? refImageRight : 0.0;
    final pad = rs == null
        ? config.padding(kind, shape)
        : rs.isLine
        // Linie: Text direkt über dem Unterstrich (Referenz 17 per COM
        // `GetBoundingRect`: Höhe = Text + Ränder + 0,4 px).
        ? EdgeInsets.fromLTRB(
            rs.marginLeft * mm + 1 + insetL,
            rs.marginTop * mm + 0.2,
            rs.marginRight * mm + 1 + insetR + imageRight,
            rs.marginBottom * mm + 0.2)
        // Form: Ränder + Innenabstand (waagerecht) wie die Referenz, 1,5 px
        // Rand; senkrecht Rand + 0,5 mm (per COM gemessen: Hauptthema,
        // Haupt-/Unterzweig, Anmerkung auf 0,1 px genau).
        : EdgeInsets.fromLTRB(
            (rs.marginLeft + rs.padding) * mm + 1.5 + insetL,
            (rs.marginTop + 0.5) * mm,
            (rs.marginRight + rs.padding) * mm + 1.5 + insetR + imageRight,
            (rs.marginBottom + 0.5) * mm,
          );
    final icon = rs != null ? refIcon : config.iconSize(kind);
    final gap = rs != null ? 5.0 : 4.0;

    final lineH = textStyle.fontSize * textStyle.height;
    // Klassisch: Texthöhe auf ganze Pixel aufgerundet (wie die Referenz).
    final textH = rs != null
        ? math.max(m.height, lineH).ceilToDouble()
        : math.max(m.height, lineH);
    // Klassisch: Breite ohne Aufrunden (das Referenzprogramm rundet nur die
    // Höhe); leerer Text ist dort schmaler.
    final textW = (displayText ?? t.text).isEmpty
        ? (rs != null
              ? textStyle.fontSize * 0.8
              : math.max(m.width, textStyle.fontSize * 1.6))
        : (rs != null ? m.exactWidth : m.width);

    // --- Zeile (Marker · Text · Indikatoren), lokal ab (0, 0)
    // Referenz: Symbole brauchen 0,5 mm Luft darüber und darunter; ohne
    // Symbol bestimmt allein der Text die Höhe.
    final markers = task.percentage != null ||
        overdue ||
        task.rollup ||
        rollupRing ||
        task.priority != null ||
        t.icons.isNotEmpty;
    final rowH = rs == null
        ? math.max(textH, icon)
        : math.max(textH, markers ? icon + mm : 0.0);
    // Klassisch: Text und Symbolzelle (Symbol + 1 mm) unten bündig – so
    // steht der Text neben Symbolen tiefer als mittig (gemessen).
    final textTop = rs != null ? rowH - textH : (rowH - textH) / 2;
    final iconCy = rs != null
        ? rowH - (icon + mm) / 2
        : (textH >= icon ? textTop + m.firstLineHeight / 2 : rowH / 2);
    // Feinlage des Texts ohne Symbole (gemessen, px).
    final textDy = rs == null || markers
        ? 0.0
        : rs.isLine
        ? -0.6
        : switch (kind) {
            TopicKind.callout => 0.5,
            TopicKind.sub => 0.25,
            _ => 0.0,
          };

    var x = rs != null && markers ? refIconInset : 0.0;
    var lastIcon = 0.0;
    Rect? progress, priority, overdueRect, rollupRect;
    final icons = <(String, Rect)>[];
    Rect slot(double s) {
      final r = Rect.fromLTWH(x, iconCy - s / 2, s, s);
      lastIcon = x;
      x += s + (rs != null ? refIconGap : gap);
      return r;
    }

    // Referenz: Priorität vor dem Fortschritt; Areole: Fortschritt vorn.
    if (overdue) overdueRect = slot(icon);
    if (rs != null && task.priority != null) priority = slot(icon);
    if (task.rollup) rollupRect = slot(icon);
    if (task.percentage != null || rollupRing) progress = slot(icon);
    if (rs == null && task.priority != null) priority = slot(icon);
    for (final u in t.icons) {
      icons.add((u, slot(icon)));
    }
    if (rs != null && markers) {
      x = lastIcon + refIconAdvance(kind, rs.isLine);
    } else if (x > 0) {
      x += 1;
    }
    Rect? numberRect;
    if (numberSize != null) {
      numberRect = Rect.fromLTWH(
        x,
        textTop,
        numberSize.width,
        numberSize.firstLineHeight,
      );
      x += numberSize.width + textStyle.fontSize * 0.35;
    }
    final textRect = Rect.fromLTWH(x, textTop + textDy, textW, textH);
    x += textW;
    final indicators = <(TopicIndicator, Rect)>[];
    // Klassisch: Link · Notiz · Anhang rechts neben der Form (siehe unten).
    // Mehrere Links: ein Symbol mit Auswahlliste (wie die Referenz).
    final linkKind = t.moreLinks.isEmpty || t.hyperlink == null
        ? TopicIndicator.link
        : TopicIndicator.links;
    final hasLink = t.hyperlink != null || t.moreLinks.isNotEmpty;
    final kinds = [
      if (rs != null && hasLink) linkKind,
      if (t.notesXhtml != null && t.notesXhtml!.isNotEmpty)
        TopicIndicator.note,
      if (rs == null && hasLink) linkKind,
      if (t.attachments.isNotEmpty) TopicIndicator.attachment,
      if (t.comments.isNotEmpty) TopicIndicator.comment,
      if (t.reminder != null && !t.reminder!.dismissed)
        TopicIndicator.reminder,
      if (t.label != null) TopicIndicator.label,
    ];
    if (rs == null) {
      final ind = icon * 0.82;
      for (final k in kinds) {
        if (indicators.isEmpty) x += 6;
        indicators.add((k, Rect.fromLTWH(x, iconCy - ind / 2, ind, ind)));
        x += ind + 3;
      }
      if (indicators.isNotEmpty) x -= 3;
    }
    var bodyW = x;
    var bodyH = rowH;

    // Referenz: Tags, Aufgabeninfo und Eigenschaften hängen als Kästen
    // unter der Form (leicht eingerückt), nicht in ihr.
    final below = rs != null;
    var belowW = 0.0, belowH = 0.0;
    Rect placeBelow(double w, double h) {
      final r = Rect.fromLTWH(0, belowH == 0 ? 0 : belowH + 2, w, h);
      belowW = math.max(belowW, w);
      belowH = r.bottom;
      return r;
    }

    // --- Tags (`TextLabels` der Datei) als Etiketten unter dem Text
    final tags = <(String, Rect)>[];
    final tagFont = rs != null
        ? refBoxFont
        : kind == TopicKind.central
        ? 11.5
        : 10.5;
    if (t.tags.isNotEmpty && below) {
      // Ein Kasten: Etikett-Symbol, darunter/daneben je Tag eine Zeile mit
      // farbig hinterlegtem Namen. Rechteck je Tag = seine Zeile (volle
      // Kastenbreite; erste/letzte Zeile reichen bis an den Rand).
      final tagStyle = refBoxStyle(rs.fontFamily);
      var tw = 0.0;
      for (final tag in t.tags) {
        tw = math.max(tw, measurer.measure(tag, tagStyle, 400).width);
      }
      final size = refBoxSize(t.tags.length, tw + refTagInset * 2);
      final box = placeBelow(size.width, size.height);
      for (var i = 0; i < t.tags.length; i++) {
        final top = i == 0 ? box.top : box.top + refBoxPadTop + i * refBoxRow;
        final bottom = i == t.tags.length - 1
            ? box.bottom
            : box.top + refBoxPadTop + (i + 1) * refBoxRow;
        tags.add((t.tags[i], Rect.fromLTRB(box.left, top, box.right, bottom)));
      }
    } else if (t.tags.isNotEmpty) {
      final tagStyle = TopicTextStyle(
        fontSize: tagFont,
        weight: FontWeight.w500,
        height: 1.2,
      );
      const tagGap = 4.0, tagPadH = 6.0, tagH = 17.0;
      final wrapW = math.max(maxW, textW);
      var tx = textRect.left, ty = rowH + 5;
      for (final tag in t.tags) {
        final w = measurer.measure(tag, tagStyle, 400).width + tagPadH * 2;
        if (tx > textRect.left && tx + w > textRect.left + wrapW) {
          tx = textRect.left;
          ty += tagH + tagGap;
        }
        tags.add((tag, Rect.fromLTWH(tx, ty, w, tagH)));
        tx += w + tagGap;
        bodyW = math.max(bodyW, tx - tagGap);
      }
      bodyH = ty + tagH;
    }

    // --- Aufgabeninfo-Karte unter Text und Tags (Referenz: Kasten unter
    // dem Zweig).
    Rect? cardRect;
    if (card != null && card.isNotEmpty && below) {
      // Referenz: gleicher Kasten wie die Tags (Symbol je Zeile).
      final cardStyle = refBoxStyle(rs.fontFamily);
      var w = 0.0;
      for (final l in card) {
        w = math.max(w, measurer.measure(l.text, cardStyle, 400).width);
      }
      final size = refBoxSize(card.length, w);
      cardRect = placeBelow(size.width, size.height);
    } else if (card != null && card.isNotEmpty) {
      const cardStyle = TopicTextStyle(fontSize: taskCardFontSize, height: 1.3);
      var w = 0.0;
      for (final l in card) {
        w = math.max(w, measurer.measure(l.text, cardStyle, 400).width);
      }
      final cw = taskCardPadH * 2 + taskCardIcon + taskCardGap + w;
      final ch = taskCardPadV * 2 + card.length * taskCardLineH;
      cardRect = Rect.fromLTWH(0, bodyH + 5, cw, ch);
      bodyW = math.max(bodyW, cw);
      bodyH += ch + 5;
    }

    // --- Eigenschaften-Tabelle (Referenz: Zweigeigenschaften am Zweig)
    Rect? propRect;
    var propNameW = 0.0;
    if (props.isNotEmpty) {
      const nameStyle = TopicTextStyle(
        fontSize: propertyCardFontSize,
        height: 1.45,
      );
      const valueStyle = TopicTextStyle(
        fontSize: propertyCardFontSize,
        weight: FontWeight.w600,
        height: 1.45,
      );
      var valueW = 0.0;
      for (final l in props) {
        propNameW = math.max(
          propNameW,
          measurer.measure(l.name, nameStyle, 240).width,
        );
        valueW = math.max(
          valueW,
          measurer.measure(l.value, valueStyle, 240).width +
              (l.computed ? propertyCardFxW : 0),
        );
      }
      final cw = propertyCardPadH * 2 + propNameW + propertyCardColGap + valueW;
      final ch = propertyCardPadV * 2 + props.length * propertyCardLineH;
      if (below) {
        propRect = placeBelow(cw.ceilToDouble(), ch);
      } else {
        propRect = Rect.fromLTWH(0, bodyH + 5, cw.ceilToDouble(), ch);
        bodyW = math.max(bodyW, propRect.width);
        bodyH += ch + 5;
      }
    }

    // --- Bild (Größe in mm wie in der Referenz), Lage zum Text
    Size? img;
    if (img0 != null) {
      final mm = config.mmToPx;
      var w = img0.width != null ? img0.width! * mm : 72.0;
      var h = img0.height != null ? img0.height! * mm : 54.0;
      if (img0.width != null && img0.height == null) h = w * 0.75;
      if (img0.height != null && img0.width == null) w = h / 0.75;
      const maxImg = 640.0;
      if (w > maxImg) {
        h = h * maxImg / w;
        w = maxImg;
      }
      img = Size(math.max(4, w), math.max(4, h));
    }
    final position = t.imagePosition ?? ImagePosition.left;
    const imgGap = 6.0;
    var innerW = bodyW, innerH = bodyH;
    var body = Offset.zero;
    Offset? imgAt;
    if (img != null) {
      switch (position) {
        case ImagePosition.above:
        case ImagePosition.below:
          innerW = math.max(bodyW, img.width);
          innerH = bodyH + imgGap + img.height;
          final above = position == ImagePosition.above;
          imgAt = Offset((innerW - img.width) / 2, above ? 0 : bodyH + imgGap);
          body = Offset((innerW - bodyW) / 2, above ? img.height + imgGap : 0);
        case ImagePosition.left:
        case ImagePosition.right:
          // Klassisch: Bild eingerückt, näher am Text (gemessen).
          final g = rs != null ? refImageGap : 8.0;
          final inset = rs != null ? refImageInset : 0.0;
          innerW = inset + img.width + g + bodyW;
          innerH = math.max(bodyH, img.height);
          final left = position == ImagePosition.left;
          imgAt = Offset(
              left ? inset : bodyW + g + inset, (innerH - img.height) / 2);
          body = Offset(left ? inset + img.width + g : 0, (innerH - bodyH) / 2);
      }
    }

    var width = innerW + pad.horizontal;
    var height = innerH + pad.vertical;
    // Flussdiagramm-Formen: Text bleibt innerhalb von Raute, Kreis …
    var flow = EdgeInsets.zero;
    if (shape.isFlowShape) {
      flow = flowShapeInsets(shape, Size(innerW, innerH));
      width += flow.horizontal;
      height += flow.vertical;
      // Kreis: immer so breit wie hoch.
      if (shape == TopicShape.circle && width != height) {
        final d = math.max(width, height);
        flow = flow +
            EdgeInsets.symmetric(
                horizontal: (d - width) / 2, vertical: (d - height) / 2);
        width = height = d;
      }
    }
    final minW = rs != null
        ? 0.0
        : switch (kind) {
            TopicKind.central => 150.0,
            TopicKind.main => 64.0,
            _ => 28.0,
          };
    final minH = rs != null
        ? 0.0
        : switch (kind) {
            TopicKind.central => 56.0,
            TopicKind.main => 36.0,
            _ => 0.0,
          };
    var dx = 0.0;
    if (width < minW) {
      dx = (minW - width) / 2;
      width = minW;
    }
    var dy = 0.0;
    if (height < minH) {
      dy = (minH - height) / 2;
      height = minH;
    }
    final origin = Offset(pad.left + dx + flow.left, pad.top + dy + flow.top);
    final shift = origin + body;
    // Kästen unter der Form: eingerückt, oberer Rand auf der Formkante.
    Size? shapeSize;
    var belowShift = Offset.zero;
    if (rs != null) {
      // Klassisch: Maße ohne Aufrunden (sonst wächst jeder Zweig um bis zu
      // 1 px), Notiz/Link/Anhang und Kästen außerhalb der Form.
      shapeSize = Size(width, height);
      if (kinds.isNotEmpty) {
        final cy = height / 2 + 0.5;
        var ix = width + refIndicatorGap;
        for (final k in kinds) {
          indicators.add((
            k,
            Rect.fromLTWH(ix, cy - refIndicatorSize / 2, refIndicatorSize,
                    refIndicatorSize)
                .shift(-(origin + body)),
          ));
          ix += refIndicatorStep;
        }
        width = ix - refIndicatorStep + refIndicatorSize;
      }
      if (belowH > 0) {
        belowShift = Offset(refBelowIndent, shapeSize.height - refBelowOverlap) -
            (origin + body);
        width = math.max(width, refBelowIndent + belowW);
        height = shapeSize.height - refBelowOverlap + belowH;
      }
    } else if (below && belowH > 0) {
      shapeSize = Size(width.ceilToDouble(), height.ceilToDouble());
      belowShift = Offset(refBelowIndent, shapeSize.height - 1) -
          (origin + body);
      width = math.max(width, refBelowIndent + belowW);
      height = shapeSize.height - 1 + belowH;
    }
    Rect? sb(Rect? r) => r?.shift(shift + belowShift);
    final content = TopicContent(
      shapeSize: shapeSize,
      size: rs != null
          ? Size(width, height)
          : Size(width.ceilToDouble(), height.ceilToDouble()),
      textRect: textRect.shift(shift),
      textStyle: textStyle,
      maxTextWidth: maxW,
      firstLineHeight: m.firstLineHeight,
      progressRect: progress?.shift(shift),
      priorityRect: priority?.shift(shift),
      overdueRect: overdueRect?.shift(shift),
      rollupRect: rollupRect?.shift(shift),
      alert: alert,
      highlight: hl,
      iconRects: [for (final (u, r) in icons) (u, r.shift(shift))],
      indicatorRects: [for (final (k, r) in indicators) (k, r.shift(shift))],
      tagRects: [for (final (g, r) in tags) (g, sb(r)!)],
      tagFontSize: tagFont,
      taskCardRect: sb(cardRect),
      taskCardLines: card,
      propertyCardRect: sb(propRect),
      propertyNameWidth: propNameW,
      displayText: displayText,
      numberText: number,
      numberRect: numberRect?.shift(shift),
      imageRect: img == null ? null : (imgAt! + origin) & img,
    );
    _contentCache[t.id] = (sig, content);
    return content;
  }
}
