// Android: Zurück-Taste beim Beenden. Maps, die nicht automatisch gespeichert
// werden können (neue Map; Format, das nicht alles trägt), fragen:
// „Als .areole sichern · Trotzdem im Format speichern · Verwerfen ·
// Abbrechen". Dazu: keine Nachbardateien auf Android (Freeplane-Bilder auf
// der Verlustliste).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/mobile/android_file_service.dart';
import 'package:areole/features/mobile/mobile_back_scope.dart';
import 'package:areole/features/mobile/saf_path.dart';
import 'package:areole/format/formats.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../formats/_shared/format_test_kit.dart' show fullFeatureMap;
import '../support/test_fonts.dart';
import 'fake_saf.dart';

/// Lässt echte Datei-Ein-/Ausgabe (Sicherung, Kontrolllesen) durchlaufen.
Future<void> settleIo(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  late Directory tmp;
  late FakeSafProvider saf;
  late AndroidMapFileService service;

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_exit_');
    saf = FakeSafProvider();
    service = AndroidMapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'Areole',
        writeLock: false,
      ),
      preview: (_) async => null,
      inboxDir: () async => Directory(p.join(tmp.path, 'Eingang')),
    );
  });

  tearDown(() {
    saf.dispose();
    MobileBackScope.autosave = null;
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    MapFileHooks.onConfirmSave = null;
    MapFileHooks.onPickSaveFormat = null;
    MapFileHooks.onConfirmExit = null;
    MapFileHooks.saveInPlace = null;
    MapFileHooks.autoSaveAllowed = null;
    MapFileHooks.defaultSaveExtension = null;
    tmp.deleteSync(recursive: true);
  });

  test('keine Nachbardateien: Freeplane-Bilder stehen auf der Verlustliste', () {
    service.install();
    expect(service.supportsSidecars, isFalse);
    final doc = MapDocument(map: fullFeatureMap(), title: 'Alles');
    final target = SafPath('content://fake/document/9', 'Alles.mm').path;
    expect(service.lossesFor(doc, target).map((l) => l.feature),
        contains(MapFeature.images));
  });

  testWidgets('Zurück beim Beenden fragt je gefährdeter Map', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final ws = createWorkspace();
    registerFilesFeature(ws, service: service, lifecycle: false, quickFolders: false);
    var autosaved = 0;
    MobileBackScope.autosave = () async => ++autosaved;
    await tester.pumpWidget(AreoleApp(workspace: ws));

    // Text-Datei mit Notiz (geht im Format verloren) und eine neue Map.
    final uri = saf.add('liste.txt', Uint8List.fromList(utf8.encode('Reise\n\tZelt\n')));
    final txtPath = SafPath(uri, 'liste.txt').path;
    late MapDocument txt;
    await tester.runAsync(() async => txt = await MapDocument.open(txtPath));
    ws.openDocument(txt);
    txt.mutate('Notiz', () => txt.map.root.notesXhtml =
        '<html xmlns="http://www.w3.org/1999/xhtml"><p>geht verloren</p></html>');
    final fresh = ws.newMap().document;
    fresh.mutate('Zweig', () => fresh.map.root.children.add(Topic(id: 'n1', text: 'Neu')));
    expect(fresh.dirty, isTrue);
    ws.showStart();
    await tester.pumpAndSettle();
    expect(exitWouldLose(txt), isTrue);
    expect(exitWouldLose(fresh), isTrue);

    // 1. Abbrechen: App bleibt offen.
    var exited = 0;
    var result = confirmAndExit(ws, exit: () async => exited++);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exit-dialog')), findsOneWidget);
    expect(find.text('1 Notiz'), findsOneWidget);
    await tester.tap(find.byKey(const Key('exit-cancel')));
    await tester.pumpAndSettle();
    expect(await result, isFalse);
    expect(exited, 0);

    // 2. Text-Datei trotzdem im Format speichern, neue Map verwerfen.
    result = confirmAndExit(ws, exit: () async => exited++);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exit-format')));
    await settleIo(tester);
    expect(find.byKey(const Key('exit-dialog')), findsOneWidget);
    expect(find.textContaining('noch nie gespeichert'), findsOneWidget);
    expect(find.byKey(const Key('exit-format')), findsNothing,
        reason: 'neue Map hat kein Format');
    await tester.tap(find.byKey(const Key('exit-discard')));
    await tester.pumpAndSettle();
    expect(await result, isTrue);
    expect(exited, 1);
    expect(autosaved, 1);
    expect(utf8.decode(saf.files[uri]!), startsWith('Reise'));
    expect(txt.dirty, isFalse);
  });

  testWidgets('„Als .areole sichern" über die System-Dateiauswahl', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final ws = createWorkspace();
    registerFilesFeature(ws, service: service, lifecycle: false, quickFolders: false);
    MobileBackScope.autosave = () async => 0;
    await tester.pumpWidget(AreoleApp(workspace: ws));
    final doc = ws
        .openDocument(MapDocument(map: MmapTemplate.newMap(rootText: 'Plan'), title: 'Plan'))
        .document;
    doc.mutate('Zweig', () => doc.map.root.children.add(Topic(id: 'z', text: 'Zelt')));
    ws.showStart();
    await tester.pumpAndSettle();

    var exited = false;
    final result = confirmAndExit(ws, exit: () async => exited = true);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exit-native')));
    await settleIo(tester);
    expect(await result, isTrue);
    expect(exited, isTrue);
    expect(SafPath.tryParse(doc.path)?.name, 'Plan.areole');
    final bytes = saf.files[SafPath.tryParse(doc.path)!.uri]!;
    expect(MapFormats.instance.detect(bytes)?.id, 'areole');
  });
}
