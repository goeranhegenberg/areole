// Welle 3 „Ansichten 2": erweiterte Filterkriterien (Aufgabeninfo, weitere
// Eigenschaften), gespeicherte Abfragen (Kriterien ↔ TopicQuery), „Filter
// ignorieren", Auswählen (Unterzweige, Ebene, umkehren, Spezialauswahl,
// Power-Auswahl), „Alles suchen", Map-Statistik, Ein-/Ausblenden in der
// Projektion.

import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/filter/filter_engine.dart';
import 'package:areole/features/filter/query_dates.dart';
import 'package:areole/features/filter/saved_queries.dart';
import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/features/search/search_controller.dart';
import 'package:areole/features/select/select_actions.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/views/element_visibility.dart';
import 'package:areole/features/views/map_statistics.dart';
import 'package:areole/features/views/projection.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

Topic byText(MindMap m, String text) =>
    walkWithParents(m).map((e) => e.$1).firstWhere((t) => t.text == text);

MapDocument sampleDoc() {
  final doc = MapDocument(map: SampleMaps.winterSweden(), title: 'Test');
  doc.select(doc.map.root.id);
  return doc;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Mittwoch, 4. November 2026, 15 Uhr.
  final now = DateTime(2026, 11, 4, 15);

  group('Datumsfilter (pri:DateCriteria)', () {
    test('Zeiträume relativ zu heute (Woche Mo–So)', () {
      DateSpan s(QueryDate c) => querySpan(c, now)!;
      expect(s(QueryDate.today).contains(DateTime(2026, 11, 4, 8)), isTrue);
      expect(s(QueryDate.today).contains(DateTime(2026, 11, 5)), isFalse);
      expect(s(QueryDate.tomorrow).contains(DateTime(2026, 11, 5, 23)), isTrue);
      expect(s(QueryDate.yesterday).contains(DateTime(2026, 11, 3)), isTrue);
      expect(s(QueryDate.thisWeek).from, DateTime(2026, 11, 2));
      expect(s(QueryDate.thisWeek).to, DateTime(2026, 11, 9));
      expect(s(QueryDate.nextWeek).from, DateTime(2026, 11, 9));
      expect(s(QueryDate.lastWeek).from, DateTime(2026, 10, 26));
      expect(s(QueryDate.nextTwoWeeks).to, DateTime(2026, 11, 23));
      expect(s(QueryDate.thisMonth).from, DateTime(2026, 11));
      expect(s(QueryDate.nextMonth).from, DateTime(2026, 12));
      expect(s(QueryDate.nextMonth).to, DateTime(2027));
      expect(s(QueryDate.throughEndOfMonth).from, DateTime(2026, 11, 4));
      expect(s(QueryDate.lastMonth).from, DateTime(2026, 10));
      expect(querySpan(QueryDate.notUsed, now), isNull);
      final custom = querySpan(
        QueryDate.custom,
        now,
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 1, 31),
      )!;
      expect(custom.contains(DateTime(2026, 1, 31, 18)), isTrue);
      expect(custom.contains(DateTime(2026, 2, 1)), isFalse);
    });

    test('Dauer vergleichen (Werktage zu 8 h)', () {
      expect(
        compareDuration(16 * 60, QueryCompare.greaterThan, 1, QueryDurationUnit.day),
        isTrue,
      );
      expect(
        compareDuration(8 * 60, QueryCompare.equalTo, 1, QueryDurationUnit.day),
        isTrue,
      );
      expect(
        compareDuration(null, QueryCompare.lessThan, 1, QueryDurationUnit.day),
        isFalse,
      );
    });
  });

  group('Erweiterte Kriterien', () {
    final t = Topic(id: 'a', text: 'Zelt')
      ..hyperlink = Hyperlink(url: 'https://example.org')
      ..notesXhtml = '<p>Heringe</p>'
      ..task = TaskInfo(
        startDate: DateTime(2026, 11, 3),
        dueDate: DateTime(2026, 11, 6),
        durationMinutes: 4 * 8 * 60,
        milestone: true,
      );
    final bare = Topic(id: 'b', text: 'Schlafsack')
      ..task = TaskInfo(dueDate: DateTime(2026, 11, 1), percentage: 50);

    test('Weitere Eigenschaften: Eine / Alle', () {
      final f = TopicFilter(
        properties: {QueryProperty.notes, QueryProperty.attachments},
      );
      expect(f.matches(t, now: now), isTrue, reason: 'Notiz genügt');
      f.propertiesMatchAll = true;
      expect(f.matches(t, now: now), isFalse, reason: 'kein Anhang');
      f.properties.remove(QueryProperty.attachments);
      f.properties.add(QueryProperty.hyperlink);
      expect(f.matches(t, now: now), isTrue);
      expect(f.matches(bare, now: now), isFalse);
    });

    test('Aufgabeninfo: Start, Ende, Dauer, Meilenstein, Überfällig', () {
      expect(TopicFilter(start: QueryDate.thisWeek).matches(t, now: now), isTrue);
      expect(TopicFilter(start: QueryDate.today).matches(t, now: now), isFalse);
      expect(TopicFilter(end: QueryDate.thisWeek).matches(t, now: now), isTrue);
      expect(TopicFilter(end: QueryDate.nextWeek).matches(t, now: now), isFalse);
      expect(
        TopicFilter(
          durationCompare: QueryCompare.greaterThan,
          duration: 3,
          durationUnit: QueryDurationUnit.day,
        ).matches(t, now: now),
        isTrue,
      );
      expect(TopicFilter(milestone: true).matches(t, now: now), isTrue);
      expect(TopicFilter(milestone: true).matches(bare, now: now), isFalse);
      expect(TopicFilter(pastDue: true).matches(bare, now: now), isTrue);
      expect(TopicFilter(pastDue: true).matches(t, now: now), isFalse);
      bare.task.percentage = 100;
      expect(TopicFilter(pastDue: true).matches(bare, now: now), isFalse);
      bare.task.percentage = 50;
    });

    test('Kriterien ↔ gespeicherte Abfrage', () {
      final f = TopicFilter(
        icons: {'${kUrn}FlagRed'},
        tags: {'Camping'},
        priorities: {1, 0},
        progress: {50, -1},
        due: {DueFilter.overdue},
        properties: {QueryProperty.notes},
        start: QueryDate.custom,
        startFrom: DateTime(2026, 1, 1),
        startTo: DateTime(2026, 1, 31),
        durationCompare: QueryCompare.lessThan,
        duration: 2,
        text: ' Zelt ',
        matchAll: false,
      );
      final q = f.toQuery();
      expect(q.priorities, {1}, reason: '„ohne" kennt die Referenz nicht');
      expect(q.percentages, {50});
      expect(q.pastDue, isTrue, reason: 'Überfällig-Häkchen');
      expect(q.markersMatchAll, isFalse);
      expect(q.text, 'Zelt');
      expect(q.duration, 2);
      final back = (TopicFilter()..loadQuery(q));
      expect(back.toQuery().sameAs(q), isTrue);
      expect(back.icons, {'${kUrn}FlagRed'});
      expect(back.start, QueryDate.custom);
      expect(back.startTo, DateTime(2026, 1, 31));
      expect(back.properties, {QueryProperty.notes});

      // Was Areole nicht auswertet, bleibt erhalten.
      final kept = TopicQuery(atRisk: true, critical: true, categories: {'A'});
      expect((TopicFilter()..loadQuery(kept)).toQuery().atRisk, isTrue);
      expect((TopicFilter()..loadQuery(kept)).toQuery().categories, {'A'});
    });
  });

  group('Gespeicherte Abfragen im Dokument', () {
    test('speichern, ersetzen, umbenennen, löschen – je ein Undo-Schritt', () {
      final doc = sampleDoc();
      final a = saveQuery(doc, 'Wichtig', TopicFilter(priorities: {1}).toQuery());
      expect(doc.map.views.queries.single.name, 'Wichtig');
      expect(a.id.length, 24, reason: 'Base64-GUID wie OIds');
      expect(nextQueryName(doc), 'Abfrage 1');
      saveQuery(doc, 'Wichtig', TopicFilter(priorities: {2}).toQuery());
      expect(doc.map.views.queries, hasLength(1));
      expect(doc.map.views.queries.single.query.priorities, {2});
      renameQuery(doc, a.id, 'Sehr wichtig');
      expect(doc.map.views.queries.single.name, 'Sehr wichtig');
      doc.undo();
      expect(doc.map.views.queries.single.name, 'Wichtig');
      deleteQuery(doc, a.id);
      expect(doc.map.views.queries, isEmpty);
      doc.undo();
      expect(doc.map.views.queries, hasLength(1));
    });
  });

  group('Filter ignorieren', () {
    test('Zweig bleibt bei jedem Modus sichtbar, Weg dorthin auch', () {
      final doc = sampleDoc();
      final laptop = byText(doc.map, 'Laptop');
      doc.select(laptop.id);
      toggleIgnoreFilters(doc);
      expect(laptop.ignoreFilters, isTrue);

      applyFilter(doc, TopicFilter(priorities: {1}), FilterMode.show);
      expect(laptop.hidden, isFalse);
      expect(byText(doc.map, 'Technik').hidden, isFalse);
      expect(byText(doc.map, 'Powerbank').hidden, isTrue);

      applyFilter(doc, TopicFilter(text: 'Laptop'), FilterMode.hide);
      expect(laptop.hidden, isFalse);
      applyFilter(doc, TopicFilter(text: 'Reisepass'), FilterMode.fade);
      expect(laptop.faded, isFalse);
      expect(byText(doc.map, 'Powerbank').faded, isTrue);

      clearFilter(doc);
      doc.select(laptop.id);
      expect(hideSelection(doc), isEmpty);
      expect(laptop.hidden, isFalse);

      doc.select(laptop.id);
      toggleIgnoreFilters(doc);
      expect(laptop.ignoreFilters, isFalse);
      doc.undo();
      expect(doc.map.findById(laptop.id)!.ignoreFilters, isTrue);
    });

    test('Einschalten macht einen ausgeblendeten Zweig sichtbar', () {
      final doc = sampleDoc();
      applyFilter(doc, TopicFilter(priorities: {1}), FilterMode.show);
      final powerbank = byText(doc.map, 'Powerbank');
      expect(powerbank.hidden, isTrue);
      doc.select(powerbank.id);
      toggleIgnoreFilters(doc);
      expect(powerbank.hidden, isFalse);
      expect(byText(doc.map, 'Technik').hidden, isFalse);
    });
  });

  group('Auswählen', () {
    test('Gleiche Ebene, umkehren', () {
      final doc = sampleDoc();
      final kleidung = byText(doc.map, 'Kleidung');
      doc.select(byText(doc.map, 'oben').id);
      selectSameLevel(doc);
      final texts = doc.selectedTopics.map((t) => t.text).toSet();
      expect(texts, containsAll(['oben', 'unten', 'Füße', 'weiteres', 'Reisepass']));
      expect(texts, isNot(contains('Skier')), reason: 'unter eingeklapptem Ski');
      expect(texts, isNot(contains('Kleidung')));

      doc.select(doc.map.root.id);
      invertSelection(doc);
      expect(doc.selection, isNot(contains(doc.map.root.id)));
      expect(doc.selection, contains(kleidung.id));
      expect(doc.selection, isNot(contains(byText(doc.map, 'Skier').id)));
    });

    test('Spezialauswahl nach Art und Bereich', () {
      final doc = sampleDoc();
      expect(
        specialSelect(
          doc,
          kinds: {TopicKindFilter.callout, TopicKindFilter.floating},
        ),
        2,
      );
      expect(
        doc.selectedTopics.map((t) => t.text).toSet(),
        {'Vorher waschen!', '= nur für die Autofahrt'},
      );
      doc.select(byText(doc.map, 'Hygiene').id);
      final n = specialSelect(
        doc,
        kinds: {TopicKindFilter.standard},
        branchOnly: true,
      );
      expect(n, 7);
    });

    test('Power-Auswahl: übereinstimmend / nicht übereinstimmend', () {
      final doc = sampleDoc();
      final n = powerSelect(doc, TopicFilter(priorities: {1}), now: now);
      expect(
        doc.selectedTopics.map((t) => t.text).toSet(),
        {'Reisepass', 'Medikamente'},
      );
      expect(n, 2);
      // Treffer unter eingeklapptem Zweig: wird aufgeklappt.
      final ski = byText(doc.map, 'Ski');
      powerSelect(doc, TopicFilter(text: 'Stöcke'), now: now);
      expect(ski.collapsed, isFalse);
      expect(doc.selectedTopics.single.text, 'Stöcke');

      final total = visibleTopics(doc).length;
      final m = powerSelect(
        doc,
        TopicFilter(priorities: {1}),
        matching: false,
        now: now,
      );
      expect(m, total - 2);
    });
  });

  test('Alles suchen wählt alle Treffer und klappt auf', () {
    final doc = sampleDoc();
    final tab = OpenMap(doc);
    addTearDown(tab.dispose);
    final s = MapSearchController.of(tab)..openBar();
    s.setQuery('Ski');
    final n = s.selectAllHits();
    expect(n, greaterThanOrEqualTo(5));
    expect(byText(doc.map, 'Ski').collapsed, isFalse);
    expect(doc.selectedTopics.every((t) => t.text.contains('Ski')), isTrue);
  });

  test('Map-Statistik zählt wie die Referenz', () {
    final map = SampleMaps.winterSweden();
    final s = MapStatistics.of(map);
    expect(s.topics, map.allTopics.length + 1, reason: '+ Anmerkung');
    expect(s.mainTopics, 7);
    expect(s.callouts, 1);
    expect(s.floating, 1);
    expect(s.hyperlinks, 1);
    expect(s.notes, 1);
    expect(s.relationships, 1);
    expect(s.boundaries, 1);
    expect(wordCount('2 dicke  Socken\nwarm'), 4);
    expect(wordCount(''), 0);
  });

  group('Ein-/Ausblenden (Projektion der Map-Fläche)', () {
    test('Vorgabe ändert nichts, ausgeblendete Klassen fehlen', () {
      final doc = sampleDoc();
      final map = doc.map;
      expect(map.views.visibility.isCustomized, isFalse);
      expect(
        identical(projectMap(map, elements: map.views.visibility), map),
        isTrue,
      );
      setElementHidden(doc, MapElementClass.icons, true);
      setElementHidden(doc, MapElementClass.relationships, true);
      setElementHidden(doc, MapElementClass.callouts, true);
      setElementHidden(doc, MapElementClass.notesIcons, true);
      setElementHidden(doc, MapElementClass.floatingTopics, true);
      expect(map.views.visibility.isCustomized, isTrue);
      final v = projectMap(map, elements: map.views.visibility);
      expect(v.allTopics.every((t) => t.icons.isEmpty), isTrue);
      expect(v.allTopics.every((t) => t.task.priority == null), isTrue);
      expect(v.relationships, isEmpty);
      expect(v.floatingTopics, isEmpty);
      expect(byText(v, 'Skihose').callouts, isEmpty);
      expect(byText(v, 'Medikamente').notesXhtml, isNull);
      // Das Dokument bleibt unverändert.
      expect(byText(map, 'Reisepass').icons, isNotEmpty);
      expect(map.relationships, hasLength(1));
      doc.undo();
      expect(
        doc.map.views.visibility.isHidden(MapElementClass.floatingTopics),
        isFalse,
      );
      resetElementVisibility(doc);
      expect(doc.map.views.visibility.isCustomized, isFalse);
    });

    test('Projektion behält alle Darstellungsfelder (Filter aktiv)', () {
      final map = SampleMaps.winterSweden();
      final pass = byText(map, 'Reisepass')
        ..offsetPinned = true
        ..width = 40
        ..numbering = TopicNumbering();
      byText(map, 'Skier').hidden = true;
      final v = projectMap(map);
      final p = byText(v, 'Reisepass');
      expect(p.offsetPinned, isTrue);
      expect(p.width, 40);
      expect(p.numbering, same(pass.numbering));
      expect(v.views, same(map.views));
    });
  });
}
