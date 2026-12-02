// Bedienung der Map-Fläche: Auswahl, Bearbeiten, Drag & Drop, Pan/Zoom,
// Einklappen, Rahmen-Auswahl.

import 'package:areole/canvas/map_canvas.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Klick wählt, Strg+Klick ergänzt, Klick ins Leere hebt auf', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await tester.tapAt(topicCenter(tester, ws, 'Duschgel'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(doc.selection, [topicByText(ws, 'Duschgel').id]);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tapAt(topicCenter(tester, ws, 'Powerbank'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 500));
    expect(doc.selection, hasLength(2));

    final empty =
        tester.getTopLeft(find.byType(MapCanvas)) + const Offset(30, 30);
    await tester.tapAt(empty);
    await tester.pump(const Duration(milliseconds: 500));
    expect(doc.selection, isEmpty);
  });

  testWidgets('Doppelklick bearbeitet direkt am Thema, Enter übernimmt', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final p = topicCenter(tester, ws, 'Duschgel');
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(p);
    await tester.pump();
    await tester.pump();
    expect(doc.editingId, topicByText(ws, 'Duschgel').id);
    expect(inlineEditor(), findsOneWidget);
    await tester.enterText(inlineEditor(), 'Duschgel + Shampoo');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(doc.editingId, isNull);
    expect(topicByText(ws, 'Duschgel + Shampoo'), isNotNull);
    expect(doc.dirty, isTrue);
  });

  testWidgets('Tippen startet die Bearbeitung und ersetzt den Text', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await tester.tapAt(topicCenter(tester, ws, 'Powerbank'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ, character: 'Z');
    await tester.pump();
    await tester.pump();
    expect(doc.editingId, isNotNull);
    final field = tester.widget<TextField>(inlineEditor());
    expect(field.controller!.text, 'Z');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(topicByText(ws, 'Powerbank'), isNotNull);
  });

  testWidgets('Drag & Drop hängt ein Thema um (mit Vorschau)', (tester) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final buch = topicByText(ws, 'Buch');
    final from = topicCenter(tester, ws, 'Buch');
    final to = topicCenter(tester, ws, 'Technik');
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await g.moveTo(from + const Offset(20, 10));
    await tester.pump();
    await g.moveTo(to);
    await tester.pump();
    expect(tab.canvas.drop, isNotNull);
    expect(tab.canvas.drop!.targetId, topicByText(ws, 'Technik').id);
    await g.up();
    await tester.pump();
    expect(tab.canvas.drop, isNull);
    expect(tab.document.parentOf(buch)!.text, 'Technik');
  });

  testWidgets('Ziehen auf leerer Fläche verschiebt die Ansicht', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final vp = ws.current!.canvas.viewport;
    final before = vp.offset;
    final start =
        tester.getTopLeft(find.byType(MapCanvas)) + const Offset(30, 400);
    await tester.dragFrom(start, const Offset(120, 40));
    await tester.pump();
    expect(vp.offset - before, const Offset(120, 40));
  });

  testWidgets('Strg+Mausrad zoomt um den Zeiger, Mausrad scrollt', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final vp = ws.current!.canvas.viewport;
    final s0 = vp.scale;
    final pos = tester.getCenter(find.byType(MapCanvas));
    final mapPoint = vp.toMap(pos - tester.getTopLeft(find.byType(MapCanvas)));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(
      PointerScrollEvent(position: pos, scrollDelta: const Offset(0, -120)),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(vp.scale, greaterThan(s0));
    final after = vp.toMap(pos - tester.getTopLeft(find.byType(MapCanvas)));
    expect((after - mapPoint).distance, lessThan(0.5));
    final o0 = vp.offset;
    await tester.sendEventToBinding(
      PointerScrollEvent(position: pos, scrollDelta: const Offset(0, 50)),
    );
    await tester.pump();
    expect(vp.offset.dy, o0.dy - 50);
  });

  testWidgets('Zoom-Leiste: +, −, Einpassen', (tester) async {
    final ws = await pumpAreole(tester);
    final vp = ws.current!.canvas.viewport;
    final s0 = vp.scale;
    await tester.tap(find.byKey(const Key('zoom-in')));
    await tester.pump();
    expect(vp.scale, greaterThan(s0));
    await tester.tap(find.byKey(const Key('zoom-out')));
    await tester.tap(find.byKey(const Key('zoom-out')));
    await tester.pump();
    expect(vp.scale, lessThan(s0));
    await tester.tap(find.byKey(const Key('zoom-fit')));
    await tester.pump();
    expect(vp.scale, closeTo(s0, 0.001));
  });

  testWidgets('Klick auf den Einklapp-Knopf klappt ein und aus', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final ski = topicByText(ws, 'Ski');
    expect(ski.collapsed, isTrue);
    await tester.tapAt(toggleCenter(tester, ws, 'Ski'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(ski.collapsed, isFalse);
    await settle(tester);
    expect(ws.current!.canvas.layout[ski.children.first.id], isNotNull);
    await tester.tapAt(toggleCenter(tester, ws, 'Ski'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(ski.collapsed, isTrue);
  });

  testWidgets('Umschalt + Ziehen auf leerer Fläche = Rahmen-Auswahl', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final a = topicCenter(tester, ws, 'Smartphone');
    final b = topicCenter(tester, ws, 'Laptop');
    final start = Offset(a.dx - 140, a.dy - 14);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    final g = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
    await g.moveTo(start + const Offset(10, 10));
    await g.moveTo(Offset(b.dx + 10, b.dy + 6));
    await tester.pump();
    expect(ws.current!.canvas.rubberBand, isNotNull);
    await g.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    final texts = doc.selectedTopics.map((t) => t.text).toSet();
    expect(
      texts,
      containsAll(['Smartphone', 'Ladekabel', 'Stirnlampe', 'Laptop']),
    );
  });

  testWidgets('Neues Thema treibt aus (Animation läuft und endet)', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    await tester.tapAt(topicCenter(tester, ws, 'Essen'));
    await tester.pump(const Duration(milliseconds: 500));
    await pressKeys(tester, LogicalKeyboardKey.insert);
    final id = tab.document.primaryId!;
    await tester.pump(const Duration(milliseconds: 16));
    expect(tab.canvas.sproutProgress(id), isNotNull);
    await settle(tester);
    expect(tab.canvas.sproutProgress(id), isNull);
  });
}
