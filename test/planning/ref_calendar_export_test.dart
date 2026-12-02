// Prüfdateien für tool/ref_calendar_check.ps1 (nur mit
// AREOLE_CALENDAR_CHECK_DIR):
//
// Schritt 1 (Areole → Referenz) schreibt
//   kalender_areole.mmap   – Beispielprojekt mit Map-Kalender (Sa Werktag,
//                            Fr frei, 6 h, zwei Feiertage), Termine im Dialog-
//                            Weg synchronisiert, Abhängigkeiten nachgeplant
//   aufrollen_areole.mmap  – Beispielprojekt, „Umsetzung" aufgerollt
//   ressourcen_areole.mmap – Verfügbarkeit 20 h, Belastung 50 %
//   kalender_rund.mmap     – Referenz-Fixture mit geändertem Kalender
// und calendar_expected.json (was die Referenz nach dem Öffnen sehen muss).
//
// Schritt 2 (Referenz → Areole) liest die von der Referenz gespeicherten
// `ref_*.mmap` und prüft, dass Kalender, Aufrollen und Verfügbarkeit
// erhalten sind (läuft nur, wenn diese Dateien existieren).

import 'dart:convert';
import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/plan_actions.dart';
import 'package:areole/features/planning/resource_actions.dart';
import 'package:areole/features/tasks/task_actions.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'planning_sample.dart';

final _dir = Platform.environment['AREOLE_CALENDAR_CHECK_DIR'];

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

final _cal = MapCalendar.of(
  workdays: const [true, true, true, true, false, true, false],
  workHours: 6,
  holidays: [DateTime(2026, 11, 11), DateTime(2026, 11, 18)],
);

List<Map<String, Object?>> _tasks(MindMap map) => [
  for (final t in map.allTopics)
    if (t.task.startDate != null && t.task.dueDate != null && !t.task.computed)
      {
        'topic': t.text,
        'start': _date(t.task.startDate!),
        'due': _date(t.task.dueDate!),
        'milestone': t.task.milestone,
      },
];

void main() {
  test('Schritt 1: Prüfdateien für die Referenz erzeugen', () async {
    usePlanningClock();
    final dir = Directory(_dir!)..createSync(recursive: true);
    final expected = <String, Object?>{};
    // XSD-Basis: Beispielprojekt ohne Änderungen.
    await File(p.join(dir.path, 'basis.mmap'))
        .writeAsBytes(MmapWriter.write(planningSampleMap()));

    // Kalender (über den Dialog-Weg: Termine werden synchronisiert).
    final k = MapDocument(map: planningSampleMap(), title: 'Kalender');
    setMapCalendar(k, _cal);
    await File(p.join(dir.path, 'kalender_areole.mmap'))
        .writeAsBytes(MmapWriter.write(k.map));
    expected['kalender_areole.mmap'] = {
      'calendar': _cal.encode(),
      'workHours': 6,
      'tasks': _tasks(k.map),
    };

    // Aufrollen.
    final r = MapDocument(map: planningSampleMap(), title: 'Aufrollen');
    final u = byText(r.map, 'Umsetzung');
    setRollup(r, u.id, true);
    final ut = byText(r.map, 'Umsetzung').task;
    await File(p.join(dir.path, 'aufrollen_areole.mmap'))
        .writeAsBytes(MmapWriter.write(r.map));
    expected['aufrollen_areole.mmap'] = {
      'rollup': 'Umsetzung',
      'start': _date(ut.startDate!),
      'due': _date(ut.dueDate!),
      'durationMinutes': ut.durationMinutes,
      'percentage': ut.percentage,
      'effortMinutes': ut.effortMinutes,
    };

    // Ressourcen.
    final s = MapDocument(map: planningSampleMap(), title: 'Ressourcen');
    setAvailability(s, 'Tanya', 20);
    final design = byText(s.map, 'Design');
    setResourceLoad(s, design.id, 'Christophe', 50);
    await File(p.join(dir.path, 'ressourcen_areole.mmap'))
        .writeAsBytes(MmapWriter.write(s.map));
    expected['ressourcen_areole.mmap'] = {
      'availability': {'Tanya': 20},
      'load': {'topic': 'Design', 'resource': 'Christophe', 'percent': 50},
    };

    // Referenz-Fixture mit geändertem Kalender (Standard + Feiertag).
    final f = MapDocument(
      map: MmapReader.read(
        File('test/planning/fixtures/kalender_ref17.mmap').readAsBytesSync(),
      ),
      title: 'Rund',
    );
    final std = MapCalendar.of(
      workdays: const [true, true, true, true, true, false, false],
      holidays: [DateTime(2026, 11, 3)],
    );
    setMapCalendar(f, std);
    await File(p.join(dir.path, 'kalender_rund.mmap'))
        .writeAsBytes(MmapWriter.write(f.map));
    expected['kalender_rund.mmap'] = {
      'calendar': std.encode(),
      'workHours': 8,
      'tasks': _tasks(f.map),
    };

    await File(p.join(dir.path, 'calendar_expected.json')).writeAsString(
      const JsonEncoder.withIndent('  ').convert(expected),
    );
  }, skip: _dir == null);

  test('Schritt 2: von der Referenz gespeicherte Dateien zurücklesen', () {
    final dir = _dir!;
    MindMap read(String name) =>
        MmapReader.read(File(p.join(dir, 'ref_$name')).readAsBytesSync());

    final k = read('kalender_areole.mmap');
    expect(k.calendar, _cal);

    final r = read('aufrollen_areole.mmap');
    final u = byText(r, 'Umsetzung').task;
    expect(u.rollup, isTrue);
    expect(u.computed, isTrue);

    final s = read('ressourcen_areole.mmap');
    expect(
      s.markerList!.resources.firstWhere((x) => x.name == 'Tanya').availability,
      20,
    );
    expect(byText(s, 'Design').task.loadOf('Christophe'), 50);

    final f = read('kalender_rund.mmap');
    expect(f.calendar!.holidays, [DateTime(2026, 11, 3)]);
    expect(f.calendar!.workHours, 8);
  }, skip: _dir == null || !File(p.join(_dir ?? '', 'ref_kalender_areole.mmap')).existsSync());
}
