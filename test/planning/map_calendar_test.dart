// Map-Kalender und Aufrollen wie Referenz 17. Alle Sollwerte stammen aus
// Vergleichsdateien, die die Referenz 17.1.178 per COM selbst erzeugt hat:
//  * `kalender_ref17.mmap`: Kalender „Samstag Werktag, Freitag frei, 6 h,
//    Feiertage 24.12.2026, 25.12.2026, 01.01.2027" (Termine von der Referenz
//    neu gerechnet, Abhängigkeiten nachgeplant).
//  * `aufrollen_ref17.mmap`: Kalender „Sa Werktag, Fr frei, 6 h, Feiertag
//    11.11.2026" und der Aufrollen-Zweig „Projekt" mit Zwischenzweig
//    „Gruppe" (Werte von der Referenz berechnet).

import 'dart:convert';
import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/plan_actions.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/features/tasks/task_actions.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/model/task_rollup.dart';
import 'package:areole/model/task_schedule.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'planning_sample.dart';

MindMap _read(String name) =>
    MmapReader.read(File('test/planning/fixtures/$name').readAsBytesSync());

MindMap _roundTrip(MindMap map) => MmapReader.read(MmapWriter.write(map));

String _xml(MindMap map) {
  final zip = ZipDecoder().decodeBytes(MmapWriter.write(map));
  final f = zip.files.firstWhere((f) => f.name == 'Document.xml');
  return utf8.decode(f.content as List<int>);
}

Topic _t(MindMap m, String text) =>
    m.allTopics.firstWhere((t) => t.text == text);

/// Kalender der Vergleichsdatei `aufrollen_ref17.mmap`.
final _cal6 = MapCalendar.of(
  workdays: const [true, true, true, true, false, true, false],
  workHours: 6,
  holidays: [DateTime(2026, 11, 11)],
);

void main() {
  setUp(usePlanningClock);

  group('MapCalendar', () {
    test('Dateiwert wie die Referenz (Sonntag zuerst, OLE-Datum)', () {
      final c = MapCalendar.decode(
        '0111101;46380.000000;46381.000000;46388.000000',
        '6',
      )!;
      expect(c.isWorkWeekday(DateTime.saturday), isTrue);
      expect(c.isWorkWeekday(DateTime.friday), isFalse);
      expect(c.isWorkWeekday(DateTime.sunday), isFalse);
      expect(c.workHours, 6);
      expect(c.holidays, [
        DateTime(2026, 12, 24),
        DateTime(2026, 12, 25),
        DateTime(2027, 1, 1),
      ]);
      expect(c.encode(), '0111101;46380.000000;46381.000000;46388.000000');
      expect(MapCalendar.standard.encode(), '0111110');
      expect(MapCalendar.decode(null, null), isNull);
      // Kaputte Werte: Standard statt Absturz.
      expect(MapCalendar.decode('0000000', '99')!.workdaysPerWeek, 5);
      expect(MapCalendar.decode('0000000', '99')!.workHours, 24);
    });

    test('Fällig = Start + Dauer in Arbeitsstunden (per COM gemessen)', () {
      // Werte aus aufrollen_ref17.mmap (Referenz-Berechnung).
      expect(_cal6.dueAfter(DateTime(2026, 11, 9), 720), DateTime(2026, 11, 10, 6));
      expect(_cal6.dueAfter(DateTime(2026, 11, 12), 1080), DateTime(2026, 11, 16, 6));
      // Start an einem freien Freitag rückt auf Samstag.
      expect(_cal6.dueAfter(DateTime(2026, 11, 13), 360), DateTime(2026, 11, 14, 6));
      expect(_cal6.dueAfter(DateTime(2026, 11, 17), 540), DateTime(2026, 11, 18, 3));
      // Standardkalender: drei Tage enden um 08:00.
      expect(
        MapCalendar.standard.dueAfter(DateTime(2026, 11, 2), 1440),
        DateTime(2026, 11, 4, 8),
      );
      // Abhängige Aufgabe der Referenz beginnt „22:00" = 2 h vor Tagesende.
      final k = MapCalendar.decode('0111101', '6')!;
      expect(k.dueAfter(DateTime(2026, 11, 4, 22), 1440), DateTime(2026, 11, 10, 4));
    });

    test('Arbeitsminuten zwischen zwei Zeitpunkten (Rollup-Dauer)', () {
      expect(
        _cal6.workingMinutes(DateTime(2026, 11, 9), DateTime(2026, 11, 18, 3)),
        2340,
      );
      expect(
        MapCalendar.standard.workingMinutes(
          DateTime(2026, 11, 9),
          DateTime(2026, 11, 20, 8),
        ),
        4800,
      );
    });

    test('Werktage zählen Feiertage nicht', () {
      expect(_cal6.workdaysBetween(DateTime(2026, 11, 9), DateTime(2026, 11, 14)), 4);
      expect(_cal6.isWorkingDay(DateTime(2026, 11, 11)), isFalse);
      expect(_cal6.nextWorkday(DateTime(2026, 11, 10)), DateTime(2026, 11, 12));
      expect(_cal6.onOrBefore(DateTime(2026, 11, 13)), DateTime(2026, 11, 12));
    });
  });

  group('Datei', () {
    test('Kalender der Referenz wird gelesen und Termine stimmen', () {
      final map = _read('kalender_ref17.mmap');
      final cal = map.calendar!;
      expect(cal.workHours, 6);
      expect(cal.isWorkWeekday(DateTime.saturday), isTrue);
      expect(cal.holidays, hasLength(3));
      // Aufgabe A: 1440 min = 4 Tage à 6 h (Mo, Di, Mi, Do) → Do 06:00.
      final a = _t(map, 'Aufgabe A');
      expect(a.task.dueDate, DateTime(2026, 11, 5, 6));
      expect(taskSpan(a.task, cal)!.workdays, 4);
      // Aufgabe B (Ende → Anfang): Freitag frei → Start Samstag.
      final b = _t(map, 'Aufgabe B');
      expect(b.task.startDate, DateTime(2026, 11, 7));
      expect(cal.dueAfter(b.task.startDate!, b.task.durationMinutes!), b.task.dueDate);
    });

    test('unverändert gespeichert bleibt der Kalender-Eintrag gleich', () {
      final map = _read('kalender_ref17.mmap');
      final xml = _xml(map);
      expect(
        xml,
        contains(
          'cst0:Calendar="0111101;46380.000000;46381.000000;46388.000000" '
          'cst0:WorkHours="6"',
        ),
      );
    });

    test('geänderter Kalender: Runde Schreiben → Lesen', () {
      final map = _read('kalender_ref17.mmap');
      map.calendar = MapCalendar.of(
        workdays: const [true, true, true, true, true, false, false],
        workHours: 7,
        holidays: [DateTime(2026, 12, 31)],
      );
      final xml = _xml(map);
      expect(xml, contains('cst0:Calendar="0111110;46387.000000" cst0:WorkHours="7"'));
      expect(_roundTrip(map).calendar, map.calendar);
    });

    test('neue Map: Kalender landet am Hauptthema im cor:Custom', () {
      final map = planningSampleMap();
      map.calendar = _cal6;
      final xml = _xml(map);
      expect(
        RegExp(
          r'<cor:Custom Index="0" Uri="http://schemas.iaresearch.com/PTMAddin" '
          r'Dirty="0000000000000001" cst0:HighlightRollupOnly="0" '
          r'cst0:Calendar="0111101;46337.000000" '
          r'cst0:WorkHours="6" xmlns:cst0="http://schemas.iaresearch.com/PTMAddin"/>',
        ).hasMatch(xml),
        isTrue,
      );
      expect(_roundTrip(map).calendar, _cal6);
    });
  });

  group('Aufrollen', () {
    test('Referenz-Datei: Aufrollen-Zweig und berechnete Werte', () {
      final map = _read('aufrollen_ref17.mmap');
      final p = _t(map, 'Projekt');
      expect(p.task.rollup, isTrue);
      expect(p.task.computed, isTrue);
      expect(_t(map, 'Gruppe').task.rollup, isFalse);
      expect(_t(map, 'Gruppe').task.computed, isTrue);
      expect(_t(map, 'Teil 1').task.computed, isFalse);
    });

    test('Areole rechnet dieselben Werte wie die Referenz', () {
      final map = _read('aufrollen_ref17.mmap');
      // Berechnete Werte löschen und neu rechnen.
      for (final n in ['Projekt', 'Gruppe']) {
        _t(map, n).task
          ..startDate = null
          ..dueDate = null
          ..durationMinutes = null
          ..effortMinutes = null
          ..percentage = null
          ..computed = false;
      }
      expect(applyTaskRollups(map), isTrue);
      final p = _t(map, 'Projekt').task;
      expect(p.startDate, DateTime(2026, 11, 9));
      expect(p.dueDate, DateTime(2026, 11, 18, 3));
      expect(p.durationMinutes, 2340);
      expect(p.percentage, 67);
      expect(p.effortMinutes, 2580);
      final g = _t(map, 'Gruppe').task;
      expect(g.startDate, DateTime(2026, 11, 14));
      expect(g.dueDate, DateTime(2026, 11, 14, 6));
      expect(g.durationMinutes, 360);
      expect(g.effortMinutes, 240);
      expect(g.percentage, 0);
      // Unveränderte Werte = keine Änderung.
      expect(applyTaskRollups(map), isFalse);
    });

    test('Standardkalender: Fortschritt nach Dauer gewichtet, Meilenstein zählt', () {
      final map = MindMap(root: Topic(id: 'r', text: 'R'));
      final p = Topic(id: 'p', text: 'Projekt');
      map.root.children.add(p);
      p.children.addAll([
        Topic(id: 'a', text: 'Teil 1')
          ..task = TaskInfo(
            startDate: DateTime(2026, 11, 9),
            dueDate: DateTime(2026, 11, 9, 2),
            durationMinutes: 120,
            effortMinutes: 180,
            percentage: 50,
          ),
        Topic(id: 'b', text: 'Teil 2')
          ..task = TaskInfo(
            startDate: DateTime(2026, 11, 12),
            dueDate: DateTime(2026, 11, 12, 3),
            durationMinutes: 180,
            percentage: 100,
          ),
        Topic(id: 'c', text: 'Meilenstein')
          ..task = TaskInfo(
            startDate: DateTime(2026, 11, 20, 8),
            dueDate: DateTime(2026, 11, 20, 8),
            durationMinutes: 0,
            milestone: true,
          ),
      ]);
      p.task.rollup = true;
      applyTaskRollups(map);
      // Werte aus der Referenz (COM, Standardkalender).
      expect(p.task.startDate, DateTime(2026, 11, 9));
      expect(p.task.dueDate, DateTime(2026, 11, 20, 8));
      expect(p.task.durationMinutes, 4800);
      expect(p.task.percentage, 80);
      expect(p.task.effortMinutes, 360);
    });

    test('Meilenstein aus Areole (tagesgenau) als spätester Unterzweig', () {
      // Wie oben, aber der Meilenstein so, wie Areole ihn anlegt: Fällig per
      // Datumsauswahl (00:00), dann „Meilenstein".
      final doc = MapDocument(map: MindMap(root: Topic(id: 'r', text: 'R')));
      final p = Topic(id: 'p', text: 'Projekt');
      doc.map.root.children.add(p);
      p.children.addAll([
        Topic(id: 'a', text: 'Teil 1')
          ..task = TaskInfo(
            startDate: DateTime(2026, 11, 9),
            durationMinutes: 120,
          ),
        Topic(id: 'c', text: 'Meilenstein'),
      ]);
      doc.select('c');
      setDueDate(doc, DateTime(2026, 11, 20, 14, 30));
      setMilestone(doc, true);
      expect(doc.findById('c')!.task.dueDate, DateTime(2026, 11, 20));
      setRollup(doc, 'p', true);
      final t = doc.findById('p')!.task;
      expect(t.dueDate, DateTime(2026, 11, 20, 8),
          reason: 'Ende des Meilenstein-Tags wie in der Referenz');
      expect(t.durationMinutes, 4800, reason: '10 Werktage wie die Referenz');
      final span = taskSpan(t, doc.map.workCalendar)!;
      expect(span.start, DateTime(2026, 11, 9));
      expect(span.end, DateTime(2026, 11, 20),
          reason: 'Zeitraum endet am Tag des Meilensteins');
      // Meilenstein als frühester Unterzweig: Start am Meilenstein-Tag.
      doc.select('a');
      setStartDate(doc, DateTime(2026, 11, 23));
      final t2 = doc.findById('p')!.task;
      expect(taskSpan(t2, doc.map.workCalendar)!.start, DateTime(2026, 11, 20));
    });

    test('Zentral im Dokument: Öffnen ohne Dirty, Änderungen im selben Undo',
        () {
      MindMap build() {
        final m = MindMap(root: Topic(id: 'r', text: 'R'));
        m.root.children.add(Topic(id: 'p', text: 'Projekt')
          ..task = (TaskInfo(
            // Veraltete berechnete Werte wie aus einer fremd bearbeiteten Datei.
            startDate: DateTime(2026, 1, 1),
            dueDate: DateTime(2026, 1, 2),
            durationMinutes: 1,
            computed: true,
          )..rollup = true)
          ..children.addAll([
            Topic(id: 'a', text: 'A')
              ..task = TaskInfo(startDate: DateTime(2026, 11, 9), durationMinutes: 480),
            Topic(id: 'b', text: 'B')
              ..task = TaskInfo(startDate: DateTime(2026, 11, 12), durationMinutes: 480),
          ]));
        return m;
      }

      // Öffnen: neu gerechnet, gilt aber nicht als geändert (wie die
      // Referenz) und ist kein Undo-Schritt.
      final doc = MapDocument(map: build());
      DateTime? due() => doc.findById('p')!.task.dueDate;
      expect(doc.findById('p')!.task.startDate, DateTime(2026, 11, 9));
      expect(due(), DateTime(2026, 11, 12, 8));
      expect(doc.dirty, isFalse);
      expect(doc.canUndo, isFalse);

      // Beliebige Änderung (hier: Unterzweig löschen) – Oberzweig folgt im
      // selben Undo-Schritt, die Map gilt als geändert.
      doc.select('b');
      doc.deleteSelection();
      expect(due(), DateTime(2026, 11, 9, 8));
      expect(doc.dirty, isTrue);
      doc.undo();
      expect(due(), DateTime(2026, 11, 12, 8), reason: 'ein Undo genügt');
      expect(doc.canUndo, isFalse);
      doc.redo();
      expect(due(), DateTime(2026, 11, 9, 8));

      // Direkt im Modell bearbeiten und mutate: ebenfalls nachgerechnet.
      doc.mutate('Termin', () {
        doc.findById('a')!.task
          ..startDate = DateTime(2026, 11, 16)
          ..durationMinutes = 960;
      });
      expect(doc.findById('p')!.task.startDate, DateTime(2026, 11, 16));
      expect(due(), DateTime(2026, 11, 17, 8));
    });

    test('Ein-/Ausschalten wie die Referenz, mit .mmap-Runde', () {
      final map = _read('aufrollen_ref17.mmap');
      final doc = MapDocument(map: map);
      final id = _t(map, 'Projekt').id;
      setRollup(doc, id, false);
      var p = _t(doc.map, 'Projekt');
      expect(p.task.computed, isFalse);
      expect(p.task.startDate, isNull);
      expect(_t(doc.map, 'Gruppe').task.computed, isFalse);
      final xml = _xml(doc.map);
      expect(xml.contains('JCVGantt'), isFalse);
      final back = _roundTrip(doc.map);
      expect(_t(back, 'Projekt').task.rollup, isFalse);
      expect(_t(back, 'Projekt').task.startDate, isNull);

      setRollup(doc, id, true);
      p = _t(doc.map, 'Projekt');
      expect(p.task.percentage, 67);
      final xml2 = _xml(doc.map);
      expect(
        xml2,
        contains('cst0:Filtered="FALSE" cst0:AlreadyDefined="TRUE"'),
      );
      // Alle Zweige darunter tragen AlreadyDefined.
      expect('cst0:AlreadyDefined="TRUE"'.allMatches(xml2).length, 7);
      final back2 = _roundTrip(doc.map);
      final bp = _t(back2, 'Projekt').task;
      expect(bp.rollup, isTrue);
      expect(bp.computed, isTrue);
      expect(bp.durationMinutes, 2340);
      expect(xml2, contains('DurationReadOnly="true"'));
    });

    test('Berechnete Zweige sind schreibgeschützt (Aufgabe-Register, Gantt)', () {
      final map = _read('aufrollen_ref17.mmap');
      final doc = MapDocument(map: map);
      final p = _t(map, 'Projekt');
      doc.select(p.id);
      setStartDate(doc, DateTime(2026, 12, 1));
      expect(_t(doc.map, 'Projekt').task.startDate, DateTime(2026, 11, 9));
      moveTasks(doc, [p.id], 3);
      expect(_t(doc.map, 'Projekt').task.startDate, DateTime(2026, 11, 9));
      // Unterzweig verschieben → Oberzweige rechnen neu.
      final t1 = _t(doc.map, 'Teil 1');
      moveTasks(doc, [t1.id], -2); // Mo 09.11. → Sa 07.11. (Werktag)
      expect(_t(doc.map, 'Teil 1').task.startDate, DateTime(2026, 11, 7));
      expect(_t(doc.map, 'Projekt').task.startDate, DateTime(2026, 11, 7));
    });
  });

  group('Termine im Map-Kalender', () {
    test('Start an freiem Tag rückt auf den nächsten Werktag', () {
      final map = planningSampleMap()..calendar = _cal6;
      final doc = MapDocument(map: map);
      final t = map.root.descendants.firstWhere(
        (t) => t.task.startDate != null && !t.task.milestone && t.children.isEmpty,
      );
      doc.select(t.id);
      setStartDate(doc, DateTime(2026, 11, 13)); // Freitag frei
      expect(doc.findById(t.id)!.task.startDate, DateTime(2026, 11, 14));
      setDuration(doc, 3 * 360);
      // Sa 14., Mo 16., Di 17.
      expect(doc.findById(t.id)!.task.dueDate, DateTime(2026, 11, 17));
      expect(doc.findById(t.id)!.task.durationMinutes, 1080);
    });

    test('Kalender synchronisieren: Fällig folgt dem neuen Kalender', () {
      final map = _read('kalender_ref17.mmap')..calendar = null;
      // Zurück auf Standard: Aufgabe A (1440 min) = 3 Tage à 8 h.
      syncTasksToCalendar(map);
      rescheduleAll(map);
      final a = _t(map, 'Aufgabe A');
      expect(a.task.dueDate, DateTime(2026, 11, 4, 8));
      // B lag auf Samstag (im alten Kalender Werktag) → rückt auf Montag.
      final b = _t(map, 'Aufgabe B');
      expect(b.task.startDate, DateTime(2026, 11, 9));
      expect(b.task.dueDate, DateTime(2026, 11, 10, 8));
    });
  });

  test('workdaysBetween rechnet wie Tag für Tag (Wochen, Feiertage, Sommerzeit)',
      () {
    int dayByDay(MapCalendar c, DateTime a, DateTime b) {
      var n = 0;
      for (var d = DateTime(a.year, a.month, a.day);
          !d.isAfter(DateTime(b.year, b.month, b.day));
          d = DateTime(d.year, d.month, d.day + 1)) {
        if (c.isWorkingDay(d)) n++;
      }
      return n;
    }

    final calendars = [
      MapCalendar.standard,
      MapCalendar.of(
        workdays: [true, true, true, true, false, true, false],
        holidays: [DateTime(2026, 3, 30), DateTime(2026, 4, 3),
          DateTime(2026, 10, 24), DateTime(2026, 10, 25)],
      ),
      MapCalendar.of(workdays: List.filled(7, true)),
    ];
    for (final c in calendars) {
      for (var s = 0; s < 40; s += 3) {
        final a = DateTime(2026, 3, 20 + s, 8);
        for (var len = -2; len < 230; len += 5) {
          final b = DateTime(2026, 3, 20 + s + len, 17);
          expect(c.workdaysBetween(a, b), dayByDay(c, a, b),
              reason: '${c.encode()} $a – $b');
        }
      }
    }
  });
}
