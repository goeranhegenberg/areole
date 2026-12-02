// Bedienung der Inhalte am Zweig: Seitenleisten-Register, Link-Dialog,
// Notizenfenster, Symbole am Zweig, Zeichenformat im Inline-Editor.

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/design/icons/task_markers.dart';
import 'package:areole/features/content/link_target.dart';
import 'package:areole/features/content/notes/note_codec.dart';
import 'package:areole/features/inspector/tags_panel.dart';
import 'package:areole/features/shell/sidebar_panels.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

Future<void> selectTopic(WidgetTester tester, Workspace ws, String text) async {
  ws.current!.document.select(topicByText(ws, text).id);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

/// Bildschirmposition eines Symbols (Notiz/Link/Anhang) am Zweig.
Offset indicatorCenter(
  WidgetTester tester,
  Workspace ws,
  String text,
  TopicIndicator kind,
) {
  final tab = ws.current!;
  final box = tab.canvas.layout[topicByText(ws, text).id]!;
  final r = box.content.indicatorRects.firstWhere((e) => e.$1 == kind).$2;
  final origin = tester.getTopLeft(find.byType(MapCanvas));
  return origin + tab.canvas.viewport.toScreen(box.abs(r).center);
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Notiz-Register: tippen, formatieren, verzögert speichern', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await selectTopic(tester, ws, 'Stirnlampe');
    ws.sidebarPanel = SidebarPanels.notes;
    await tester.pump();
    final field = find.byKey(const Key('note-editor-field'));
    expect(field, findsOneWidget);
    await tester.tap(field);
    await tester.pump();
    await tester.enterText(field, 'Ersatzbatterien einpacken');
    await tester.pump();
    // Wort „Ersatzbatterien" fett über die Symbolleiste.
    final editable = tester.widget<TextField>(field).controller!;
    editable.selection = const TextSelection(baseOffset: 0, extentOffset: 15);
    await tester.tap(find.byKey(const Key('note-bold')));
    await tester.pump(const Duration(milliseconds: 800));
    final t = topicByText(ws, 'Stirnlampe');
    expect(
      t.notesXhtml,
      '<html xmlns="$kXhtmlNs"><p><b>Ersatzbatterien</b> einpacken</p></html>',
    );
    // Notiz-Symbol erscheint am Zweig.
    final box = ws.current!.canvas.layout[t.id]!;
    expect(
      box.content.indicatorRects.map((e) => e.$1),
      contains(TopicIndicator.note),
    );
    // Rückgängig entfernt die Notiz wieder (ein Schritt).
    ws.current!.document.undo();
    await tester.pump();
    expect(topicByText(ws, 'Stirnlampe').notesXhtml, isNull);
  });

  testWidgets('Strg+K: Link-Dialog Webadresse und Zweig in dieser Map', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await selectTopic(tester, ws, 'Stirnlampe');
    await pressKeys(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.text('Link hinzufügen'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('link-web')), 'intsode.com');
    await tester.pump();
    await tester.tap(find.byKey(const Key('link-ok')));
    await tester.pumpAndSettle();
    final t = topicByText(ws, 'Stirnlampe');
    expect(t.hyperlink!.url, 'https://intsode.com');

    // Bearbeiten: Zweig in dieser Map.
    await pressKeys(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.text('Link bearbeiten'), findsOneWidget);
    await tester.tap(find.byKey(const Key('link-kind-topic')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('link-topic-search')),
      'Reisepass',
    );
    await tester.pumpAndSettle();
    final target = topicByText(ws, 'Reisepass');
    await tester.tap(find.byKey(Key('link-topic-${target.id}')));
    // Doppelklick-Erkennung abwarten.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('link-ok')));
    await tester.pumpAndSettle();
    expect(LinkTarget.topicIdOf(t.hyperlink!.url), target.id);

    // Klick aufs Link-Symbol springt zum Zweig.
    await tester.tapAt(
      indicatorCenter(tester, ws, 'Stirnlampe', TopicIndicator.link),
    );
    await tester.pumpAndSettle();
    expect(ws.current!.document.primaryId, target.id);

    // Entfernen über den Dialog.
    await selectTopic(tester, ws, 'Stirnlampe');
    await pressKeys(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('link-remove')));
    await tester.pumpAndSettle();
    expect(t.hyperlink, isNull);
  });

  testWidgets('Klick aufs Notiz-Symbol öffnet das Notizenfenster', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await settle(tester);
    // „Medikamente" hat in der Beispiel-Map eine Notiz.
    await tester.tapAt(
      indicatorCenter(tester, ws, 'Medikamente', TopicIndicator.note),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notes-window')), findsOneWidget);
    expect(ws.current!.document.primary!.text, 'Medikamente');
    final field = find.descendant(
      of: find.byKey(const Key('notes-window')),
      matching: find.byKey(const Key('note-editor-field')),
    );
    expect(
      tester.widget<TextField>(field).controller!.text,
      'Ibuprofen, Pflaster, Blasenpflaster',
    );
    // Fenster folgt der Auswahl.
    await selectTopic(tester, ws, 'Stirnlampe');
    expect(tester.widget<TextField>(field).controller!.text, '');
    await tester.tap(find.byKey(const Key('notes-window-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notes-window')), findsNothing);
  });

  testWidgets('Strg+T öffnet das Notizenfenster', (tester) async {
    final ws = await pumpAreole(tester);
    await selectTopic(tester, ws, 'Stirnlampe');
    await pressKeys(tester, LogicalKeyboardKey.keyT, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notes-window')), findsOneWidget);
    await tester.tap(find.byKey(const Key('notes-window-close')));
    await tester.pumpAndSettle();
  });

  testWidgets('Tags-Register: Tag tippen, Vorschlag übernehmen, entfernen', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await selectTopic(tester, ws, 'Stirnlampe');
    ws.sidebarPanel = kTagsPanelId;
    await tester.pump();
    await tester.enterText(find.byKey(const Key('panel-tag-input')), '#Göran');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    final t = topicByText(ws, 'Stirnlampe');
    expect(t.tags, ['Göran']);
    // Tag erscheint als Etikett am Zweig.
    expect(
      ws.current!.canvas.layout[t.id]!.content.tagRects.single.$1,
      'Göran',
    );

    await selectTopic(tester, ws, 'Laptop');
    await tester.tap(find.byKey(const Key('panel-tag-suggest-Göran')));
    await tester.pump();
    expect(topicByText(ws, 'Laptop').tags, ['Göran']);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('panel-tag-Göran')),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pump();
    expect(topicByText(ws, 'Laptop').tags, isEmpty);
  });

  testWidgets('Eigenschaften: Zahl anlegen, Wert mit Komma, Ja/Nein', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await selectTopic(tester, ws, 'Stirnlampe');
    ws.sidebarPanel = kTagsPanelId;
    await tester.pump();
    await tester.tap(find.byKey(const Key('panel-prop-add')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('panel-prop-name')), 'Gewicht');
    await tester.tap(find.byKey(const Key('panel-prop-type-number')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('panel-prop-create')));
    await tester.pump();
    final value = find.byKey(const Key('panel-prop-value-Gewicht'));
    await tester.enterText(value, '0,35');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    final t = topicByText(ws, 'Stirnlampe');
    expect(t.properties.single.value, '0.35');
    expect(t.properties.single.type, 'number');

    await tester.tap(find.byKey(const Key('panel-prop-add')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('panel-prop-name')), 'Gepackt');
    await tester.tap(find.byKey(const Key('panel-prop-type-boolean')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('panel-prop-create')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('panel-prop-bool-Gepackt')));
    await tester.pump();
    expect(t.properties.last.value, 'true');
  });

  testWidgets(
    'Inline-Editor: Strg+B auf markiertes Wort, Undo als ein Schritt',
    (tester) async {
      final ws = await pumpAreole(tester);
      await selectTopic(tester, ws, 'Stirnlampe');
      final doc = ws.current!.document;
      final id = doc.primaryId!;
      await pressKeys(tester, LogicalKeyboardKey.f2);
      await tester.pump();
      expect(doc.editingId, id);
      expect(find.byKey(const Key('inline-format-B')), findsOneWidget);
      final field = find.descendant(
        of: find.byType(MapCanvas),
        matching: find.byType(TextField),
      );
      final c = tester.widget<TextField>(field).controller!;
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
      await pressKeys(tester, LogicalKeyboardKey.keyB, ctrl: true);
      // Mini-Symbolleiste: Farbe wählen.
      await tester.tap(find.byKey(const Key('inline-format-color')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('inline-color-ffd93025')));
      await tester.pump();
      expect(
        doc.editingId,
        id,
        reason: 'Symbolleiste beendet die Bearbeitung nicht',
      );
      await pressKeys(tester, LogicalKeyboardKey.enter);
      await tester.pump();
      final t = doc.findById(id)!;
      expect(t.text, 'Stirnlampe');
      expect(t.fontRanges, hasLength(1));
      expect((t.fontRanges[0].from, t.fontRanges[0].to), (0, 4));
      expect(t.fontRanges[0].font.bold, isTrue);
      expect(t.fontRanges[0].font.color, 0xffd93025);
      expect(doc.undoLabel, 'Zeichenformat');
      doc.undo();
      await tester.pump();
      expect(doc.findById(id)!.fontRanges, isEmpty);
    },
  );

  testWidgets('„#Tag" am Textende wird beim Übernehmen zum Tag (Referenz 24)', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await selectTopic(tester, ws, 'Laptop');
    final doc = ws.current!.document;
    final id = doc.primaryId!;
    await pressKeys(tester, LogicalKeyboardKey.f2);
    final field = find.descendant(
      of: find.byType(MapCanvas),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'Laptop #Göran #Büro');
    await pressKeys(tester, LogicalKeyboardKey.enter);
    final t = doc.findById(id)!;
    expect(t.text, 'Laptop');
    expect(t.tags, ['Göran', 'Büro']);
    // Kanal #3 bleibt Text (Tag muss mit Buchstaben beginnen).
    await pressKeys(tester, LogicalKeyboardKey.f2);
    await tester.enterText(field, 'Kanal #3');
    await pressKeys(tester, LogicalKeyboardKey.enter);
    expect(doc.findById(id)!.text, 'Kanal #3');
  });

  testWidgets('Esc im Inline-Editor verwirft auch Zeichenformate', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    await selectTopic(tester, ws, 'Laptop');
    final doc = ws.current!.document;
    await pressKeys(tester, LogicalKeyboardKey.f2);
    await pressKeys(tester, LogicalKeyboardKey.keyU, ctrl: true, shift: true);
    expect(doc.primary!.fontRanges, isNotEmpty);
    await pressKeys(tester, LogicalKeyboardKey.escape);
    expect(doc.editingId, isNull);
    expect(doc.primary!.fontRanges, isEmpty);
    expect(doc.canUndo, isFalse);
  });
}
