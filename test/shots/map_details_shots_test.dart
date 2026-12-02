// Screenshots der Map-Details (Abhängigkeiten, frei positionierter
// Hauptzweig, Anmerkung) in der echten Shell:
//
//   flutter test test/shots/map_details_shots_test.dart --dart-define=SHOTS=true
//
// → build/shots/mapdetails_*.png

import 'dart:io';

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/layout/structure_geometry.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/shot_capture.dart';
import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

MindMap _read(String path) => MmapReader.read(File(path).readAsBytesSync());

void main() {
  setUpAll(loadAppFonts);

  Future<void> pump(WidgetTester tester, MindMap map, String title) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ws = createWorkspace();
    ws.themeMode = ThemeMode.light;
    ws.openDocument(MapDocument(map: map, title: title));
    await tester.pumpWidget(shotApp(ws));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('Abhängigkeiten: Symbol, Auswahl, Kontextmenü', (tester) async {
    final map = _read('test/planning/fixtures/abhaengigkeiten_ref17.mmap');
    await pump(tester, map, 'Abhängigkeiten');
    await captureApp(tester, 'mapdetails_abhaengigkeiten');
    final ws = (tester.widget(find.byType(AreoleApp)) as AreoleApp).workspace;
    final c = ws.current!.canvas;
    final g = c.layout.relationships.first;
    final at = tester.getTopLeft(find.byType(MapCanvas)) +
        c.viewport.toScreen(dependencyIconRect(g.mid, g.p0, g.p3).center);
    final gesture = await tester.startGesture(
      at,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    await captureApp(tester, 'mapdetails_abhaengigkeit_menue');
    await tester.tapAt(const Offset(5, 450));
    await tester.pumpAndSettle();
  }, skip: !_shots);

  testWidgets('Frei positionierter Hauptzweig und freie Anmerkung', (
    tester,
  ) async {
    final map = _read('test/fixtures/packlisten/2015_Schweden_drei Wochen.mmap');
    map.root.children.firstWhere((t) => t.text == 'Schlafzeug')
      ..offsetX = 40
      ..offsetY = -30
      ..offsetPinned = true;
    await pump(tester, map, 'Schweden');
    await captureApp(tester, 'mapdetails_frei_positioniert');
  }, skip: !_shots || packlistenSkip != null);

  testWidgets('Auswahl, Einklapp-Knopf und Zähler bei 200 %', (tester) async {
    final map = _read('test/fixtures/packlisten/2023_Winterzelten.mmap');
    final eltern = map.root.children.firstWhere((t) => t.text == 'von Eltern');
    eltern.children.firstWhere((t) => t.text == 'Kleidung').collapsed = true;
    await pump(tester, map, 'Winterzelten');
    final ws = (tester.widget(find.byType(AreoleApp)) as AreoleApp).workspace;
    final c = ws.current!.canvas;
    ws.current!.document.select(eltern.id);
    c.viewport.setScale(2);
    c.centerOnTopic(eltern.id);
    await tester.pump(const Duration(milliseconds: 600));
    await captureApp(tester, 'mapdetails_auswahl_200');
  }, skip: !_shots || packlistenSkip != null);
}
