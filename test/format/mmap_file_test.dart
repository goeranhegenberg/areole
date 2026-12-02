// Speichern/Öffnen-Dienst im Temp-Ordner: Lock, Sicherungen, atomares Speichern.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_template_data.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'format_test_utils.dart';

void main() {
  late Directory tmp;
  late MmapFileConfig config;
  late String mapPath;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('areole_file_test_');
    config = MmapFileConfig(
      backupDir: Directory(p.join(tmp.path, 'support', 'backups')),
      userName: 'tester',
      maxBackups: 3,
    );
    mapPath = p.join(tmp.path, '2025_Winter_Schweden.mmap');
    if (packlistenDir.existsSync()) {
      File(mapPath)
          .writeAsBytesSync(fixtureBytes('2025_Winter_Schweden.mmap'));
    }
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('Lock-Pfad wie bei der Referenz', () {
    expect(p.basename(MmapFile.lockPathFor(p.join('x', '2024_Zeitz.mmap'))),
        r'~$2024_Zeitz.mmap.~$lock');
  });

  test('Fremder Lock wird erkannt (Beispiel-Lock)', () async {
    final sample = File(p.join('docs', 'sample_ref_lock.bin'));
    File(MmapFile.lockPathFor(mapPath)).writeAsBytesSync(sample.readAsBytesSync());
    final f = await MmapFile.open(mapPath, config: config);
    expect(f.lockedByOther, isTrue);
    expect(f.lockInfo!.userName, 'goeran');
    expect(f.lockInfo!.since, isNotNull);
    await f.close();
    // Fremder Lock bleibt liegen.
    expect(File(MmapFile.lockPathFor(mapPath)).existsSync(), isTrue);
  }, skip: packlistenSkip);

  test('eigener Lock im Referenz-Format, beim Schließen entfernt', () async {
    final f = await MmapFile.open(mapPath, config: config);
    expect(f.lockedByOther, isFalse);
    final lock = File(MmapFile.lockPathFor(mapPath));
    expect(lock.existsSync(), isTrue);
    final content = utf8.decode(lock.readAsBytesSync());
    expect(content, startsWith('<?xml version="1.0" encoding="UTF-8" standalone="no"?>\r\n<Lock '));
    expect(MmapLockInfo.parse(content)!.userName, 'tester');
    // Byte-gleich zum Format des Referenzprogramms (bis auf den Namen).
    final sample = utf8.decode(
        File(p.join('docs', 'sample_ref_lock.bin')).readAsBytesSync());
    expect(content.replaceAll('tester', 'goeran'), sample);
    await f.close();
    expect(lock.existsSync(), isFalse);
  }, skip: packlistenSkip);

  test('Speichern: Sicherung, atomar, Inhalt neu', () async {
    final f = await MmapFile.open(mapPath, config: config);
    final before = File(mapPath).readAsBytesSync();
    f.map.root.text = 'Winter Schweden 2025/26';
    await f.save(f.map);
    final backups = config.backupDir.listSync().whereType<File>().toList();
    expect(backups, hasLength(1));
    expect(backups.single.readAsBytesSync(), before);
    expect(p.basename(backups.single.path),
        matches(RegExp(
            r'^2025_Winter_Schweden\.\d{8}_\d{6}_\d{3}\.[0-9a-f]{8}\.mmap$')));
    final reread = MmapReader.read(File(mapPath).readAsBytesSync());
    expect(reread.root.text, 'Winter Schweden 2025/26');
    expect(f.map.metadata.modified, isNotNull);
    // Keine Temp-Reste im Ordner.
    expect(
        tmp.listSync().whereType<File>().map((e) => p.basename(e.path)).toList()
          ..sort(),
        ['2025_Winter_Schweden.mmap', r'~$2025_Winter_Schweden.mmap.~$lock']);
    expect(await f.changedOnDisk(), isFalse);
    await f.close();
  }, skip: packlistenSkip);

  test('höchstens maxBackups Sicherungen je Datei', () async {
    final f = await MmapFile.open(mapPath, config: config);
    for (var i = 0; i < 6; i++) {
      f.map.root.text = 'Stand $i';
      await f.save(f.map);
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(config.backupDir.listSync(), hasLength(3));
    await f.close();
  }, skip: packlistenSkip);

  test('Sicherungen gleichnamiger Dateien aus verschiedenen Ordnern '
      'verdrängen sich nicht', () async {
    final a = File(p.join(tmp.path, 'a', 'Liste.mmap'))..createSync(recursive: true);
    final b = File(p.join(tmp.path, 'b', 'Liste.mmap'))..createSync(recursive: true);
    a.writeAsStringSync('A');
    b.writeAsStringSync('B');
    final now = DateTime(2026, 11, 19, 12);
    for (var i = 0; i < 5; i++) {
      await MmapFile.backupFile(a, config, now.add(Duration(seconds: i)));
    }
    await MmapFile.backupFile(b, config, now);
    final names = config.backupDir
        .listSync()
        .map((e) => p.basename(e.path))
        .toList();
    expect(MmapFile.folderTag(a.path), isNot(MmapFile.folderTag(b.path)));
    // a: höchstens maxBackups (3), b: seine eine Sicherung bleibt.
    expect(names.where((n) => n.contains(MmapFile.folderTag(a.path))),
        hasLength(3));
    final bName = names.singleWhere(
        (n) => n.contains(MmapFile.folderTag(b.path)));
    expect(File(p.join(config.backupDir.path, bName)).readAsStringSync(), 'B');
  });

  test('Vorschau beim Speichern ersetzen', () async {
    final f = await MmapFile.open(mapPath, config: config);
    final png = base64.decode(mmapBlankPreviewPng);
    await f.save(f.map, previewPng: png);
    final pkg = MmapPackage.decode(File(mapPath).readAsBytesSync());
    expect(pkg.entry('Preview.png')!.bytes, png);
    // Nächstes Speichern ohne Vorschau behält die neue.
    await f.save(f.map);
    expect(MmapPackage.decode(File(mapPath).readAsBytesSync())
        .entry('Preview.png')!.bytes, png);
    await f.close();
  }, skip: packlistenSkip);

  test('Änderung von außen wird bemerkt', () async {
    final f = await MmapFile.open(mapPath, config: config);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    File(mapPath).writeAsBytesSync(fixtureBytes('2024_Schweden.mmap'));
    File(mapPath).setLastModifiedSync(DateTime.now().add(const Duration(seconds: 5)));
    expect(await f.changedOnDisk(), isTrue);
    await f.close();
  }, skip: packlistenSkip);

  test('neue Map anlegen und unter neuem Namen speichern', () async {
    final newPath = p.join(tmp.path, '2026_Neu.mmap');
    final map = MmapTemplate.newMap(rootText: 'Neue Reise');
    map.root.children.add(Topic(id: 'tmp', text: 'Zelt'));
    final f = await MmapFile.create(newPath, map, config: config);
    expect(File(MmapFile.lockPathFor(newPath)).existsSync(), isTrue);
    final otherPath = p.join(tmp.path, '2026_Kopie.mmap');
    await f.saveAs(otherPath, map);
    expect(File(MmapFile.lockPathFor(newPath)).existsSync(), isFalse);
    expect(File(MmapFile.lockPathFor(otherPath)).existsSync(), isTrue);
    final back = MmapReader.read(File(otherPath).readAsBytesSync());
    expect(back.root.children.single.text, 'Zelt');
    await f.close();
    expect(File(MmapFile.lockPathFor(otherPath)).existsSync(), isFalse);
  });

  test('neue Objekte bleiben über mehrere Speichervorgänge stabil', () async {
    final f = await MmapFile.open(mapPath, config: config);
    f.map.root.children.first.children.add(Topic(id: newMmapId(), text: 'Neu')
      ..properties = [CustomProperty(name: 'Gewicht', value: '2')]
      ..attachments = [
        Attachment(
          name: 'a.txt',
          binId: (f.map.package! as MmapPackage).addBin(Uint8List.fromList([65])),
        ),
      ]);
    await f.save(f.map);
    final first = documentXmlOf(File(mapPath).readAsBytesSync());
    await f.save(f.map);
    final second = documentXmlOf(File(mapPath).readAsBytesSync());
    final d = stableDiff(first, second);
    expect(d.removed, isEmpty, reason: d.added.join('\n'));
    expect(d.added, isEmpty);
    await f.close();
  }, skip: packlistenSkip);

  test('kaputte Datei ergibt verständliche FormatException', () async {
    final broken = p.join(tmp.path, 'kaputt.mmap');
    File(broken).writeAsStringSync('kein zip');
    await expectLater(MmapFile.open(broken, config: config),
        throwsA(isA<FormatException>()));
  });
}
