// Bedienung der Struktur-Elemente auf der Fläche wie die Referenz:
// Verbindung per Strg+Umschalt+R und Klick, Ziehen von Kontrollpunkten und
// Endpunkten, Auswahl/Entf/Kontextmenü, Beschriftung per Doppelklick,
// Hauptzweig per Ziehpunkt frei positionieren, Anmerkung verschieben,
// Pinsel und das Format-Register.

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/sidebar_panels.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_harness.dart';
import '../support/structure_sample.dart';
import '../support/test_fonts.dart';

Future<Workspace> pumpStructure(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = ThemeMode.light;
  ws.openDocument(MapDocument(map: structureSample(), title: 'Radreise'));
  ws.sidebarPanel = SidebarPanels.format;
  await tester.pumpWidget(AreoleApp(workspace: ws));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return ws;
}

Offset screen(WidgetTester tester, Workspace ws, Offset map) =>
    tester.getTopLeft(find.byType(MapCanvas)) +
    ws.current!.canvas.viewport.toScreen(map);

/// Scrollt das Format-Register, bis [f] gebaut und sichtbar ist.
Future<void> reveal(WidgetTester tester, Finder f) async {
  await tester.dragUntilVisible(
    f,
    find.byKey(const Key('format-panel')),
    const Offset(0, -120),
  );
  await tester.pump();
}

Future<void> pause(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 500));

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Strg+Umschalt+R und Klick auf Ziel verbindet zwei Zweige', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final doc = ws.current!.document;
    final st = ws.current!.canvas.structure;
    await tester.tapAt(topicCenter(tester, ws, 'Flickzeug'));
    await pause(tester);
    await pressKeys(tester, LogicalKeyboardKey.keyR, ctrl: true, shift: true);
    expect(st.toolActive, isTrue);
    expect(st.toolFromId, topicByText(ws, 'Flickzeug').id);
    await tester.tapAt(topicCenter(tester, ws, 'Isomatte'));
    await pause(tester);
    expect(st.toolActive, isFalse);
    final r = doc.map.relationships.last;
    expect((r.fromId, r.toId),
        (topicByText(ws, 'Flickzeug').id, topicByText(ws, 'Isomatte').id));
    expect(st.selectedRelationshipId, r.id);
    // Rückgängig entfernt die Verbindung wieder.
    await pressKeys(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    expect(doc.map.relationships.length, 2);
    await settle(tester);
  });

  testWidgets('Werkzeug: vom ersten zum zweiten Zweig ziehen, Esc bricht ab', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final doc = ws.current!.document;
    final st = ws.current!.canvas.structure;
    doc.clearSelection();
    await pressKeys(tester, LogicalKeyboardKey.keyR, ctrl: true, shift: true);
    expect(st.toolActive, isTrue);
    final g = await tester.startGesture(
      topicCenter(tester, ws, 'Schlafsack'),
      kind: PointerDeviceKind.mouse,
    );
    await g.moveTo(topicCenter(tester, ws, 'Essen'));
    await tester.pump();
    expect(st.toolPointer, isNotNull);
    await g.up();
    await tester.pump();
    expect(doc.map.relationships.length, 3);
    expect(doc.map.relationships.last.toId, topicByText(ws, 'Essen').id);
    // Esc bricht ein neues Werkzeug ab.
    await pressKeys(tester, LogicalKeyboardKey.keyR, ctrl: true, shift: true);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(st.toolActive, isFalse);
    await settle(tester);
  });

  testWidgets('Klick wählt die Verbindung, Kontrollpunkt ziehen formt sie', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final c = ws.current!.canvas;
    final doc = ws.current!.document;
    final r = doc.map.relationships.last;
    final g = c.layout.relationshipById(r.id)!;
    await tester.tapAt(screen(tester, ws, g.mid));
    await pause(tester);
    expect(c.structure.selectedRelationshipId, r.id);
    expect(doc.selection, isEmpty);
    // Anfasser sichtbar: Start, Ende, zwei Kontrollpunkte.
    expect(c.structure.handles().length, 4);
    // Anfasser des Kontrollpunkts (Referenz-Design: Scheitel der Kurve).
    final from = screen(tester, ws, g.h1);
    final gesture =
        await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await gesture.moveTo(from + const Offset(10, -10));
    await gesture.moveTo(from + const Offset(40, -60));
    await tester.pump();
    expect(c.structure.previewRelationship(), isNotNull);
    await gesture.up();
    await tester.pump();
    final now = doc.map.relationships.last;
    expect(now.manualRoute, isTrue);
    final g2 = c.layout.relationshipById(r.id)!;
    expect((g2.h1 - (g.h1 + const Offset(40, -60) / c.viewport.scale)).distance,
        lessThan(2));
    // Einmal Rückgängig = ganze Geste.
    doc.undo();
    expect(doc.map.relationships.last.manualRoute, isFalse);
    await settle(tester);
  });

  testWidgets('Endpunkt auf anderen Zweig ziehen hängt die Verbindung um', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final c = ws.current!.canvas;
    final doc = ws.current!.document;
    final r = doc.map.relationships.last;
    c.structure.selectRelationship(r.id);
    await tester.pump();
    final g = c.layout.relationshipById(r.id)!;
    final from = screen(tester, ws, g.p3);
    final gesture =
        await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await gesture.moveTo(from + const Offset(10, 10));
    await gesture.moveTo(topicCenter(tester, ws, 'Ersatzschlauch'));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(doc.map.relationships.last.toId,
        topicByText(ws, 'Ersatzschlauch').id);
    await settle(tester);
  });

  testWidgets('Entf löscht die ausgewählte Verbindung bzw. Umrandung', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final c = ws.current!.canvas;
    final doc = ws.current!.document;
    c.structure.selectRelationship(doc.map.relationships.first.id);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(doc.map.relationships.length, 1);
    c.structure.selectBoundary(doc.map.boundaries.first.topicId);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(doc.map.boundaries.length, 2);
    // Kein Zweig wurde gelöscht.
    expect(topicByText(ws, 'Fahrrad').children.length, 3);
    await settle(tester);
  });

  testWidgets('Rechtsklick auf Verbindung: Kontextmenü wie die Referenz', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final c = ws.current!.canvas;
    final doc = ws.current!.document;
    final r = doc.map.relationships.last;
    final g = c.layout.relationshipById(r.id)!;
    final at = screen(tester, ws, g.mid);
    final gesture = await tester.startGesture(
      at,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    Finder inMenu(Finder f) => find.descendant(
          of: find.byType(PopupMenuItem<VoidCallback>),
          matching: f,
        );
    expect(inMenu(find.text('Umkehren')), findsOneWidget);
    expect(inMenu(find.text('Automatisch anpassen')), findsOneWidget);
    final menuItem = find.descendant(
      of: find.byType(PopupMenuItem<VoidCallback>),
      matching: find.text('Rechtwinklig'),
    );
    expect(menuItem, findsOneWidget);
    expect(inMenu(find.textContaining('Springen zu')), findsNWidgets(2));
    await tester.tap(menuItem);
    await tester.pumpAndSettle();
    expect(doc.map.relationships.last.lineShape,
        RelationshipLineShape.rightAngle);
  });

  testWidgets('Doppelklick auf Verbindung bearbeitet die Beschriftung', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final c = ws.current!.canvas;
    final doc = ws.current!.document;
    final r = doc.map.relationships.last;
    final at = screen(tester, ws, c.layout.relationshipById(r.id)!.mid);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(at);
    await tester.pump();
    await tester.pump();
    expect(c.structure.editingLabelId, r.id);
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Beschriftung',
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, 'Werkzeug teilen');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(doc.map.relationships.last.label, 'Werkzeug teilen');
    expect(c.structure.editingLabelId, isNull);
    await settle(tester);
  });

  testWidgets('Ziehpunkt verschiebt Hauptzweig frei, Position zurücksetzen', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final c = ws.current!.canvas;
    final doc = ws.current!.document;
    final team = topicByText(ws, 'Team');
    await tester.tapAt(topicCenter(tester, ws, 'Team'));
    await pause(tester);
    final pin = c.structure.mainPinHandle()!;
    final before = c.layout[team.id]!.rect;
    final from = screen(tester, ws, pin.center);
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await g.moveTo(from + const Offset(10, 10));
    await g.moveTo(from + const Offset(80, 120));
    await tester.pump();
    expect(c.structure.previewMainRect(), isNotNull);
    await g.up();
    await tester.pump();
    expect(team.offsetPinned, isTrue);
    final after = c.layout[team.id]!.rect;
    final moved = (after.topLeft - before.topLeft) * c.viewport.scale;
    expect((moved - const Offset(80, 120)).distance, lessThan(6));
    // Rechtsklick-Befehl „Position zurücksetzen".
    await ws.commands['structure.resetPosition']!.run(
      CommandContext(ws, tester.element(find.byType(MapCanvas))),
    );
    expect(team.offsetPinned, isFalse);
    expect(doc.canUndo, isTrue);
    await settle(tester);
  });

  testWidgets('Anmerkung ziehen verschiebt sie am Zweig (bleibt Callout)', (
    tester,
  ) async {
    final ws = await pumpStructure(tester);
    final c = ws.current!.canvas;
    final owner = topicByText(ws, 'Kettenöl');
    final callout = owner.callouts.single;
    final from = screen(tester, ws, c.layout[callout.id]!.rect.center);
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await g.moveTo(from + const Offset(10, 10));
    await g.moveTo(from + const Offset(60, 50));
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(owner.callouts, contains(callout));
    expect(callout.offsetX, isNotNull);
    final box = c.layout[callout.id]!;
    final expected = c.viewport.toMap(from + const Offset(60, 50) -
        tester.getTopLeft(find.byType(MapCanvas)));
    // Der Platzbedarf der Anmerkung verschiebt den Besitzer mit; die
    // Nachführung gleicht das aus – die Anmerkung liegt unter dem Zeiger.
    expect((box.rect.center - expected).distance, lessThanOrEqualTo(2));
    await settle(tester);
  });

  testWidgets('Format-Register: Form, Füllfarbe, Pinsel', (tester) async {
    final ws = await pumpStructure(tester);
    final doc = ws.current!.document;
    final route = topicByText(ws, 'Route');
    await tester.tapAt(topicCenter(tester, ws, 'Route'));
    await pause(tester);
    expect(find.byKey(const Key('format-panel')), findsOneWidget);
    await tester.tap(find.byKey(const Key('shape-capsule')));
    await tester.pump();
    expect(route.shape, TopicShape.capsule);
    await reveal(tester, find.byKey(const Key('fill-ffe6f2e8')));
    await tester.tap(find.byKey(const Key('fill-ffe6f2e8')));
    await tester.pump();
    expect(route.fillColor, 0xffe6f2e8);
    // Pinsel: Format von „Route" auf „Team" übertragen.
    await reveal(tester, find.byKey(const Key('format-brush')));
    await tester.tap(find.byKey(const Key('format-brush')));
    await tester.pump();
    await tester.tapAt(topicCenter(tester, ws, 'Team'));
    await pause(tester);
    final team = topicByText(ws, 'Team');
    expect((team.shape, team.fillColor), (TopicShape.capsule, 0xffe6f2e8));
    expect(doc.primaryId, team.id);
    await settle(tester);
  });

  testWidgets('Format-Register für Verbindung und Umrandung', (tester) async {
    final ws = await pumpStructure(tester);
    final c = ws.current!.canvas;
    final doc = ws.current!.document;
    c.structure.selectRelationship(doc.map.relationships.first.id);
    await tester.pump();
    await tester.tap(find.byKey(const Key('rel-end-diamond')));
    await tester.pump();
    expect(doc.map.relationships.first.endArrow, ArrowHead.diamond);
    await reveal(tester, find.byKey(const Key('rel-dash-longDash')));
    await tester.tap(find.byKey(const Key('rel-dash-longDash')));
    await tester.pump();
    expect(doc.map.relationships.first.dash, LineDash.longDash);
    c.structure.selectBoundary(doc.map.boundaries.first.topicId);
    await tester.pump();
    await tester.tap(find.byKey(const Key('bnd-shape-zigzag')));
    await tester.pump();
    expect(doc.map.boundaries.first.shape, BoundaryShape.zigzag);
    await settle(tester);
  });
}
