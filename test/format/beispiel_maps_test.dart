// Erzeugte Beispiel-Maps (`test/fixtures/beispiele/`, erfundene Inhalte):
// vorhanden, ohne private Daten und mit den wichtigsten Fällen des Formats.
// Den Round-Trip prüft `mmap_roundtrip_test.dart`.
//
// Neu schreiben:
//   flutter test test/format/beispiel_maps_test.dart --dart-define=BEISPIELE_SCHREIBEN=true

import 'dart:convert';
import 'dart:io';

import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'beispiel_maps.dart';
import 'format_test_utils.dart';

const _schreiben = bool.fromEnvironment('BEISPIELE_SCHREIBEN');

void main() {
  test('Beispiel-Maps liegen im Repo', () {
    if (_schreiben) {
      beispielDir.createSync(recursive: true);
      for (final e in beispielMaps.entries) {
        final bytes = MmapWriter.write(
          e.value(),
          MmapWriteOptions(userName: 'areole', now: DateTime(2027, 1, 4, 9)),
        );
        File(p.join(beispielDir.path, e.key)).writeAsBytesSync(bytes);
      }
    }
    expect(beispielFixtures().map((f) => p.basename(f.path)).toSet(),
        beispielMaps.keys.toSet());
  });

  test('Beispiel-Maps enthalten keine privaten Daten', () {
    final privat = RegExp(r'goeran|Göran|Hegenberg|\\Users\\|Packlisten',
        caseSensitive: false);
    for (final f in beispielFixtures()) {
      final xml = utf8.decode(
          MmapPackage.decode(f.readAsBytesSync())
              .entry(MmapPackage.documentEntry)!
              .bytes!,
          allowMalformed: true);
      expect(privat.allMatches(xml).map((m) => m[0]).toList(), isEmpty,
          reason: p.basename(f.path));
    }
  });

  test('Beispiel-Maps decken die wichtigsten Fälle ab', () {
    final maps = [
      for (final f in beispielFixtures()) MmapReader.read(f.readAsBytesSync()),
    ];
    final topics = [for (final m in maps) ...m.allTopics];
    bool any(bool Function(Topic t) f) => topics.any(f);
    final cases = <String, bool>{
      'Symbole': any((t) => t.icons.isNotEmpty),
      'Haken/Fortschritt': any((t) => t.task.percentage == 100),
      'Priorität': any((t) => t.task.priority != null),
      'Termine': any((t) => t.task.dueDate != null),
      'Ressourcen': any((t) => t.task.resources.isNotEmpty),
      'Tags': any((t) => t.tags.isNotEmpty),
      'Notiz': any((t) => t.notesXhtml != null),
      'Link': any((t) => t.hyperlink != null),
      'Anhang': any((t) => t.attachments.isNotEmpty),
      'Bild': any((t) => t.image != null),
      'Zeichenformat': any((t) => t.fontRanges.isNotEmpty),
      'Eigenschaften': any((t) => t.properties.isNotEmpty),
      'Formel': any((t) => t.formulas.isNotEmpty),
      'Anmerkung': any((t) => t.callouts.isNotEmpty),
      'Nummerierung': any((t) => t.numbering != null),
      'ausgeblendet': any((t) => t.hidden),
      'abgeblendet': any((t) => t.faded),
      'eingeklappt': any((t) => t.collapsed),
      'frei positioniert': any((t) => t.offsetPinned),
      'Organigramm': any((t) => t.layout == TopicLayout.orgChartDown),
      'Zeitleiste': any((t) => t.layout == TopicLayout.timeline),
      'freie Anmerkung': maps.any((m) => m.floatingTopics.isNotEmpty),
      'Verbindung': maps.any((m) => m.relationships.isNotEmpty),
      'Abhängigkeit':
          maps.any((m) => m.relationships.any((r) => r.dependency != null)),
      'Umrandung': maps.any((m) => m.boundaries.isNotEmpty),
      'eigenes Design': maps.any((m) => m.designId != null),
    };
    final missing = [
      for (final e in cases.entries)
        if (!e.value) e.key,
    ];
    expect(missing, isEmpty);
  });
}
