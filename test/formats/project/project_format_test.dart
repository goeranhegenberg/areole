// Projektdateien (Project-XML/MSPDI und MPX): Bausatz-Prüfungen mit den
// Beispiel-Maps, Packlisten-Kopien und Zufalls-Maps, Fixtures aus einem
// fremden Programm (MPXJ 16.11 – erfundenes Projekt „Sommerfest") und
// Rundläufe Areole → Projekt → Areole mit Terminen, Dauer, Abhängigkeiten,
// Ressourcen und Meilensteinen.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/project/mpx.dart';
import 'package:areole/format/project/mspdi.dart';
import 'package:areole/format/project/project_data.dart';
import 'package:areole/format/project/project_formats.dart';
import 'package:areole/format/project/project_map.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../format/format_test_utils.dart';
import '../_shared/format_test_kit.dart';

/// Kleine Projekt-Map mit allem, was Projektdateien tragen.
MindMap projectMap() {
  final map = MindMap(root: Topic(id: 'r', text: 'Sommerfest'));
  Topic t(String id, String text, [List<Topic>? kids]) => Topic(id: id, text: text, children: kids);
  final budget = t('b', 'Budget festlegen')
    ..task.startDate = DateTime(2026, 6, 1, 8)
    ..task.dueDate = DateTime(2026, 6, 3, 17)
    ..task.durationMinutes = 3 * 480
    ..task.percentage = 100
    ..task.priority = 2
    ..task.resources = ['Anna']
    ..notesXhtml = '<html xmlns="http://www.w3.org/1999/xhtml"><body><p>Kasse prüfen</p><p>Spenden, Sponsoren</p></body></html>'
    ..hyperlink = Hyperlink(url: 'https://example.org/budget');
  final ort = t('o', 'Ort buchen, "Halle"')
    ..task.startDate = DateTime(2026, 6, 4, 8)
    ..task.dueDate = DateTime(2026, 6, 5, 17)
    ..task.durationMinutes = 2 * 480
    ..task.percentage = 50
    ..task.resources = ['Ben', 'Anna'];
  final aufbau = t('a', 'Aufbau')
    ..task.startDate = DateTime(2026, 6, 8, 8)
    ..task.dueDate = DateTime(2026, 6, 8, 12)
    ..task.durationMinutes = 240;
  final fest = t('f', 'Festtag')
    ..task.startDate = DateTime(2026, 6, 9, 8)
    ..task.dueDate = DateTime(2026, 6, 9, 8)
    ..task.milestone = true;
  map.root.children.addAll([
    t('p', 'Planung', [budget, ort]),
    t('d', 'Durchführung', [aufbau, fest]),
    t('x', 'Ideen ohne Termin', [t('x1', 'Tombola')]),
  ]);
  map.relationships.addAll([
    Relationship(id: 'r1', fromId: 'b', toId: 'o', dependency: TaskDependency.finishToStart),
    Relationship(id: 'r2', fromId: 'o', toId: 'a', dependency: TaskDependency.startToStart),
    Relationship(id: 'r3', fromId: 'a', toId: 'f', dependency: TaskDependency.finishToFinish),
  ]);
  return map;
}

void _expectProjectMap(MindMap back) {
  Topic byText(String s) => back.allTopics.firstWhere((t) => t.text == s);
  expect(back.root.text, 'Sommerfest');
  expect(back.root.children.map((t) => t.text), ['Planung', 'Durchführung', 'Ideen ohne Termin']);
  final budget = byText('Budget festlegen');
  expect(budget.task.startDate, DateTime(2026, 6, 1, 8));
  expect(budget.task.dueDate, DateTime(2026, 6, 3, 17));
  expect(budget.task.durationMinutes, 1440);
  expect(budget.task.percentage, 100);
  expect(budget.task.priority, 2);
  expect(budget.task.resources, ['Anna']);
  expect(byText('Ort buchen, "Halle"').task.resources, ['Ben', 'Anna']);
  expect(byText('Aufbau').task.durationMinutes, 240);
  expect(byText('Festtag').task.milestone, isTrue);
  expect(byText('Tombola').task.isEmpty, isTrue);
  final deps = {
    for (final r in back.relationships)
      '${back.findById(r.fromId)!.text}>${back.findById(r.toId)!.text}': r.dependency,
  };
  expect(deps, {
    'Budget festlegen>Ort buchen, "Halle"': TaskDependency.finishToStart,
    'Ort buchen, "Halle">Aufbau': TaskDependency.startToStart,
    'Aufbau>Festtag': TaskDependency.finishToFinish,
  });
}

void main() {
  for (final format in const [MspdiFormat(), MpxFormat()]) {
    final kit = FormatTestKit(format, shape: floatingAsMainBranches);
    kit.standardTests();
    kit.fixtureTests({
      'sommerfest_mpxj.${format.extensions.first}': (map) {
        expect(map.root.text, 'Sommerfest Verein');
        final fest = map.root.children.single;
        expect(fest.text, 'Sommerfest');
        expect(fest.children.map((t) => t.text), ['Planung', 'Durchführung']);
        final budget = fest.children.first.children.first;
        expect(budget.text, 'Budget festlegen');
        expect(budget.task.percentage, 100);
        expect(budget.task.startDate, DateTime(2026, 6, 1, format is MspdiFormat ? 8 : 0));
        expect(budget.task.durationMinutes, 1440);
        expect(budget.task.resources, ['Anna']);
        expect(budget.task.priority, 3, reason: 'Project 700 = Höher');
        expect(budget.notesXhtml, contains('Spenden einplanen'));
        final aufbau = fest.children[1].children.first;
        expect(aufbau.task.resources, ['Anna', 'Ben']);
        expect(fest.children[1].children[1].task.milestone, isTrue);
        expect(map.relationships, hasLength(3));
        final ss = map.relationships.firstWhere((r) => r.toId == fest.children[1].children[1].id);
        expect(ss.dependency, TaskDependency.startToStart);
        expect(ss.fromId, aufbau.id);
      },
    });

    group('${format.id}: Projekt-Map', () {
      test('Rundlauf mit Terminen, Dauer, Abhängigkeiten, Ressourcen, Meilenstein', () {
        final map = projectMap();
        final bytes = format.write(map);
        _expectProjectMap(format.read(bytes));
        expect(format.losses(map).map((l) => l.feature),
            format is MspdiFormat ? isEmpty : [MapFeature.hyperlinks]);
      });

      test('Hauptthema als Sammelvorgang wird wieder Hauptthema', () {
        final map = projectMap()..root.task.percentage = 50;
        final data = projectFromMap(map, options: const ProjectExportOptions(includeRoot: true));
        expect(data.tasks.first.name, 'Sommerfest');
        expect(data.tasks.first.summary, isTrue);
        final bytes = format is MspdiFormat
            ? utf8.encode(Mspdi.write(data))
            : Mpx.write(data);
        final back = format.read(Uint8List.fromList(bytes));
        expect(back.root.task.percentage, 50);
        _expectProjectMap(back);
      });

      test('nur Aufgaben, fertige überspringen', () {
        final data = projectFromMap(projectMap(),
            options: const ProjectExportOptions(onlyTasks: true, skipDone: true));
        expect(data.tasks.map((t) => t.name),
            ['Planung', 'Ort buchen, "Halle"', 'Durchführung', 'Aufbau', 'Festtag']);
        // Abhängigkeit zum übersprungenen Vorgang entfällt.
        expect(data.tasks[1].predecessors, isEmpty);
      });
    });
  }

  test('MSPDI: Schema-Reihenfolge, Kalender, Projekt-Sammelvorgang', () {
    final xml = utf8.decode(const MspdiFormat().write(projectMap()));
    final doc = XmlDocument.parse(xml);
    final root = doc.rootElement;
    expect(root.name.local, 'Project');
    expect(root.getAttribute('xmlns'), mspdiNamespace);
    final tasks = root.findAllElements('Task').toList();
    expect(tasks.first.getElement('UID')!.innerText, '0');
    expect(tasks.first.getElement('OutlineLevel')!.innerText, '0');
    final names = tasks.first.childElements.map((e) => e.name.local).toList();
    expect(names.indexOf('Name'), lessThan(names.indexOf('OutlineLevel')));
    final budget = tasks.firstWhere((t) => t.getElement('Name')!.innerText == 'Budget festlegen');
    final order = budget.childElements.map((e) => e.name.local).toList();
    for (final (a, b) in [
      ('UID', 'Name'),
      ('OutlineLevel', 'Priority'),
      ('Start', 'Finish'),
      ('Duration', 'Milestone'),
      ('PercentComplete', 'ConstraintType'),
      ('HyperlinkAddress', 'Notes'),
    ]) {
      expect(order.indexOf(a), lessThan(order.indexOf(b)), reason: '$a vor $b');
    }
    expect(budget.getElement('Duration')!.innerText, 'PT24H0M0S');
    expect(budget.getElement('Priority')!.innerText, '800');
    expect(root.findAllElements('Calendar').single.findAllElements('WorkingTime'), hasLength(10));
    expect(root.findAllElements('Assignment'), hasLength(3));
  });

  test('MPX: Windows-1252, Notiz-Zeilen als 0x7F, Vorgänger mit Typ', () {
    final bytes = const MpxFormat().write(projectMap());
    expect(bytes.contains(0xC3), isFalse, reason: 'kein UTF-8');
    expect(bytes.contains(0xFC), isTrue, reason: 'ü in Windows-1252');
    final text = latin1.decode(bytes);
    expect(text, startsWith('MPX,'));
    expect(text, contains('\x7F'));
    expect(text, contains('"Ort buchen, ""Halle"""'));
    expect(RegExp(r'^70,Aufbau,.*,3SS,', multiLine: true).hasMatch(text), isTrue);
    expect(text, contains(',Very High,'));
  });

  test('Packlisten nach Project-XML: alle Zweige, Fortschritt bleibt', () {
    for (final f in packlistFixtures()) {
      final map = MmapReader.read(f.readAsBytesSync());
      final data = projectFromMap(map);
      var count = 0;
      void walk(Topic t) {
        if (t.hidden) return;
        count++;
        t.children.forEach(walk);
      }

      map.root.children.forEach(walk);
      map.floatingTopics.forEach(walk);
      expect(data.tasks, hasLength(count), reason: f.path);
      final back = const MspdiFormat().read(const MspdiFormat().write(map));
      final done = map.allTopics.where((t) => t.task.percentage == 100 && !t.hidden).length;
      expect(back.allTopics.where((t) => t.task.percentage == 100).length, done, reason: f.path);
    }
  }, skip: packlistenSkip);

  test('Projektdaten-Hilfen: Prioritäten', () {
    expect(projectPriority(1), 900);
    expect(projectPriority(9), 100);
    expect(projectPriority(null), 500);
    expect(areolePriority(500), isNull);
    expect(areolePriority(1000), 1);
    expect(areolePriority(250), 8);
  });

  test('Dateien für die Gegenprobe (build/project_test, MPXJ: tool/project_check.ps1)', () {
    final dir = Directory('build/project_test')..createSync(recursive: true);
    final map = projectMap();
    File('${dir.path}/sommerfest.xml').writeAsBytesSync(const MspdiFormat().write(map));
    File('${dir.path}/sommerfest.mpx').writeAsBytesSync(const MpxFormat().write(map));
    final data = projectFromMap(map, options: const ProjectExportOptions(includeRoot: true));
    File('${dir.path}/sommerfest_root.xml').writeAsStringSync(Mspdi.write(data));
    for (final f in packlistFixtures().take(2)) {
      final m = MmapReader.read(f.readAsBytesSync());
      final name = f.uri.pathSegments.last.replaceAll('.mmap', '').replaceAll(' ', '_');
      File('${dir.path}/$name.xml').writeAsBytesSync(const MspdiFormat().write(m));
      File('${dir.path}/$name.mpx').writeAsBytesSync(const MpxFormat().write(m));
    }
  });

  test('Fixtures existieren', () {
    expect(File('test/fixtures/mspdi/sommerfest_mpxj.xml').existsSync(), isTrue);
    expect(File('test/fixtures/mpx/sommerfest_mpxj.mpx').existsSync(), isTrue);
  });
}
