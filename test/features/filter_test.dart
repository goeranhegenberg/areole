// Filter: Kriterien, Anwenden (Nur Treffer / Abblenden / Ausblenden), Undo,
// Projektion – und der Filterzustand übersteht die .mmap-Runde (echte
// Packlisten, die im Referenzprogramm gefiltert gespeichert wurden).

import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/filter/filter_engine.dart';
import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/features/views/projection.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';

Topic byText(MindMap m, String text) =>
    walkWithParents(m).map((e) => e.$1).firstWhere((t) => t.text == text);

void main() {
  group('TopicFilter', () {
    final t = Topic(id: 'a', text: 'Zelt aufbauen')
      ..icons = ['${kUrn}FlagRed']
      ..tags = ['Camping']
      ..task = TaskInfo(percentage: 60, priority: 2, resources: ['Göran'])
      ..notesXhtml =
          '<html xmlns="http://www.w3.org/1999/xhtml"><p>Heringe &amp; Leinen</p></html>';

    test('Gruppen UND / ODER', () {
      final f = TopicFilter(priorities: {2}, progress: {50});
      expect(f.matches(t), isTrue, reason: '60 % liegt in der 50-%-Stufe');
      f.priorities
        ..clear()
        ..add(1);
      expect(f.matches(t), isFalse);
      f.matchAll = false;
      expect(f.matches(t), isTrue);
    });

    test('Text in Zweig, Tag und Notiz (ohne Groß/Klein)', () {
      expect(TopicFilter(text: 'zelt').matches(t), isTrue);
      expect(TopicFilter(text: 'camp').matches(t), isTrue);
      expect(TopicFilter(text: 'heringe & leinen').matches(t), isTrue);
      expect(TopicFilter(text: 'Schlafsack').matches(t), isFalse);
      expect(TopicFilter().matches(t), isFalse, reason: 'leer = kein Treffer');
    });

    test('Ressourcen und Symbole', () {
      expect(TopicFilter(resources: {'Göran'}).matches(t), isTrue);
      expect(TopicFilter(icons: {'${kUrn}FlagRed'}).matches(t), isTrue);
      expect(TopicFilter(icons: {'${kUrn}FlagBlue'}).matches(t), isFalse);
    });

    test('Fälligkeit nach Tagen', () {
      final now = DateTime(2026, 11, 4, 15); // Mittwoch
      expect(dueBucket(DateTime(2026, 11, 3), now), DueFilter.overdue);
      expect(dueBucket(DateTime(2026, 11, 4, 8), now), DueFilter.today);
      expect(dueBucket(DateTime(2026, 11, 8), now), DueFilter.thisWeek);
      expect(dueBucket(DateTime(2026, 11, 9), now), DueFilter.later);
      expect(dueBucket(null, now), DueFilter.none);
    });
  });

  group('applyFilter auf dem Dokument', () {
    late MapDocument doc;
    setUp(() {
      doc = MapDocument(map: SampleMaps.winterSweden(), title: 'Test');
      doc.select(doc.map.root.id);
    });

    test('Nur Treffer: Treffer + Weg sichtbar, Rest ausgeblendet, Undo', () {
      final f = TopicFilter(priorities: {1});
      final matches = applyFilter(doc, f, FilterMode.show);
      expect(matches, isNotEmpty);
      final reisepass = byText(doc.map, 'Reisepass');
      expect(matches, contains(reisepass.id));
      expect(reisepass.hidden, isFalse);
      // Weg dorthin bleibt sichtbar.
      var p = doc.parentOf(reisepass);
      while (p != null) {
        expect(p.hidden, isFalse, reason: p.text);
        p = doc.parentOf(p);
      }
      expect(byText(doc.map, 'Skihose').hidden, isTrue);
      expect(isMapFiltered(doc.map), isTrue);
      expect(hiddenTopicCount(doc.map), greaterThan(5));

      // Projektion zeigt die ausgeblendeten Zweige nicht.
      final shown = projectMap(doc.map).allTopics.map((t) => t.text).toSet();
      expect(shown, contains('Reisepass'));
      expect(shown, isNot(contains('Skihose')));

      doc.undo();
      expect(isMapFiltered(doc.map), isFalse);
    });

    test('Abblenden: Nicht-Treffer faded, nichts ausgeblendet', () {
      applyFilter(doc, TopicFilter(text: 'Stirnlampe'), FilterMode.fade);
      expect(byText(doc.map, 'Stirnlampe').faded, isFalse);
      expect(byText(doc.map, 'Skihose').faded, isTrue);
      expect(hiddenTopicCount(doc.map), 0);
      expect(fadedTopicCount(doc.map), greaterThan(5));
    });

    test('Treffer ausblenden (Erledigte ausblenden)', () {
      applyFilter(doc, TopicFilter(progress: {100}), FilterMode.hide);
      expect(byText(doc.map, 'Reisepass').hidden, isTrue);
      expect(byText(doc.map, 'Stirnlampe').hidden, isFalse);
      clearFilter(doc);
      expect(isMapFiltered(doc.map), isFalse);
    });

    test('Auswahl ausblenden / nur Auswahl einblenden', () {
      final skihose = byText(doc.map, 'Skihose');
      doc.select(skihose.id);
      final hidden = hideSelection(doc);
      expect(hidden, {skihose.id});
      expect(skihose.hidden, isTrue);
      expect(doc.primaryId, isNot(skihose.id), reason: 'Auswahl wandert');

      clearFilter(doc);
      final kleidung = byText(doc.map, 'Kleidung');
      doc.select(kleidung.id);
      showOnlySelection(doc);
      expect(kleidung.hidden, isFalse);
      expect(kleidung.descendants.every((d) => !d.hidden), isTrue);
      expect(byText(doc.map, 'Reisepass').hidden, isTrue);
    });

    test('Eingeklappte Zweige mit Treffern werden aufgeklappt', () {
      final kleidung = byText(doc.map, 'Kleidung');
      doc.setCollapsed(kleidung.id, true);
      applyFilter(doc, TopicFilter(text: 'Pullover'), FilterMode.show);
      expect(kleidung.collapsed, isFalse);
    });
  });

  group('Drill-down-Projektion', () {
    test('Zweig wird Hauptthema, freie Anmerkungen entfallen', () {
      final map = SampleMaps.winterSweden()
        ..floatingTopics.add(Topic(id: 'f1', text: 'Frei'));
      final kleidung = byText(map, 'Kleidung');
      final view = projectMap(map, rootId: kleidung.id);
      expect(view.root.id, kleidung.id);
      expect(view.floatingTopics, isEmpty);
      expect(view.root.layout, TopicLayout.map);
      expect(
        identical(view.root.task, kleidung.task),
        isTrue,
        reason: 'Werte geteilt, nicht kopiert',
      );
      expect(pathTo(map, byText(map, 'Pullover').id).first, map.root);
    });

    test('Ohne Filter/Drill liefert die Projektion die Map selbst', () {
      final map = SampleMaps.winterSweden();
      expect(identical(projectMap(map), map), isTrue);
      final all = projectMap(map, expandAll: true);
      expect(all.allTopics.every((t) => !t.collapsed), isTrue);
    });
  });

  group('.mmap-Runde (echte Packlisten)', () {
    test('Filter der Referenz wird gelesen und bleibt beim Speichern', () {
      final bytes = fixtureBytes('2015_Camporee_eine Woche.mmap');
      final m = MmapReader.read(bytes);
      expect(isMapFiltered(m), isTrue);
      final hidden = walkWithParents(m).where((e) => e.$1.hidden).length;
      expect(hidden, 32);
      // Unverändert speichern: Document.xml bleibt kanonisch gleich.
      final out = MmapWriter.write(m);
      final d = stableDiff(documentXmlOf(bytes), documentXmlOf(out));
      expect(d.removed, isEmpty);
      expect(d.added, isEmpty);
      final again = MmapReader.read(out);
      expect(walkWithParents(again).where((e) => e.$1.hidden).length, 32);
    });

    test('Filter entfernen und neuer Filter überstehen die Runde', () {
      final bytes = fixtureBytes('2015_Camporee_eine Woche.mmap');
      final doc = MapDocument(map: MmapReader.read(bytes), title: 'Camporee');
      clearFilter(doc);
      var m = MmapReader.read(MmapWriter.write(doc.map));
      expect(isMapFiltered(m), isFalse);

      // Erledigte (100 %) ausblenden → als ap:Visibility Hidden gespeichert.
      final doc2 = MapDocument(map: m, title: 'Camporee');
      final matches = applyFilter(
        doc2,
        TopicFilter(progress: {100}),
        FilterMode.hide,
      );
      expect(matches, isNotEmpty);
      final out = MmapWriter.write(doc2.map);
      expect(documentXmlOf(out), contains('Hidden="true"'));
      m = MmapReader.read(out);
      final reread = walkWithParents(m)
          .where((e) => e.$1.hidden)
          .map((e) => e.$1.id)
          .toSet();
      expect(reread, matches);

      // Abblenden ebenso.
      final doc3 = MapDocument(map: m, title: 'Camporee');
      applyFilter(doc3, TopicFilter(text: 'Zelt'), FilterMode.fade);
      final faded = MmapReader.read(MmapWriter.write(doc3.map));
      expect(fadedTopicCount(faded), fadedTopicCount(doc3.map));
      expect(fadedTopicCount(faded), greaterThan(0));
    });

    test('Neues Thema mit Filterzustand bekommt ap:Visibility', () {
      final doc = MapDocument(
        map: MmapReader.read(fixtureBytes('2024_Schweden.mmap')),
        title: 'Schweden',
      );
      doc.select(doc.map.root.children.first.id);
      final t = doc.insertSubtopic(text: 'Neu', edit: false);
      doc.select(t.id);
      hideSelection(doc);
      final m = MmapReader.read(MmapWriter.write(doc.map));
      expect(m.findById(t.id)?.hidden, isTrue);
    });
  }, skip: packlistenSkip);
}
