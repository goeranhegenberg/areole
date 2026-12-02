// Aufgaben-Abhängigkeiten im .mmap-Format: Referenz 17 speichert sie als
// `ap:Relationship` mit `cor:Custom Uri="http://schemas.iaresearch.com/PTMAddin"
// cst0:DependencyType="FinishToStart"` und einem leeren Symbol-Thema
// (`DependencyIcon="TRUE"`) in `ap:FloatingTopics`. Die Fixture
// `abhaengigkeiten_ref17.mmap` hat Referenz 17.1.178 selbst per COM
// (`Topic.SetDependency`) erzeugt.

import 'dart:convert';
import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/plan_actions.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'planning_sample.dart';

MindMap _fixture() => MmapReader.read(
  File('test/planning/fixtures/abhaengigkeiten_ref17.mmap').readAsBytesSync(),
);

MindMap _roundTrip(MindMap map) => MmapReader.read(MmapWriter.write(map));

String _xml(MindMap map) {
  final zip = ZipDecoder().decodeBytes(MmapWriter.write(map));
  final f = zip.files.firstWhere((f) => f.name == 'Document.xml');
  return utf8.decode(f.content as List<int>);
}

String _text(MindMap m, String id) => m.findById(id)!.text;

void main() {
  setUp(usePlanningClock);

  test('Referenz-Datei: Abhängigkeiten und Typen werden gelesen', () {
    final map = _fixture();
    final deps = taskDependencies(map).toList();
    expect(deps, hasLength(3));
    expect(
      [for (final d in deps) '${_text(map, d.fromId)}→${_text(map, d.toId)} ${d.dependency!.name}'],
      [
        'Aufgabe A→Aufgabe B finishToStart',
        'Aufgabe A→Aufgabe C startToFinish',
        'Aufgabe B→Aufgabe C finishToFinish',
      ],
    );
    // Das Symbol-Thema ist keine Beschriftung.
    expect(deps.every((d) => d.label.isEmpty), isTrue);
    // Fälligkeit mit 08:00 wie die Referenz.
    final a = map.allTopics.firstWhere((t) => t.text == 'Aufgabe A');
    expect(a.task.dueDate, DateTime(2026, 11, 4, 8));
    expect(taskSpan(a.task)!.workdays, 3);
  });

  test('unverändert gespeichert bleibt die Abhängigkeit byte-nah', () {
    final map = _fixture();
    final xml = _xml(map);
    expect(RegExp('DependencyType="FinishToStart"').allMatches(xml), hasLength(1));
    expect(RegExp('DependencyIcon="TRUE"').allMatches(xml), hasLength(3));
    final again = _roundTrip(map);
    expect(
      [for (final d in taskDependencies(again)) d.dependency],
      [
        TaskDependency.finishToStart,
        TaskDependency.startToFinish,
        TaskDependency.finishToFinish,
      ],
    );
  });

  test('Typ ändern und entfernen an der Referenz-Datei', () {
    final doc = MapDocument(map: _fixture(), title: 'mm');
    final deps = taskDependencies(doc.map).toList();
    setDependencyType(doc, deps[1].id, TaskDependency.startToStart);
    removeDependencies(doc, [deps[2].id]);
    final xml = _xml(doc.map);
    expect(xml, contains('DependencyType="StartToStart"'));
    expect(xml, isNot(contains('DependencyType="StartToFinish"')));
    expect(xml, isNot(contains('DependencyType="FinishToFinish"')));
    // Kein zweites Custom-Element je Verbindung; die übrigen PTMAddin-Daten
    // der Datei (HighlightRollupOnly am Hauptthema) bleiben.
    expect(RegExp('DependencyType="').allMatches(xml), hasLength(2));
    expect(RegExp('DependencyIcon="TRUE"').allMatches(xml), hasLength(2));
    expect(xml, contains('HighlightRollupOnly="0"'));
    final back = _roundTrip(doc.map);
    expect([for (final d in taskDependencies(back)) d.dependency], [
      TaskDependency.finishToStart,
      TaskDependency.startToStart,
    ]);
  });

  test('neue Abhängigkeit aus Areole: wie die Referenz geschrieben', () {
    final doc = MapDocument(map: planningSampleMap(), title: 'p');
    final content = byText(doc.map, 'Inhalte schreiben');
    final dev = byText(doc.map, 'Entwicklung');
    addDependency(doc, content.id, dev.id);
    moveTasks(doc, [byText(doc.map, 'Konzept').id], 1);

    final xml = _xml(doc.map);
    // 5 Abhängigkeiten, jede mit Symbol-Thema.
    expect(RegExp('DependencyType="').allMatches(xml), hasLength(5));
    expect(RegExp('DependencyIcon="TRUE"').allMatches(xml), hasLength(5));
    expect(xml, contains('xmlns:cst0="http://schemas.iaresearch.com/PTMAddin"'));
    // Reihenfolge laut XSD: cor:Custom vor ap:ConnectionGroup.
    final rel = RegExp(r'<ap:Relationship [^>]*>(<[^ >]+)').firstMatch(xml)!;
    expect(rel.group(1), '<cor:Custom');

    final back = _roundTrip(doc.map);
    final deps = taskDependencies(back).toList();
    expect(deps, hasLength(5));
    final last = deps.last;
    expect(back.findById(last.fromId)!.text, 'Inhalte schreiben');
    expect(back.findById(last.toId)!.text, 'Entwicklung');
    expect(last.dependency, TaskDependency.finishToStart);
    expect(last.label, '');
    // Termine überleben die Runde (Konzept +1 Tag, Nachfolger nachgerückt).
    final t = byText(back, 'Konzept').task;
    expect(t.startDate, DateTime(2026, 10, 30));
    expect(t.dueDate, DateTime(2026, 11, 5));
    expect(taskSpan(byText(back, 'Entwicklung').task)!.start, DateTime(2026, 11, 16));
  });

  test('Abhängigkeit entfernen löscht Verbindung samt Symbol', () {
    final doc = MapDocument(map: _roundTrip(planningSampleMap()), title: 'p');
    final all = taskDependencies(doc.map).map((r) => r.id).toList();
    removeDependencies(doc, all);
    final xml = _xml(doc.map);
    expect(xml, isNot(contains('DependencyType')));
    expect(xml, isNot(contains('DependencyIcon')));
    // Übrig bleibt nur der Schalter der Aufgaben-Hervorhebung am Hauptthema
    // (neue Maps wie die Referenz: alle Zweige).
    expect(RegExp('Uri="[^"]*PTMAddin"').allMatches(xml), hasLength(1));
    expect(xml, contains('HighlightRollupOnly="0"'));
    expect(taskDependencies(_roundTrip(doc.map)), isEmpty);
  });

  test('Abhängigkeit an vorhandener Verbindung: Beschriftung bleibt', () {
    final doc = MapDocument(map: planningSampleMap(), title: 'p');
    final a = byText(doc.map, 'Kickoff'), b = byText(doc.map, 'Go-live');
    doc.addRelationship(a.id, b.id, label: 'Meilensteine');
    final once = MapDocument(map: _roundTrip(doc.map), title: 'p');
    final rel = once.map.relationships.firstWhere((r) => r.label == 'Meilensteine');
    addDependency(once, rel.fromId, rel.toId);
    final back = _roundTrip(once.map);
    final r = back.relationships.firstWhere((r) => r.label == 'Meilensteine');
    expect(r.dependency, TaskDependency.finishToStart);
  });
}
