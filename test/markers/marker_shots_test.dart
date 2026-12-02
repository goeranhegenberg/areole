// Screenshots für Markierungen, Aufgaben und Abhak-Modus nach build/shots/.
//
//   flutter test test/markers/marker_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/design/areole_theme.dart';
import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/packing/packing_mode.dart';
import 'package:areole/features/packing/packing_view.dart';
import 'package:areole/features/shell/commands.dart';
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

Future<Workspace> _pump(
  WidgetTester tester, {
  required Size size,
  required double dpr,
  required bool dark,
  MindMap? map,
  String title = 'Winter Schweden',
  String? select,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  debugDisableShadows = false;
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final m = map ?? SampleMaps.winterSweden();
  final doc = MapDocument(map: m, title: title);
  final target = select == null
      ? m.root
      : m.allTopics.firstWhere((t) => t.text == select);
  doc.select(target.id);
  ws.openDocument(doc);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: AreoleApp(workspace: ws),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 600));
  return ws;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Packliste mit Aufgabeninfo-Beispielen (Termine, Ressourcen, überfällig).
MindMap _taskMap() {
  final m = SampleMaps.winterSweden();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final lampe = m.allTopics.firstWhere((t) => t.text == 'Stirnlampe');
  lampe.task
    ..startDate = today.subtract(const Duration(days: 9))
    ..dueDate = today.subtract(const Duration(days: 2))
    ..resources = ['Göran', 'Robin'];
  final pass = m.allTopics.firstWhere((t) => t.text == 'Reisepass');
  pass.task
    ..dueDate = today.add(const Duration(days: 12))
    ..effortMinutes = 90
    ..milestone = true;
  return m;
}

void main() {
  setUpAll(loadAppFonts);

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';

    testWidgets('Symbol-Bibliothek $mode', (tester) async {
      tester.view.physicalSize = const Size(980, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: _shotKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAreoleTheme(dark ? Brightness.dark : Brightness.light),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final i in StockIcons.catalog)
                      SizedBox(
                        width: 150,
                        child: Row(
                          children: [
                            StockIconView(i.urn, size: 32),
                            const SizedBox(width: 6),
                            StockIconView(i.urn, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                i.label,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await _capture(tester, 'marker_icons_$mode');
    }, skip: !_enabled);

    testWidgets('Markierungs-Register Desktop $mode', (tester) async {
      final m = SampleMaps.winterSweden();
      final ws = await _pump(
        tester,
        size: const Size(1440, 900),
        dpr: 1,
        dark: dark,
        map: m,
        select: 'Stirnlampe',
      );
      ws.sidebarPanel = SidebarPanels.markers;
      await _settle(tester);
      await _capture(tester, 'markierungen_desktop_$mode');
    }, skip: !_enabled);

    testWidgets('Aufgaben-Register Desktop $mode', (tester) async {
      final ws = await _pump(
        tester,
        size: const Size(1440, 900),
        dpr: 1,
        dark: dark,
        map: _taskMap(),
        select: 'Stirnlampe',
      );
      ws.sidebarPanel = SidebarPanels.task;
      ws.current!.canvas.centerOnTopic(
        ws.current!.document.map.allTopics
            .firstWhere((t) => t.text == 'Stirnlampe')
            .id,
      );
      await _settle(tester);
      await _capture(tester, 'aufgabe_desktop_$mode');
    }, skip: !_enabled);

    testWidgets('Abhak-Modus Desktop $mode', (tester) async {
      final m = MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap'));
      final ws = await _pump(
        tester,
        size: const Size(1440, 900),
        dpr: 1,
        dark: dark,
        map: m,
        title: '2025_Winter_Schweden',
      );
      final tab = ws.current!;
      final ctx = CommandContext(ws, tester.element(find.byType(Scaffold)));
      final packing = PackingMode.of(tab);
      setPackingActive(ctx, packing, true);
      // Ein paar Einträge abhaken (erste Hälfte des ersten Hauptzweigs).
      final first = tab.document.map.root.children.first;
      var n = 0;
      for (final t in first.descendants.where((t) => t.children.isEmpty)) {
        if (n++ > 4) break;
        packing.toggle(t.id);
      }
      await _settle(tester);
      await _capture(tester, 'packen_desktop_$mode');
      packing.listView = true;
      await _settle(tester);
      await _capture(tester, 'packen_desktop_liste_$mode');
    }, skip: !_enabled || packlistenSkip != null);

    testWidgets('Abhak-Modus Handy $mode', (tester) async {
      final m = MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap'));
      final ws = await _pump(
        tester,
        size: const Size(390, 844),
        dpr: 2,
        dark: dark,
        map: m,
        title: '2025_Winter_Schweden',
      );
      await tester.tap(find.byKey(const Key('mobile-packing')));
      await _settle(tester);
      final tab = ws.current!;
      final packing = PackingMode.of(tab);
      expect(packing.active, isTrue);
      expect(packing.listView, isTrue, reason: 'Handy startet mit Liste');
      // Drei Einträge per Tippen abhaken.
      final items = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('packing-item-'),
      );
      for (var i = 0; i < 3; i++) {
        await tester.tap(items.at(i));
        await tester.pump(const Duration(milliseconds: 200));
      }
      await _settle(tester);
      await _capture(tester, 'packen_handy_liste_$mode');
      packing.listView = false;
      await _settle(tester);
      await _capture(tester, 'packen_handy_map_$mode');
    }, skip: !_enabled || packlistenSkip != null);

    testWidgets('Markierungs-Register Handy $mode', (tester) async {
      await _pump(
        tester,
        size: const Size(390, 844),
        dpr: 2,
        dark: dark,
        select: 'Laptop',
      );
      await tester.tap(find.byKey(const Key('mobile-properties')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('panel-tab-markers')));
      await _settle(tester);
      await _capture(tester, 'markierungen_handy_$mode');
    }, skip: !_enabled);
  }
}
