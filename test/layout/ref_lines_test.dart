// Linien und Elemente zwischen den Zweigen wie in der Referenz (Werte per COM
// und an 400-%-Exporten gemessen, siehe CLAUDE.md §5 „Linien zwischen den
// Zweigen"): automatische Verbindungen, Anmerkung unter dem Zweig, Umrandung
// mit gerader Außenkante, Kapsel eingeklappter Zweige, freie Anmerkung weicht
// frei positionierten Hauptzweigen aus, Export zeichnet Verbindungen unter den
// Zweigen.

import 'package:areole/document/map_document.dart';
import 'package:areole/features/structure/structure_ops.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/map_layout.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/vector/scene_builder.dart';
import 'package:areole/render/vector/vector_scene.dart';
import 'package:areole/design/areole_theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _mm = 96 / 25.4;

Topic _t(String text, [List<Topic> children = const []]) =>
    Topic(id: newMmapId(), text: text, children: List.of(children));

Topic _main(String text, double side, [List<Topic> children = const []]) =>
    _t(text, children)
      ..offsetX = 30 * side
      ..offsetY = 0;

TopicBox _box(String id, BranchSide side, Rect shape,
        {TopicKind kind = TopicKind.main}) =>
    TopicBox(
      topic: Topic(id: id, text: id),
      kind: kind,
      level: kind == TopicKind.central ? 0 : 1,
      side: side,
      branchIndex: 0,
      shape: TopicShape.roundedRectangle,
      content: TopicContent(
        size: shape.size,
        textRect: Offset.zero & shape.size,
        textStyle: const TopicTextStyle(fontSize: 12),
        maxTextWidth: 200,
        firstLineHeight: 15,
      ),
      origin: shape.topLeft,
    );

Rect _mmRect(double l, double t, double w, double h) =>
    Rect.fromLTWH(l * _mm, t * _mm, w * _mm, h * _mm);

void main() {
  setUpAll(loadAppFonts);

  group('Automatische Verbindung (Kontrollpunkte in mm)', () {
    (Offset, Offset) cps(TopicBox a, TopicBox b) =>
        LayoutEngine.refAutoControls(a, b, Offset.zero);

    test('gleiche Seite: nach außen, aufeinander zu', () {
      // Rechts 1 → Rechts 2 (23,9 mm Höhenunterschied): (25, 6) / (25, −6).
      final a = _box('a', BranchSide.right, _mmRect(37.3, -65.2, 39, 10.8));
      final b = _box('b', BranchSide.right, _mmRect(37.3, -41.3, 39, 10.8));
      final (c1, c2) = cps(a, b);
      expect(c1.dx, closeTo(25, 0.01));
      expect(c1.dy, closeTo(6, 0.01));
      expect(c2.dy, closeTo(-6, 0.01));
      // Rechts 1 → Rechts 4 (71,8 mm): 0,4 × Abstand = 28,7 mm.
      final d = _box('d', BranchSide.right, _mmRect(37.3, 6.55, 39, 10.8));
      expect(cps(a, d).$1.dx, closeTo(28.71, 0.05));
      // Links, eng beieinander (< 20 mm): fest +3/−3.
      final l1 = _box('l1', BranchSide.left, _mmRect(-101, 21.3, 71, 10.8));
      final l2 = _box('l2', BranchSide.left, _mmRect(-73.6, 3.5, 43.6, 10.8));
      final (e1, e2) = cps(l1, l2);
      expect(e1, const Offset(-25, 3));
      expect(e2, const Offset(-25, -3));
    });

    test('gegenüber in derselben Hälfte: Bogen nach außen', () {
      // Rechts 1 → Links 6 (beide oben): (−6, −13) / (6, −13).
      final a = _box('a', BranchSide.right, _mmRect(37.3, -65.2, 39, 10.8));
      final b = _box('b', BranchSide.left, _mmRect(-73.6, -50, 43.6, 10.8));
      final (c1, c2) = cps(a, b);
      expect(c1, const Offset(-6, -13));
      expect(c2, const Offset(6, -13));
    });

    test('gegenüber über die Mitte: zum anderen Zweig hin', () {
      final a = _box('a', BranchSide.right, _mmRect(81.97, 3.5, 16, 6.8));
      final b = _box('b', BranchSide.left, _mmRect(-94.6, -12.3, 15.6, 6.8));
      final (c1, c2) = cps(a, b);
      // 0,1 × 176,8 mm waagerecht = 17,7 mm, 10 mm senkrecht.
      expect(c1.dx, closeTo(-17.68, 0.05));
      expect(c1.dy, -10);
      expect(c2, -c1);
    });

    test('Scheitel der Kurve erreicht Endpunkt + Kontrollpunkt', () {
      final map = MmapTemplate.newMap(rootText: 'V');
      final doc = MapDocument(map: map);
      final a = _main('Oben', 1), b = _main('Unten', 1);
      doc.mutate('x', () => map.root.children.addAll([a, b]));
      final r = connectTopics(doc, a.id, b.id)!;
      final g = layoutMap(map).relationshipById(r.id)!;
      // Gleiche Seite: Kurve geht 25 mm rechts aus der Form heraus.
      final apex = [for (var i = 0; i <= 40; i++) g.at(i / 40).dx]
          .reduce((x, y) => x > y ? x : y);
      expect(apex, closeTo(g.h1.dx, 3));
      expect(g.h1.dx - g.p0.dx, closeTo(25 * _mm, 0.01));
    });
  });

  test('Anmerkung ohne Offset: mittig unter dem Zweig, 2 mm Abstand', () {
    final map = MmapTemplate.newMap(rootText: 'A');
    final owner = _main('Mit Anmerkung', 1)..callouts.add(_t('Anmerkung'));
    map.root.children.add(owner);
    final layout = layoutMap(map);
    final o = layout[owner.id]!.rect;
    final c = layout[owner.callouts.single.id]!.rect;
    expect(c.top - o.bottom, closeTo(2 * _mm, 0.5));
    expect(c.center.dx, closeTo(o.center.dx, 0.5));
    final tip = layout.callouts.single.tip;
    expect(tip.dy, closeTo(o.bottom, 0.01));
    expect(tip.dx, closeTo(c.left + c.width * 0.385, 0.5));
  });

  test('Umrandung: Außenkante gerade, Innenseite bis zum Offset-Punkt', () {
    final map = MmapTemplate.newMap(rootText: 'U');
    final doc = MapDocument(map: map);
    final t = _main('Umrandung', 1, [_t('Kurz'), _t('Ein deutlich längeres Kind')]);
    doc.mutate('x', () => map.root.children.add(t));
    doc.select(t.id);
    toggleBoundaries(doc);
    final layout = layoutMap(map);
    final g = layout.boundaries.single;
    final kids = [for (final k in t.children) layout[k.id]!.rect];
    final outer = kids.map((r) => r.right).reduce((a, b) => a > b ? a : b) +
        LayoutEngine.refBoundaryMargin;
    final bounds = g.path.getBounds();
    expect(bounds.right, closeTo(outer, 0.5));
    // Auch neben dem kurzen Kind liegt die Kante ganz außen (gerade).
    final y = kids.first.center.dy;
    expect(g.path.contains(Offset(outer - 1, y)), isTrue);
    // Innen: 7,3 mm Platz vor der Form + Rand.
    final shape = layout[t.id]!.rect;
    expect(bounds.left,
        closeTo(shape.left - LayoutEngine.mainPinInsetMm * _mm - 10.5, 0.5));
  });

  test('Eingeklappt: Kapsel hinter der Form gehört zum Platz des Zweigs', () {
    final map = MmapTemplate.newMap(rootText: 'E');
    final t = _main('Eingeklappt', 1, [_t('a'), _t('b')])..collapsed = true;
    map.root.children.add(t);
    final layout = layoutMap(map);
    final b = layout[t.id]!;
    expect(b.toggleCenter.dx - b.shapeRect.right,
        closeTo(TopicBox.refPillGap + TopicBox.refPillMinWidth / 2, 0.01));
    expect(layout.bounds.right,
        greaterThanOrEqualTo(b.shapeRect.right + TopicBox.refPillGap + 20));
  });

  test('Freie Anmerkung weicht einem frei positionierten Hauptzweig aus', () {
    final map = MmapTemplate.newMap(rootText: 'F');
    final pinned = _t('Frei positioniert')
      ..offsetX = 30
      ..offsetY = -40
      ..offsetPinned = true;
    final free = _t('Freie Anmerkung')
      ..offsetX = 20
      ..offsetY = -42;
    map.root.children.add(pinned);
    map.floatingTopics.add(free);
    final layout = layoutMap(map);
    final p = layout[pinned.id]!.rect, f = layout[free.id]!.rect;
    // Mitte der Anmerkung liegt höher → sie rückt mit 4 mm Abstand darüber.
    expect(p.top - f.bottom, closeTo(4 * _mm, 0.5));
  });

  test('Export: Verbindungen liegen unter den Zweigen', () {
    final map = MmapTemplate.newMap(rootText: 'X');
    final doc = MapDocument(map: map);
    final a = _main('Oben', 1), b = _main('Unten', 1);
    doc.mutate('x', () => map.root.children.addAll([a, b]));
    final r = connectTopics(doc, a.id, b.id)!;
    updateRelationship(doc, r.id, 'Farbe', (r) => r.color = 0xff00ff00);
    final scene = SceneBuilder(palette: AreolePalette.light)
        .build(layoutMap(map), map);
    final firstText = scene.items.indexWhere((i) => i is VText);
    final lastRel = scene.items.lastIndexWhere((i) =>
        i is VShape &&
        (i.stroke == const Color(0xff00ff00) ||
            i.fill == const Color(0xff00ff00)));
    expect(lastRel, greaterThanOrEqualTo(0));
    expect(lastRel, lessThan(firstText));
  });
}
