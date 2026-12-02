// Web-Datei-Schicht ohne Browser: Bytes statt Pfade (BrowserFiles), Öffnen
// aus der Dateiauswahl, Speichern = Download, Import, Drag & Drop, Liste
// „Zuletzt geöffnet" und die im Browser fehlenden Befehle. Läuft auf der VM –
// geprüft wird die Logik, die die Web-App unter /app/ nutzt.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/features/shell/status_bar.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/web/web_feature.dart';
import 'package:areole/features/web/web_file_service.dart';
import 'package:areole/format/browser_files.dart';
import 'package:areole/format/formats.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';

const _fixture = 'test/fixtures/packlisten/2025_Winter_Schweden.mmap';

class _Downloads {
  final List<(String, Uint8List, String)> items = [];
  Future<void> call(String name, Uint8List bytes, String mime) async =>
      items.add((name, bytes, mime));
}

/// Ein Thema mit [text] irgendwo in der Map?
bool _hasTopic(MindMap map, String text) =>
    map.allTopics.any((t) => t.text == text);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BrowserFiles files;
  late _Downloads downloads;
  late WebMapFileService service;
  (String, Uint8List)? nextPick;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    files = BrowserFiles();
    downloads = _Downloads();
    nextPick = null;
    service = WebMapFileService(
      files: files,
      download: downloads.call,
      pick: (_) async => nextPick,
      preview: (_) async => null,
    )..install();
  });

  tearDown(() {
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    MapFileHooks.onPickOpenPath = null;
    MapFileHooks.openExtensions = const ['mmap'];
    RecentFiles.isAvailable = null;
    RecentFiles.describeLocation = null;
    StatusBar.describePath = null;
  });

  group('BrowserFiles', () {
    test('Schein-Pfad trägt den Namen, Titel und Endung stimmen', () {
      final path = files.add('2026_Beispiel.mmap', Uint8List.fromList([1]));
      expect(path, startsWith(BrowserFiles.scheme));
      expect(BrowserFiles.isBrowserPath(path), isTrue);
      expect(BrowserFiles.nameOf(path), '2026_Beispiel.mmap');
      expect(MapFileHooks.isNative(path), isTrue);
      expect((MapDocument.blank()..path = path).title, '2026_Beispiel');
      // `://` lässt ordnerbasierte Funktionen den Pfad überspringen.
      expect(path.contains('://'), isTrue);
    });

    test('gleicher Name zweimal = zwei Pfade', () {
      final a = files.add('x.mmap', Uint8List(1));
      final b = files.add('x.mmap', Uint8List(2));
      expect(a, isNot(b));
      expect(files.read(b).length, 2);
    });

    test('Namen werden bereinigt, fehlende Datei meldet sich verständlich', () {
      expect(
        BrowserFiles.cleanName(r'C:\fake\pfad\Reise:2026?.mmap'),
        'Reise_2026_.mmap',
      );
      expect(BrowserFiles.cleanName('  '), 'Map.mmap');
      final path = files.newPath('weg.mmap');
      expect(
        () => files.read(path),
        throwsA(
          isA<BrowserFileMissing>().having(
            (e) => e.toString(),
            'Meldung',
            allOf(contains('weg.mmap'), contains('Öffnen')),
          ),
        ),
      );
      expect(
        () => files.write('/tmp/x.mmap', Uint8List(1)),
        throwsArgumentError,
      );
    });

    test('MIME-Typen für Downloads', () {
      expect(mimeTypeForName('a.mmap'), 'application/octet-stream');
      expect(mimeTypeForName('a.PDF'), 'application/pdf');
      expect(mimeTypeForName('a.opml'), 'text/x-opml');
      expect(mimeTypeForName('a.docx'), contains('wordprocessingml'));
      expect(mimeTypeForName('ohne'), 'application/octet-stream');
    });
  });

  group('WebMapFileService', () {
    test(
      'Öffnen über die Dateiauswahl liefert einen browser://-Pfad',
      () async {
        final bytes = File(_fixture).readAsBytesSync();
        nextPick = ('2025_Winter_Schweden.mmap', bytes);
        final path = await MapFileHooks.onPickOpenPath!();
        expect(BrowserFiles.isBrowserPath(path), isTrue);
        final doc = await MapDocument.open(path!);
        expect(doc.path, path);
        expect(doc.title, '2025_Winter_Schweden');
        expect(
          doc.map.allTopics.length,
          MmapReader.read(bytes).allTopics.length,
        );
        expect(doc.dirty, isFalse);
      },
      skip: packlistenSkip,
    );

    test('Abbruch der Auswahl öffnet nichts', () async {
      nextPick = null;
      expect(await MapFileHooks.onPickOpenPath!(), isNull);
    });

    test(
      'Speichern = Download; unverändert bleibt das Dokument gleich',
      () async {
        final original = File(_fixture).readAsBytesSync();
        final path = files.add('2025_Winter_Schweden.mmap', original);
        final doc = await MapDocument.open(path);
        final root = doc.map.root;
        final parent = doc.map.root.children.first;
        doc.insertSubtopic(
          parentId: parent.id,
          text: 'Stirnlampe',
          edit: false,
        );
        expect(doc.dirty, isTrue);

        await doc.save();
        expect(doc.dirty, isFalse);
        expect(doc.path, path);
        expect(downloads.items, hasLength(1));
        final (name, bytes, mime) = downloads.items.single;
        expect(name, '2025_Winter_Schweden.mmap');
        expect(mime, 'application/octet-stream');
        // Download = Inhalt im Speicher = gültige .mmap mit dem neuen Zweig.
        expect(files.read(path), bytes);
        final back = MmapReader.read(bytes);
        expect(_hasTopic(back, 'Stirnlampe'), isTrue);
        expect(back.root.text, root.text);

        // Noch einmal speichern ohne Änderung: neue Zweige behalten ihre IDs.
        await doc.save();
        final again = MmapReader.read(downloads.items.last.$2);
        final id1 = back.allTopics.firstWhere((t) => t.text == 'Stirnlampe').id;
        final id2 = again.allTopics
            .firstWhere((t) => t.text == 'Stirnlampe')
            .id;
        expect(id2, id1);
      },
      skip: packlistenSkip,
    );

    test(
      'Neue Map: „Speichern unter" fragt nicht, Name vom Titel, Format .areole',
      () async {
        final doc = MapDocument(
          map: MmapTemplate.newMap(rootText: 'Ideen'),
          title: 'Ideen',
        );
        final target = await MapFileHooks.onPickSavePath!(doc, 'Ideen');
        expect(target, isNotNull);
        expect(BrowserFiles.nameOf(target!), 'Ideen.areole');
        await doc.save(asPath: target);
        expect(doc.path, target);
        expect(doc.title, 'Ideen');
        expect(downloads.items.single.$1, 'Ideen.areole');
        expect(
          MapFormats.instance.detect(downloads.items.single.$2)?.id,
          'areole',
        );
        expect(
          MapFormats.instance.native.read(downloads.items.single.$2).root.text,
          'Ideen',
        );
        // Ausdrücklich .mmap gewählt: bleibt .mmap.
        final mmap = await MapFileHooks.onPickSavePath!(doc, 'Ideen.mmap');
        expect(BrowserFiles.nameOf(mmap!), 'Ideen.mmap');
      },
    );

    test('Beispiel-Map lässt sich speichern und wieder öffnen', () async {
      final doc = MapDocument(
        map: SampleMaps.winterSweden(),
        title: 'Winter Schweden',
      );
      final target = await MapFileHooks.onPickSavePath!(
        doc,
        'Winter Schweden.mmap',
      );
      await doc.save(asPath: target);
      final reopened = await MapDocument.open(target!);
      expect(reopened.map.allTopics.length, doc.map.allTopics.length);
    });

    test(
      'OPML/Markdown öffnen als Datei und speichern in ihr Format zurück',
      () async {
        final map = MmapTemplate.newMap(rootText: 'Packliste');
        final opml = exportBytes(map, MapFileFormat.opml);
        final path = files.add('liste.opml', opml);
        final doc = await MapDocument.open(path);
        expect(doc.path, path, reason: 'Strg+S schreibt ins Originalformat');
        expect(doc.title, 'liste');
        expect(doc.map.root.text, 'Packliste');
        doc.insertSubtopic(text: 'Zelt', edit: false);
        await doc.save();
        final (name, bytes, mime) = downloads.items.single;
        expect(name, 'liste.opml');
        expect(mime, 'text/x-opml');
        expect(String.fromCharCodes(bytes), contains('text="Zelt"'));

        final md = files.add(
          'notizen.md',
          Uint8List.fromList('# Urlaub\n\n- Zelt\n- Kocher\n'.codeUnits),
        );
        final mdDoc = await MapDocument.open(md);
        expect(mdDoc.map.root.text, 'Urlaub');
        expect(mdDoc.map.root.children.map((t) => t.text), ['Zelt', 'Kocher']);
      },
    );

    test(
      'Fremde Dateien und fehlende Bytes werden verständlich abgelehnt',
      () async {
        final bild = files.add('foto.jpg', Uint8List(4));
        await expectLater(
          MapDocument.open(bild),
          throwsA(isA<UnsupportedFormatException>()),
        );
        await expectLater(
          MapDocument.open('C:/Daten/x.mmap'),
          throwsA(isA<UnsupportedError>()),
        );
        await expectLater(
          MapDocument.open(files.newPath('weg.mmap')),
          throwsA(isA<BrowserFileMissing>()),
        );
      },
    );

    test('Export in andere Formate lädt dieses Format herunter', () async {
      final doc = MapDocument(
        map: SampleMaps.winterSweden(),
        title: 'Winter Schweden',
      );
      await service.save(doc, files.newPath('Winter Schweden.opml'));
      final (name, bytes, mime) = downloads.items.single;
      expect(name, 'Winter Schweden.opml');
      expect(mime, 'text/x-opml');
      expect(String.fromCharCodes(bytes), contains('<opml'));
    });

    test('Keine Locks, keine Änderungen von außen', () async {
      final path = files.add(
        'a.mmap',
        MmapWriter.write(MmapTemplate.newMap(rootText: 'A')),
      );
      final doc = await MapDocument.open(path);
      expect(service.lockNotice(path), isNull);
      expect(await service.checkDiskChanges(), isEmpty);
      expect(service.changedOutside(path), isFalse);
      // Rückfrage vor Strg+S: sauber false, ohne dart:io-Zugriff.
      expect(await service.changedSinceOpen(path), isFalse);
      expect(await MapFileService(preview: (_) async => null)
          .changedSinceOpen(path), isFalse,
          reason: 'auch die Basis fasst Schein-Pfade nicht an');
      await service.close(doc);
      // Bytes bleiben für „Zuletzt geöffnet" in derselben Sitzung.
      expect(files.contains(path), isTrue);
    });
  });

  group('Web-Feature in der Shell', () {
    test('Drag & Drop öffnet Maps als Tabs, Fremdes wird gemeldet', () async {
      final ws = createWorkspace();
      registerFilesFeature(ws, service: service, lifecycle: false);
      final web = registerWebFeature(ws, service, browser: false);
      final rejected = await web.openDropped([
        (name: 'urlaub.mmap', bytes: File(_fixture).readAsBytesSync()),
        (name: 'foto.png', bytes: Uint8List(3)),
      ]);
      expect(ws.tabs, hasLength(1));
      expect(BrowserFiles.isBrowserPath(ws.current!.document.path), isTrue);
      expect(ws.current!.document.title, 'urlaub');
      expect(rejected, ['foto.png']);
      expect(web.hasUnsaved, isFalse);
      ws.current!.document.insertSubtopic(text: 'Neu', edit: false);
      expect(web.hasUnsaved, isTrue);
    }, skip: packlistenSkip);

    test('Befehle mit Ordnerzugriff fehlen, „Zuletzt geöffnet" nur aus der '
        'Sitzung', () async {
      final ws = createWorkspace();
      for (final id in kWebUnsupportedCommands) {
        expect(ws.commands[id], isNotNull, reason: id);
      }
      registerFilesFeature(ws, service: service, lifecycle: false);
      registerWebFeature(ws, service, browser: false);
      for (final id in kWebUnsupportedCommands) {
        expect(ws.commands[id], isNull, reason: id);
      }
      expect(MapFileHooks.openExtensions, containsAll(['mmap', 'opml', 'md']));
      expect(
        ws.quickFolders.where((f) => f.path == kPacklistenDir),
        hasLength(Directory(kPacklistenDir).existsSync() ? 1 : 0),
        reason: 'Packlisten-Kachel nur auf dem Desktop (VM hier)',
      );

      final live = files.add(
        'heute.mmap',
        MmapWriter.write(MmapTemplate.newMap(rootText: 'Heute')),
      );
      await ws.recent.add('browser://99/gestern.mmap');
      await ws.recent.add(live);
      expect(ws.recent.paths, [live]);
      expect(RecentFiles.describeLocation!(live), 'Im Browser geladen');
      expect(StatusBar.describePath!(live), startsWith('heute.mmap'));
    });
  });
}
