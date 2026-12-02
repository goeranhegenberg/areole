// XMind in den Datei-Abläufen der App: Öffnen (auch ohne bzw. mit falscher
// Endung), Strg+S zurück ins XMind-Format mit Sicherung, keine Verluste,
// „Speichern unter" .xmind aus einer .mmap, verschlüsselte Datei.

import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/format/codec/map_format.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/xmind/xmind_format.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;
  late MapFileService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_xmind_');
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
    File(p.join('test', 'fixtures', 'xmind', name)).copySync(target);
    return target;
  }

  test('Öffnen-Dialog bietet .xmind an', () {
    expect(MapFileHooks.openExtensions, contains('xmind'));
  });

  test('Strg+S schreibt XMind zurück (Version 3 bleibt), Sicherung angelegt', () async {
    final path = copyFixture('xmind27_feldtest_bearbeitet.xmind', 'feld.xmind');
    final doc = await MapDocument.open(path);
    expect(service.formatOf(path)?.id, 'xmind');
    expect(doc.fileExtension, 'xmind');
    expect(service.lossesFor(doc, path), isEmpty);
    doc.insertSubtopic(text: 'Neu in Areole', edit: false);
    doc.mutate('Termin', () {
      doc.map.root.children.first.task.dueDate = DateTime(2027, 6, 1, 9);
    });
    expect(service.lossesFor(doc, path), isEmpty,
        reason: 'Termine stehen in den Areole-Zusatzdaten');
    await doc.save();
    final bytes = File(path).readAsBytesSync();
    expect(MapFormats.instance.detect(bytes)?.id, 'xmind');
    final back = const XmindFormat().read(bytes);
    expect(back.allTopicsDeep.map((t) => t.text), contains('Neu in Areole'));
    expect(back.root.children.first.task.dueDate, DateTime(2027, 6, 1, 9));
    expect((back.package! as XmindPackage).dataStructureVersion, '3');
    expect((back.package! as XmindPackage).sheets, hasLength(2));
    expect(Directory(p.join(tmp.path, 'backups')).listSync(), isNotEmpty);
    expect(File(MmapFile.lockPathFor(path)).existsSync(), isFalse);

    // Zweites Speichern ohne Änderung: gleicher Inhalt.
    final again = await MapDocument.open(path);
    again.insertSubtopic(text: 'noch einer', edit: false);
    await again.save();
    expect(const XmindFormat().read(File(path).readAsBytesSync()).allTopicsDeep.map((t) => t.text),
        containsAll(['Neu in Areole', 'noch einer']));
  });

  test('Erkennung am Inhalt: .xmind unter falscher Endung bleibt XMind', () async {
    final path = copyFixture('xmindparser_v25.xmind', 'umbenannt.bin');
    final doc = await MapDocument.open(path);
    expect(service.formatOf(path)?.id, 'xmind');
    doc.insertSubtopic(text: 'neu', edit: false);
    await doc.save();
    expect(MapFormats.instance.detect(File(path).readAsBytesSync())?.id, 'xmind');
  });

  test('.mmap → „Speichern unter" .xmind', () async {
    final mmap = p.join(tmp.path, 'feld.mmap');
    File(p.join('test', 'fixtures', 'beispiele', 'feldtest.mmap')).copySync(mmap);
    final doc = await MapDocument.open(mmap);
    final target = p.join(tmp.path, 'feld.xmind');
    await doc.save(asPath: target);
    expect(doc.path, target);
    expect(service.formatOf(target)?.id, 'xmind');
    final back = const XmindFormat().read(File(target).readAsBytesSync());
    final changed = changedFeatures(doc.map, back);
    expect(changed, isEmpty,
        reason: '${[for (final f in changed) ...describeFeatureChanges(doc.map, back, f)]}');
    expect(back.media!.ids, isNotEmpty, reason: 'Bilder/Anhänge wandern mit');
  });

  test('Areole-Map ohne Vorlage als .xmind', () async {
    final doc = MapDocument(map: MindMap(root: Topic(id: 'r', text: 'Leer')), title: 'Leer');
    final target = p.join(tmp.path, 'leer.xmind');
    await doc.save(asPath: target);
    final back = const XmindFormat().read(File(target).readAsBytesSync());
    expect(back.root.text, 'Leer');
  });
}
