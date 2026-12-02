// Bedienung wie die Referenz: „+"-Knöpfe am Auswahlrahmen, Klick auf
// Marker, Strg/Umschalt beim Ziehen, Leertaste, Umschalt+Klick auf den
// Einklapp-Knopf, Tab-Navigation, Kürzel.

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/canvas/quick_add.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> select(WidgetTester tester, Offset p) async {
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('„+"-Knöpfe am ausgewählten Zweig fügen ein', (tester) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    await select(tester, topicCenter(tester, ws, 'Duschgel'));
    final handles = tab.canvas.quickAdds;
    expect(handles.map((h) => h.kind).toSet(), {
      QuickAdd.before,
      QuickAdd.after,
      QuickAdd.sub,
      QuickAdd.parent,
    });
    final origin = tester.getTopLeft(find.byType(MapCanvas));
    final sub = handles.firstWhere((h) => h.kind == QuickAdd.sub);
    await tester.tapAt(origin + tab.canvas.viewport.toScreen(sub.center));
    await tester.pump();
    expect(topicByText(ws, 'Duschgel').children.single.text, 'Unterzweig');
    expect(tab.document.editingId, isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
  });

  testWidgets('Klick auf den Fortschrittsring schaltet weiter', (tester) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final t = topicByText(ws, 'Duschgel');
    final box = tab.canvas.layout[t.id]!;
    final origin = tester.getTopLeft(find.byType(MapCanvas));
    final ring =
        origin +
        tab.canvas.viewport.toScreen(box.abs(box.content.progressRect!).center);
    await tester.tapAt(ring);
    await tester.pump(const Duration(milliseconds: 500));
    expect(t.task.percentage, 25);
    expect(tab.document.primaryId, t.id);
  });

  testWidgets('Strg beim Loslassen kopiert statt zu verschieben', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final buch = topicByText(ws, 'Buch');
    final from = topicCenter(tester, ws, 'Buch');
    final to = topicCenter(tester, ws, 'Technik');
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await g.moveTo(from + const Offset(20, 10));
    await g.moveTo(to);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await g.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    final doc = ws.current!.document;
    expect(doc.parentOf(buch)!.text, 'Sonstiges');
    expect(topicByText(ws, 'Technik').children.last.text, 'Buch');
    await settle(tester);
  });

  testWidgets('Umschalt beim Loslassen löst als freie Anmerkung', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final buch = topicByText(ws, 'Buch');
    final from = topicCenter(tester, ws, 'Buch');
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await g.moveTo(from + const Offset(20, 10));
    await g.moveTo(from + const Offset(-60, 90));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await g.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(ws.current!.document.map.floatingTopics, contains(buch));
  });

  testWidgets('Esc bricht das Ziehen ab', (tester) async {
    final ws = await pumpAreole(tester);
    final buch = topicByText(ws, 'Buch');
    final from = topicCenter(tester, ws, 'Buch');
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await g.moveTo(from + const Offset(20, 10));
    await g.moveTo(topicCenter(tester, ws, 'Technik'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await g.up();
    await tester.pump();
    expect(ws.current!.document.parentOf(buch)!.text, 'Sonstiges');
  });

  testWidgets('Ziehen am Hauptthema verschiebt die Map', (tester) async {
    final ws = await pumpAreole(tester);
    final vp = ws.current!.canvas.viewport;
    final before = vp.offset;
    final root = ws.current!.document.map.root.text;
    await tester.dragFrom(topicCenter(tester, ws, root), const Offset(80, 30));
    await tester.pump();
    expect(vp.offset - before, const Offset(80, 30));
  });

  testWidgets('Leertaste bearbeitet am Textende', (tester) async {
    final ws = await pumpAreole(tester);
    await select(tester, topicCenter(tester, ws, 'Powerbank'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump();
    final field = tester.widget<TextField>(inlineEditor());
    expect(field.controller!.selection.baseOffset, 'Powerbank'.length);
    expect(field.controller!.selection.isCollapsed, isTrue);
  });

  testWidgets('Umschalt+Klick auf den Knopf klappt den ganzen Zweigbaum', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final kleidung = topicByText(ws, 'Kleidung');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tapAt(toggleCenter(tester, ws, 'Kleidung'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump(const Duration(milliseconds: 500));
    expect(kleidung.collapsed, isTrue);
    expect(topicByText(ws, 'oben').collapsed, isTrue);
    expect(ws.current!.canvas.layout[kleidung.id]!.hiddenCount, 4);
  });

  testWidgets('Tab = Unterzweig (Konzept), auch aus dem Editor heraus', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await select(tester, topicCenter(tester, ws, 'Duschgel'));
    await pressKeys(tester, LogicalKeyboardKey.tab);
    expect(doc.parentOf(doc.primary!)!.text, 'Duschgel');
    await tester.enterText(inlineEditor(), 'Shampoo');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(doc.parentOf(doc.primary!)!.text, 'Shampoo');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
  });

  testWidgets('Kürzel: Strg+B fett, Strg+0 100 %, Alt+Umschalt+. alle Ebenen', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    await select(tester, topicCenter(tester, ws, 'Duschgel'));
    await pressKeys(tester, LogicalKeyboardKey.keyB, ctrl: true);
    expect(topicByText(ws, 'Duschgel').font.bold, isTrue);
    await pressKeys(tester, LogicalKeyboardKey.digit0, ctrl: true);
    expect(tab.canvas.viewport.scale, 1);
    await pressKeys(tester, LogicalKeyboardKey.period, alt: true, shift: true);
    expect(topicByText(ws, 'Ski').collapsed, isFalse);
  });
}
