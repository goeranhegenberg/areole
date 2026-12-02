// Screenshots der Gestaltungs-Dialoge in der App (hell/dunkel, Desktop und
// Handy) und einer Map mit zugewiesenem Design der Referenz:
//
//   flutter test test/gestaltung/gestaltung_shots_test.dart --dart-define=SHOTS=true
// → build/shots/gestaltung_app_*.png

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/gestaltung/background_dialog.dart';
import 'package:areole/features/gestaltung/design_editor.dart';
import 'package:areole/features/gestaltung/design_files.dart';
import 'package:areole/features/gestaltung/image_collection.dart';
import 'package:areole/features/gestaltung/smart_fill_dialog.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image =
        await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/gestaltung_app_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}

Topic _t(String text) => Topic(id: newMmapId(), text: text);

MindMap _map() {
  final m = MmapTemplate.newMap(rootText: 'Radreise Ostsee');
  Topic item(String n, String g) => _t(n)
    ..properties.add(CustomProperty(name: 'Gewicht', value: g, type: 'number'));
  m.root.children.addAll([
    _t('Packen')
      ..task.percentage = 0
      ..children.addAll([
        item('Zelt', '2.4')..task.percentage = 100,
        item('Kocher', '0.4')..task.percentage = 0,
      ]),
    _t('Route')..children.addAll([_t('Rostock'), _t('Usedom')]),
    _t('Budget'),
  ]);
  return m;
}

Future<MapDocument> _pump(WidgetTester tester, Size size, double dpr,
    {required bool dark, MindMap? map}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  final Workspace ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final doc = MapDocument(map: map ?? _map(), title: 'Radreise Ostsee');
  ws.openDocument(doc);
  await tester.pumpWidget(
      RepaintBoundary(key: _shotKey, child: AreoleApp(workspace: ws)));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return doc;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadAppFonts);

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';
    for (final (dev, size, dpr) in [
      ('desktop', const Size(1440, 900), 1.0),
      ('handy', const Size(390, 844), 2.0),
    ]) {
      testWidgets('Design-Editor $dev $mode', (tester) async {
        final doc = await _pump(tester, size, dpr, dark: dark);
        doc.select(doc.map.root.children.first.id);
        showDesignEditor(tester.element(find.byType(MapCanvas)), doc,
            onSaveDesign: () {});
        await _settle(tester);
        // Eine Änderung: Hauptzweige als Kapsel in Rosa.
        await tester.tap(find.byKey(const Key('design-shape-capsule')));
        await _settle(tester);
        await tester.tap(find.byKey(const Key('design-fill-ffffcccc')));
        await _settle(tester);
        expect(doc.map.style!.main.fillColor, 0xffffcccc);
        await _capture(tester, 'editor_${dev}_$mode');
      }, skip: !_enabled);

      testWidgets('Smart Fill $dev $mode', (tester) async {
        final doc = await _pump(tester, size, dpr, dark: dark);
        doc.select(doc.map.root.children.first.children.first.id);
        showSmartFillDialog(tester.element(find.byType(MapCanvas)), doc);
        await _settle(tester);
        await tester.enterText(
            find.byKey(const Key('smartfill-property-0')), 'Gewicht');
        await tester.enterText(find.byKey(const Key('smartfill-value-0')), '2');
        await _settle(tester);
        await _capture(tester, 'smartfill_${dev}_$mode');
      }, skip: !_enabled);

      testWidgets('Map-Hintergrund und Sammlung $dev $mode', (tester) async {
        final doc = await _pump(tester, size, dpr, dark: dark);
        final ctx = tester.element(find.byType(MapCanvas));
        showBackgroundDialog(ctx, doc);
        await _settle(tester);
        await _capture(tester, 'hintergrund_${dev}_$mode');
        await tester.tap(find.byKey(const Key('bg-collection')));
        await _settle(tester);
        await _capture(tester, 'sammlung_${dev}_$mode');
      }, skip: !_enabled);
    }

    testWidgets('Map mit Design der Referenz (Weltraum) $mode',
        (tester) async {
      final dir = installedDesignDir();
      if (dir == null) return;
      final doc = await _pump(tester, const Size(1440, 900), 1, dark: dark);
      await tester.runAsync(() async {
        assignDesignBytes(doc,
            File('${dir.path}/Motiv - Weltraum.mmas').readAsBytesSync(),
            'Motiv - Weltraum');
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await _settle(tester);
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
      await _settle(tester);
      await _capture(tester, 'weltraum_$mode');
    }, skip: !_enabled);

    testWidgets('Sammlung Hintergründe $mode', (tester) async {
      final doc = await _pump(tester, const Size(1440, 900), 1, dark: dark);
      final ctx = tester.element(find.byType(MapCanvas));
      showImageCollection(ctx, backgroundsFirst: true);
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 500)));
      await _settle(tester);
      expect(doc.map.backgroundImage, isNull);
      await _capture(tester, 'sammlung_hintergruende_$mode');
    }, skip: !_enabled);
  }
}
