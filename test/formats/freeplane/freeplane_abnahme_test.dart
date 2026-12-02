// Abnahme mit dem echten Freeplane/FreeMind (nur auf Wunsch, siehe
// docs/formats/freeplane.md):
//
//   1. flutter test test/formats/freeplane/freeplane_abnahme_test.dart
//        --dart-define=FP_ABNAHME=P:/tmp/fp/abnahme --dart-define=FP_SCHRITT=schreiben
//      legt Areole-Dateien an (X.mm, Bilder daneben).
//   2. Freeplane öffnet jede X.mm und speichert sie als X_fp.mm
//      (test/formats/freeplane/abnahme/fp_abnahme.ps1).
//   3. … --dart-define=FP_SCHRITT=pruefen liest X_fp.mm und vergleicht.

import 'dart:io';

import 'package:areole/features/files/disk_sidecars.dart';
import 'package:areole/format/codec/icon_mapping.dart';
import 'package:areole/format/freeplane/freeplane_format.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../_shared/format_test_kit.dart';

const _dir = String.fromEnvironment('FP_ABNAHME');
const _step = String.fromEnvironment('FP_SCHRITT');

const fp = FreeplaneFormat();

MindMap _edited(MindMap map) {
  final first = map.root.children.first;
  first.text = '${first.text} (in Areole geändert)';
  final neu = Topic(id: newMmapId(), text: 'Neu aus Areole: Ä & <>')
    ..task.percentage = 30
    ..task.priority = 2
    ..icons = [areoleIconUrn('Rocket'), areoleIconUrn('Check')]
    ..notesXhtml = '<html xmlns="http://www.w3.org/1999/xhtml"><p>Notiz <b>fett</b></p></html>'
    ..tags = ['Areole']
    ..task.dueDate = DateTime(2027, 3, 1, 9, 30)
    ..callouts = [Topic(id: newMmapId(), text: 'Anmerkung aus Areole')];
  map.root.children.add(neu);
  map.relationships.add(Relationship(
      id: newMmapId(), fromId: neu.id, toId: map.root.children.first.id, label: 'neu'));
  return map;
}

Map<String, MindMap Function()> _cases() => {
      'neu_alles': fullFeatureMap,
      'fixture_bearbeitet': () =>
          _edited(fp.read(File('test/fixtures/freeplane/freeplane_1_13.mm').readAsBytesSync())),
      'freemind_bearbeitet': () =>
          _edited(fp.read(File('test/fixtures/freeplane/freemind_1_0_1.mm').readAsBytesSync())),
      for (final f in packlistFiles().take(3))
        'packliste_${p.basenameWithoutExtension(f.path).replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}':
            () => MmapReader.read(f.readAsBytesSync()),
    };

void main() {
  test('Abnahme $_step', () {
    final dir = Directory(_dir)..createSync(recursive: true);
    if (_step == 'schreiben') {
      File(p.join(dir.path, 'kaktus.png'))
          .writeAsBytesSync(File('test/fixtures/freeplane/kaktus.png').readAsBytesSync());
      for (final c in _cases().entries) {
        final path = p.join(dir.path, '${c.key}.mm');
        File(path).writeAsBytesSync(fp.write(c.value(), options: MapWriteOptions(sidecars: DiskSidecars(path))));
      }
      return;
    }
    final report = StringBuffer();
    for (final c in _cases().entries) {
      final path = p.join(dir.path, '${c.key}.mm');
      final fpPath = p.join(dir.path, '${c.key}_fp.mm');
      if (!File(fpPath).existsSync()) {
        report.writeln('${c.key}: keine Freeplane-Datei');
        continue;
      }
      final mine = fp.read(File(path).readAsBytesSync(), sidecars: DiskSidecars(path));
      final back = fp.read(File(fpPath).readAsBytesSync(), sidecars: DiskSidecars(fpPath));
      final changed = changedFeatures(mine, back);
      report.writeln('${c.key}: Areole → Freeplane → Areole: '
          '${changed.isEmpty ? 'gleich' : changed.map((f) => describeFeatureChanges(mine, back, f)).toList()}');
      final model = c.value();
      final lost = changedFeatures(model, back);
      report.writeln('   gegenüber dem Modell verloren: ${lost.map((f) => f.name).toList()} '
          '(gemeldet: ${fp.losses(model, options: MapWriteOptions(sidecars: DiskSidecars(path))).map((l) => l.feature.name).toList()})');
    }
    File(p.join(dir.path, 'bericht.txt')).writeAsStringSync(report.toString());
    // ignore: avoid_print
    print(report);
  }, skip: _dir.isEmpty ? 'nur mit --dart-define=FP_ABNAHME=<ordner>' : null);
}
