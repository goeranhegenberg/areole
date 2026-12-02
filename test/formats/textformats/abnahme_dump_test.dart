// Schreibt Mermaid- und PlantUML-Dateien für die Abnahme mit den
// Originalprogrammen (mermaid-cli, plantuml.jar) in einen Ordner:
//   flutter test test/formats/textformats/abnahme_dump_test.dart \
//     --dart-define=TEXTFORMATS_DUMP=build/textformats_abnahme
// Ohne den Schalter wird nichts geschrieben.

import 'dart:io';

import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/textformats/mermaid_format.dart';
import 'package:areole/format/textformats/plantuml_format.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../_shared/format_test_kit.dart';

const _dir = String.fromEnvironment('TEXTFORMATS_DUMP');

void main() {
  test('Abnahme-Dateien schreiben', () {
    final maps = <String, MindMap>{
      'alle_merkmale': fullFeatureMap(),
      for (var s = 1; s <= 25; s++) 'zufall_$s': randomMap(s),
      for (final f in [...beispielMapFiles(), ...packlistFiles()])
        'map_${p.basenameWithoutExtension(f.path).replaceAll(RegExp(r'\W+'), '_')}':
            MmapReader.read(f.readAsBytesSync()),
    };
    final formats = <String, MapFormat>{
      'mermaid': const MermaidFormat(),
      'mermaid_ohne': const MermaidFormat(areoleComments: false),
      'plantuml': const PlantumlFormat(),
      'plantuml_ohne': const PlantumlFormat(areoleComments: false),
    };
    for (final fe in formats.entries) {
      final dir = Directory(p.join(_dir, fe.key))..createSync(recursive: true);
      final ext = fe.value.extensions.first;
      for (final me in maps.entries) {
        File(p.join(dir.path, '${me.key}.$ext'))
            .writeAsBytesSync(fe.value.write(me.value));
      }
      // Fixtures gelesen, bearbeitet (Zweig neu, umbenannt) und geschrieben.
      final fixtures = Directory(p.join('test', 'fixtures', 'textformats',
              fe.key.replaceFirst('_ohne', '')))
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.$ext'));
      for (final f in fixtures) {
        final map = fe.value.read(f.readAsBytesSync());
        map.root.children.add(Topic(id: 'neu', text: 'Neu: Ä&<>"'));
        map.root.children.first.text += ' (geändert)';
        File(p.join(dir.path, 'bearbeitet_${p.basename(f.path)}'))
            .writeAsBytesSync(fe.value.write(map, original: f.readAsBytesSync()));
      }
    }
  }, skip: _dir.isEmpty ? 'nur mit --dart-define=TEXTFORMATS_DUMP=<ordner>' : null);
}
