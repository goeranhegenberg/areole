// Feiertage, Ressourcen (Verfügbarkeit, Belastung, Auslastung, Verwalten)
// und Gantt-Ausgabe (PNG/SVG/PDF, Bereiche) – reine Logik mit .mmap-Runde.

import 'dart:convert';
import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/markers/marker_actions.dart' show toggleResource;
import 'package:areole/features/planning/gantt/gantt_export.dart';
import 'package:areole/features/planning/german_holidays.dart';
import 'package:areole/features/planning/plan_actions.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/features/planning/planning_state.dart';
import 'package:areole/features/planning/resource_actions.dart';
import 'package:areole/features/planning/resource_model.dart';
import 'package:areole/features/tasks/task_actions.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_xml.dart' show apNs, kUrn;
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/vector/pdf_scene.dart';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../support/test_fonts.dart';
import 'planning_sample.dart';

MindMap _roundTrip(MindMap map) => MmapReader.read(MmapWriter.write(map));

String _xml(MindMap map) {
  final zip = ZipDecoder().decodeBytes(MmapWriter.write(map));
  final f = zip.files.firstWhere((f) => f.name == 'Document.xml');
  return utf8.decode(f.content as List<int>);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(usePlanningClock);

  group('Deutsche Feiertage', () {
    test('Ostern und bewegliche Feiertage', () {
      expect(easterSunday(2026), DateTime(2026, 4, 5));
      expect(easterSunday(2027), DateTime(2027, 3, 28));
      expect(easterSunday(2024), DateTime(2024, 3, 31));
      final by = germanHolidays(2026, GermanState.by);
      expect(by.any((h) => h.name == 'Fronleichnam' && h.date == DateTime(2026, 6, 4)), isTrue);
      expect(by.any((h) => h.name == 'Heilige Drei Könige'), isTrue);
    });

    test('je Bundesland', () {
      final sn = germanHolidays(2026, GermanState.sn);
      expect(sn.any((h) => h.name == 'Buß- und Bettag' && h.date == DateTime(2026, 11, 18)), isTrue);
      expect(sn.any((h) => h.name == 'Reformationstag'), isTrue);
      expect(sn.any((h) => h.name == 'Fronleichnam'), isFalse);
      final be = germanHolidays(2026, GermanState.be);
      expect(be.any((h) => h.name == 'Internationaler Frauentag'), isTrue);
      final th = germanHolidays(2026, GermanState.th);
      expect(th.any((h) => h.name == 'Weltkindertag'), isTrue);
      // Bundesweit 9 gesetzliche Feiertage (+ Heiligabend/Silvester optional).
      final bund = germanHolidays(2026, null).where((h) => !h.optional);
      expect(bund, hasLength(9));
      expect(germanHolidayName(DateTime(2026, 10, 3)), 'Tag der Deutschen Einheit');
    });
  });

  group('Ressourcen', () {
    test('Verfügbarkeit und Belastung: Runde wie die Referenz', () {
      final map = planningSampleMap();
      final doc = MapDocument(map: map);
      createResource(doc, 'Anna');
      setAvailability(doc, 'Anna', 20);
      final t = doc.map.allTopics.firstWhere((t) => t.task.resources.length > 1);
      final r = t.task.resources.last;
      setResourceLoad(doc, t.id, r, 50);
      final xml = _xml(doc.map);
      expect(
        xml,
        contains(
          '<ap:ResourceAvailability AvailabilityUnit="${kUrn}Week" '
          'Dirty="0000000000000001" Availability="20" '
          'AvailabilityLoad="100"/>',
        ),
      );
      expect(xml, contains('ResourcesLoad="${t.task.resources.map((x) => x == r ? 50 : 100).join(',')}"'));
      final back = _roundTrip(doc.map);
      expect(
        back.markerList!.resources.firstWhere((x) => x.name == 'Anna').availability,
        20,
      );
      expect(back.findById(t.id)!.task.loadOf(r), 50);
    });

    test('Ressourcen mit Komma (so schreibt die Referenz sie per COM)', () {
      final el = MmapReader.readTask(
        XmlDocument.parse(
          '<ap:Task xmlns:ap="$apNs" Resources="Anna, Bernd" '
          'ResourcesLoad="100,50"/>',
        ).rootElement,
      );
      expect(el.resources, ['Anna', 'Bernd']);
      expect(el.loadOf('Bernd'), 50);
      // Semikolon hat Vorrang (Namen mit Komma).
      final sc = MmapReader.readTask(
        XmlDocument.parse(
          '<ap:Task xmlns:ap="$apNs" Resources="Schmidt, Thomas; Müller, Anita"/>',
        ).rootElement,
      );
      expect(sc.resources, ['Schmidt, Thomas', 'Müller, Anita']);
    });

    test('Auslastung: Bedarf / Verfügbarkeit je Woche', () {
      final map = planningSampleMap();
      final usage = {for (final u in resourceUsage(map)) u.name: u};
      expect(usage, isNotEmpty);
      for (final u in usage.values) {
        expect(u.availability, defaultAvailability);
        for (final h in u.weekHours.values) {
          expect(h, greaterThanOrEqualTo(0));
        }
      }
      // Eine Aufgabe mit 5 Werktagen à 8 h = 40 h = 100 % einer Woche.
      final m = MindMap(root: Topic(id: 'r', text: 'R'));
      final a = Topic(id: 'a', text: 'A')
        ..task = TaskInfo(
          startDate: DateTime(2026, 11, 2),
          dueDate: DateTime(2026, 11, 6),
          durationMinutes: 5 * 480,
          resources: ['Kim'],
        );
      final b = Topic(id: 'b', text: 'B')
        ..task = TaskInfo(
          startDate: DateTime(2026, 11, 4),
          dueDate: DateTime(2026, 11, 4),
          durationMinutes: 480,
          resources: ['Kim'],
          resourceLoads: {'Kim': 50},
        );
      m.root.children.addAll([a, b]);
      final kim = resourceUsage(m).single;
      expect(kim.hoursIn(DateTime(2026, 11, 2)), 44);
      expect(kim.weekPercent(DateTime(2026, 11, 2)), closeTo(110, 0.01));
      expect(kim.dayHours[DateTime(2026, 11, 4)], 12);
      expect(overloadedWeeks(m), {DateTime(2026, 11, 2)});
    });

    test('Belastungen folgen den Zuweisungen (entfernen, umbenennen, Kanban)', () {
      MapDocument docWith() {
        final m = MindMap(root: Topic(id: 'r', text: 'R'))
          ..root.children.add(Topic(id: 'a', text: 'A')
            ..task = TaskInfo(
              resources: ['Kim', 'Bo'],
              resourceLoads: {'Kim': 50, 'Bo': 25},
            ));
        return MapDocument(map: m)..select('a');
      }

      Map<String, int> loads(MapDocument d) => d.findById('a')!.task.resourceLoads;

      // Aufgabe-Register: „Ressource entfernen".
      var doc = docWith();
      removeResourceFromSelection(doc, 'Kim');
      expect(doc.findById('a')!.task.resources, ['Bo']);
      expect(loads(doc), {'Bo': 25});
      // Markierungen: Ressource abwählen und wieder zuweisen = 100 %.
      doc = docWith();
      toggleResource(doc, 'Kim');
      expect(loads(doc), {'Bo': 25});
      toggleResource(doc, 'Kim');
      expect(doc.findById('a')!.task.loadOf('Kim'), 100);
      // Umbenennen in der Markierungsliste: Belastung wandert mit.
      doc = docWith();
      renameResource(doc, 'Kim', 'Kai');
      expect(loads(doc), {'Kai': 50, 'Bo': 25});
      // „Alle Aufgabeninfo entfernen".
      doc = docWith();
      clearTaskInfo(doc);
      expect(loads(doc), isEmpty);
      // Kanban: Karte von Kim nach Ute ziehen.
      doc = docWith();
      moveKanbanCard(
        doc,
        'a',
        KanbanGrouping.resource,
        KanbanColumn(key: 'Kim', label: 'Kim', value: 'Kim'),
        KanbanColumn(key: 'Ute', label: 'Ute', value: 'Ute'),
      );
      expect(doc.findById('a')!.task.resources, ['Bo', 'Ute']);
      expect(loads(doc), {'Bo': 25, 'Ute': 50});
      // Nach dem Speichern keine verwaisten Belastungen in der Datei.
      final back = _roundTrip(doc.map).allTopics.firstWhere((t) => t.text == 'A');
      expect(back.task.resourceLoads, {'Bo': 25, 'Ute': 50});
    });

    test('umbenennen, zusammenführen, duplizieren, entfernen', () {
      final doc = MapDocument(map: planningSampleMap());
      final names = mapResources(doc.map);
      expect(names.length, greaterThanOrEqualTo(2));
      final a = names[0], b = names[1];
      renameResource(doc, a, 'Neu');
      expect(mapResources(doc.map), contains('Neu'));
      expect(mapResources(doc.map), isNot(contains(a)));
      // Umbenennen auf vorhandenen Namen = zusammenführen.
      renameResource(doc, 'Neu', b);
      expect(mapResources(doc.map), isNot(contains('Neu')));
      for (final t in doc.map.allTopics) {
        expect(t.task.resources.where((r) => r == b).length, lessThanOrEqualTo(1));
      }
      final copy = duplicateResource(doc, b);
      expect(copy, '$b (Kopie)');
      deleteResources(doc, [b, copy]);
      expect(doc.map.allTopics.any((t) => t.task.resources.contains(b)), isFalse);
      // Ein Undo-Schritt je Aktion.
      doc.undo();
      expect(doc.map.allTopics.any((t) => t.task.resources.contains(b)), isTrue);
      final back = _roundTrip(doc.map);
      expect(mapResources(back), contains(b));
    });
  });

  group('Gantt-Ausgabe', () {
    setUpAll(loadAppFonts);

    test('PNG, SVG und Bereiche', () async {
      final map = planningSampleMap();
      final all = GanttSheet.of(map, GanttSheetOptions(title: 'Website-Relaunch'));
      expect(all.rows, isNotEmpty);
      final svg = all.svg();
      expect(svg, startsWith('<?xml'));
      expect(svg, contains('Website-Relaunch'));
      expect(svg, contains('Aufgabe'));
      final png = await all.png(pixelRatio: 1);
      expect(png.sublist(1, 4), utf8.encode('PNG'));

      final sel = map.root.descendants.firstWhere((t) => t.task.startDate != null && t.children.isEmpty);
      final only = GanttSheet.of(
        map,
        GanttSheetOptions(range: GanttRange.selected, selected: {sel.id}),
      );
      expect(only.rows.map((r) => r.id), contains(sel.id));
      expect(only.rows.length, lessThan(all.rows.length));

      final dates = GanttSheet.of(
        map,
        GanttSheetOptions(
          range: GanttRange.dates,
          from: DateTime(2026, 11, 16),
          to: DateTime(2026, 11, 20),
        ),
      );
      expect(dates.first, DateTime(2026, 11, 16));
      expect(dates.last, DateTime(2026, 11, 20));
      for (final r in dates.rows) {
        expect(r.bar!.end.isBefore(DateTime(2026, 11, 16)), isFalse);
        expect(r.bar!.start.isAfter(DateTime(2026, 11, 20)), isFalse);
      }
      // Wochen-Zoom: an Wochen ausgerichtet.
      final week = GanttSheet.of(map, GanttSheetOptions(zoom: GanttZoom.week));
      expect(week.first.weekday, DateTime.monday);
    });

    test('PDF mit eingebetteten Schriften, mehrseitig', () async {
      final fonts = await PdfFontSet.load(rootBundle.load);
      final map = planningSampleMap();
      final pdf = await ganttPdf(map, GanttSheetOptions(title: 'Gantt'), fonts);
      expect(utf8.decode(pdf.sublist(0, 5)), '%PDF-');
      // Hochformat A4 mit großem Zoom → mehr Zeilen je Seite, eine Seite.
      final portrait = await ganttPdf(
        map,
        GanttSheetOptions(zoom: GanttZoom.month),
        fonts,
        landscape: false,
      );
      expect(portrait.length, greaterThan(1000));
      if (const bool.fromEnvironment('SHOTS')) {
        await File('build/shots/planung2_gantt.pdf').writeAsBytes(pdf);
      }
    });
  });
}

