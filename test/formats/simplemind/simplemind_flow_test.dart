// SimpleMind in den Datei-Abläufen der App: Öffnen (auch mit falscher
// Endung), Strg+S zurück ins SimpleMind-Format mit Sicherung, Verlustliste,
// „Speichern unter" .smmx aus einer .mmap, neue Map ohne Vorlage.

import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/format/codec/map_format.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/simplemind/simplemind_format.dart';
import 'package:areole/format/simplemind/smmx_model.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const format = SimplemindFormat();
  late Directory tmp;
  late MapFileService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_smmx_');
    service = MapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'tester',
      ),
      preview: (_) async => null,
    )..install();
  });

  tearDown(() async {
    await service.closeAll();
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    MapFileHooks.onConfirmSave = null;
    MapFileHooks.onPickSaveFormat = null;
    MapFileHooks.saveInPlace = null;
    MapFileHooks.autoSaveAllowed = null;
    MapFileHooks.defaultSaveExtension = null;
    tmp.deleteSync(recursive: true);
  });

  String copyFixture(String name, [String? as]) {
    final target = p.join(tmp.path, as ?? name);
    File(p.join('test', 'fixtures', 'simplemind', name)).copySync(target);
    return target;
  }

  test('Öffnen-Dialog bietet .smmx an', () {
    expect(MapFileHooks.openExtensions, contains('smmx'));
  });

  test(
    'Strg+S schreibt SimpleMind zurück, Gruppenrand bleibt, Sicherung',
    () async {
      final path = copyFixture('gartenfest.smmx', 'fest.smmx');
      final doc = await MapDocument.open(path);
      expect(service.formatOf(path)?.id, 'simplemind');
      expect(doc.fileExtension, 'smmx');
      expect(service.lossesFor(doc, path), isEmpty);
      doc.insertSubtopic(text: 'Neu in Areole', edit: false);
      doc.mutate('Haken', () {
        doc.map.root.children.first.task.percentage = 0;
      });
      expect(service.lossesFor(doc, path), isEmpty);
      doc.mutate('Priorität', () {
        doc.map.root.children.first.task.priority = 2;
      });
      expect(service.lossesFor(doc, path).map((l) => l.feature), [
        MapFeature.priority,
      ]);
      doc.mutate('zurück', () {
        doc.map.root.children.first.task.priority = null;
      });
      await doc.save();
      final bytes = File(path).readAsBytesSync();
      expect(MapFormats.instance.detect(bytes)?.id, 'simplemind');
      final back = format.read(bytes);
      expect(back.allTopicsDeep.map((t) => t.text), contains('Neu in Areole'));
      expect(back.root.children.first.task.percentage, 0);
      final src = sourceOf(back.source, 'simplemind')! as SmmxMapSource;
      expect(src.document.findAllElements('node-group'), hasLength(1));
      expect(Directory(p.join(tmp.path, 'backups')).listSync(), isNotEmpty);
      expect(File(MmapFile.lockPathFor(path)).existsSync(), isFalse);

      // Zweites Speichern: Positionen und Inhalt bleiben stabil.
      final again = await MapDocument.open(path);
      again.insertSubtopic(text: 'noch einer', edit: false);
      await again.save();
      final twice = format.read(File(path).readAsBytesSync());
      expect(
        twice.allTopicsDeep.map((t) => t.text),
        containsAll(['Neu in Areole', 'noch einer', 'Tante Ärmel & Söhne']),
      );
      expect(
        changedFeatures(
          back,
          twice,
          only: {
            MapFeature.positions,
            MapFeature.relationships,
            MapFeature.boundaries,
            MapFeature.icons,
          },
        ),
        isEmpty,
      );
    },
  );

  test(
    'Erkennung am Inhalt: .smmx unter falscher Endung bleibt SimpleMind',
    () async {
      final path = copyFixture('feldtest_rundlauf.smmx', 'umbenannt.bin');
      final doc = await MapDocument.open(path);
      expect(service.formatOf(path)?.id, 'simplemind');
      doc.insertSubtopic(text: 'neu', edit: false);
      await doc.save();
      expect(
        MapFormats.instance.detect(File(path).readAsBytesSync())?.id,
        'simplemind',
      );
    },
  );

  test('.mmap → „Speichern unter" .smmx: Verluste wie gemeldet', () async {
    final mmap = p.join(tmp.path, 'feld.mmap');
    File(p.join('test', 'fixtures', 'beispiele', 'radtour_ostsee.mmap'))
        .copySync(mmap);
    final doc = await MapDocument.open(mmap);
    final reported = {for (final l in format.losses(doc.map)) l.feature};
    final target = p.join(tmp.path, 'feld.smmx');
    await doc.save(asPath: target);
    expect(doc.path, target);
    expect(service.formatOf(target)?.id, 'simplemind');
    final back = format.read(File(target).readAsBytesSync());
    expect(changedFeatures(doc.map, back).difference(reported), isEmpty);
  });

  test('Areole-Map ohne Vorlage als .smmx', () async {
    final doc = MapDocument(
      map: MindMap(
        root: Topic(id: 'r', text: 'Leer'),
      ),
      title: 'Leer',
    );
    final target = p.join(tmp.path, 'leer.smmx');
    await doc.save(asPath: target);
    final back = format.read(File(target).readAsBytesSync());
    expect(back.root.text, 'Leer');
  });
}
