// Android (SAF) mit mehreren Formaten: .areole öffnen und in dieselbe URI
// zurückspeichern, OPML bleibt OPML, Erkennung am Inhalt bei Dateien ohne
// passende Endung, „Speichern unter" einer neuen Map als .areole.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/mobile/android_file_service.dart';
import 'package:areole/features/mobile/android_files.dart';
import 'package:areole/features/mobile/saf_path.dart';
import 'package:areole/format/formats.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'fake_saf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late FakeSafProvider saf;
  late AndroidMapFileService service;
  final areole = MapFormats.instance.native;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('areole_saf_formats_');
    saf = FakeSafProvider();
    service = AndroidMapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'Areole',
        writeLock: false,
      ),
      preview: (_) async => null,
      inboxDir: () async => Directory(p.join(tmp.path, 'Eingang')),
    )..install();
  });

  tearDown(() {
    saf.dispose();
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    MapFileHooks.saveInPlace = null;
    MapFileHooks.defaultSaveExtension = null;
    tmp.deleteSync(recursive: true);
  });

  test('.areole öffnen, ändern, in dieselbe URI zurück (mit Sicherung)', () async {
    final uri = saf.add('Ideen.areole',
        areole.write(MmapTemplate.newMap(rootText: 'Ideen')));
    final path = SafPath(uri, 'Ideen.areole').path;
    final doc = await MapDocument.open(path);
    expect(doc.path, path);
    expect(doc.fileName, 'Ideen.areole');
    expect(service.formatOf(path)?.id, 'areole');
    doc.insertSubtopic(text: 'Zelt', edit: false);
    await doc.save();
    final back = areole.read(saf.files[uri]!);
    expect(back.root.children.single.text, 'Zelt');
    expect(Directory(p.join(tmp.path, 'backups')).listSync().single.path,
        endsWith('.areole'));
  });

  test('OPML bleibt OPML (Strg+S ins Originalformat)', () async {
    final uri = saf.add('liste.opml', Uint8List.fromList(utf8.encode(
        '<?xml version="1.0"?><opml version="2.0"><body><outline text="Reise"/></body></opml>')));
    final path = SafPath(uri, 'liste.opml').path;
    final doc = await MapDocument.open(path);
    expect(doc.path, path);
    doc.insertSubtopic(text: 'Zelt', edit: false);
    await doc.save();
    expect(utf8.decode(saf.files[uri]!), contains('text="Zelt"'));
  });

  test('neue Map: „Speichern unter" schlägt .areole vor', () async {
    final doc = MapDocument(map: MmapTemplate.newMap(rootText: 'Plan'), title: 'Plan');
    final target = await MapFileHooks.onPickSavePath!(doc, 'Plan');
    expect(SafPath.tryParse(target)!.name, 'Plan.areole');
    await doc.save(asPath: target);
    final uri = SafPath.tryParse(target)!.uri;
    expect(MapFormats.instance.detect(saf.files[uri]!)?.id, 'areole');
    expect(MapFileHooks.isNative(target!), isTrue);
  });

  test('Eingang: Format am Inhalt, passende Endung', () {
    final bytes = areole.write(MmapTemplate.newMap(rootText: 'Geteilt'));
    expect(
      AndroidMapFileService.fileNameFor(
          const SafDocument(uri: 'content://x/document/1', name: 'Anhang'), bytes),
      'Anhang.areole',
    );
    expect(
      AndroidMapFileService.fileNameFor(
          const SafDocument(uri: 'content://x/document/2', name: 'Anhang.bin'), bytes),
      'Anhang.areole',
    );
    expect(
      AndroidMapFileService.fileNameFor(
          const SafDocument(uri: 'content://x/document/3', name: 'Reise.areole'), bytes),
      'Reise.areole',
    );
  });
}
