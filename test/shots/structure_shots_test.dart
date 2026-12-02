// Screenshots der Struktur- und Format-Funktionen nach build/shots/:
// Verbindung mit Anfassern, Umrandungen, Anmerkungen, Format-Register,
// Map-Design-Galerie und alle Designs – hell/dunkel, Desktop und Handy.
//
//   flutter test test/shots/structure_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/canvas/map_design.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/format/design_gallery.dart';
import 'package:areole/features/format/format_ops.dart';
import 'package:areole/features/shell/sidebar_panels.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/structure_sample.dart';
import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

class _Device {
  const _Device(this.name, this.size, this.dpr);
  final String name;
  final Size size;
  final double dpr;
}

const _desktop = _Device('desktop', Size(1440, 900), 1);
const _phone = _Device('phone', Size(390, 844), 2);

Future<(Workspace, MapDocument)> _pump(
  WidgetTester tester,
  _Device d, {
  required bool dark,
  MindMap? map,
  String? designId,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  debugDisableShadows = false;
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final m = map ?? structureSample();
  if (designId != null) m.designId = designId;
  final doc = MapDocument(map: m, title: 'Radreise Ostsee');
  ws.openDocument(doc);
  ws.sidebarPanel = SidebarPanels.format;
  await tester.pumpWidget(
    RepaintBoundary(key: _shotKey, child: AreoleApp(workspace: ws)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 600));
  return (ws, doc);
}

Topic _byText(MindMap m, String text) => m.allTopics
    .expand((t) => [t, ...t.callouts])
    .firstWhere((t) => t.text == text);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadAppFonts);

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';

    testWidgets('Verbindung mit Anfassern desktop $mode', (tester) async {
      final (ws, doc) = await _pump(tester, _desktop, dark: dark);
      final rel = doc.map.relationships.last;
      ws.current!.canvas.structure.selectRelationship(rel.id);
      await _settle(tester);
      await _capture(tester, 'struktur_verbindung_desktop_$mode');
    }, skip: !_enabled);

    testWidgets('Umrandung desktop $mode', (tester) async {
      final (ws, doc) = await _pump(tester, _desktop, dark: dark);
      final b = doc.map.boundaries[1];
      ws.current!.canvas.structure.selectBoundary(b.topicId);
      await _settle(tester);
      await _capture(tester, 'struktur_umrandung_desktop_$mode');
    }, skip: !_enabled);

    testWidgets('Format-Register Zweig desktop $mode', (tester) async {
      final (_, doc) = await _pump(tester, _desktop, dark: dark);
      doc.select(_byText(doc.map, 'Fahrrad').id);
      await _settle(tester);
      await _capture(tester, 'format_register_desktop_$mode');
    }, skip: !_enabled);

    testWidgets('Anmerkungen desktop $mode', (tester) async {
      final (_, doc) = await _pump(tester, _desktop, dark: dark);
      doc.select(_byText(doc.map, 'Vorher nachkaufen!').id);
      await _settle(tester);
      await _capture(tester, 'struktur_callout_desktop_$mode');
    }, skip: !_enabled);

    testWidgets('Design-Galerie desktop $mode', (tester) async {
      final (_, doc) = await _pump(tester, _desktop, dark: dark);
      final ctx = tester.element(find.byType(MapCanvas));
      showDesignGallery(ctx, doc);
      await _settle(tester);
      await _capture(tester, 'design_galerie_desktop_$mode');
    }, skip: !_enabled);

    testWidgets('Handy Verbindung $mode', (tester) async {
      final (ws, doc) = await _pump(tester, _phone, dark: dark);
      ws.current!.canvas.structure
          .selectRelationship(doc.map.relationships.first.id);
      await _settle(tester);
      await _capture(tester, 'struktur_verbindung_phone_$mode');
    }, skip: !_enabled);

    testWidgets('Handy Format-Register $mode', (tester) async {
      final (_, doc) = await _pump(tester, _phone, dark: dark);
      doc.select(_byText(doc.map, 'Route').id);
      await _settle(tester);
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await _settle(tester);
      await _capture(tester, 'format_register_phone_$mode');
    }, skip: !_enabled);
  }

  for (final design in MapDesigns.builtIn) {
    for (final dark in [false, true]) {
      final mode = dark ? 'dunkel' : 'hell';
      testWidgets('Design ${design.id} $mode', (tester) async {
        final (_, doc) = await _pump(tester, _desktop, dark: dark);
        applyDesign(doc, design);
        doc.select(_byText(doc.map, 'Team').id);
        await _settle(tester);
        await _capture(tester, 'design_${design.id}_desktop_$mode');
      }, skip: !_enabled);
    }
  }

  testWidgets('Werkzeug Verbindung + frei positionierter Hauptzweig',
      (tester) async {
    final map = structureSample();
    _byText(map, 'Kosten')
      ..offsetX = 40
      ..offsetY = 70
      ..offsetPinned = true;
    final (ws, doc) = await _pump(tester, _desktop, dark: false, map: map);
    final c = ws.current!.canvas;
    doc.select(_byText(doc.map, 'Kosten').id);
    c.structure.startTool(fromId: _byText(doc.map, 'Isomatte').id);
    final target = c.layout[_byText(doc.map, 'Fähre').id]!.rect.center;
    c.setHover(_byText(doc.map, 'Fähre').id, null);
    c.structure.setToolPointer(target);
    await _settle(tester);
    await _capture(tester, 'struktur_werkzeug_desktop_hell');
  }, skip: !_enabled);

  testWidgets('Umrandungsformen', (tester) async {
    final map = structureSample();
    final shapes = [
      BoundaryShape.zigzag,
      BoundaryShape.waves,
      BoundaryShape.rectangle,
      BoundaryShape.summaryElbow,
      BoundaryShape.lines,
    ];
    map.boundaries.clear();
    final mains = map.root.children;
    for (var i = 0; i < mains.length; i++) {
      map.boundaries.add(Boundary(topicId: mains[i].id, shape: shapes[i]));
    }
    await _pump(tester, _desktop, dark: false, map: map);
    await _settle(tester);
    await _capture(tester, 'struktur_umrandungsformen_desktop_hell');
  }, skip: !_enabled);

  testWidgets('Packliste mit Anmerkung (2023_Winterzelten)', (tester) async {
    final map = MmapReader.read(
      File('test/fixtures/packlisten/2023_Winterzelten.mmap').readAsBytesSync(),
    );
    final (ws, _) = await _pump(tester, _desktop, dark: false, map: map);
    final c = ws.current!.canvas;
    final callout = c.layout.paintOrder
        .firstWhere((b) => b.topic.callouts.isNotEmpty);
    c.viewport.set(1, Offset.zero);
    c.centerOnTopic(callout.id);
    await _settle(tester);
    await _capture(tester, 'struktur_callout_packliste_desktop_hell');
  }, skip: !_enabled || packlistenSkip != null);
}
