// Datei-Abläufe mit mehreren Formaten: .areole als Standard für neue Maps,
// Erkennung am Inhalt, Strg+S ins Originalformat mit Sicherung, Verlust- und
// Format-Dialog, Wechsel von .mmap nach .areole (Lock frei), Plätze noch
// nicht umgesetzter Formate, Format im Tab.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/features/shell/core_commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/codec/planned_format.dart';
import 'package:areole/format/formats.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_fonts.dart';

void main() {
  late Directory tmp;
  late MapFileService service;

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_formats_');
    service = MapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'tester',
      ),
      preview: (_) async => null,
    );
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

  /// Desktop-Fenster wie in den anderen Shell-Tests.
  void desktop(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  (Workspace, FilesFeature) setupWorkspace() {
    final ws = createWorkspace();
    final f = registerFilesFeature(ws,
        service: service, lifecycle: false, quickFolders: false);
    return (ws, f);
  }

  String inTmp(String name) => p.join(tmp.path, name);

  group('Dienst', () {
    test('neue Map → .areole, öffnen, ändern, Strg+S mit Sicherung', () async {
      service.install();
      final doc = MapDocument(map: MmapTemplate.newMap(rootText: 'Ideen'), title: 'Ideen');
      expect(service.defaultSaveExtension(doc), 'areole');
      final path = inTmp('Ideen.areole');
      await doc.save(asPath: path);
      final bytes = File(path).readAsBytesSync();
      expect(MapFormats.instance.detect(bytes)?.id, 'areole');

      final again = await MapDocument.open(path);
      expect(again.path, path);
      expect(MapFileHooks.isNative(path), isTrue);
      expect(again.fileName, 'Ideen.areole');
      again.insertSubtopic(text: 'Zweig & Ä', edit: false);
      await again.save();
      final back = MapFormats.instance.native.read(File(path).readAsBytesSync());
      expect(back.root.children.map((t) => t.text), contains('Zweig & Ä'));
      final backups = Directory(inTmp('backups')).listSync();
      expect(backups.map((f) => p.basename(f.path)),
          everyElement(allOf(startsWith('Ideen.'), endsWith('.areole'))));
      expect(backups, isNotEmpty);
    });

    test('Erkennung am Inhalt: .areole unter .mmap-Namen bleibt .areole', () async {
      service.install();
      final map = MmapTemplate.newMap(rootText: 'Getarnt');
      final path = inTmp('getarnt.mmap');
      File(path).writeAsBytesSync(MapFormats.instance.native.write(map));
      final doc = await MapDocument.open(path);
      expect(service.formatOf(path)?.id, 'areole');
      doc.insertSubtopic(text: 'neu', edit: false);
      await doc.save();
      expect(MapFormats.instance.detect(File(path).readAsBytesSync())?.id, 'areole',
          reason: 'Strg+S behält das erkannte Format');
      expect(File(MmapFile.lockPathFor(path)).existsSync(), isFalse,
          reason: 'Sperrdateien nur für echte .mmap');
    });

    test('OPML: Strg+S schreibt OPML zurück, Verluste werden genannt', () async {
      service.install();
      final path = inTmp('liste.opml');
      File(path).writeAsStringSync(
          '<?xml version="1.0"?><opml version="2.0"><body><outline text="Reise">'
          '<outline text="Zelt"/></outline></body></opml>');
      final doc = await MapDocument.open(path);
      expect(doc.path, path);
      expect(service.lossesFor(doc, path), isEmpty);
      final zelt = doc.map.root.children.single;
      doc.mutate('Termin', () {
        zelt.task.dueDate = DateTime(2027, 5, 1);
        zelt.callouts.add(Topic(id: 'c1', text: 'Hinweis'));
      });
      expect(describeLosses(service.lossesFor(doc, path)),
          allOf(contains('1 Termin'), contains('1 Anmerkung')));
      await doc.save();
      expect(File(path).readAsStringSync(), contains('<opml'));
    });

    test('.mmap → „Speichern unter" .areole: Lock frei, Format gemerkt', () async {
      service.install();
      final mmap = inTmp('feld.mmap');
      File(p.join('test', 'fixtures', 'beispiele', 'feldtest.mmap')).copySync(mmap);
      final doc = await MapDocument.open(mmap);
      expect(File(MmapFile.lockPathFor(mmap)).existsSync(), isTrue);
      final target = inTmp('feld.areole');
      await doc.save(asPath: target);
      expect(doc.path, target);
      expect(File(MmapFile.lockPathFor(mmap)).existsSync(), isFalse);
      expect(service.formatOf(target)?.id, 'areole');
      final back = MapFormats.instance.native.read(File(target).readAsBytesSync());
      expect(back.media!.ids, hasLength(2), reason: 'Bilder/Anhänge wandern mit');
    });

    test('Platz eines noch nicht umgesetzten Formats: klare Meldung', () async {
      // Eigenes Test-Format statt eines echten Platzes – die echten Plätze
      // werden nach und nach durch fertige Formate ersetzt.
      MapFormats.debugInstance =
          MapFormats([...MapFormats.instance.all, const _PlannedTestFormat()]);
      addTearDown(() => MapFormats.debugInstance = null);
      service.install();
      final path = inTmp('fremd.testplan');
      File(path).writeAsBytesSync('Testplan'.codeUnits);
      await expectLater(
          MapDocument.open(path),
          throwsA(isA<UnsupportedFormatException>().having((e) => e.message,
              'message', allOf(contains('Testformat'), contains('noch nicht')))));
      expect(MapFileHooks.openExtensions, isNot(contains('testplan')));
    });

    test('Öffnen-Dialog bietet alle lesbaren Endungen an', () {
      service.install();
      expect(MapFileHooks.openExtensions,
          containsAll(['areole', 'mmap', 'mmat', 'opml', 'md', 'txt']));
    });
  });

  group('Dialoge', () {
    testWidgets('Verlust-Dialog: Abbrechen, Trotzdem, nicht mehr fragen', (tester) async {
      desktop(tester);
      final (ws, files) = setupWorkspace();
      await tester.pumpWidget(AreoleApp(workspace: ws));
      final path = inTmp('liste.txt');
      final doc = MapDocument(map: MindMap(root: Topic(id: 'r', text: 'Liste')))
        ..path = path;
      doc.map.root.children.add(Topic(id: 'a', text: 'Zelt')..notesXhtml =
          '<html xmlns="http://www.w3.org/1999/xhtml"><p>Notiz</p></html>');
      final context = ws.navigatorKey.currentContext!;

      var answer = files.confirmSave(context, doc, path);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('loss-dialog')), findsOneWidget);
      expect(find.text('1 Notiz'), findsOneWidget);
      await tester.tap(find.byKey(const Key('loss-cancel')));
      await tester.pumpAndSettle();
      expect(await answer, SaveConfirmation.cancel);

      answer = files.confirmSave(context, doc, path);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('loss-mute')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('loss-save')));
      await tester.pumpAndSettle();
      expect(await answer, SaveConfirmation.save);

      // Für diese Datei nicht mehr fragen.
      expect(await files.confirmSave(context, doc, path), SaveConfirmation.save);
      expect(find.byKey(const Key('loss-dialog')), findsNothing);
      expect(files.autoSaveAllowed(doc), isTrue);
      // Eine andere Datei fragt weiter; automatisch speichern ist dort aus.
      final other = MapDocument(map: doc.map)..path = inTmp('andere.txt');
      expect(files.autoSaveAllowed(other), isFalse);
    });

    testWidgets('Format-Dialog listet schreibbare Formate mit Verlusten', (tester) async {
      desktop(tester);
      final (ws, files) = setupWorkspace();
      await tester.pumpWidget(AreoleApp(workspace: ws));
      final doc = MapDocument(map: MmapTemplate.newMap(rootText: 'Plan'), title: 'Plan');
      doc.map.root.children.add(Topic(id: 'a', text: 'A')..task.dueDate = DateTime(2027));
      final chosen = files.pickSaveFormat(ws.navigatorKey.currentContext!, doc);
      await tester.pumpAndSettle();
      for (final id in ['areole', 'mmap', 'opml', 'markdown', 'text']) {
        expect(find.byKey(Key('save-format-$id')), findsOneWidget, reason: id);
      }
      // Je Format prüfen (nicht zählen): weitere Formate können für diese
      // Map ebenfalls verlustfrei sein.
      for (final id in ['areole', 'mmap']) {
        expect(
          find.descendant(
            of: find.byKey(Key('save-format-$id')),
            matching: find.text('Verlustfrei – alles bleibt erhalten'),
          ),
          findsOneWidget,
          reason: id,
        );
      }
      expect(
        find.descendant(
          of: find.byKey(const Key('save-format-opml')),
          matching: find.textContaining('Verliert: 1 Termin'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('save-format-opml')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('save-format-ok')));
      await tester.pumpAndSettle();
      expect(await chosen, 'opml');
    });

    testWidgets('„Als .areole speichern" aus dem Verlust-Dialog', (tester) async {
      desktop(tester);
      final (ws, _) = setupWorkspace();
      await tester.pumpWidget(AreoleApp(workspace: ws));
      final txt = inTmp('notiz.txt');
      await tester.runAsync(() async {
        File(txt).writeAsStringSync('Reise\n\tZelt\n');
        await ws.openPath(txt);
      });
      await tester.pump();
      final doc = ws.current!.document;
      expect(find.byKey(const Key('tab-format-txt')), findsOneWidget);
      doc.mutate('Notiz', () => doc.map.root.notesXhtml =
          '<html xmlns="http://www.w3.org/1999/xhtml"><p>geht verloren</p></html>');
      MapFileHooks.onConfirmSave = (c, d, path) async =>
          path.endsWith('.txt') ? SaveConfirmation.saveAsNative : SaveConfirmation.save;
      MapFileHooks.onPickSavePath = (d, name) async => inTmp(name);
      var ok = false;
      await tester.runAsync(() async {
        ok = await saveDocument(ws, doc, ws.navigatorKey.currentContext!);
      });
      expect(ok, isTrue);
      expect(doc.path, inTmp('notiz.areole'));
      expect(File(txt).readAsStringSync(), 'Reise\n\tZelt\n', reason: 'Original unberührt');
      await tester.pump();
      expect(find.byKey(const Key('tab-format-areole')), findsOneWidget);
    });
  });
}

/// Noch nicht umgesetztes Format nur für den Test (Erkennung an der Endung).
class _PlannedTestFormat extends PlannedFormat {
  const _PlannedTestFormat();

  @override
  String get id => 'testplan';

  @override
  String get name => 'Testformat';

  @override
  List<String> get extensions => const ['testplan'];

  @override
  List<String> get mimeTypes => const [];

  @override
  double sniff(Uint8List bytes, {String? fileName}) =>
      (fileName ?? '').endsWith('.testplan') ? 0.9 : 0;
}
