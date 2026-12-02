// Erfundene Beispiel-Maps für die Play-Store-Screenshots als echte .mmap-Dateien
// nach build/store/maps/ (zum Kopieren auf den Emulator, siehe
// docs/store/play_listing.md). Dieselben Maps wie die Website (Sommerfest 2027,
// Radtour Ostsee) – nie echte Packlisten.
//
//   flutter test test/store/store_maps_test.dart --dart-define=STORE=true

import 'dart:io';

import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../shots/website_shots_test.dart' show bikeTripMap, gardenPartyMap;
import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('STORE');

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Beispiel-Maps als .mmap schreiben', (tester) async {
    final out = Directory('build/store/maps')..createSync(recursive: true);
    final tmp = Directory.systemTemp.createTempSync('areole_store_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final config = MmapFileConfig(
      backupDir: Directory(p.join(tmp.path, 'backups')),
      userName: 'Areole',
      writeLock: false,
    );
    final maps = <String, MindMap>{
      // Ohne Termine/Ressourcen: ruhigere Map für das Titelbild.
      'Sommerfest 2027.mmap': gardenPartyMap(planning: false),
      // Mit Terminen, Ressourcen, Meilenstein: Gantt, Kanban, Aufgabenliste.
      'Sommerfest Planung.mmap': gardenPartyMap(),
      'Radtour Ostsee.mmap': bikeTripMap(),
    };
    await tester.runAsync(() async {
      for (final e in maps.entries) {
        final path = p.join(out.path, e.key);
        if (File(path).existsSync()) File(path).deleteSync();
        final png = await renderMapPng(e.value);
        final f = await MmapFile.create(path, e.value,
            config: config, previewPng: png);
        await f.close();
        final back = MmapReader.read(File(path).readAsBytesSync());
        expect(back.root.text, e.value.root.text);
      }
    });
  }, skip: !_enabled);
}
