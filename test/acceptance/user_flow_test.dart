// Abnahme: Bedien-Durchläufe wie ein Nutzer in der echten Shell mit einer
// Packlisten-Kopie – und die typischen Missgeschicke.

import 'dart:io';

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/canvas/quick_add.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/features/content/notes/note_codec.dart';
import 'package:areole/features/outline/outline_view.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/app_harness.dart';
import '../support/layout_checks.dart';
import '../support/test_fonts.dart';

const _fixture = '2025_Winter_Schweden.mmap';

void main() {
  late Directory tmp;
  late String mapPath;
  late MapFileService service;

  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_flow_');
    mapPath = p.join(tmp.path, _fixture);
    // Ohne private Packlisten läuft nur der Test ohne Datei (2 000 Zweige).
    if (packlistenDir.existsSync()) {
      File(p.join(packlistenDir.path, _fixture)).copySync(mapPath);
    }
    service = MapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'tester',
      ),
      preview: (_) async => null,
    );
  });

  tearDown(() {
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<Workspace> openShell(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ws = createWorkspace();
    ws.themeMode = ThemeMode.light;
    registerFilesFeature(
      ws,
      service: service,
      lifecycle: false,
      quickFolders: false,
    );
    await tester.runAsync(() => ws.openPath(mapPath));
    await tester.pumpWidget(AreoleApp(workspace: ws));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    return ws;
  }

  Future<void> closeAll(WidgetTester tester) =>
      tester.runAsync(service.closeAll);

  Future<void> click(WidgetTester tester, Offset at) async {
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> select(WidgetTester tester, Workspace ws, String text) =>
      click(tester, topicCenter(tester, ws, text));

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(inlineEditor(), text);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
  }

  Future<MindMap> readBack(WidgetTester tester) async =>
      MmapReader.read((await tester.runAsync(File(mapPath).readAsBytes))!);

  /// Strg+S wie ein Nutzer; Datei-I/O läuft in echter Zeit.
  Future<void> saveByKey(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
  }

  /// Befehl wie aus dem Menü (Kontext der Map-Fläche).
  Future<void> run(WidgetTester tester, Workspace ws, String id) async {
    final context = tester.element(find.byType(MapCanvas).first);
    await ws.commands[id]!.run(CommandContext(ws, context));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('Durchlauf: anlegen, umbenennen, ziehen, abhaken, Notiz, Filter, '
      'Gliederung, Ersetzen, Undo bis Anfang, speichern, neu laden', (
    tester,
  ) async {
    final ws = await openShell(tester);
    final tab = ws.current!;
    final doc = tab.document;
    final originalTexts = doc.map.allTopics.map((t) => t.text).toList();

    // 1. Enter = Nebenzweig (nach „Technik" ein Hauptzweig).
    await select(tester, ws, 'Technik');
    await pressKeys(tester, LogicalKeyboardKey.enter);
    await type(tester, 'Zelt');
    final zelt = topicByText(ws, 'Zelt');
    expect(doc.parentOf(zelt), doc.map.root);
    // Einfg = Unterzweig.
    await pressKeys(tester, LogicalKeyboardKey.insert);
    await type(tester, 'Heringe');
    expect(doc.parentOf(topicByText(ws, 'Heringe')), zelt);
    // Tab = Unterzweig des gewählten Zweigs.
    await pressKeys(tester, LogicalKeyboardKey.tab);
    await type(tester, 'Hammer');
    expect(doc.parentOf(topicByText(ws, 'Hammer'))!.text, 'Heringe');
    // „+"-Raute (außen = Unterzweig) am Zelt.
    await select(tester, ws, 'Zelt');
    final sub = tab.canvas.quickAdds.firstWhere((h) => h.kind == QuickAdd.sub);
    final origin = tester.getTopLeft(find.byType(MapCanvas));
    await tester.tapAt(origin + tab.canvas.viewport.toScreen(sub.center));
    await tester.pump();
    await type(tester, 'Plane');
    expect(doc.parentOf(topicByText(ws, 'Plane')), zelt);
    expect(layoutCollisions(tab.canvas.layout), isEmpty);

    // 2. Umbenennen per F2.
    await select(tester, ws, 'Stirnlampe');
    await pressKeys(tester, LogicalKeyboardKey.f2);
    await type(tester, 'Stirnlampe (rot)');
    expect(doc.map.allTopics.any((t) => t.text == 'Stirnlampe (rot)'), isTrue);

    // 3. Ziehen: „Plane" auf „Technik" → Unterzweig von Technik.
    final plane = topicByText(ws, 'Plane');
    final from = topicCenter(tester, ws, 'Plane');
    final to = topicCenter(tester, ws, 'Technik');
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await g.moveTo(from + const Offset(20, 10));
    await g.moveTo(to);
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(doc.parentOf(plane)!.text, 'Technik');

    // 4. Abhak-Modus: Tippen hakt ab.
    await run(tester, ws, 'packing.toggle');
    final lampe = topicByText(ws, 'Stirnlampe (rot)');
    await click(tester, topicCenter(tester, ws, 'Stirnlampe (rot)'));
    expect(lampe.task.percentage, 100);
    await run(tester, ws, 'packing.toggle');

    // 5. Notiz im Register „Notiz".
    await select(tester, ws, 'Zelt');
    ws.sidebarPanel = 'notes';
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('note-editor-field')),
      'Leichtes Zelt mitnehmen',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(notePreviewText(zelt.notesXhtml), contains('Leichtes Zelt'));

    // 6. Filter „Erledigte ausblenden".
    await run(tester, ws, 'filter.quick.hideDone');
    expect(tab.canvas.layout[lampe.id], isNull);
    expect(lampe.hidden, isTrue);
    await run(tester, ws, 'filter.clear');
    expect(tab.canvas.layout[lampe.id], isNotNull);

    // 7. Gliederung zeigt die neuen Zweige.
    await pressKeys(tester, LogicalKeyboardKey.keyO, ctrl: true, shift: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(OutlineView), findsOneWidget);
    final rows = tester.state<OutlineViewState>(find.byType(OutlineView)).rows;
    expect(rows.map((r) => r.topic.text), containsAll(['Zelt', 'Hammer']));
    await pressKeys(tester, LogicalKeyboardKey.keyM, ctrl: true, shift: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(MapCanvas), findsOneWidget);

    // 8. Suchen & Ersetzen: „Socken" → „Strümpfe".
    await pressKeys(tester, LogicalKeyboardKey.keyH, ctrl: true);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byKey(const Key('search-field')), 'Socken');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byKey(const Key('replace-field')), 'Strümpfe');
    await tester.pump();
    await tester.tap(find.byKey(const Key('replace-all')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(doc.map.allTopics.where((t) => t.text.contains('Socken')), isEmpty);
    expect(
      doc.map.allTopics.where((t) => t.text.contains('Strümpfe')),
      isNotEmpty,
    );
    await tester.tap(find.byKey(const Key('search-close')));
    await tester.pump();

    // Zurück auf die Map klicken (Fokus lag noch im Notiz-Editor).
    await select(tester, ws, 'Zelt');
    // 9. Rückgängig bis zum Anfang: Map wie geöffnet.
    final edited = doc.map.allTopics.map((t) => t.text).toList();
    var steps = 0;
    while (doc.canUndo && steps < 300) {
      await pressKeys(tester, LogicalKeyboardKey.keyZ, ctrl: true);
      steps++;
    }
    expect(doc.map.allTopics.map((t) => t.text).toList(), originalTexts);
    expect(doc.map.allTopics.every((t) => !t.hidden), isTrue);
    expect(
      doc.map.allTopics
          .firstWhere((t) => t.text == 'Stirnlampe')
          .task
          .percentage,
      isNot(100),
    );
    // … und alles wieder herstellen.
    while (doc.canRedo) {
      await pressKeys(tester, LogicalKeyboardKey.keyY, ctrl: true);
    }
    expect(doc.map.allTopics.map((t) => t.text).toList(), edited);

    // 10. Speichern (Strg+S), schließen, neu laden.
    await saveByKey(tester);
    await tester.pump();
    expect(doc.dirty, isFalse);
    final back = await readBack(tester);
    Topic byText(String s) => back.allTopics.firstWhere((t) => t.text == s);
    expect(back.root.children.map((t) => t.text), contains('Zelt'));
    expect(byText('Hammer').text, 'Hammer');
    expect(byText('Stirnlampe (rot)').task.percentage, 100);
    expect(
      notePreviewText(byText('Zelt').notesXhtml),
      contains('Leichtes Zelt'),
    );
    expect(
      back.root.children
          .firstWhere((t) => t.text == 'Technik')
          .children
          .map((t) => t.text),
      contains('Plane'),
    );
    expect(back.allTopics.where((t) => t.text.contains('Socken')), isEmpty);
    expect(back.allTopics.any((t) => t.hidden), isFalse);
    await closeAll(tester);
  }, skip: packlistenSkip != null);

  testWidgets('Missgeschicke: Doppelklick, Esc beim Ziehen, Speichern beim '
      'Bearbeiten, Undo nach Speichern, leerer und sehr langer Text', (
    tester,
  ) async {
    final ws = await openShell(tester);
    final tab = ws.current!;
    final doc = tab.document;

    // Doppelklick auf einen Zweig = bearbeiten (kein zweiter Zweig, kein Abhaken).
    final count = doc.topicCount;
    final at = topicCenter(tester, ws, 'Pullover');
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 100));
    expect(doc.editingId, topicByText(ws, 'Pullover').id);
    expect(doc.topicCount, count);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 500));
    expect(doc.editingId, isNull);
    expect(doc.dirty, isFalse);

    // Esc mitten im Ziehen: nichts verschoben, nichts schmutzig.
    final jeans = topicByText(ws, 'Jeans');
    final parentBefore = doc.parentOf(jeans);
    final from = topicCenter(tester, ws, 'Jeans');
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await g.moveTo(from + const Offset(20, 10));
    await g.moveTo(topicCenter(tester, ws, 'Technik'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await g.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(doc.parentOf(jeans), parentBefore);
    expect(tab.canvas.drop, isNull);
    expect(doc.dirty, isFalse);

    // Speichern während der Inline-Bearbeitung: Text wird übernommen und gespeichert.
    await select(tester, ws, 'Anorak');
    await pressKeys(tester, LogicalKeyboardKey.f2);
    await tester.enterText(inlineEditor(), 'Daunenjacke');
    await tester.pump();
    await saveByKey(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(doc.editingId, isNull);
    expect(doc.dirty, isFalse);
    var back = await readBack(tester);
    expect(back.allTopics.any((t) => t.text == 'Daunenjacke'), isTrue);
    expect(inlineEditor(), findsNothing);

    // Undo nach dem Speichern: wieder ungespeichert, Text zurück.
    await pressKeys(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    expect(doc.map.allTopics.any((t) => t.text == 'Anorak'), isTrue);
    expect(doc.dirty, isTrue);

    // Leerer Zweigtext: Zweig bleibt bedienbar (Fläche > 0) und speicherbar.
    await select(tester, ws, 'Regenjacke');
    await pressKeys(tester, LogicalKeyboardKey.f2);
    await type(tester, '');
    final empty = doc.primary!;
    expect(empty.text, '');
    final box = tab.canvas.layout[empty.id]!;
    expect(box.rect.width, greaterThan(20));
    expect(box.rect.height, greaterThan(10));

    // Sehr langer Text bricht um, überlappt nichts.
    final long = List.filled(60, 'Wanderschuhe').join(' ');
    await select(tester, ws, 'Pullover');
    await pressKeys(tester, LogicalKeyboardKey.f2);
    await type(tester, long);
    final lb = tab.canvas.layout[topicByText(ws, long).id]!;
    expect(lb.rect.width, lessThan(600));
    expect(layoutCollisions(tab.canvas.layout), isEmpty);

    await saveByKey(tester);
    await tester.pump();
    back = await readBack(tester);
    expect(back.allTopics.any((t) => t.text == long), isTrue);
    expect(back.allTopics.any((t) => t.text.isEmpty && t != back.root), isTrue);
    await closeAll(tester);
  }, skip: packlistenSkip != null);

  testWidgets('Tab schließen mit Änderungen fragt; Abbrechen behält, '
      'Nicht speichern verwirft', (tester) async {
    final ws = await openShell(tester);
    final doc = ws.current!.document;
    await select(tester, ws, 'Jeans');
    await pressKeys(tester, LogicalKeyboardKey.delete);
    expect(doc.dirty, isTrue);
    await pressKeys(tester, LogicalKeyboardKey.keyW, ctrl: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('unsaved-dialog')), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(ws.tabs.length, 1);
    await pressKeys(tester, LogicalKeyboardKey.keyW, ctrl: true);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('unsaved-discard')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    expect(ws.tabs, isEmpty);
    final back = await readBack(tester);
    expect(back.allTopics.any((t) => t.text == 'Jeans'), isTrue);
    await closeAll(tester);
  }, skip: packlistenSkip != null);

  testWidgets('Notiz tippen und sofort Strg+S: Notiz ist gespeichert', (
    tester,
  ) async {
    final ws = await openShell(tester);
    final doc = ws.current!.document;
    await select(tester, ws, 'Jeans');
    ws.sidebarPanel = 'notes';
    await tester.pump();
    await tester.tap(find.byKey(const Key('note-editor-field')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('note-editor-field')),
      'Die blaue',
    );
    // Sofort speichern – vor der Verzögerung des Notiz-Editors.
    await saveByKey(tester);
    expect(doc.dirty, isFalse);
    final back = await readBack(tester);
    expect(
      notePreviewText(
        back.allTopics.firstWhere((t) => t.text == 'Jeans').notesXhtml,
      ),
      'Die blaue',
    );
    // Notiz tippen und Tab schließen: fragt nach (zählt als Änderung).
    await tester.enterText(
      find.byKey(const Key('note-editor-field')),
      'Die schwarze',
    );
    await pressKeys(tester, LogicalKeyboardKey.keyW, ctrl: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('unsaved-dialog')), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pump(const Duration(milliseconds: 300));
    await closeAll(tester);
  }, skip: packlistenSkip != null);

  testWidgets('Speichern während weiter getippt wird verliert nichts', (
    tester,
  ) async {
    final ws = await openShell(tester);
    final doc = ws.current!.document;
    // Änderung, Speichern läuft – noch vor dem Ende eine weitere Änderung.
    doc.setText(topicByText(ws, 'Jeans').id, 'Jeans (blau)');
    late Future<void> saving;
    await tester.runAsync(() async {
      saving = doc.save();
      doc.setText(topicByText(ws, 'Pullover').id, 'Pullover (grau)');
      await saving;
    });
    expect(
      doc.dirty,
      isTrue,
      reason: '„Pullover (grau)" ist noch nicht gespeichert',
    );
    await closeAll(tester);
  }, skip: packlistenSkip != null);

  testWidgets(
    '2 000 Zweige: öffnen, einpassen, einfügen und tippen bleiben flüssig',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ws = createWorkspace()..themeMode = ThemeMode.light;
      final doc = MapDocument(map: SampleMaps.generated(2000), title: 'Groß');
      doc.select(doc.map.root.id);
      ws.openDocument(doc);
      await tester.pumpWidget(AreoleApp(workspace: ws));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      final tab = ws.current!;
      expect(doc.topicCount, greaterThanOrEqualTo(2000));
      expect(layoutCollisions(tab.canvas.layout), isEmpty);

      final leaf = doc.map.allTopics.lastWhere((t) => t.children.isEmpty);
      doc.select(leaf.id);
      await tester.pump(const Duration(milliseconds: 500));
      final sw = Stopwatch()..start();
      await pressKeys(tester, LogicalKeyboardKey.enter);
      for (final ch in 'Neuer Zweig'.split('')) {
        tester.testTextInput.enterText(ch);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      sw.stop();
      // Zwölf Bilder in deutlich unter einer Sekunde (Layout ist gecacht).
      expect(sw.elapsedMilliseconds, lessThan(1500));
      expect(tab.canvas.lastLayoutDuration.inMilliseconds, lessThan(60));
    },
  );
}
