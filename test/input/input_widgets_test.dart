// Bedienung in der Shell: Tastenkürzel der Referenz (Aufteilen, Datum,
// Notizenfenster, Auswahlverlauf, Farben, Kontextmenü), Editor-Kürzel,
// Kontextleiste, Map-Tabs (Kontextmenü, Ziehen), Erinnerungs-Meldung.

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/design/icons/task_markers.dart';
import 'package:areole/features/content/notes/notes_window.dart';
import 'package:areole/features/input/context_bar.dart';
import 'package:areole/features/input/input_feature.dart';
import 'package:areole/features/input/input_ids.dart';
import 'package:areole/features/input/input_indicators.dart';
import 'package:areole/features/review/review_ids.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

Future<void> select(WidgetTester tester, Workspace ws, String text) async {
  await tester.tapAt(topicCenter(tester, ws, text));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    ReminderWatcher.timersEnabled = false;
    ContextBarSettings.enabled.value = true;
  });

  testWidgets('Alt+Strg+Enter teilt, Strg+Umschalt+D setzt Datum, F2 + '
      'Alt+Umschalt+↓ teilt am Cursor', (tester) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await select(tester, ws, 'extra dicke Socken');
    final parentId = doc.parentOf(doc.primary!)!.id;
    List<String> siblings() =>
        doc.findById(parentId)!.children.map((c) => c.text).toList();
    await pressKeys(tester, LogicalKeyboardKey.enter, ctrl: true, alt: true);
    await settle(tester);
    expect(siblings(), containsAllInOrder(['extra', 'dicke', 'Socken']));
    doc.undo();
    await tester.pump();
    expect(siblings(), contains('extra dicke Socken'));

    await select(tester, ws, 'Hausschuhe');
    await pressKeys(tester, LogicalKeyboardKey.keyD, ctrl: true, shift: true);
    expect(
      doc.primary!.text,
      matches(RegExp(r'^\d\d\.\d\d\.\d{4} \d\d:\d\d Hausschuhe$')),
    );
    doc.undo();
    await tester.pump();

    // Im Editor: Cursor nach „Haus“, Alt+Umschalt+↓ → „schuhe“ wird Zweig.
    await pressKeys(tester, LogicalKeyboardKey.f2);
    await tester.pump();
    final field = tester.widget<TextField>(inlineEditor());
    field.controller!.selection = const TextSelection.collapsed(offset: 4);
    await tester.pump();
    await pressKeys(
      tester,
      LogicalKeyboardKey.arrowDown,
      alt: true,
      shift: true,
    );
    await settle(tester);
    expect(doc.editingId, isNull);
    expect(siblings(), containsAllInOrder(['Haus', 'schuhe']));
    expect(doc.primary!.text, 'schuhe');
  });

  testWidgets('F11 schaltet das Notizenfenster, Strg+Umschalt+Bild↓ geht '
      'zum nächsten Zweig', (tester) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await select(tester, ws, 'Pullover');
    await pressKeys(tester, LogicalKeyboardKey.f11);
    await tester.pump(const Duration(milliseconds: 100));
    expect(NotesWindow.isOpen(ws), isTrue);
    final before = doc.primaryId;
    await pressKeys(
      tester,
      LogicalKeyboardKey.pageDown,
      ctrl: true,
      shift: true,
    );
    expect(doc.primaryId, isNot(before));
    await pressKeys(tester, LogicalKeyboardKey.f11);
    await tester.pump(const Duration(milliseconds: 100));
    expect(NotesWindow.isOpen(ws), isFalse);
  });

  testWidgets('Rücktaste / Umschalt+Rücktaste: Auswahlverlauf', (tester) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await select(tester, ws, 'Pullover');
    await select(tester, ws, 'Anorak');
    await select(tester, ws, 'Duschgel');
    await pressKeys(tester, LogicalKeyboardKey.backspace);
    expect(doc.primary!.text, 'Anorak');
    await pressKeys(tester, LogicalKeyboardKey.backspace);
    expect(doc.primary!.text, 'Pullover');
    await pressKeys(tester, LogicalKeyboardKey.backspace, shift: true);
    expect(doc.primary!.text, 'Anorak');
  });

  testWidgets('Strg+Umschalt+G / C: Schrift- und Füllfarbe aus dem Menü', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await select(tester, ws, 'Anorak');
    await pressKeys(tester, LogicalKeyboardKey.keyG, ctrl: true, shift: true);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('color-${0xFF0070C0}')));
    await tester.pumpAndSettle();
    expect(doc.primary!.font.color, 0xFF0070C0);
    await pressKeys(tester, LogicalKeyboardKey.keyC, ctrl: true, shift: true);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('color-${0xFFFFFF00}')));
    await tester.pumpAndSettle();
    expect(doc.primary!.fillColor, 0xFFFFFF00);
  });

  testWidgets('Strg+F11 Kommentar, Strg+Umschalt+F5 Beschriftung, Umschalt+F10 '
      'Kontextmenü', (tester) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await select(tester, ws, 'Anorak');
    await pressKeys(tester, LogicalKeyboardKey.f5, ctrl: true, shift: true);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('label-name')), 'Jacke 1');
    await tester.tap(find.byKey(const Key('label-ok')));
    await tester.pumpAndSettle();
    expect(doc.primary!.label, 'Jacke__');

    await pressKeys(tester, LogicalKeyboardKey.f10, shift: true);
    await tester.pumpAndSettle();
    expect(find.text('Als Link kopieren'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await pressKeys(tester, LogicalKeyboardKey.f11, ctrl: true);
    await tester.pumpAndSettle();
    // Kommentare gehören dem Feature „Überprüfen“ (Register Kommentare).
    expect(ws.sidebarPanel, commentsPanelId);
  });

  testWidgets('Kontextleiste erscheint nach Ruhepause, fügt Unterzweig ein, '
      'abschaltbar', (tester) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await select(tester, ws, 'Pullover');
    await tester.pump(const Duration(milliseconds: 600));
    final bar = find.byKey(const Key('context-bar'));
    expect(bar, findsOneWidget);
    // Die Leiste verdeckt nie den gewählten Zweig; ist irgendwo Platz, auch
    // keinen anderen (hier: freier Hauptzweig „Hygiene“).
    final c = ws.current!.canvas;
    final canvasOrigin = tester.getTopLeft(find.byType(MapCanvas));
    List<String> covered() {
      final barRect = tester.getRect(bar);
      return [
        for (final b in c.layout.paintOrder)
          if (Rect.fromPoints(
            c.viewport.toScreen(b.rect.topLeft),
            c.viewport.toScreen(b.rect.bottomRight),
          ).shift(canvasOrigin).overlaps(barRect))
            b.topic.text,
      ];
    }

    expect(covered(), isNot(contains('Pullover')));
    await select(tester, ws, 'Hygiene');
    await tester.pump(const Duration(milliseconds: 600));
    expect(covered(), isEmpty);
    await select(tester, ws, 'Pullover');
    await tester.pump(const Duration(milliseconds: 600));
    final count = doc.primary!.children.length;
    await tester.tap(find.byKey(const Key('context-bar-insert.subtopic')));
    await settle(tester);
    expect(doc.findById(doc.primaryId!)!.text, 'Unterzweig');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(doc.parentOf(doc.primary!)!.children.length, greaterThan(count));

    await ws.commands[InputIds.contextBar]!.run(
      CommandContext(ws, tester.element(find.byType(MapCanvas))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('context-bar')), findsNothing);
  });

  testWidgets('Map-Tabs: Kontextmenü „Alle anderen schließen“, Ziehen sortiert '
      'um', (tester) async {
    final ws = await pumpAreole(tester);
    ws.newMap();
    ws.newMap();
    await tester.pump();
    final docs = ws.tabs.map((t) => t.document).toList();
    // Ziehen: ersten Tab hinter den dritten.
    final from = tester.getCenter(find.byKey(const Key('tab-0')));
    final to =
        tester.getCenter(find.byKey(const Key('tab-2'))) + const Offset(40, 0);
    final g = await tester.startGesture(from);
    await tester.pump();
    await g.moveBy(const Offset(20, 0));
    await tester.pump();
    await g.moveTo(to);
    await tester.pump();
    expect(find.byKey(const Key('tab-drop-marker')), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    expect(ws.tabs.map((t) => t.document), [docs[1], docs[2], docs[0]]);

    await tester.tap(find.byKey(const Key('tab-1')), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-menu-closeOthers')));
    await tester.pumpAndSettle();
    expect(ws.tabs.map((t) => t.document), [docs[2]]);
  });

  testWidgets('Link-Liste: nach oben und entfernen', (tester) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final t = doc.map.allTopics.firstWhere((t) => t.text == 'Anorak');
    doc.mutate('Links', () {
      t.hyperlink = Hyperlink(url: 'https://a.example');
      t.moreLinks = [
        Hyperlink(url: 'https://b.example', id: 'b'),
        Hyperlink(url: 'https://c.example', id: 'c'),
      ];
    });
    await tester.pump();
    Future<void> open() async {
      InputIndicators.onTap(
        CommandContext(ws, tester.element(find.byType(MapCanvas))),
        t,
        TopicIndicator.links,
        const Offset(400, 300),
      );
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.byKey(const Key('link-menu-up-0')), findsNothing);
    await tester.tap(find.byKey(const Key('link-menu-up-2')));
    await tester.pumpAndSettle();
    expect(t.allLinks.map((l) => l.url), [
      'https://a.example',
      'https://c.example',
      'https://b.example',
    ]);
    await open();
    await tester.tap(find.byKey(const Key('link-menu-remove-0')));
    await tester.pumpAndSettle();
    expect(t.allLinks.map((l) => l.url), [
      'https://c.example',
      'https://b.example',
    ]);
    doc.undo();
    expect(doc.findById(t.id)!.allLinks, hasLength(3));
  });

  testWidgets('Erinnerung wird gemeldet und verworfen', (tester) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final t = doc.map.allTopics.firstWhere((t) => t.text == 'Anorak');
    final now = DateTime.now();
    t.reminder = TopicReminder(
      due: now.subtract(const Duration(minutes: 2)),
      subject: 'Anorak imprägnieren',
    );
    doc.select(t.id);
    await tester.pump();
    final check = ReminderWatcher.of(ws).check();
    await tester.pumpAndSettle();
    expect(find.text('Anorak imprägnieren'), findsOneWidget);
    expect(find.textContaining('Überfällig seit'), findsOneWidget);
    await tester.tap(find.byKey(const Key('reminder-dismiss')));
    await tester.pumpAndSettle();
    await check;
    expect(t.reminder!.dismissed, isTrue);
    expect(doc.dirty, isTrue);
  });
}
