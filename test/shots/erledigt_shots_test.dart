// Screenshots der Aufgaben-Hervorhebung (erledigt grün, überfällig rosa) und
// des Abschnitts „Aufgabenanzeige" im Map-Kalender, hell/dunkel, breit/Handy:
//
//   flutter test test/shots/erledigt_shots_test.dart --dart-define=SHOTS=true
//
// → build/shots/erledigt_*.png. Mit AREOLE_SHOT_MAP=<Pfad einer Kopie> wird
// zusätzlich diese Map aufgenommen (erledigt_eigene_*.png), z. B. eine Kopie
// einer echten Packliste zum Vergleich mit einem Export der Referenz.

import 'dart:io';

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/calendar_dialog.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/shot_capture.dart';
import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

MindMap _read(String path) => MmapReader.read(File(path).readAsBytesSync());

void main() {
  setUpAll(loadAppFonts);

  Future<MapDocument> pump(
    WidgetTester tester,
    MindMap map, {
    required bool dark,
    Size size = const Size(1440, 900),
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ws = createWorkspace();
    ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    final doc = MapDocument(map: map, title: 'Packliste');
    ws.openDocument(doc);
    await tester.pumpWidget(shotApp(ws));
    await tester.pump();
    ws.current!.canvas.fitToView();
    await tester.pump(const Duration(milliseconds: 600));
    return doc;
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';
    testWidgets('Packliste $mode: grün, rosa, umgeschaltet', (tester) async {
      final map = _read('test/planning/fixtures/hervorhebung_ref17.mmap');
      final doc = await pump(tester, map, dark: dark);
      await captureApp(tester, 'erledigt_packliste_$mode');
      // Hut erledigt, Socken (gespeichertes Grün) und Ausweis zurück/erledigt.
      Topic t(String s) => map.allTopics.firstWhere((x) => x.text == s);
      doc.mutate('Fortschritt', () {
        t('Hut').task.percentage = 100;
        t('Socken').task.percentage = 0;
        t('Ausweis').task.percentage = 100;
      });
      await tester.pump(const Duration(milliseconds: 100));
      await captureApp(tester, 'erledigt_umgeschaltet_$mode');
    }, skip: !_shots);

    testWidgets('Map-Kalender: Aufgabenanzeige $mode', (tester) async {
      final map = _read('test/planning/fixtures/hervorhebung_ref17.mmap');
      final doc = await pump(tester, map, dark: dark);
      showMapCalendarDialog(tester.element(find.byType(MapCanvas)), doc);
      await tester.pumpAndSettle();
      await captureApp(tester, 'erledigt_dialog_$mode');
    }, skip: !_shots);
  }

  testWidgets('Handy: Packliste und Dialog', (tester) async {
    final map = _read('test/planning/fixtures/hervorhebung_ref17.mmap');
    final doc = await pump(tester, map, dark: false, size: const Size(390, 844));
    await captureApp(tester, 'erledigt_handy');
    showMapCalendarDialog(tester.element(find.byType(MapCanvas)), doc);
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Nur aufgerollte Zweige hervorheben'),
      find.byType(Scrollable).last,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await captureApp(tester, 'erledigt_handy_dialog');
  }, skip: !_shots);

  final own = Platform.environment['AREOLE_SHOT_MAP'];
  for (final dark in [false, true]) {
    testWidgets('eigene Map (${dark ? 'dunkel' : 'hell'})', (tester) async {
      await pump(tester, _read(own!), dark: dark, size: const Size(1600, 1900));
      await captureApp(tester, 'erledigt_eigene_${dark ? 'dunkel' : 'hell'}');
    }, skip: !_shots || own == null);
  }
}
