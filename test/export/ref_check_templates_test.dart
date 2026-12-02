// Schreibt die Dateien für die Referenz-Abnahme der Vorlagen-Funktionen
// (Areole-Vorlagen, .mmat → Map, Neue Reise, eigene Vorlage) nach
// $AREOLE_REF_CHECK_DIR, im Format von tool/ref_check.ps1:
//
//   $env:AREOLE_REF_CHECK_DIR = "$env:TEMP\areole_ref_tpl"
//   flutter test test/export/ref_check_templates_test.dart
//   powershell -File tool\ref_check.ps1 -SkipGenerate -OutDir $env:AREOLE_REF_CHECK_DIR

import 'dart:convert';
import 'dart:io';

import 'package:areole/features/templates/builtin_templates.dart';
import 'package:areole/features/templates/template_gallery.dart';
import 'package:areole/features/templates/template_logic.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';
import '../format/ref_check_export_test.dart'
    show expectedTopics, topicJson, topicSignature;

void main() {
  final dirPath = Platform.environment['AREOLE_REF_CHECK_DIR'];
  test('Vorlagen-Dateien für die Referenz-Abnahme schreiben', () async {
    final dir = Directory(dirPath!)..createSync(recursive: true);
    final expected = <Map<String, Object?>>[];

    void emit(String name, MindMap map) {
      final bytes = MmapWriter.write(
          map, const MmapWriteOptions(userName: 'areole-check'));
      File(p.join(dir.path, name)).writeAsBytesSync(bytes);
      final back = MmapReader.read(bytes);
      expected.add({
        'file': name,
        'topics': expectedTopics(back, topicJson),
        'sig': expectedTopics(back, topicSignature),
        'floating': back.floatingTopics.length,
        'relationships': back.relationships.length,
        'boundaries': back.boundaries.length,
      });
    }

    for (final t in BuiltinTemplates.all) {
      emit('tpl_${t.id}.mmap', t.build());
    }
    final trip = newTripFromBytes(fixtureBytes('2025_Winter_Schweden.mmap'),
        const TripName(2026, 'Winter_Schweden'),
        oldYear: 2025);
    emit('trip_2026_Winter_Schweden.mmap', trip.map);
    final store = UserTemplateStore(Directory(p.join(dir.path, '_vorlagen')));
    final own = await store.save(
        MmapReader.read(fixtureBytes('2024_Winter_Schweden.mmap')), 'eigene');
    emit('own_template.mmap', await mapFromTemplateFile(own));
    final installed = installedTemplateDir();
    if (installed != null) {
      final files = installed
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.mmat'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final f in files.take(6)) {
        emit('mmat_${p.basenameWithoutExtension(f.path).replaceAll(' ', '_')}.mmap',
            mapFromTemplateBytes(f.readAsBytesSync()));
      }
    }
    File(p.join(dir.path, 'expected.json')).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(expected));
  }, skip: packlistenSkip ??
      (dirPath == null ? 'nur mit AREOLE_REF_CHECK_DIR' : null));
}
