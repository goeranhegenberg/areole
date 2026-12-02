// Android-Datei-Anbindung (SAF) mit echten Packlisten-Kopien: öffnen aus einer
// content://-URI, abhaken, in dieselbe URI zurückspeichern (Sicherung im
// App-Speicher, kein Lock), „Öffnen mit"/Teilen, Änderung von außen.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/mobile/android_file_service.dart';
import 'package:areole/features/mobile/android_files.dart';
import 'package:areole/features/mobile/saf_path.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';
import 'fake_saf.dart';

const _fixture = '2025_Winter_Schweden.mmap';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late FakeSafProvider saf;
  late AndroidMapFileService service;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('areole_saf_');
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
    tmp.deleteSync(recursive: true);
  });

  group('SafPath', () {
    test('Name hängt an der URI, Titel und Endung stimmen', () {
      const uri =
          'content://com.android.providers.downloads.documents/document/msf%3A1000000123';
      final path = const SafPath(uri, '2025_Winter_Schweden.mmap').path;
      expect(SafPath.isSaf(path), isTrue);
      final back = SafPath.tryParse(path)!;
      expect(back.uri, uri);
      expect(back.name, '2025_Winter_Schweden.mmap');
      expect(MapFileHooks.isNative(path), isTrue);
      expect(
        MapDocument.blank()..path = path,
        isA<MapDocument>().having(
          (d) => d.title,
          'title',
          '2025_Winter_Schweden',
        ),
      );
      expect(back.location, 'Downloads');
    });

    test('Ort aus der Dokument-ID', () {
      expect(
        SafPath.locationOf(
          'content://com.android.externalstorage.documents/document/'
          'primary%3ADownload%2FPacklisten%2Fx.mmap',
        ),
        'Interner Speicher › Download › Packlisten',
      );
      expect(
        SafPath.locationOf(
          'content://com.google.android.apps.docs.storage/document/acc%3D1',
        ),
        'Google Drive',
      );
      // Rohe URI ohne angehängten Namen: Name aus der Dokument-ID.
      expect(
        SafPath.tryParse(
          'content://com.android.externalstorage.documents/document/'
          'primary%3ADownload%2F2024_Schweden.mmap',
        )!.name,
        '2024_Schweden.mmap',
      );
      expect(SafPath.isSaf(r'D:\Allgemein\x.mmap'), isFalse);
    });
  });

  test(
    'öffnen, abhaken, in dieselbe URI speichern, Sicherung, kein Lock',
    () async {
      final uri = saf.addFixture(_fixture);
      final original = saf.files[uri]!;
      final path = SafPath(uri, _fixture).path;

      final doc = await MapDocument.open(path);
      expect(doc.title, '2025_Winter_Schweden');
      expect(doc.path, path);
      final topic = doc.map.allTopics.firstWhere((t) => t.text == 'Löffel');
      expect(topic.task.percentage, 0);
      doc.toggleDone(topic.id);
      await doc.save();
      expect(doc.dirty, isFalse);
      expect(saf.writes, 1);

      // Zurück in derselben URI, TaskPercentage gesetzt.
      final again = MmapReader.read(saf.files[uri]!);
      expect(
        again.allTopics.firstWhere((t) => t.text == 'Löffel').task.percentage,
        100,
      );
      // Sicherung der vorigen Fassung im App-Speicher.
      final backups = Directory(p.join(tmp.path, 'backups')).listSync();
      expect(backups, hasLength(1));
      expect(File(backups.single.path).readAsBytesSync(), original);
      // Keine Lock-Datei irgendwo (SAF kann keine Geschwisterdateien anlegen).
      expect(
        tmp.listSync(recursive: true).where((e) => e.path.contains(r'~$')),
        isEmpty,
      );

      // Zweites Speichern: OIds stabil (Quellen übernommen).
      final bytes1 = saf.files[uri]!;
      await doc.save();
      final a = MmapReader.read(bytes1).allTopics.map((t) => t.id).toList();
      final b = MmapReader.read(saf.files[uri]!).allTopics
          .map((t) => t.id)
          .toList();
      expect(b, a);
    },
    skip: packlistenSkip,
  );

  test('Speichern unter legt per Dialog an und speichert dorthin', () async {
    final doc = MapDocument.blank(title: '2026_Neue Reise');
    doc.select(doc.map.root.id);
    doc.insertSubtopic();
    final target = await service.pickSavePath(doc, '2026_Neue Reise.mmap');
    expect(target, isNotNull);
    await doc.save(asPath: target);
    final saved = SafPath.tryParse(target)!;
    expect(saved.name, '2026_Neue Reise.mmap');
    expect(MmapReader.read(saf.files[saved.uri]!).root.text, 'Hauptthema');
    expect(doc.title, '2026_Neue Reise');
  });

  test(
    'Anbieter kürzt nicht: Speichern meldet Fehler, Sicherung bleibt',
    () async {
      final uri = saf.addFixture(_fixture);
      saf.noTruncate = true;
      final doc = await MapDocument.open(SafPath(uri, _fixture).path);
      // Kürzer machen: viele Zweige löschen.
      doc.mutate(
        'weg',
        () =>
            doc.map.root.children.removeRange(1, doc.map.root.children.length),
      );
      await expectLater(doc.save(), throwsA(isA<FileSystemException>()));
      expect(doc.dirty, isTrue);
      expect(Directory(p.join(tmp.path, 'backups')).listSync(), hasLength(1));
    },
    skip: packlistenSkip,
  );

  test('Änderung von außen über das Änderungsdatum', () async {
    final uri = saf.addFixture(_fixture);
    final path = SafPath(uri, _fixture).path;
    await MapDocument.open(path);
    expect(await service.checkDiskChanges(), isEmpty);
    saf.modified[uri] = DateTime(2026, 12, 24);
    expect(await service.checkDiskChanges(), [path]);
    expect(service.changedOutside(path), isTrue);
    await service.ignoreChange(path);
    expect(service.changedOutside(path), isFalse);
    expect(await service.checkDiskChanges(), isEmpty);
  }, skip: packlistenSkip);

  test('Rückfrage vor Strg+S: SAF über das Änderungsdatum, nie über File',
      () async {
    final uri = saf.add(
      'Neue Reise.mmap',
      MmapWriter.write(MmapTemplate.newMap(rootText: 'Reise')),
    );
    final path = SafPath(uri, 'Neue Reise.mmap').path;
    final doc = await MapDocument.open(path);
    // Unverändert: keine Rückfrage (und kein FileSystemException/Absturz
    // durch File(content://…)).
    expect(await service.changedSinceOpen(path), isFalse);
    // Von außen geändert: Rückfrage.
    saf.modified[uri] = DateTime(2026, 12, 24);
    expect(await service.changedSinceOpen(path), isTrue);
    // Ignoriert: keine Rückfrage mehr.
    await service.ignoreChange(path);
    expect(await service.changedSinceOpen(path), isFalse);
    // Nach dem Speichern gilt das neue Datum als bekannt.
    saf.modified[uri] = DateTime(2026, 12, 25);
    expect(await service.changedSinceOpen(path), isTrue);
    await doc.save();
    expect(await service.changedSinceOpen(path), isFalse);
    // Unbekannte bzw. nicht geöffnete URI: sauber false.
    expect(
      await service.changedSinceOpen(
        const SafPath('content://x/document/1', 'y.mmap').path,
      ),
      isFalse,
    );
  });

  group('Eingang („Öffnen mit"/Teilen)', () {
    test('beschreibbar → direkt die URI', () async {
      final uri = saf.addFixture(_fixture);
      final d = await AndroidFiles().describe(uri);
      expect(await service.resolve(d), SafPath(uri, _fixture).path);
    });

    test(
      'nur lesbar → Kopie im App-Speicher, gleicher Inhalt wiederverwendet',
      () async {
        final uri = saf.addFixture(_fixture, writable: false);
        final d = await AndroidFiles().describe(uri);
        String? copied;
        final path = await service.resolve(d, readOnlyCopy: (n) => copied = n);
        expect(copied, _fixture);
        expect(p.dirname(path), p.join(tmp.path, 'Eingang'));
        expect(File(path).readAsBytesSync(), saf.files[uri]);
        expect(await service.resolve(d), path);

        // Kopie lässt sich öffnen und speichern – ohne Lock.
        final doc = await MapDocument.open(path);
        doc.toggleDone(doc.map.root.children.first.id);
        await doc.save();
        expect(File(MmapFile.lockPathFor(path)).existsSync(), isFalse);
      },
    );

    test('ZIP ohne Endung wird .mmap, Fremdes wird abgelehnt', () {
      final bytes = File(p.join('test', 'fixtures', 'packlisten', _fixture))
          .readAsBytesSync();
      expect(
        AndroidMapFileService.fileNameFor(
          const SafDocument(uri: 'content://x/document/1', name: 'Packliste'),
          bytes,
        ),
        'Packliste.mmap',
      );
      expect(
        AndroidMapFileService.fileNameFor(
          const SafDocument(uri: 'content://x/document/1', name: 'IMG.jpg'),
          bytes,
        ),
        'IMG.mmap',
      );
      expect(
        () => AndroidMapFileService.fileNameFor(
          const SafDocument(uri: 'content://x/document/2', name: 'Foto.jpg'),
          Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(40, 0)]),
        ),
        throwsFormatException,
      );
      expect(
        () => AndroidMapFileService.fileNameFor(
          const SafDocument(uri: 'content://x/document/3', name: 'kaputt.mmap'),
          Uint8List.fromList(List.filled(40, 1)),
        ),
        throwsFormatException,
      );
    });
  }, skip: packlistenSkip);

  test('Zugriff entzogen: verständliche Meldung', () async {
    const path =
        'content://com.android.externalstorage.documents/document/weg#/2024_Weg.mmap';
    await expectLater(
      MapDocument.open(path),
      throwsA(
        isA<FileSystemException>().having(
          (e) => e.message,
          'message',
          contains('„Öffnen …"'),
        ),
      ),
    );
  });
}
