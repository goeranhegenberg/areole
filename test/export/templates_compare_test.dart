// Vorlagen (eigene, .mmat, neue Reise) und Map-Vergleich – mit echten
// Packlisten-Kopien; jede erzeugte Map übersteht eine .mmap-Runde.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/features/compare/map_diff.dart';
import 'package:areole/features/templates/builtin_templates.dart';
import 'package:areole/features/templates/template_logic.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';

MindMap _fixture(String name) => MmapReader.read(fixtureBytes(name));

MindMap _roundTrip(MindMap m) => MmapReader.read(MmapWriter.write(m));

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('areole_tpl_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('Areole-Vorlagen', () {
    test('alle bauen eine gültige Map, die eine .mmap-Runde übersteht', () {
      expect(BuiltinTemplates.all.map((t) => t.title), [
        'Packliste',
        'Projekt',
        'Brainstorming',
        'Wochenplan',
        'Entscheidung',
        'Flussdiagramm',
        'Konzept-Map',
        'Meeting',
      ]);
      for (final info in BuiltinTemplates.all) {
        final m = info.build();
        final back = _roundTrip(m);
        expect(back.root.text, m.root.text, reason: info.title);
        expect(back.root.children.map((t) => t.text),
            m.root.children.map((t) => t.text), reason: info.title);
        expect(back.allTopics.length, m.allTopics.length, reason: info.title);
      }
      // Packliste: jeder Blatt-Punkt hat einen Haken (0 %).
      final pack = _roundTrip(BuiltinTemplates.packliste());
      final leaves = pack.root.descendants.where((t) => t.children.isEmpty);
      expect(leaves.every((t) => t.task.percentage == 0), isTrue);
      // Wochenplan als Zeitleiste.
      expect(_roundTrip(BuiltinTemplates.wochenplan()).root.layout,
          TopicLayout.timeline);
    });

    test('zweimal gebaut = verschiedene IDs', () {
      final a = BuiltinTemplates.projekt(), b = BuiltinTemplates.projekt();
      expect(a.root.children.first.id, isNot(b.root.children.first.id));
    });
  });

  group('Vorlage im .mmat-Format', () {
    test('Wurzel wird ap:Map, neue Map-OId, Speichern ergibt .mmap', () {
      // Eine .mmat aus einer Areole-Map bauen (Wurzel umbenennen).
      final pkg = MmapTemplate.package(rootText: 'Projektstatus');
      final xml = pkg.document.toXmlString()
          .replaceFirst('<ap:Map ', '<ap:MapTemplate ')
          .replaceFirst('</ap:Map>', '</ap:MapTemplate>');
      final bytes = pkg.encode(replacements: {
        MmapPackage.documentEntry: Uint8List.fromList(utf8.encode(xml)),
      });
      expect(MmapPackage.decode(bytes).document.rootElement.name.local,
          'MapTemplate');
      final map = mapFromTemplateBytes(bytes);
      final out = MmapWriter.write(map);
      final doc = MmapPackage.decode(out).document.rootElement;
      expect(doc.name.local, 'Map');
      expect(map.root.text, 'Projektstatus');
    });

    test('echte Referenz-Vorlagen (falls installiert) öffnen als Map', () {
      final dir = Directory(p.joinAll([
        Platform.environment['LOCALAPPDATA'] ?? '',
        ...refLibraryPath,
        'GER',
        'Templates',
      ]));
      if (!dir.existsSync()) return;
      final files = dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.mmat'))
          .take(12)
          .toList();
      for (final f in files) {
        final map = mapFromTemplateBytes(f.readAsBytesSync());
        final back = MmapPackage.decode(MmapWriter.write(map));
        expect(back.document.rootElement.name.local, 'Map', reason: f.path);
        expect(previewOf(f.readAsBytesSync()), isNotNull, reason: f.path);
      }
    });
  });

  group('Neue Reise aus alter Reise', () {
    test('Name/Jahr aus Dateinamen und Vorschlag JJJJ_Name.mmap', () {
      final t = TripName.parse(p.join('X', '2025_Winter_Schweden.mmap'));
      expect(t.year, 2025);
      expect(t.name, 'Winter_Schweden');
      final n = suggestNextTrip(p.join('X', '2025_Winter_Schweden.mmap'),
          now: DateTime(2026, 11, 2));
      expect(n.fileName(), '2026_Winter_Schweden.mmap');
      expect(suggestNextTrip('2015_Paris mit Fahrrad.mmap', now: DateTime(2026))
          .fileName(), '2026_Paris mit Fahrrad.mmap');
      expect(TripName.parse('Packliste-Wochenendausflug').year, isNull);
      expect(const TripName(2027, 'a/b:c').fileName(), '2027_a_b_c.mmap');
    });

    test('Kopie: alle Haken auf 0, Rest unverändert, Datei neben der alten', () async {
      // Kopie der Fixture in einen Temp-Ordner (Originale nie anfassen).
      final old = File(p.join(tmp.path, '2025_Winter_Schweden.mmap'))
        ..writeAsBytesSync(fixtureBytes('2025_Winter_Schweden.mmap'));
      final oldMap = MmapReader.read(old.readAsBytesSync());
      final checked = oldMap.allTopics
          .where((t) => (t.task.percentage ?? 0) > 0)
          .length;
      final target = suggestNextTrip(old.path, now: DateTime(2026, 11, 2));
      final trip = newTripFromBytes(old.readAsBytesSync(), target, oldYear: 2025);
      expect(trip.resetCount, checked);
      final path = p.join(p.dirname(old.path), target.fileName());
      await writeNewTrip(path, trip.map);
      expect(p.basename(path), '2026_Winter_Schweden.mmap');

      final back = MmapReader.read(File(path).readAsBytesSync());
      expect(back.allTopics.where((t) => (t.task.percentage ?? 0) > 0), isEmpty);
      expect(back.allTopics.map((t) => t.text).toList(),
          oldMap.allTopics.map((t) => t.text).toList());
      // Map hat eine neue OId, alte Datei unverändert.
      String? oid(Uint8List bytes) =>
          MmapPackage.decode(bytes).document.rootElement.getAttribute('OId');
      expect(oid(File(path).readAsBytesSync()),
          isNot(oid(old.readAsBytesSync())));
      expect(old.readAsBytesSync(), fixtureBytes('2025_Winter_Schweden.mmap'));
      // Nie überschreiben.
      expect(() => writeNewTrip(path, trip.map), throwsA(isA<FileSystemException>()));
    }, skip: packlistenSkip);
  });

  group('Eigene Vorlagen', () {
    test('speichern, auflisten, öffnen – Haken auf 0, Dokument unberührt', () async {
      final store = UserTemplateStore(Directory(p.join(tmp.path, 'Vorlagen')));
      final map = _fixture('2024_Winter_Schweden.mmap');
      final before = map.allTopics.map((t) => t.task.percentage).toList();
      final path = await store.save(map, 'Winterreise');
      expect(map.allTopics.map((t) => t.task.percentage).toList(), before);
      final files = await store.list();
      expect(files.map((f) => p.basename(f.path)), ['Winterreise.mmap']);
      final tpl = await mapFromTemplateFile(path);
      expect(tpl.allTopics.where((t) => (t.task.percentage ?? 0) > 0), isEmpty);
      await store.delete(path);
      expect(await store.list(), isEmpty);
    });
  }, skip: packlistenSkip);

  group('Map vergleichen', () {
    test('2024 vs. 2025 Winter Schweden: Abgleich über Text-Pfad', () {
      final a = _fixture('2024_Winter_Schweden.mmap');
      final b = _fixture('2025_Winter_Schweden.mmap');
      final diff = compareMaps(a, b);
      final report = StringBuffer();
      for (final e in diff.entries) {
        report.writeln('${e.kind.label.padRight(11)} ${e.path.join(' › ')}'
            '${e.details.isEmpty ? '' : '   [${e.details.join('; ')}]'}');
      }
      report.writeln('unverändert: ${diff.unchanged}');
      Directory('build/export_test').createSync(recursive: true);
      File('build/export_test/vergleich_winter.txt').writeAsStringSync('$report');

      // Jedes Thema taucht genau einmal auf (zugeordnet, neu oder entfernt).
      final countA = a.allTopics.length - 1, countB = b.allTopics.length - 1;
      final inA = diff.entries.where((e) => e.a != null).length + diff.unchanged;
      final inB = diff.entries.where((e) => e.b != null).length + diff.unchanged;
      expect(inA, countA);
      expect(inB, countB);
      // Neu = Texte, die es in 2024 nirgends gab.
      String n(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
      final textsA = a.allTopics.map((t) => n(t.text)).toSet();
      for (final e in diff.of(DiffKind.added)) {
        final dup = b.allTopics.where((t) => n(t.text) == n(e.text)).length;
        if (dup == 1) expect(textsA, isNot(contains(n(e.text))), reason: e.text);
      }
    });

    test('künstliche Änderungen werden richtig erkannt', () {
      final a = _fixture('2024_Winter_Schweden.mmap');
      // B = Kopie von A mit gezielten Änderungen.
      final b = MmapReader.read(MmapWriter.write(a));
      final kleidung = b.root.children.first;
      final moved = kleidung.children.last; // verschieben ans Ende der Map
      kleidung.children.remove(moved);
      b.root.children.last.children.add(moved);
      final removed = b.root.children[1].children.removeAt(0);
      b.root.children[1].children.add(Topic(id: 'neu1', text: 'Thermoskanne XXL'));
      final renamed = b.root.children[2].children.first;
      final oldText = renamed.text;
      renamed.text = '$oldText (neu)';
      final flagged = b.root.children[2].children.last..icons.add('${kUrn}FlagRed');

      final diff = compareMaps(a, b);
      expect(diff.of(DiffKind.added).map((e) => e.text), contains('Thermoskanne XXL'));
      expect(diff.of(DiffKind.removed).map((e) => e.text), contains(removed.text));
      final mv = diff.of(DiffKind.moved).single;
      expect(mv.text, moved.text);
      // Unterzweige des verschobenen Zweigs zählen nicht einzeln.
      expect(diff.of(DiffKind.moved).length, 1);
      final ch = diff.of(DiffKind.changed).map((e) => e.text).toList();
      expect(ch, contains('$oldText (neu)'));
      expect(ch, contains(flagged.text));
    });

    test('Fortschritt zählt nur auf Wunsch als Änderung', () {
      final a = _fixture('2024_Winter_Schweden.mmap');
      a.root.children.first.children.first.task.percentage = 100;
      final b = MmapReader.read(MmapWriter.write(a));
      expect(resetProgress(b), greaterThan(0));
      expect(compareMaps(a, b).isEmpty, isTrue);
      final strict = compareMaps(a, b,
          options: const CompareOptions(ignoreProgress: false));
      expect(strict.of(DiffKind.changed), isNotEmpty);
    });
  }, skip: packlistenSkip);
}
