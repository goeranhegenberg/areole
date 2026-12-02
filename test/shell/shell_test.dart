// Shell: Startseite, Tabs, Tastatur wie die Referenz, Befehlspalette, Menüs,
// Seitenleiste, Statusleiste, Handy-Layout, Registry-Erweiterung.

import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/sidebar_panels.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Startseite → Beispiel öffnen → Tab + Statusleiste', (
    tester,
  ) async {
    final ws = await pumpAreole(tester, openSample: false);
    expect(find.text('Zuletzt geöffnet'.toUpperCase()), findsOneWidget);
    await tester.tap(find.byKey(const Key('start-sample')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(ws.tabs, hasLength(1));
    expect(find.byKey(const Key('tab-0')), findsOneWidget);
    expect(find.text('62 Zweige'), findsOneWidget);
    expect(find.text('Unverändert'), findsOneWidget);
  });

  testWidgets('Tastatur: Einfg, Tippen, Enter, Enter, Strg+Z, Strg+Y', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await tester.tapAt(topicCenter(tester, ws, 'Sonstiges'));
    await tester.pump(const Duration(milliseconds: 500));
    final count = doc.topicCount;

    await pressKeys(tester, LogicalKeyboardKey.insert);
    await tester.pump();
    expect(doc.topicCount, count + 1);
    expect(inlineEditor(), findsOneWidget);
    await tester.enterText(inlineEditor(), 'Zelt');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // übernehmen
    await tester.pump();
    expect(doc.primary!.text, 'Zelt');
    expect(find.text('Ungespeichert'), findsOneWidget);

    await pressKeys(tester, LogicalKeyboardKey.enter); // Geschwister
    await tester.pump();
    expect(doc.topicCount, count + 2);
    await tester.sendKeyEvent(
      LogicalKeyboardKey.escape,
    ); // Bearbeitung abbrechen
    await tester.pump();

    await pressKeys(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    expect(doc.topicCount, count + 1);
    await pressKeys(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    expect(doc.topicCount, count);
    await pressKeys(tester, LogicalKeyboardKey.keyY, ctrl: true);
    expect(doc.topicCount, count + 1);
    await settle(tester);
  });

  testWidgets('Tastatur: Pfeile, Entf, F2, Strg+Umschalt+Einfg, Prioritäten', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await tester.tapAt(topicCenter(tester, ws, 'Ladekabel'));
    await tester.pump(const Duration(milliseconds: 500));

    await pressKeys(tester, LogicalKeyboardKey.arrowDown);
    expect(doc.primary!.text, 'Stirnlampe');
    await pressKeys(tester, LogicalKeyboardKey.arrowUp);
    expect(doc.primary!.text, 'Ladekabel');

    await pressKeys(tester, LogicalKeyboardKey.digit5, ctrl: true, shift: true);
    expect(doc.primary!.task.priority, 5);
    await pressKeys(tester, LogicalKeyboardKey.digit4, alt: true);
    expect(doc.primary!.task.percentage, 100);
    await pressKeys(tester, LogicalKeyboardKey.digit1, ctrl: true);
    expect(doc.primary!.icons, contains('${kUrn}FlagRed'));

    await pressKeys(tester, LogicalKeyboardKey.insert, ctrl: true, shift: true);
    expect(doc.primary!.children.single.text, 'Ladekabel');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    await pressKeys(tester, LogicalKeyboardKey.f2);
    expect(doc.editingId, doc.primaryId);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    final count = doc.topicCount;
    await pressKeys(tester, LogicalKeyboardKey.delete);
    expect(doc.topicCount, count - 2);
    await settle(tester);
  });

  testWidgets('Alt+Umschalt+1 zeigt eine Ebene, Alt+Umschalt+A alle', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await pressKeys(tester, LogicalKeyboardKey.digit1, alt: true, shift: true);
    expect(topicByText(ws, 'Kleidung').collapsed, isTrue);
    await pressKeys(tester, LogicalKeyboardKey.keyA, alt: true, shift: true);
    expect(doc.map.allTopics.any((t) => t.collapsed), isFalse);
  });

  testWidgets('Strg+Umschalt+P: Befehlspalette findet und führt Befehle aus', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await pressKeys(tester, LogicalKeyboardKey.keyP, ctrl: true, shift: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('palette-search')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('palette-search')), 'zeitl');
    await tester.pump();
    expect(find.text('Zeitleiste'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(ws.current!.document.map.root.layout, TopicLayout.timeline);
    expect(find.text('Layout: Zeitleiste'), findsOneWidget);
  });

  testWidgets('Menü „Format" listet Layouts, Auswahl wechselt das Layout', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await tester.tap(find.byKey(const Key('menu-format')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('cmd-format.layout.orgChartDown')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('cmd-format.layout.orgChartDown')));
    await tester.pumpAndSettle();
    expect(ws.current!.document.map.root.layout, TopicLayout.orgChartDown);
  });

  testWidgets('Seitenleiste: Register wechseln, ein-/ausklappen', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    expect(find.byKey(const Key('sidebar')), findsOneWidget);
    await tester.tapAt(topicCenter(tester, ws, 'Medikamente'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Ibuprofen, Pflaster, Blasenpflaster'), findsOneWidget);
    await tester.tap(find.byKey(const Key('panel-tab-task')));
    await tester.pump();
    expect(find.text('Priorität 1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sidebar')), findsNothing);
  });

  testWidgets('Registry: neues Register und neuer Befehl ohne Shell-Umbau', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    var ran = 0;
    ws.commands.register(
      AreoleCommand(
        id: 'test.hello',
        label: 'Hallo Welle 1',
        menu: CommandMenu.insert,
        shortcuts: const [
          SingleActivator(LogicalKeyboardKey.keyH, control: true, alt: true),
        ],
        run: (_) => ran++,
      ),
    );
    ws.panels.register(
      SidebarPanel(
        id: SidebarPanels.notes,
        label: 'Notiz',
        icon: Icons.notes,
        order: 10,
        builder: (context, ctx) => const Text('Echter Notiz-Editor'),
      ),
    );
    await tester.pump();
    expect(find.text('Echter Notiz-Editor'), findsOneWidget);
    await tester.tapAt(topicCenter(tester, ws, 'Duschgel'));
    await tester.pump(const Duration(milliseconds: 500));
    await pressKeys(tester, LogicalKeyboardKey.keyH, ctrl: true, alt: true);
    expect(ran, 1);
    await tester.tap(find.byKey(const Key('menu-insert')));
    await tester.pumpAndSettle();
    expect(find.text('Hallo Welle 1'), findsOneWidget);
  });

  testWidgets(
    'Tabs: neue Map, wechseln, schließen mit Rückfrage bei Änderungen',
    (tester) async {
      final ws = await pumpAreole(tester);
      await tester.tap(find.byKey(const Key('tab-new')));
      await tester.pump();
      await settle(tester);
      expect(ws.tabs, hasLength(2));
      expect(ws.activeIndex, 1);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.escape,
      ); // Bearbeitung beenden
      await tester.pump();
      await pressKeys(tester, LogicalKeyboardKey.tab, ctrl: true);
      expect(ws.activeIndex, 0);

      ws.current!.document.insertSubtopic(edit: false);
      await tester.pump();
      await pressKeys(tester, LogicalKeyboardKey.keyW, ctrl: true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('unsaved-dialog')), findsOneWidget);
      await tester.tap(find.text('Nicht speichern'));
      await tester.pumpAndSettle();
      expect(ws.tabs, hasLength(1));
    },
  );

  testWidgets('Speichern ohne Format-Hook meldet verständlich', (tester) async {
    MapFileHooks.onSaveRequested = null;
    await pumpAreole(tester);
    await pressKeys(tester, LogicalKeyboardKey.keyS, ctrl: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('noch nicht angeschlossen'), findsOneWidget);
  });

  testWidgets(
    'Speichern über Hook: Pfad setzt Titel, Dirty wird zurückgesetzt',
    (tester) async {
      String? savedTo;
      MapFileHooks.onSaveRequested = (doc, path) async => savedTo = path;
      addTearDown(() => MapFileHooks.onSaveRequested = null);
      final ws = await pumpAreole(tester);
      final doc = ws.current!.document
        ..path = r'C:\tmp\2025_Winter_Schweden.mmap';
      doc.insertSubtopic(edit: false);
      await tester.pump();
      await pressKeys(tester, LogicalKeyboardKey.keyS, ctrl: true);
      await tester.pump(const Duration(milliseconds: 100));
      expect(savedTo, r'C:\tmp\2025_Winter_Schweden.mmap');
      expect(doc.dirty, isFalse);
      expect(find.text('2025_Winter_Schweden'), findsOneWidget);
      await settle(tester);
    },
  );

  testWidgets('Rechtsklick öffnet das Kontextmenü am Thema', (tester) async {
    final ws = await pumpAreole(tester);
    final p = topicCenter(tester, ws, 'Duschgel');
    await tester.tapAt(p, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Unterzweig'), findsOneWidget);
    await tester.tap(find.text('Unterzweig'));
    await tester.pumpAndSettle();
    expect(topicByText(ws, 'Duschgel').children, hasLength(1));
  });

  testWidgets(
    'Handy: Befehlsleiste unten, Menüs und Seitenleiste als Bottom-Sheet',
    (tester) async {
      final ws = await pumpAreole(tester, size: const Size(390, 844));
      expect(find.byKey(const Key('mobile-menu-insert')), findsOneWidget);
      expect(find.byKey(const Key('sidebar')), findsNothing);
      final count = ws.current!.document.topicCount;
      await tester.tap(find.byKey(const Key('fab-subtopic')));
      await tester.pump();
      expect(ws.current!.document.topicCount, count + 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);

      await tester.tap(find.byKey(const Key('mobile-menu-tasks')));
      await tester.pumpAndSettle();
      // Gruppen mit Überschrift, Fortschritt als Marker-Leiste.
      expect(find.text('FORTSCHRITT'), findsOneWidget);
      expect(
        find.byKey(const Key('mobile-cmd-task.progress.50')),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(195, 60)); // Sheet schließen
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('mobile-properties')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('panel-tab-markers')), findsOneWidget);
    },
  );
}
