// Layout der Struktur-Elemente: Verbindungen (Kontrollpunkte, Formen,
// Teilverbindung), Umrandungsformen inkl. Klammer, frei positionierte
// Hauptzweige, Nummerierung, Breite/Abstände und Design-Formen.


import 'dart:io';

import 'package:areole/canvas/map_design.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/map_layout.dart';
import 'package:areole/layout/structure_geometry.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';
import '../support/structure_sample.dart';
import '../support/test_fonts.dart';

Topic byText(MindMap m, String text) =>
    m.allTopics.firstWhere((t) => t.text == text);

void main() {
  setUpAll(loadAppFonts);
  late LayoutEngine engine;
  setUp(() => engine = LayoutEngine(measurer: PainterTextMeasurer()));
  const mm = 96 / 25.4;

  group('Verbindungen', () {
    test('Automatisch: Kurve beginnt und endet am Thema-Rand', () {
      final m = structureSample();
      final l = engine.layout(m);
      final g = l.relationships.first;
      final a = l[g.relationship.fromId]!.rect;
      final b = l[g.relationship.toId]!.rect;
      expect(a.inflate(4).contains(g.p0), isTrue);
      expect(b.inflate(6).contains(g.p3), isTrue);
      expect(a.contains(g.p0), isFalse);
      expect(g.partial, isFalse);
      expect(l.hitRelationship(g.mid, tolerance: 6), same(g));
    });

    test('Von Hand geformt: Kontrollpunkte relativ zur Themenmitte (mm)', () {
      final m = structureSample();
      final r = m.relationships.first
        ..autoRoute = false
        ..control1 = const MmPoint(10, -30)
        ..control2 = const MmPoint(-5, 20);
      final l = engine.layout(m);
      final g = l.relationshipById(r.id)!;
      final a = l[r.fromId]!.rect.center;
      final b = l[r.toId]!.rect.center;
      expect((g.c1 - (a + const Offset(10, -30) * mm)).distance, lessThan(0.01));
      expect((g.c2 - (b + const Offset(-5, 20) * mm)).distance, lessThan(0.01));
    });

    test('Alle Linienformen liefern einen Pfad mit Richtung', () {
      for (final s in RelationshipLineShape.values) {
        final m = structureSample();
        m.relationships.first.lineShape = s;
        final g = engine.layout(m).relationships.first;
        expect(g.shape, s);
        final len = g.path.computeMetrics().fold<double>(0, (a, x) => a + x.length);
        expect(len, greaterThan(20), reason: s.name);
        expect(g.endDir.distance, closeTo(1, 0.01), reason: s.name);
      }
    });

    test('Eingeklapptes Ende: Teilverbindung als Stummel', () {
      final m = structureSample();
      byText(m, 'Route').collapsed = true;
      final l = engine.layout(m);
      final g = l.relationshipById(m.relationships.first.id)!;
      expect(g.partial, isTrue);
      expect((g.p3 - g.p0).distance, closeTo(34, 0.5));
    });
  });

  group('Umrandungen', () {
    test('Jede Form umschließt den Teilbaum', () {
      for (final shape in BoundaryShape.values.where((s) => !s.isSummary)) {
        final m = structureSample();
        m.boundaries.first.shape = shape;
        final l = engine.layout(m);
        final b = l.boundaryOf(m.boundaries.first.topicId)!;
        final owner = byText(m, 'Fahrrad');
        for (final t in [owner, ...owner.descendants]) {
          final r = l[t.id]!.rect;
          expect(b.path.contains(r.center), isTrue,
              reason: '${shape.name}: ${t.text}');
        }
      }
    });

    test('Klammer liegt außen neben dem Teilbaum, ohne Fläche', () {
      final m = structureSample();
      final l = engine.layout(m);
      final b = l.boundaryOf(byText(m, 'Kosten').id)!;
      expect(b.summary, isTrue);
      final kosten = byText(m, 'Kosten');
      final right = [kosten, ...kosten.descendants]
          .map((t) => l[t.id]!.rect)
          .reduce((a, c) => a.expandToInclude(c));
      final side = l[kosten.id]!.side;
      if (side == BranchSide.left) {
        expect(b.bounds.right, lessThan(right.left + 1));
      } else {
        expect(b.bounds.left, greaterThan(right.right - 1));
      }
      // Ein Klick in die Klammer-„Fläche" trifft sie nicht.
      expect(l.hitBoundary(right.center), isNot(same(b)));
    });

    test('Designform gilt, wenn die Umrandung keine eigene hat', () {
      final m = structureSample();
      engine.style = MapDesigns.kaktus.layout;
      final l = engine.layout(m);
      expect(l.boundaryOf(byText(m, 'Fahrrad').id)!.shape,
          BoundaryShape.scallops);
    });
  });

  group('Hauptzweige frei positionieren', () {
    test('Gepinnter Offset setzt den Anschlusspunkt (mm ab Mitte)', () {
      final m = structureSample();
      final k = byText(m, 'Kosten')
        ..offsetX = 60
        ..offsetY = 80
        ..offsetPinned = true;
      final l = engine.layout(m);
      final box = l[k.id]!;
      final center = l[m.root.id]!.rect.center;
      // Referenz 17: Unterkante der Form, innere Kante 7,3 mm dahinter.
      final anchor = Offset(
          box.rect.left - LayoutEngine.mainPinInsetMm * mm, box.rect.bottom);
      expect((anchor - (center + const Offset(60, 80) * mm)).distance,
          lessThan(0.5));
      expect(box.side, BranchSide.right);
    });

    test('Negativer Offset = linke Seite', () {
      final m = structureSample();
      final k = byText(m, 'Route')
        ..offsetX = -70
        ..offsetY = -40
        ..offsetPinned = true;
      final l = engine.layout(m);
      expect(l[k.id]!.side, BranchSide.left);
      expect(l[k.children.first.id]!.rect.right,
          lessThan(l[k.id]!.rect.left));
    });

    test('Ohne Pin bleibt der Offset nur ein Seitenhinweis', () {
      final m = structureSample();
      final b0 = engine.layout(m)[byText(m, 'Team').id]!;
      final before = b0.rect;
      // Das Vorzeichen von CX gibt nur die Seite vor (Referenz).
      final left = b0.side == BranchSide.left;
      byText(m, 'Team')
        ..offsetX = left ? -300 : 300
        ..offsetY = 300;
      final b1 = engine.layout(m)[byText(m, 'Team').id]!;
      expect(b1.side, b0.side);
      expect((b1.rect.center - before.center).distance, lessThan(400));
    });
  });

  group('Nummerierung', () {
    test('Formate wie die Referenz', () {
      expect(formatNumber(4, '1'), '4');
      expect(formatNumber(4, 'I'), 'IV');
      expect(formatNumber(14, 'i'), 'xiv');
      expect(formatNumber(28, 'A'), 'AB');
      expect(formatNumber(3, 'a'), 'c');
    });

    test('Volle Nummern über Ebenen, Präfix vor dem Text', () {
      final m = structureSample();
      final schlafen = byText(m, 'Übernachtung')
        ..numbering = TopicNumbering(depth: 2, styles: ['A', '1', '1', '1', '1']);
      final labels = numberLabels(m);
      expect(labels[schlafen.children[0].id], 'A.');
      expect(labels[schlafen.children[0].children[1].id], 'A.2.');
      expect(labels[schlafen.children[2].id], 'C.');
      final l = engine.layout(m);
      final box = l[schlafen.children[1].id]!;
      expect(box.content.numberText, 'B.');
      expect(box.content.numberRect!.right,
          lessThanOrEqualTo(box.content.textRect.left));
    });

    test('Nur eigene Ebene (Repeat 0) und Ebenen-Text', () {
      final m = structureSample();
      final schlafen = byText(m, 'Übernachtung')
        ..numbering = TopicNumbering(
          depth: 2,
          repeat: 0,
          levelTexts: ['Teil', '', '', '', ''],
        );
      final labels = numberLabels(m);
      expect(labels[schlafen.children[1].id], 'Teil 2.');
      expect(labels[schlafen.children[0].children[0].id], '1.');
    });
  });

  group('Zweig-Format', () {
    test('Breite (mm) begrenzt den Umbruch', () {
      final m = structureSample();
      final t = byText(m, 'Tag 1: Lübeck – Kühlungsborn');
      final wide = engine.layout(m)[t.id]!.rect;
      t.width = 15;
      final narrow = engine.layout(m)[t.id]!.rect;
      expect(narrow.width, lessThan(wide.width));
      expect(narrow.height, greaterThan(wide.height));
    });

    test('Abstände zu und zwischen Unterzweigen', () {
      final m = structureSample();
      final rad = byText(m, 'Fahrrad');
      final l1 = engine.layout(m);
      final gap1 = (l1[rad.children[1].id]!.rect.top -
          l1[rad.children[0].id]!.rect.bottom);
      final dx1 = (l1[rad.children[0].id]!.rect.left - l1[rad.id]!.rect.right).abs();
      rad
        ..siblingSpacing = 6
        ..childSpacing = 20;
      final l2 = engine.layout(m);
      final gap2 = (l2[rad.children[1].id]!.rect.top -
          l2[rad.children[0].id]!.rect.bottom);
      final dx2 = (l2[rad.children[0].id]!.rect.left - l2[rad.id]!.rect.right).abs();
      expect(gap2, greaterThan(gap1 + 10));
      expect(dx2, greaterThan(dx1));
    });

    test('Linienform des Zweigs wird an die Unterzweige vererbt', () {
      final m = structureSample();
      byText(m, 'Übernachtung').branchLine = BranchLineStyle.straight;
      final l = engine.layout(m);
      final zelt = byText(m, 'Zelt');
      final c = l.connectors.firstWhere((c) => c.childId == zelt.children.first.id);
      expect(c.lineStyle, BranchLineStyle.straight);
    });

    test('Klassisch: Unterzweige Ebene 2 als Box, tiefer als Linie', () {
      final m = structureSample();
      engine.style = MapDesigns.klassisch.layout;
      final l = engine.layout(m);
      expect(l[byText(m, 'Zelt').id]!.shape, TopicShape.roundedRectangle);
      expect(l[byText(m, 'Heringe').id]!.shape, TopicShape.line);
    });
  });

  group('Anmerkungen', () {
    void expectCalloutsFree(MindMap m, MapLayout l) {
      for (final cb in l.paintOrder.where((b) => b.kind == TopicKind.callout)) {
        for (final b in l.paintOrder) {
          if (b == cb || b.kind == TopicKind.callout) continue;
          expect(cb.rect.deflate(1).overlaps(b.rect.deflate(1)), isFalse,
              reason: 'Anmerkung "${cb.topic.text}" überdeckt "${b.topic.text}"');
        }
      }
    }

    test('Geschwister machen Platz (Packliste 2023_Winterzelten)', () {
      final m = MmapReader.read(File(
        'test/fixtures/packlisten/2023_Winterzelten.mmap',
      ).readAsBytesSync());
      expect(m.allTopics.any((t) => t.callouts.isNotEmpty), isTrue);
      expectCalloutsFree(m, engine.layout(m));
    }, skip: packlistenSkip);

    test('Mehrere Anmerkungen ohne Offset stapeln sich über dem Zweig', () {
      final m = structureSample();
      final k = byText(m, 'Kettenöl');
      k.callouts.add(Topic(id: 'c2', text: 'Zweite Anmerkung'));
      final l = engine.layout(m);
      final a = l[k.callouts[0].id]!.rect, b = l[k.callouts[1].id]!.rect;
      expect(a.bottom, lessThanOrEqualTo(l[k.id]!.rect.top));
      expect(b.bottom, lessThanOrEqualTo(a.top));
      expectCalloutsFree(m, l);
    });
  });
}
