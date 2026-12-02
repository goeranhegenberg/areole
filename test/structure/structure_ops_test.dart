// Struktur- und Format-Befehle auf dem Dokument – jeweils mit Undo und
// einer echten .mmap-Runde (MmapWriter → MmapReader → Wert da).

import 'package:areole/canvas/map_design.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/format/format_ops.dart';
import 'package:areole/features/structure/structure_ops.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';
import '../support/structure_sample.dart';

Topic byText(MindMap m, String text) =>
    m.allTopics.firstWhere((t) => t.text == text);

/// Schreibt und liest die Map; das Ergebnis muss inhaltlich gleich sein.
MindMap roundTrip(MindMap m) {
  final back = MmapReader.read(MmapWriter.write(m));
  // Umrandungen stehen in der Datei am Thema – Reihenfolge = Baumreihenfolge.
  final order = [for (final b in back.boundaries) b.topicId];
  m.boundaries.sort(
    (a, b) => order.indexOf(a.topicId).compareTo(order.indexOf(b.topicId)),
  );
  // Neue Maps bekommen beim Schreiben die StyleGroup der Vorlage.
  final diff = diffMaps(m, back)
      .where((d) => !(m.style == null && d.startsWith('style:')))
      .where((d) =>
          !(m.metadata.created == null && d.startsWith('metadata.created')))
      .toList();
  expect(diff, isEmpty);
  return back;
}

void main() {
  late MapDocument doc;
  setUp(() => doc = MapDocument(map: structureSample()));

  group('Verbindungen', () {
    test('Umkehren tauscht Richtung, Pfeile und Kontrollpunkte', () {
      final r = doc.map.relationships.last
        ..startArrow = ArrowHead.oval
        ..control1 = const MmPoint(1, 2)
        ..control2 = const MmPoint(3, 4)
        ..autoRoute = false;
      final (from, to) = (r.fromId, r.toId);
      reverseRelationship(doc, r.id);
      final now = findRelationship(doc, r.id)!;
      expect((now.fromId, now.toId), (to, from));
      expect((now.startArrow, now.endArrow), (ArrowHead.openArrow, ArrowHead.oval));
      expect((now.control1, now.control2), (const MmPoint(3, 4), const MmPoint(1, 2)));
      final back = roundTrip(doc.map);
      expect(back.relationships.last.fromId, to);
      doc.undo();
      expect(findRelationship(doc, r.id)!.fromId, from);
    });

    test('Automatisch anpassen schaltet die Handform ab', () {
      final r = doc.map.relationships.first
        ..autoRoute = false
        ..control1 = const MmPoint(5, 5)
        ..control2 = const MmPoint(5, 5);
      expect(r.manualRoute, isTrue);
      autoRouteRelationship(doc, r.id);
      expect(findRelationship(doc, r.id)!.manualRoute, isFalse);
      expect(roundTrip(doc.map).relationships.first.autoRoute, isTrue);
    });

    test('Zwei Zweige verbinden und löschen', () {
      final a = byText(doc.map, 'Flickzeug'), b = byText(doc.map, 'Isomatte');
      final r = connectTopics(doc, a.id, b.id)!;
      expect(r.id.length, 24, reason: 'OId im .mmap-Format (newMmapId)');
      expect(roundTrip(doc.map).relationships.length, 3);
      deleteRelationship(doc, r.id);
      expect(findRelationship(doc, r.id), isNull);
    });
  });

  group('Umrandungen', () {
    test('Strg+Umschalt+B: für alle Ausgewählten, zweites Mal entfernt', () {
      final a = byText(doc.map, 'Route'), b = byText(doc.map, 'Team');
      doc.setSelection([a.id, b.id]);
      toggleBoundaries(doc, shape: BoundaryShape.waves);
      expect(findBoundary(doc, a.id)!.shape, BoundaryShape.waves);
      expect(findBoundary(doc, b.id), isNotNull);
      expect(roundTrip(doc.map).boundaries.length, 5);
      toggleBoundaries(doc);
      expect(findBoundary(doc, a.id), isNull);
      expect(findBoundary(doc, b.id), isNull);
    });

    test('Form setzen legt fehlende an', () {
      final t = byText(doc.map, 'Team');
      setBoundaryShape(doc, [t.id], BoundaryShape.summaryArc);
      expect(findBoundary(doc, t.id)!.shape, BoundaryShape.summaryArc);
      final back = roundTrip(doc.map);
      expect(back.boundaries.firstWhere((b) => b.topicId == t.id).shape,
          BoundaryShape.summaryArc);
    });
  });

  group('Anmerkungen', () {
    test('Freie Anmerkung an Zweig hängen und wieder lösen', () {
      final f = doc.map.floatingTopics.single;
      final owner = byText(doc.map, 'Zelt');
      expect(attachAsCallout(doc, f.id, owner.id), isTrue);
      expect(owner.callouts.single, same(f));
      expect(doc.map.floatingTopics, isEmpty);
      final back = roundTrip(doc.map);
      expect(byText(back, 'Zelt').callouts.single.text, 'Wetter prüfen');
      expect(detachCallout(doc, f.id), isTrue);
      expect(doc.map.floatingTopics.single.text, 'Wetter prüfen');
    });
  });

  group('Positionen', () {
    test('Position zurücksetzen nur für frei positionierte', () {
      final k = byText(doc.map, 'Kosten')
        ..offsetX = 30
        ..offsetY = 40
        ..offsetPinned = true;
      final r = byText(doc.map, 'Route');
      expect(hasManualPosition(doc, k), isTrue);
      expect(hasManualPosition(doc, r), isFalse);
      resetAllPositions(doc);
      expect((k.offsetX, k.offsetPinned), (null, false));
      doc.undo();
      expect(byText(doc.map, 'Kosten').offsetPinned, isTrue);
    });
  });

  group('Layout', () {
    test('Layout für mehrere Zweige, wirksames Layout wird geerbt', () {
      final a = byText(doc.map, 'Route'), b = byText(doc.map, 'Fahrrad');
      doc.setSelection([a.id, b.id]);
      setLayoutForSelection(doc, TopicLayout.treeRight);
      expect(a.layout, TopicLayout.treeRight);
      expect(effectiveLayout(doc, b.children.first), TopicLayout.treeRight);
      expect(effectiveLayout(doc, byText(doc.map, 'Göran')),
          TopicLayout.orgChartDown);
      expect(roundTrip(doc.map).root.children.first.layout,
          TopicLayout.treeRight);
    });
  });

  group('Nummerierung', () {
    test('Schema setzen, Tiefe, entfernen – im .mmap-Format', () {
      setNumbering(doc, NumberingScheme.romanDecimal,
          topicId: doc.map.root.id, depth: 3);
      final n = doc.map.root.numbering!;
      expect((n.styles.first, n.depth, n.repeat), ('I', 3, 3));
      final back = roundTrip(doc.map);
      expect(back.root.numbering!.styles.take(2), ['I', '1']);
      setNumbering(doc, null, topicId: doc.map.root.id);
      expect(doc.map.root.numbering, isNull);
      expect(numberingOwner(doc, byText(doc.map, 'Tag 1: Lübeck – Kühlungsborn'))!
          .text, 'Route');
    });
  });

  group('Sortieren', () {
    MindMap tasks() {
      final m = structureSample();
      final k = byText(m, 'Kosten');
      k.children[0].task
        ..priority = 3
        ..percentage = 100
        ..dueDate = DateTime(2026, 7, 3);
      k.children[1].task
        ..priority = 1
        ..percentage = 0
        ..dueDate = DateTime(2026, 6, 1);
      k.children[2].task.percentage = 50;
      return m;
    }

    test('Alphabetisch, Priorität, Fortschritt, Fälligkeit', () {
      doc = MapDocument(map: tasks());
      final k = byText(doc.map, 'Kosten');
      List<String> names() => k.children.map((t) => t.text).toList();
      sortSubtopics(doc, SortKey.alphabetical, topicId: k.id);
      expect(names(), ['Campingplätze', 'Essen', 'Fähre']);
      sortSubtopics(doc, SortKey.priority, topicId: k.id);
      expect(names(), ['Campingplätze', 'Fähre', 'Essen']);
      sortSubtopics(doc, SortKey.progress, topicId: k.id);
      expect(names(), ['Campingplätze', 'Essen', 'Fähre']);
      sortSubtopics(doc, SortKey.dueDate, topicId: k.id, descending: true);
      expect(names().take(2), ['Fähre', 'Campingplätze']);
      expect(roundTrip(doc.map).root.children.last.children.first.text, 'Fähre');
      doc.undo();
      final again = byText(doc.map, 'Kosten').children.map((t) => t.text);
      expect(again, ['Campingplätze', 'Essen', 'Fähre']);
    });

    test('Alle Ebenen sortiert auch Enkel', () {
      final s = byText(doc.map, 'Übernachtung');
      sortSubtopics(doc, SortKey.alphabetical, topicId: s.id, allLevels: true);
      expect(s.children.map((t) => t.text), ['Isomatte', 'Schlafsack', 'Zelt']);
      expect(byText(doc.map, 'Zelt').children.map((t) => t.text),
          ['Heringe', 'Plane']);
    });
  });

  group('Format', () {
    test('Format-Felder überstehen die .mmap-Runde', () {
      final t = byText(doc.map, 'Fahrrad');
      doc.select(t.id);
      setShape(doc, TopicShape.capsule);
      setFillColor(doc, 0xffe6f2e8);
      setLineColor(doc, 0xff2e7d4f);
      setFontColor(doc, 0xff101820);
      setFontSize(doc, 14);
      setBranchLine(doc, BranchLineStyle.roundedElbow);
      setWidth(doc, 45);
      setChildSpacing(doc, 12);
      setSiblingSpacing(doc, 2.5);
      final back = byText(roundTrip(doc.map), 'Fahrrad');
      expect(back.shape, TopicShape.capsule);
      expect(back.branchLine, BranchLineStyle.roundedElbow);
      expect((back.width, back.childSpacing, back.siblingSpacing),
          (45.0, 12.0, 2.5));
      expect(back.font.size, 14);
      resetFormatting(doc);
      expect((t.shape, t.fillColor, t.branchLine, t.width),
          (TopicShape.inherit, null, null, null));
    });

    test('Schrift größer/kleiner in Referenz-Stufen', () {
      final t = byText(doc.map, 'Route');
      doc.select(t.id);
      growFont(doc, larger: true);
      expect(t.font.size, 12);
      growFont(doc, larger: true);
      expect(t.font.size, 14);
      growFont(doc, larger: false);
      expect(t.font.size, 12);
    });

    test('Pinsel: einmal oder dauerhaft', () {
      final src = byText(doc.map, 'Route')
        ..fillColor = 0xfffce4ec
        ..shape = TopicShape.hexagon;
      final brush = FormatBrush()..pick(src);
      expect(brush.applyTo(doc, byText(doc.map, 'Team').id), isTrue);
      expect(byText(doc.map, 'Team').shape, TopicShape.hexagon);
      expect(brush.active, isFalse);
      brush.pick(src, sticky: true);
      brush.applyTo(doc, byText(doc.map, 'Kosten').id);
      brush.applyTo(doc, byText(doc.map, 'Fahrrad').id);
      expect(brush.active, isTrue);
      expect(byText(doc.map, 'Fahrrad').fillColor, 0xfffce4ec);
      brush.stop();
      expect(brush.active, isFalse);
    });
  });

  group('Map-Designs', () {
    test('Ohne Kennung: Standard-StyleGroup → klassisch, eigenes Design → Datei',
        () {
      final m = MmapReader.read(fixtureBytes('2024_Schweden.mmap'));
      expect(resolveDesign(m).id, classicDesignId);
      m.style!.main.fillColor = 0xffff0000;
      // Klassisches Design liest die StyleGroup der Datei direkt.
      expect(resolveDesign(m).id, classicDesignId);
      expect(designFromStyle(m.style!).light.main!.fill!.toARGB32(), 0xffff0000);
    }, skip: packlistenSkip);

    test('Zuweisen schreibt Kennung und StyleGroup (Referenz sieht es)', () {
      final d = MapDocument(map: MmapReader.read(fixtureBytes('2024_Schweden.mmap')));
      applyDesign(d, MapDesigns.kaktus);
      expect(resolveDesign(d.map).id, 'kaktus');
      final back = roundTrip(d.map);
      expect(back.designId, 'kaktus');
      expect(back.style!.central.fillColor, 0xff2e6b4a);
      expect(back.style!.boundaryShape, BoundaryShape.scallops);
      d.undo();
      expect(resolveDesign(d.map).id, classicDesignId);
    }, skip: packlistenSkip);

    test('Alte und unbekannte Kennungen ergeben das klassische Design', () {
      // Frühere Stände schrieben den Produktnamen des Referenzprogramms bzw.
      // „datei" als Kennung; beides muss weiter klassisch zeichnen.
      for (final old in ['mind' 'manager', 'datei', 'gibt-es-nicht', null]) {
        final m = MmapTemplate.newMap()..designId = old;
        final d = resolveDesign(m);
        expect(d.isClassic, isTrue, reason: '$old');
        expect(d.id, classicDesignId, reason: '$old');
        // Nach dem Speichern bleibt die Kennung der Datei unverändert.
        expect(roundTrip(m).designId, old, reason: '$old');
      }
    });

    test('Klassisch entspricht den Standard-Farben der Referenz', () {
      final s = MapDesigns.klassisch.toMapStyle(null);
      expect(isClassicStandard(s), isTrue);
      expect(s.deep.shape, TopicShape.line);
      expect(s.central.branchLine, BranchLineStyle.roundedElbow);
    });
  });
}
