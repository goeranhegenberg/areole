// Erzeugt Prüfdateien für tool/ref_planning_check.ps1 (nur wenn
// AREOLE_PLANNING_CHECK_DIR gesetzt ist):
//   planung_basis.mmap        – Beispielprojekt ohne Abhängigkeiten (XSD-Basis)
//   planung_kopie.mmap        – Beispielprojekt mit Abhängigkeiten aller vier
//                               Typen, im Gantt verschoben (Nachfolger gerückt)
//   abhaengigkeiten_kopie.mmap – Kopie der Referenz-Fixture, Typ geändert,
//                               eine Abhängigkeit entfernt, eine neu
// und expected.json mit dem, was die Referenz nach dem Öffnen sehen muss.

import 'dart:convert';
import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/plan_actions.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'planning_sample.dart';

final _dir = Platform.environment['AREOLE_PLANNING_CHECK_DIR'];

String _pascal(TaskDependency d) =>
    d.name[0].toUpperCase() + d.name.substring(1);

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Map<String, Object?> _expect(String file, MindMap map, List<String> dates) => {
  'file': file,
  'dependencies': [
    for (final r in taskDependencies(map))
      {
        'from': map.findById(r.fromId)!.text,
        'to': map.findById(r.toId)!.text,
        'type': _pascal(r.dependency!),
      },
  ],
  'dates': [
    for (final text in dates)
      {
        'topic': text,
        'start': _date(byText(map, text).task.startDate!),
        'due': _date(byText(map, text).task.dueDate!),
      },
  ],
};

void main() {
  test('Prüfdateien für die Referenz erzeugen', () async {
    usePlanningClock();
    final dir = Directory(_dir!)..createSync(recursive: true);
    final expected = <Map<String, Object?>>[];

    final basis = planningSampleMap()..relationships.clear();
    await File(p.join(dir.path, 'planung_basis.mmap'))
        .writeAsBytes(MmapWriter.write(basis));

    final doc = MapDocument(map: planningSampleMap(), title: 'Projekt');
    final m = doc.map;
    addDependency(doc, byText(m, 'Inhalte schreiben').id, byText(m, 'Entwicklung').id);
    addDependency(
      doc,
      byText(m, 'Altdaten übernehmen').id,
      byText(m, 'Entwicklung').id,
      type: TaskDependency.finishToFinish,
    );
    addDependency(
      doc,
      byText(m, 'Kickoff').id,
      byText(m, 'Go-live').id,
      type: TaskDependency.startToFinish,
    );
    moveTasks(doc, [byText(m, 'Konzept').id], 1);
    setTaskSpan(doc, byText(m, 'Test & Abnahme').id, DateTime(2026, 11, 23), DateTime(2026, 11, 27));
    await File(p.join(dir.path, 'planung_kopie.mmap'))
        .writeAsBytes(MmapWriter.write(doc.map));
    expected.add(
      _expect('planung_kopie.mmap', doc.map, [
        'Konzept',
        'Design',
        'Entwicklung',
        'Test & Abnahme',
      ]),
    );

    final mm = MapDocument(
      map: MmapReader.read(
        File('test/planning/fixtures/abhaengigkeiten_ref17.mmap').readAsBytesSync(),
      ),
      title: 'mm',
    );
    final deps = taskDependencies(mm.map).toList();
    setDependencyType(mm, deps[1].id, TaskDependency.startToStart);
    removeDependencies(mm, [deps[2].id]);
    final a = mm.map.allTopics.firstWhere((t) => t.text == 'Aufgabe A');
    final c = mm.map.allTopics.firstWhere((t) => t.text == 'Aufgabe C');
    final b = mm.map.allTopics.firstWhere((t) => t.text == 'Aufgabe B');
    addDependency(mm, b.id, c.id, type: TaskDependency.finishToStart);
    moveTasks(mm, [a.id], 1);
    await File(p.join(dir.path, 'abhaengigkeiten_kopie.mmap'))
        .writeAsBytes(MmapWriter.write(mm.map));
    expected.add(
      _expect('abhaengigkeiten_kopie.mmap', mm.map, [
        'Aufgabe A',
        'Aufgabe B',
        'Aufgabe C',
      ]),
    );

    await File(p.join(dir.path, 'expected.json')).writeAsString(
      const JsonEncoder.withIndent('  ').convert(expected),
    );
  }, skip: _dir == null);
}
