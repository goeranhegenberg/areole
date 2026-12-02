// Ansichtsdaten in der .mmap wie Referenz 17: Ein-/Ausblenden
// (`ap:VisibilityStyle`), gespeicherte Abfragen (`ap:FiltersGroup`),
// „Filter ignorieren" (`ap:FilterSettings`), Folien (`ap:NamedViewGroup` +
// `ap:MapViewGroup/ap:VisibleRoot`), Analyseansichten (`cor:Custom` des
// Add-ins) und die Wortzahl der Statistik.
//
// Die Fixtures unter `test/fixtures/ansichten_ref17/` hat Referenz 17.1 selbst
// geschrieben (per COM aus `beispiele/projektplan.mmap` erzeugt bzw. eine
// Areole-Datei geöffnet und wieder gespeichert): Lesen muss genau das
// liefern, was die Referenz zeigt, und eine unveränderte Runde darf das XML
// nicht ändern.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/mmap/mmap_xml.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'format_test_utils.dart';

Uint8List refFixture(String name) =>
    File('test/fixtures/ansichten_ref17/$name').readAsBytesSync();

XmlElement mapXml(Uint8List mmap) =>
    XmlDocument.parse(documentXmlOf(mmap)).rootElement;

MindMap roundTrip(MindMap m) => MmapReader.read(MmapWriter.write(m));

Topic byText(MindMap m, String text) {
  for (final t in m.allTopics) {
    if (t.text == text) return t;
  }
  throw StateError('Kein Zweig „$text"');
}

void expectUnchanged(Uint8List bytes) {
  final out = MmapWriter.write(MmapReader.read(bytes));
  final d = stableDiff(documentXmlOf(bytes), documentXmlOf(out));
  expect(d.removed, isEmpty, reason: 'entfernt: ${d.removed.take(5)}');
  expect(d.added, isEmpty, reason: 'hinzugefügt: ${d.added.take(5)}');
}

void main() {
  refMain();
  test('Referenz-Runde: Testmap übersteht Areole', () {
    expectRefRoundTrip(roundTrip(refRoundTripMap()));
  });
  test('Referenz-Runde: von Areole geschrieben, von der Referenz gespeichert', () {
    // Areole → Referenz 17.1 (COM: öffnen, Folien/Ansichtsfilter geprüft,
    // SaveAs) → Areole.
    final bytes = refFixture('areole_runde_ref17.mmap');
    expectRefRoundTrip(MmapReader.read(bytes));
    expectUnchanged(bytes);
  });

  group('Ein-/Ausblenden (ap:VisibilityStyle)', () {
    test('Datei der Referenz: alle COM-Klassen ausgeblendet', () {
      final bytes = refFixture('einblenden_ref17.mmap');
      final v = MmapReader.read(bytes).views.visibility;
      for (final c in [
        MapElementClass.icons,
        MapElementClass.images,
        MapElementClass.taskInfo,
        MapElementClass.notesIcons,
        MapElementClass.linkIcons,
        MapElementClass.labels,
        MapElementClass.comments,
        MapElementClass.revision,
        MapElementClass.topicPins,
        MapElementClass.callouts,
        MapElementClass.relationships,
        MapElementClass.floatingTopics,
      ]) {
        expect(v.isHidden(c), isTrue, reason: c.name);
      }
      expect(v.isHidden(MapElementClass.tags), isFalse);
      expectUnchanged(bytes);
    });

    test('Ausblenden schreibt alle 24 Attribute, Vorgabe entfernt das Element', () {
      final m = MmapReader.read(beispielBytes('projektplan.mmap'));
      expect(m.views.visibility.isCustomized, isFalse);
      m.views.visibility.hidden
        ..add(MapElementClass.tags)
        ..add(MapElementClass.relationships);
      final out = MmapWriter.write(m);
      final v = apPath(mapXml(out), ['DocumentGroup', 'VisibilityStyle'])!;
      expect(v.attributes.where((a) => a.name.local != 'Dirty'), hasLength(24));
      expect(v.getAttribute('HideTextLabelMarkers'), 'true');
      expect(v.getAttribute('HideRelationships'), 'true');
      expect(v.getAttribute('HideMapVersionNumber'), 'true');
      expect(v.getAttribute('HideTaskInformationYear'), 'true');
      expect(v.getAttribute('ShowMiniView'), 'false');
      final back = MmapReader.read(out);
      expect(back.views.visibility.sameAs(m.views.visibility), isTrue);

      back.views.visibility.hidden
        ..clear()
        ..addAll(ElementVisibility.defaults());
      final reset = MmapWriter.write(back);
      expect(apPath(mapXml(reset), ['DocumentGroup', 'VisibilityStyle']), isNull);
    });
  });

  group('Gespeicherte Abfragen (ap:FiltersGroup)', () {
    test('Abfragen aus der Referenz lesen (Bitmaske, Datumsfilter)', () {
      final bytes = refFixture('abfragen_ref17.mmap');
      final q = MmapReader.read(bytes).views.queries;
      expect(q.map((x) => x.name), [
        'Wichtig Planung',
        'Notizen+Links diese Woche',
      ]);
      expect(q[0].query.icons, {'${kUrn}FlagRed'});
      expect(q[0].query.priorities, {1});
      expect(q[0].query.text, 'Planung');
      expect(q[0].query.expandMatches, isTrue);
      expect(q[1].query.properties, {
        QueryProperty.hyperlink,
        QueryProperty.notes,
      });
      expect(q[1].query.propertiesMatchAll, isTrue);
      expect(q[1].query.start, QueryDate.thisWeek);
      expect(q[1].query.end, QueryDate.notUsed);
      expect(q[1].query.expandMatches, isFalse);
      expect(q[0].id, 'M3q9ijbeQdGhfS154Kvc8A==');
      expectUnchanged(bytes);
    });

    test('neue Abfrage wie die Referenz schreiben, Runde übersteht alles', () {
      final m = MmapReader.read(beispielBytes('projektplan.mmap'));
      final query = TopicQuery(
        icons: {'${kUrn}FlagRed'},
        tags: {'Team A'},
        priorities: {1, 2},
        percentages: {50},
        resources: {'Göran'},
        markersMatchAll: true,
        start: QueryDate.custom,
        startFrom: DateTime(2027, 1, 4),
        startTo: DateTime(2027, 1, 29),
        end: QueryDate.nextWeek,
        duration: 3,
        durationUnit: QueryDurationUnit.day,
        durationCompare: QueryCompare.greaterThan,
        milestone: true,
        pastDue: true,
        properties: {QueryProperty.notes, QueryProperty.attachments},
        expandMatches: false,
        text: 'Abnahme',
      );
      m.views.queries.add(
        SavedQuery(id: 'rjv0G4y2Tt6bEEkQtrmVVg==', name: 'Test', query: query),
      );
      final out = MmapWriter.write(m);
      final g = apPath(mapXml(out), ['FiltersGroup', 'NamedTopicFilterGroup'])!;
      expect(g.getAttribute('UniqueIndex'), 'rjv0G4y2Tt6bEEkQtrmVVg==');
      expect(
        g.childElements.map((e) => e.name.local).toList(),
        ['GroupName', 'Id', 'MarkerCriteriaGroup', 'TaskCriteriaGroup', 'MatchCriteria'],
      );
      final time = apPath(g, ['TaskCriteriaGroup', 'TaskTimeCriteria'])!;
      expect(time.getAttribute('StartDateCriteria'), '${kUrn}Custom');
      expect(time.getAttribute('StartFromDate'), '2027-01-04T00:00:00');
      expect(time.getAttribute('EndDateCriteria'), '${kUrn}NextWeek');
      expect(time.getAttribute('DurationUnit'), '${kUrn}Day');
      expect(time.getAttribute('DurationComparisonCriteria'), '${kUrn}GreaterThan');
      final match = apChild(g, 'MatchCriteria')!;
      expect(match.getAttribute('TopicPropertyCriteria'), '6');
      expect(match.getAttribute('MapMarkerMatchOption'), '${kUrn}MatchAll');
      // Reihenfolge der Map-Kinder laut XSD: vor NamedViewGroup.
      final names = mapXml(out).childElements.map((e) => e.name.local).toList();
      expect(names.indexOf('FiltersGroup'), greaterThan(names.indexOf('MarkersSetGroup')));

      final back = MmapReader.read(out).views.queries.single;
      expect(back.name, 'Test');
      expect(back.query.sameAs(query), isTrue);
      // Unverändert speichern: XML bleibt.
      expectUnchanged(out);
    });

    test('Abfrage löschen entfernt die Gruppe', () {
      final m = MmapReader.read(refFixture('abfragen_ref17.mmap'));
      m.views.queries.removeAt(0);
      final back = roundTrip(m);
      expect(back.views.queries.map((q) => q.name), ['Notizen+Links diese Woche']);
      m.views.queries.clear();
      expect(apChild(mapXml(MmapWriter.write(m)), 'FiltersGroup'), isNull);
    });
  });

  group('Filter ignorieren (ap:FilterSettings)', () {
    test('Referenz-Datei lesen, setzen, entfernen', () {
      final bytes = refFixture('filter_ignorieren_ref17.mmap');
      final m = MmapReader.read(bytes);
      final ignored = m.allTopics.where((t) => t.ignoreFilters).toList();
      expect(ignored, hasLength(1));
      expectUnchanged(bytes);

      ignored.single.ignoreFilters = false;
      final other = m.allTopics.firstWhere((t) => t.text.isNotEmpty && !identical(t, ignored.single) && t != m.root);
      other.ignoreFilters = true;
      final out = MmapWriter.write(m);
      expect(documentXmlOf(out), contains('IgnoreFilters="true"'));
      final back = MmapReader.read(out);
      expect(back.findById(other.id)!.ignoreFilters, isTrue);
      expect(back.findById(ignored.single.id)!.ignoreFilters, isFalse);
      // Neu angelegt als letztes Kind des Zweigs (XSD).
      final el = mapXml(out).descendantElements.firstWhere(
        (e) => isAp(e, 'Topic') && e.getAttribute('OId') == other.id,
      );
      expect(el.childElements.last.name.local, 'FilterSettings');
    });
  });

  group('Folien (ap:NamedViewGroup)', () {
    test('Folien der Referenz: Reihenfolge, Name, Zweig', () {
      final bytes = refFixture('folien_ref17.mmap');
      final m = MmapReader.read(bytes);
      final s = m.views.slides;
      expect(s.map((x) => x.name), ['Planung', 'Umsetzung', 'Abnahme', 'Website-Relaunch']);
      expect(m.findById(s[0].topicId!)!.text, 'Planung');
      expect(s.last.topicId, isNull, reason: 'Folie des Hauptthemas');
      expect(s[0].scale, closeTo(0.5117, 0.001));
      expectUnchanged(bytes);
    });

    test('Folie anlegen, umbenennen, verschieben, löschen', () {
      final m = MmapReader.read(refFixture('folien_ref17.mmap'));
      final views = m.views;
      final kick = byText(m, 'Kickoff');
      views.slides
        ..add(
          MapSlide(
            id: 'nEuEFoLiE0000000000000==',
            name: 'Kickoff',
            topicId: kick.id,
            viewIndex: views.nextViewIndex,
          ),
        )
        ..insert(0, views.slides.removeAt(2)) // Abnahme nach vorn
        ..removeWhere((x) => x.name == 'Umsetzung');
      views.slides[1].name = 'Planung (Woche 1)';
      final out = MmapWriter.write(m);
      final back = MmapReader.read(out).views.slides;
      expect(back.map((x) => x.name), [
        'Abnahme',
        'Planung (Woche 1)',
        'Website-Relaunch',
        'Kickoff',
      ]);
      expect(back.last.topicId, kick.id);
      final xml = mapXml(out);
      final named = apChildren(apChild(xml, 'NamedViewGroup'), 'NamedView').toList();
      expect(named, hasLength(5), reason: 'Grundansicht + 4 Folien');
      final indices = named.map((e) => e.getAttribute('ViewIndex')).toSet();
      expect(indices, hasLength(5), reason: 'eindeutige ViewIndex');
      // Gelöschte Folie: keine MapViewGroup, keine Zweigzustände mehr.
      final removedIndex = '3';
      expect(
        apChildren(xml, 'MapViewGroup').where((g) => g.getAttribute('ViewIndex') == removedIndex),
        isEmpty,
      );
      expect(
        xml.descendantElements.where(
          (e) => isAp(e, 'TopicViewGroup') && e.getAttribute('ViewIndex') == removedIndex,
        ),
        isEmpty,
      );
      expectUnchanged(out);
    });

    test('Erste Folie in einer Map ohne Folien legt die Grundansicht an', () {
      final m = MmapReader.read(beispielBytes('projektplan.mmap'));
      final t = byText(m, 'Planung');
      m.views.slides.add(
        MapSlide(id: 'AAAAAAAAAAAAAAAAAAAAAA==', name: 'Planung', topicId: t.id, viewIndex: m.views.nextViewIndex),
      );
      final xml = mapXml(MmapWriter.write(m));
      final named = apChildren(apChild(xml, 'NamedViewGroup'), 'NamedView').toList();
      expect(named, hasLength(2));
      final slideIndex = named[1].getAttribute('ViewIndex');
      expect(named[0].getAttribute('ViewIndex'), isNot(slideIndex));
      final g = apChildren(xml, 'MapViewGroup').firstWhere((e) => e.getAttribute('ViewIndex') == slideIndex);
      expect(apPath(g, ['VisibleRoot', 'ObjectReference'])!.getAttribute('OIdRef'), t.id);
    });
  });

  group('Analyseansicht (Add-in der Referenz)', () {
    test('Ansichten und Zweiglagen lesen, Runde ohne Änderung', () {
      final bytes = refFixture('analyse_ref17.mmap');
      final m = MmapReader.read(bytes);
      final a = m.views.analyses;
      expect(a, hasLength(1));
      expect(a[0].name, 'Aufwand contra Auswirkung');
      expect(a[0].type, AnalysisType.segmented);
      expect(a[0].usesBands, isFalse);
      expect(a[0].x.name, 'Erwartete Auswirkung');
      expect(a[0].areas, ['Aufbewahren', 'Untersuchen', 'Ignorieren', 'Ausführen']);
      expect(a[0].icons.first, 'StockIcon-64.jpg');
      final placed = a[0].placements.entries.where((e) => e.value.placed);
      expect(placed, isNotEmpty);
      expectUnchanged(bytes);
    });

    test('neue Ansicht und Lage schreiben wie das Add-in', () {
      final m = MmapReader.read(beispielBytes('projektplan.mmap'));
      final t = byText(m, 'Planung');
      m.views.analyses.add(
        AnalysisView(
          name: 'Zeit Management',
          type: AnalysisType.twoAxis,
          settings: 'default=false',
          x: AnalysisAxis(name: 'Dringlichkeit'),
          y: AnalysisAxis(name: 'Wichtigkeit', highIsGood: false),
          icons: ['TaskPriorityIcon-2.jpg', 'TaskPriorityIcon-1.jpg', 'TaskPriorityIcon-4.jpg', 'TaskPriorityIcon-3.jpg'],
          placements: {t.id: const AnalysisPlacement(x: 80, y: 25)},
        ),
      );
      final out = MmapWriter.write(m);
      final xml = documentXmlOf(out);
      expect(xml, contains('analyticsname="Zeit Management"'));
      expect(xml, contains('analyticsx="Dringlichkeit,Hoch,Niedrig,True"'));
      expect(xml, contains('analyticsy="Wichtigkeit,Hoch,Niedrig,False"'));
      expect(xml, contains('analyticstype="2axis"'));
      expect(xml, contains('analyticsname="@@notfound@@"'));
      expect(xml, contains('analyticscoord="80;25"'));
      expect(xml, contains('cst0:tabindex="0"'));
      final back = MmapReader.read(out).views.analyses.single;
      expect(back.name, 'Zeit Management');
      expect(back.usesBands, isTrue);
      expect(back.y.highIsGood, isFalse);
      expect(back.placements[t.id], const AnalysisPlacement(x: 80, y: 25));
      expectUnchanged(out);
    });
  });

  test('Statistik: Wörter wie die Referenz (statt Vorlagenwert)', () {
    final m = MmapReader.read(beispielBytes('projektplan.mmap'));
    byText(m, 'Planung').text = 'Planung und Vorbereitung';
    final out = MmapWriter.write(m);
    final words = int.parse(
      apPath(mapXml(out), ['DocumentGroup', 'Statistics'])!.getAttribute('NumberOfWords')!,
    );
    final expected = m.allTopics.fold<int>(
      0,
      (n, t) => n + t.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length,
    );
    // Callouts zählen ebenfalls (allTopics kennt sie nicht).
    expect(words, greaterThanOrEqualTo(expected));
    expect(words, lessThan(expected + 10));
  });
}

// ---------------------------------------------------------------------------
// Referenz-Runde: Areole schreibt Testdateien (REF_OUT), die Referenz öffnet
// und speichert sie per COM, Areole liest das Ergebnis (REF_IN) wieder.
//
//   flutter test test/format/mmap_views_test.dart --dart-define=REF_OUT=<ordner>
//   flutter test test/format/mmap_views_test.dart --dart-define=REF_IN=<ordner>
// ---------------------------------------------------------------------------

const _refOut = String.fromEnvironment('REF_OUT');
const _refIn = String.fromEnvironment('REF_IN');

MindMap refRoundTripMap() {
  final m = MmapReader.read(beispielBytes('projektplan.mmap'));
  m.views.visibility.hidden
    ..add(MapElementClass.icons)
    ..add(MapElementClass.relationships)
    ..add(MapElementClass.tags);
  m.views.queries.add(
    SavedQuery(
      id: 'QXJlb2xlQWJmcmFnZTAwMQ==',
      name: 'Areole: Prio 1 mit Notiz',
      query: TopicQuery(
        icons: {'${kUrn}FlagRed'},
        priorities: {1},
        properties: {QueryProperty.notes, QueryProperty.hyperlink},
        start: QueryDate.nextWeek,
        duration: 2,
        durationUnit: QueryDurationUnit.day,
        durationCompare: QueryCompare.greaterThan,
        text: 'Abnahme',
      ),
    ),
  );
  byText(m, 'Umsetzung').ignoreFilters = true;
  m.views.slides
    ..add(
      MapSlide(
        id: 'QXJlb2xlRm9saWUwMDAwMQ==',
        name: 'Areole-Folie Planung',
        topicId: byText(m, 'Planung').id,
        viewIndex: m.views.nextViewIndex,
      ),
    )
    ..add(
      MapSlide(
        id: 'QXJlb2xlRm9saWUwMDAwMg==',
        name: 'Areole-Folie Übersicht',
        viewIndex: m.views.nextViewIndex + 1,
      ),
    );
  m.views.analyses.add(
    AnalysisView(
      name: 'Areole Analyse',
      x: AnalysisAxis(name: 'Nutzen'),
      y: AnalysisAxis(name: 'Aufwand', highIsGood: false),
      areas: ['Prüfen', 'Sofort', 'Später', 'Lassen'],
      icons: [
        'TaskPriorityIcon-2.jpg',
        'TaskPriorityIcon-1.jpg',
        'TaskPriorityIcon-4.jpg',
        'TaskPriorityIcon-3.jpg',
      ],
      placements: {
        byText(m, 'Planung').id: const AnalysisPlacement(x: 80, y: 70),
        byText(m, 'Umsetzung').id: const AnalysisPlacement(
          status: AnalysisPlacement.used,
        ),
      },
    ),
  );
  return m;
}

void expectRefRoundTrip(MindMap back) {
  final v = back.views;
  expect(v.visibility.isHidden(MapElementClass.icons), isTrue);
  expect(v.visibility.isHidden(MapElementClass.relationships), isTrue);
  expect(v.visibility.isHidden(MapElementClass.tags), isTrue);
  expect(v.visibility.isHidden(MapElementClass.images), isFalse);
  final q = v.queries.single;
  expect(q.name, 'Areole: Prio 1 mit Notiz');
  expect(q.query.priorities, {1});
  expect(q.query.icons, {'${kUrn}FlagRed'});
  expect(q.query.properties, {QueryProperty.notes, QueryProperty.hyperlink});
  expect(q.query.start, QueryDate.nextWeek);
  expect(q.query.duration, 2);
  expect(q.query.durationCompare, QueryCompare.greaterThan);
  expect(q.query.text, 'Abnahme');
  expect(byText(back, 'Umsetzung').ignoreFilters, isTrue);
  expect(v.slides.map((s) => s.name), [
    'Areole-Folie Planung',
    'Areole-Folie Übersicht',
  ]);
  expect(back.findById(v.slides.first.topicId!)!.text, 'Planung');
  expect(v.slides.last.topicId, isNull);
  final a = v.analyses.single;
  expect(a.name, 'Areole Analyse');
  expect(a.y.highIsGood, isFalse);
  expect(a.areas, ['Prüfen', 'Sofort', 'Später', 'Lassen']);
  expect(a.placements[byText(back, 'Planung').id]!.placed, isTrue);
  expect(a.placements[byText(back, 'Planung').id]!.x, 80);
}

void refMain() {
  test('Referenz-Runde: Dateien schreiben', () {
    final m = refRoundTripMap();
    final bytes = MmapWriter.write(m);
    expectRefRoundTrip(MmapReader.read(bytes));
    Directory(_refOut).createSync(recursive: true);
    File('$_refOut/areole_ansichten2.mmap').writeAsBytesSync(bytes);
  }, skip: _refOut.isEmpty);

  test('Referenz-Runde: von der Referenz gespeicherte Datei lesen', () {
    final f = File('$_refIn/areole_ansichten2_ref.mmap');
    expectRefRoundTrip(MmapReader.read(f.readAsBytesSync()));
  }, skip: _refIn.isEmpty);
}
