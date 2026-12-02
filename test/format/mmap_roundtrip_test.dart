// Round-Trip über alle echten Packlisten (lokal, privat), die erzeugten
// Beispiel-Maps und die vom Referenzprogramm geschriebene Abhängigkeits-
// Fixture: lesen → schreiben → lesen.

import 'dart:io';

import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/model_compare.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'format_test_utils.dart';

void main() {
  final fixtures = [
    ...packlistFixtures(),
    ...beispielFixtures(),
    File(p.join('test', 'planning', 'fixtures', 'abhaengigkeiten_ref17.mmap')),
  ];

  test('es gibt 50 Packlisten', () {
    expect(packlistFixtures(), hasLength(50));
  }, skip: packlistenSkip);

  test('es gibt Beispiel-Maps', () {
    expect(beispielFixtures(), hasLength(greaterThanOrEqualTo(5)));
  });

  for (final file in fixtures) {
    final name = p.basename(file.path);
    test('Round-Trip: $name', () {
      final original = file.readAsBytesSync();
      final map1 = MmapReader.read(original);
      final written = MmapWriter.write(map1);
      final map2 = MmapReader.read(written);

      // Modell gleich.
      expect(diffMaps(map1, map2), isEmpty);

      // XML kanonisch gleich bis auf den Änderungszeitstempel.
      final diff = canonicalDiff(
        documentXmlOf(original),
        documentXmlOf(written),
        ignore: {'DateTimeStamps@LastModified'},
      );
      expect(diff, isEmpty, reason: diff.join('\n'));

      // ZIP: gleiche Einträge, Kommentare und Inhalte (außer Document.xml).
      final a = MmapPackage.decode(original);
      final b = MmapPackage.decode(written);
      expect(b.archiveComment, a.archiveComment);
      expect(b.entries.map((e) => e.name).toList(),
          a.entries.map((e) => e.name).toList());
      for (var i = 0; i < a.entries.length; i++) {
        final ea = a.entries[i], eb = b.entries[i];
        expect(eb.comment, ea.comment, reason: ea.name);
        expect(eb.isDirectory, ea.isDirectory, reason: ea.name);
        if (ea.name != MmapPackage.documentEntry) {
          expect(eb.bytes, ea.bytes, reason: ea.name);
        }
      }
    });
  }

  // Zusätzliche Dateien des Referenzprogramms (z. B. die mitgelieferten Vorlagen
  // mit Notizen, Beziehungen, Umrandungen) - nur lokal, wenn gesetzt.
  final extra = Platform.environment['AREOLE_EXTRA_MMAP_DIR'];
  if (extra != null && Directory(extra).existsSync()) {
    final files = Directory(extra)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => RegExp(r'\.mm(ap|at|mp)$', caseSensitive: false)
            .hasMatch(f.path))
        .toList();
    for (final file in files) {
      test('Round-Trip (extra): ${p.basename(file.path)}', () {
        final original = file.readAsBytesSync();
        final map1 = MmapReader.read(original);
        final written = MmapWriter.write(map1);
        final map2 = MmapReader.read(written);
        expect(diffMaps(map1, map2), isEmpty);
        final diff = canonicalDiff(
          documentXmlOf(original),
          documentXmlOf(written),
          ignore: {'DateTimeStamps@LastModified'},
        );
        expect(diff, isEmpty, reason: diff.join('\n'));
      });
    }
  }
}
