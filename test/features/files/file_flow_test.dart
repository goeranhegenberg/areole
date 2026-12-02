// Datei-Abläufe der App mit echten Fixture-Kopien im Temp-Ordner:
// öffnen → bearbeiten → speichern → schließen → neu öffnen, Vorschau,
// Banner bei fremdem Lock, Änderung von außen, Import, Kommandozeile.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/features/files/window_bridge.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/formats.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../format/format_test_utils.dart';
import '../../support/test_fonts.dart';

const _fixture = '2025_Winter_Schweden.mmap';

void main() {
  late Directory tmp;
  late String mapPath;
  late MapFileService service;

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_flow_');
    mapPath = p.join(tmp.path, _fixture);
    // Ohne private Packlisten laufen nur die Tests ohne diese Datei.
    if (packlistenDir.existsSync()) {
      File(p.join(packlistenDir.path, _fixture)).copySync(mapPath);
    }
    service = MapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'tester',
      ),
    );
  });

  tearDown(() {
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    tmp.deleteSync(recursive: true);
  });

  (Workspace, FilesFeature) setupWorkspace() {
    final ws = createWorkspace();
    final f = registerFilesFeature(
      ws,
      service: service,
      lifecycle: false,
      quickFolders: false,
    );
    return (ws, f);
  }

  testWidgets('öffnen, umbenennen, abhaken, speichern, neu laden', (
    tester,
  ) async {
    final (ws, _) = setupWorkspace();
    await tester.runAsync(() async {
      final tab = (await ws.openPath(mapPath))!;
      final doc = tab.document;
      expect(doc.path, mapPath);
      expect(File(MmapFile.lockPathFor(mapPath)).existsSync(), isTrue);

      final topic = doc.map.allTopics.firstWhere((t) => t.text == 'Löffel');
      doc.setText(topic.id, 'Löffel (Holz)');
      doc.toggleDone(topic.id);
      expect(doc.dirty, isTrue);
      await doc.save();
      expect(doc.dirty, isFalse);

      // Vorschau ist ein echtes Bild in der Größe wie bei der Referenz.
      final pkg = MmapPackage.decode(await File(mapPath).readAsBytes());
      final png = pkg.entry('Preview.png')!.bytes!;
      final d = ByteData.sublistView(png);
      expect(png.sublist(1, 4), 'PNG'.codeUnits);
      final (w, h) = (d.getUint32(16), d.getUint32(20));
      expect(w, inInclusiveRange(16, 320));
      expect(h, inInclusiveRange(16, 220));
      File('build/shots/file_flow_preview.png')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png);

      ws.closeTab(ws.tabs.indexOf(tab));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(File(MmapFile.lockPathFor(mapPath)).existsSync(), isFalse);

      final again = MmapReader.read(await File(mapPath).readAsBytes());
      final t = again.allTopics.firstWhere((t) => t.text == 'Löffel (Holz)');
      expect(t.task.percentage, anyOf(0, 100));
      expect(t.task.percentage, topic.task.percentage);
    });
  }, skip: packlistenSkip != null);

  testWidgets('Datei ist schon offen → Tab wird nur aktiviert', (tester) async {
    final (ws, _) = setupWorkspace();
    await tester.runAsync(() async {
      await ws.openPath(mapPath);
      ws.newMap();
      await ws.openPath(mapPath);
      expect(ws.tabs.length, 2);
      expect(ws.current!.document.path, mapPath);
      await service.closeAll();
    });
  }, skip: packlistenSkip != null);

  testWidgets('Fremder Lock zeigt dezenten Hinweis, blockiert nicht', (
    tester,
  ) async {
    File(MmapFile.lockPathFor(mapPath)).writeAsBytesSync(
      File(p.join('docs', 'sample_ref_lock.bin')).readAsBytesSync(),
    );
    final (ws, _) = setupWorkspace();
    ws.themeMode = ThemeMode.light;
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => ws.openPath(mapPath));
    await tester.pumpWidget(AreoleApp(workspace: ws));
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      find.textContaining('evtl. in einem anderen Programm geöffnet (Benutzer goeran)'),
      findsOneWidget,
    );
    // Bearbeiten und Speichern gehen trotzdem.
    final doc = ws.current!.document;
    doc.setText(doc.map.root.id, 'Winter Schweden neu');
    await tester.runAsync(doc.save);
    expect(doc.dirty, isFalse);
    // Fremder Lock bleibt liegen.
    expect(File(MmapFile.lockPathFor(mapPath)).existsSync(), isTrue);
    await tester.tap(find.text('Ausblenden'));
    await tester.pump();
    expect(
      find.textContaining('in einem anderen Programm geöffnet'),
      findsNothing,
    );
    await tester.runAsync(service.closeAll);
  }, skip: packlistenSkip != null);

  testWidgets('Änderung von außen → Banner, Neu laden übernimmt sie', (
    tester,
  ) async {
    final (ws, files) = setupWorkspace();
    ws.themeMode = ThemeMode.light;
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => ws.openPath(mapPath));
    await tester.pumpWidget(AreoleApp(workspace: ws));
    await tester.pump(const Duration(milliseconds: 50));

    // Jemand (z. B. die Referenz) speichert die Datei mit anderem Hauptthema.
    await tester.runAsync(() async {
      final other = MapDocument(
        map: MmapReader.read(await File(mapPath).readAsBytes()),
      );
      other.map.root.text = 'Von außen geändert';
      final writer = MapFileService(
        config: MmapFileConfig(
          backupDir: Directory(p.join(tmp.path, 'b2')),
          userName: 'fremd',
          writeLock: false,
        ),
        preview: (_) async => null,
      );
      final outside = p.join(tmp.path, 'outside.mmap');
      await writer.save(other, outside);
      await writer.closeAll();
      await File(outside).copy(mapPath);
      await File(mapPath)
          .setLastModified(DateTime.now().add(const Duration(seconds: 5)));
      final changed = await service.checkDiskChanges();
      expect(changed, [mapPath]);
    });
    await tester.pump();
    expect(
      find.textContaining('außerhalb von Areole geändert'),
      findsOneWidget,
    );
    await tester.runAsync(() => files.reload(ws.current!));
    await tester.pump();
    expect(ws.current!.document.map.root.text, 'Von außen geändert');
    expect(find.textContaining('außerhalb von Areole geändert'), findsNothing);
    await tester.runAsync(service.closeAll);
  }, skip: packlistenSkip != null);

  testWidgets('Speichern unter verschiebt den Lock', (tester) async {
    final (ws, _) = setupWorkspace();
    await tester.runAsync(() async {
      final doc = (await ws.openPath(mapPath))!.document;
      final target = p.join(tmp.path, '2026_Neue Reise.mmap');
      await doc.save(asPath: target);
      expect(doc.path, target);
      expect(File(MmapFile.lockPathFor(mapPath)).existsSync(), isFalse);
      expect(File(MmapFile.lockPathFor(target)).existsSync(), isTrue);
      expect(service.fileFor(target), isNotNull);
      expect(service.fileFor(mapPath), isNull);
      await service.closeAll();
      expect(File(MmapFile.lockPathFor(target)).existsSync(), isFalse);
    });
  }, skip: packlistenSkip != null);

  testWidgets('OPML öffnet als Datei; Speichern unter .mmap legt .mmap an', (
    tester,
  ) async {
    final (ws, _) = setupWorkspace();
    await tester.runAsync(() async {
      final opml = p.join(tmp.path, 'liste.opml');
      await File(opml).writeAsString(
        '<?xml version="1.0"?><opml version="2.0"><head><title>Liste</title>'
        '</head><body><outline text="Zelt"/><outline text="Isomatte"/></body></opml>',
      );
      final doc = (await ws.openPath(opml))!.document;
      expect(doc.path, opml, reason: 'Strg+S schreibt ins Originalformat');
      expect(doc.dirty, isFalse);
      expect(doc.title, 'liste');
      doc.insertSubtopic(text: 'Kocher', edit: false);
      await doc.save();
      expect(File(opml).readAsStringSync(), contains('text="Kocher"'));
      final target = p.join(tmp.path, 'liste.mmap');
      await doc.save(asPath: target);
      final back = MmapReader.read(await File(target).readAsBytes());
      expect(
        back.allTopics.map((t) => t.text),
        containsAll(['Zelt', 'Isomatte']),
      );
      await service.closeAll();
    });
  });

  testWidgets('Kommandozeile öffnet Dateien, Schalter werden übergangen', (
    tester,
  ) async {
    final (ws, files) = setupWorkspace();
    await tester.runAsync(() async {
      await files.openPaths([
        '--verbose',
        mapPath,
        p.join(tmp.path, 'fehlt.mmap'),
      ]);
      expect(ws.tabs.length, 1);
      expect(ws.current!.document.path, mapPath);
      await service.closeAll();
    });
  }, skip: packlistenSkip != null);

  test('Öffnen-Dialog bietet alle lesbaren Formate an (.mmap, OPML, Markdown, Text)', () {
    expect(kOpenExtensions, containsAll(MapFileFormat.importExtensions));
    expect(kOpenExtensions, contains('mmat'));
  });

  test('Fenstertitel', () {
    expect(windowTitleFor(null), 'Areole');
    expect(
      windowTitleFor('2025_Winter_Schweden'),
      '2025_Winter_Schweden – Areole',
    );
    expect(windowTitleFor('Liste', dirty: true), 'Liste* – Areole');
  });
}
