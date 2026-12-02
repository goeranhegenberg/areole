// Erzeugt gefilterte .mmap-Dateien für die Referenz-Abnahme (Temp-Ordner):
//   flutter test test/features/filter_export_test.dart
//     --dart-define=FILTER_EXPORT=C:\Temp\areole_filter
// Ohne Define übersprungen.

import 'dart:convert';
import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/filter/filter_engine.dart';
import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';

const _dir = String.fromEnvironment('FILTER_EXPORT');

void main() {
  test('Gefilterte Packlisten exportieren', () {
    final out = Directory(_dir)..createSync(recursive: true);
    final expected = <Map<String, Object>>[];
    void write(String name, MapDocument doc) {
      File('${out.path}/$name').writeAsBytesSync(MmapWriter.write(doc.map));
      expected.add({
        'file': name,
        'hidden': walkWithParents(doc.map).where((e) => e.$1.hidden).length,
        'faded': walkWithParents(doc.map).where((e) => e.$1.faded).length,
      });
    }

    // 1. Erledigtes ausblenden (Packliste nach dem Packen).
    final a = MapDocument(
      map: MmapReader.read(fixtureBytes('2015_Camporee_eine Woche.mmap')),
      title: 'a',
    );
    clearFilter(a);
    applyFilter(a, TopicFilter(progress: {100}), FilterMode.hide);
    write('filter_hide_done.mmap', a);

    // 2. Abblenden: nur Offenes voll sichtbar.
    final b = MapDocument(
      map: MmapReader.read(fixtureBytes('2024_Schweden.mmap')),
      title: 'b',
    );
    final first = b.map.root.children.first.text;
    applyFilter(b, TopicFilter(text: first), FilterMode.fade);
    write('filter_fade.mmap', b);

    // 3. Filter der Referenz entfernt.
    final c = MapDocument(
      map: MmapReader.read(fixtureBytes('2015_Camporee_eine Woche.mmap')),
      title: 'c',
    );
    clearFilter(c);
    write('filter_cleared.mmap', c);

    File('${out.path}/expected_filter.json')
        .writeAsStringSync(jsonEncode(expected));
  }, skip: packlistenSkip ?? _dir.isEmpty);
}
