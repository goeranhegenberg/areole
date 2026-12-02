import 'package:areole/document/sample_maps.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/map_layout.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

Topic byText(MindMap m, String text) =>
    m.allTopics.firstWhere((t) => t.text == text);

/// Prüft, dass sich keine zwei Baum-Themen überlappen.
void expectNoOverlaps(MapLayout l) {
  final boxes = l.paintOrder.where((b) => !b.kind.isFree).toList();
  for (var i = 0; i < boxes.length; i++) {
    for (var j = i + 1; j < boxes.length; j++) {
      final a = boxes[i].rect.deflate(0.5), b = boxes[j].rect.deflate(0.5);
      expect(
        a.overlaps(b),
        isFalse,
        reason: '"${boxes[i].topic.text}" überlappt "${boxes[j].topic.text}"',
      );
    }
  }
}

void main() {
  setUpAll(loadAppFonts);
  late LayoutEngine engine;
  setUp(() => engine = LayoutEngine(measurer: PainterTextMeasurer()));

  group('Map-Layout', () {
    test('Zentralthema mittig, Hauptäste links und rechts', () {
      final m = SampleMaps.winterSweden();
      final l = engine.layout(m);
      final root = l[m.root.id]!;
      expect(root.rect.center.dx, closeTo(0, 0.01));
      expect(root.rect.center.dy, closeTo(0, 0.01));
      final mains = m.root.children.map((t) => l[t.id]!).toList();
      final right = mains.where((b) => b.side == BranchSide.right).toList();
      final left = mains.where((b) => b.side == BranchSide.left).toList();
      expect(right, isNotEmpty);
      expect(left, isNotEmpty);
      for (final b in right) {
        expect(b.rect.left, greaterThan(root.rect.right));
      }
      for (final b in left) {
        expect(b.rect.right, lessThan(root.rect.left));
      }
      // Im Uhrzeigersinn: erstes Hauptthema oben rechts.
      expect(mains.first.side, BranchSide.right);
      expectNoOverlaps(l);
    });

    test('Seiten aus manuellen Offsets der Datei', () {
      final m = SampleMaps.winterSweden();
      for (var i = 0; i < m.root.children.length; i++) {
        m.root.children[i].offsetX = i.isEven ? 30 : -30;
      }
      final l = engine.layout(m);
      for (var i = 0; i < m.root.children.length; i++) {
        expect(
          l[m.root.children[i].id]!.side,
          i.isEven ? BranchSide.right : BranchSide.left,
        );
      }
    });

    test('Eingeklappter Ast: Zähler, keine Kinder im Layout', () {
      final m = SampleMaps.winterSweden();
      final ski = byText(m, 'Ski');
      final l = engine.layout(m);
      expect(l[ski.id]!.hiddenCount, 5);
      for (final c in ski.children) {
        expect(l[c.id], isNull);
      }
    });

    test('Eine Linie je sichtbarem Unterthema', () {
      final m = SampleMaps.winterSweden();
      final l = engine.layout(m);
      final treeTopics = l.paintOrder.where(
        (b) => b.parentId != null && !b.kind.isFree,
      );
      expect(l.connectors.length, treeTopics.length);
    });
  });

  group('Alle Layouts', () {
    for (final layout in TopicLayout.values.where(
      (v) => v != TopicLayout.inherit,
    )) {
      test('$layout: überlappungsfrei', () {
        final m = SampleMaps.winterSweden()..root.layout = layout;
        expectNoOverlaps(engine.layout(m));
      });
    }

    test('Organigramm: Hauptthemen unter dem Zentralthema nebeneinander', () {
      final m = SampleMaps.winterSweden()
        ..root.layout = TopicLayout.orgChartDown;
      final l = engine.layout(m);
      final root = l[m.root.id]!;
      final mains = m.root.children.map((t) => l[t.id]!).toList();
      for (var i = 0; i < mains.length; i++) {
        expect(mains[i].rect.top, greaterThan(root.rect.bottom));
        if (i > 0) {
          expect(mains[i].rect.left, greaterThan(mains[i - 1].rect.right));
        }
      }
    });

    test('Organigramm aufwärts: Hauptthemen über dem Zentralthema', () {
      final m = SampleMaps.winterSweden()..root.layout = TopicLayout.orgChartUp;
      final l = engine.layout(m);
      final root = l[m.root.id]!;
      for (final t in m.root.children) {
        expect(l[t.id]!.rect.bottom, lessThan(root.rect.top));
      }
    });

    test('Baum rechts: Kinder darunter, eingerückt', () {
      final m = SampleMaps.winterSweden()..root.layout = TopicLayout.treeRight;
      final l = engine.layout(m);
      final root = l[m.root.id]!;
      var lastTop = root.rect.bottom;
      for (final t in m.root.children) {
        final b = l[t.id]!;
        expect(b.rect.left, greaterThan(root.rect.left));
        expect(b.rect.top, greaterThan(lastTop - 0.01));
        lastTop = b.rect.top;
      }
    });

    test('Baum links: rechtsbündig unter dem Elternthema', () {
      final m = SampleMaps.winterSweden()..root.layout = TopicLayout.treeLeft;
      final l = engine.layout(m);
      final root = l[m.root.id]!;
      for (final t in m.root.children) {
        expect(l[t.id]!.rect.right, lessThan(root.rect.right));
      }
    });

    test('Zeitleiste: Achse und Themen abwechselnd darüber/darunter', () {
      final m = SampleMaps.winterSweden()..root.layout = TopicLayout.timeline;
      final l = engine.layout(m);
      expect(l.axes, hasLength(1));
      final axisY = l.axes.single.start.dy;
      final mains = m.root.children.map((t) => l[t.id]!).toList();
      for (var i = 0; i < mains.length; i++) {
        if (i.isOdd) {
          expect(mains[i].rect.bottom, lessThan(axisY));
        } else {
          expect(mains[i].rect.top, greaterThan(axisY));
        }
      }
      expect(l.axes.single.ticks, hasLength(mains.length));
    });

    test('Links: alle Hauptthemen links', () {
      final m = SampleMaps.winterSweden()..root.layout = TopicLayout.left;
      final l = engine.layout(m);
      final root = l[m.root.id]!;
      for (final t in m.root.children) {
        expect(l[t.id]!.rect.right, lessThan(root.rect.left));
      }
    });
  });

  test('Layout pro Thema vererbbar (inherit) und überschreibbar', () {
    final m = SampleMaps.winterSweden();
    final kleidung = byText(m, 'Kleidung')..layout = TopicLayout.orgChartDown;
    final l = engine.layout(m);
    final k = l[kleidung.id]!;
    for (final c in kleidung.children) {
      // Unterthemen unterhalb (Organigramm), Enkel erben weiter.
      expect(l[c.id]!.rect.top, greaterThan(k.rect.bottom));
    }
    final oben = byText(m, 'oben');
    final firstGrandChild = l[oben.children.first.id]!;
    expect(firstGrandChild.rect.top, greaterThan(l[oben.id]!.rect.bottom));
    // Die übrigen Hauptäste bleiben im Map-Layout.
    final hygiene = l[byText(m, 'Hygiene').id]!;
    final zb = l[byText(m, 'Duschgel').id]!;
    expect(zb.rect.left, greaterThan(hygiene.rect.right));
  });

  group('Inhalt', () {
    test('Icons und Marker stehen vor dem Text, Indikatoren dahinter', () {
      final m = SampleMaps.winterSweden();
      final med = byText(m, 'Medikamente');
      final b = engine.layout(m)[med.id]!;
      final c = b.content;
      expect(c.progressRect, isNotNull);
      expect(c.priorityRect, isNotNull);
      expect(c.iconRects, hasLength(1));
      expect(c.progressRect!.right, lessThanOrEqualTo(c.priorityRect!.left));
      expect(
        c.priorityRect!.right,
        lessThanOrEqualTo(c.iconRects.first.$2.left),
      );
      expect(c.iconRects.first.$2.right, lessThanOrEqualTo(c.textRect.left));
      expect(c.indicatorRects, hasLength(1));
      expect(
        c.indicatorRects.first.$2.left,
        greaterThanOrEqualTo(c.textRect.right),
      );
    });

    test('Langer Text bricht bei der Max-Breite um', () {
      final m = SampleMaps.winterSweden();
      final t = byText(m, 'Panzertape')
        ..text =
            'Ein sehr langer Thementext, der in der Referenz ebenfalls '
            'umbrechen würde, weil er deutlich breiter als fünfzig Millimeter ist';
      final short = engine.layout(SampleMaps.winterSweden());
      final b = engine.layout(m)[t.id]!;
      expect(
        b.content.textRect.width,
        lessThanOrEqualTo(b.content.maxTextWidth),
      );
      final oneLine = short.paintOrder
          .firstWhere((x) => x.topic.text == 'Panzertape')
          .content
          .textRect
          .height;
      expect(b.content.textRect.height, greaterThan(oneLine * 2.5));
    });
  });

  group('Freie Elemente', () {
    test('Floating Topic am Offset (mm → px, linke untere Ecke wie Referenz)',
        () {
      final m = SampleMaps.winterSweden();
      final f = m.floatingTopics.single;
      final b = engine.layout(m)[f.id]!;
      expect(b.kind, TopicKind.floating);
      expect(b.rect.left, closeTo(f.offsetX! * 96 / 25.4, 0.5));
      expect(b.rect.bottom, closeTo(f.offsetY! * 96 / 25.4, 0.5));
    });

    test('Floating Topic ohne Offset unterhalb der Map', () {
      final m = SampleMaps.winterSweden();
      final f = m.floatingTopics.single
        ..offsetX = null
        ..offsetY = null;
      final l = engine.layout(m);
      final tree = l.paintOrder.where((b) => b.kind != TopicKind.floating);
      final maxBottom = tree
          .map((b) => b.rect.bottom)
          .reduce((a, b) => a > b ? a : b);
      expect(l[f.id]!.rect.top, greaterThan(maxBottom));
    });

    test('Callout neben dem Thema, ohne Überlappung, mit Zeiger', () {
      final m = SampleMaps.winterSweden();
      final owner = byText(m, 'Skihose');
      final l = engine.layout(m);
      final callout = l[owner.callouts.single.id]!;
      expect(callout.kind, TopicKind.callout);
      for (final b in l.paintOrder) {
        if (b == callout) continue;
        expect(b.rect.overlaps(callout.rect), isFalse, reason: b.topic.text);
      }
      final p = l.callouts.single;
      expect(l[owner.id]!.rect.inflate(1).contains(p.tip), isTrue);
    });

    test('Relationship als Bézier zwischen den Themen, mit Pfeilende', () {
      final m = SampleMaps.winterSweden();
      final l = engine.layout(m);
      final g = l.relationships.single;
      final from = l[g.relationship.fromId]!.rect;
      final to = l[g.relationship.toId]!.rect;
      expect((g.p0 - from.center).distance, lessThan(from.longestSide));
      expect((g.p3 - to.center).distance, lessThan(to.longestSide));
      // Gewölbt: Mitte liegt neben der Verbindungsgeraden.
      final mid = g.at(0.5);
      final straight = (g.p0 + g.p3) / 2;
      expect((mid - straight).distance, greaterThan(20));
    });

    test('Boundary umschließt Thema und alle sichtbaren Unterthemen', () {
      final m = SampleMaps.winterSweden();
      final doks = byText(m, 'Dokumente');
      final l = engine.layout(m);
      final hull = l.boundaries.single.path;
      for (final t in [doks, ...doks.children]) {
        final r = l[t.id]!.rect;
        expect(hull.contains(r.center), isTrue, reason: t.text);
        expect(hull.contains(r.topLeft), isTrue, reason: t.text);
        expect(hull.contains(r.bottomRight), isTrue, reason: t.text);
      }
    });
  });

  test('Performance: 2 000 Themen Relayout < 16 ms', () {
    final m = SampleMaps.generated(2000);
    expect(m.allTopics.length, 2000);
    engine.layout(m); // Messung aufwärmen (TextPainter-Cache)
    final times = <int>[];
    for (var i = 0; i < 7; i++) {
      final sw = Stopwatch()..start();
      final l = engine.layout(m);
      sw.stop();
      times.add(sw.elapsedMicroseconds);
      expect(l.boxes.length, 2000);
    }
    times.sort();
    final median = times[times.length ~/ 2] / 1000;
    // ignore: avoid_print
    printOnFailure('Relayout-Median: $median ms, alle: $times µs');
    expect(median, lessThan(16));
  });
}
