// Screenshots „Ansichten 2" nach build/shots/ansichten2/: Power-Filter mit
// Aufgabeninfo/Eigenschaften und gespeicherten Abfragen, Power-Auswahl,
// Spezialauswahl, Ein-/Ausblenden, Map-Statistik, Fenster teilen,
// Mini-Ansicht, Folienansicht, Analyseansicht – hell/dunkel, Desktop/Handy.
//
//   flutter test test/shots/ansichten2_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/analysis/analysis_actions.dart';
import 'package:areole/features/analysis/analysis_dialogs.dart';
import 'package:areole/features/analysis/analysis_logic.dart';
import 'package:areole/features/analysis/analysis_view.dart';
import 'package:areole/features/filter/filter_bar.dart';
import 'package:areole/features/filter/filter_controller.dart';
import 'package:areole/features/filter/saved_queries.dart';
import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/features/present/slide_actions.dart';
import 'package:areole/features/present/slides_view.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/select/select_dialogs.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/views/element_visibility.dart';
import 'package:areole/features/views/map_statistics.dart';
import 'package:areole/features/views/mini_view.dart';
import 'package:areole/features/views/register_views.dart';
import 'package:areole/features/views/split_view.dart';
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
  debugDisableShadows = false;
  await tester.pump();
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/ansichten2/$name.png');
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

Topic _t(MindMap m, String text) =>
    m.allTopics.firstWhere((t) => t.text == text);

Future<Workspace> _pump(
  WidgetTester tester,
  _Device d, {
  required bool dark,
  String select = 'Stirnlampe',
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final map = SampleMaps.winterSweden();
  // Etwas Aufgabeninfo für Filter und Analyse.
  _t(map, 'Stirnlampe').task
    ..startDate = DateTime(2026, 11, 16)
    ..dueDate = DateTime(2026, 11, 20)
    ..durationMinutes = 5 * 8 * 60
    ..resources = ['Göran'];
  _t(map, 'Reisepass').task
    ..dueDate = DateTime(2026, 11, 2)
    ..milestone = true;
  final doc = MapDocument(map: map, title: 'Winter Schweden');
  doc.select(_t(map, select).id);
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
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

BuildContext _ctx(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
  });

  for (final d in [_desktop, _phone]) {
    for (final dark in [false, true]) {
      final mode = dark ? 'dunkel' : 'hell';
      final suffix = '${d.name}_$mode';
      final phone = d == _phone;

      testWidgets('Power-Filter $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        saveQuery(
          tab.document,
          'Wichtig + Notizen',
          TopicFilter(
            priorities: {1},
            properties: {QueryProperty.notes},
          ).toQuery(),
        );
        final f = FilterController.of(tab);
        f.update((x) {
          x
            ..priorities.add(1)
            ..end = QueryDate.thisWeek
            ..properties.add(QueryProperty.notes)
            ..matchAll = false;
        });
        if (phone) {
          // Handy: Register im Bottom-Sheet.
          ws.sidebarPanel = kFilterPanelId;
        } else {
          ws.sidebarPanel = kFilterPanelId;
        }
        await _settle(tester);
        final aufgaben = find.byKey(const Key('filter-section-Aufgabeninfo'));
        if (aufgaben.evaluate().isNotEmpty) {
          await tester.ensureVisible(aufgaben);
          await tester.tap(aufgaben);
          await _settle(tester);
          final eig = find.byKey(
            const Key('filter-section-Weitere Eigenschaften'),
          );
          await tester.ensureVisible(eig);
          await tester.tap(eig);
          await _settle(tester);
        }
        await _capture(tester, 'power_filter_$suffix');
      }, skip: !_enabled);

      testWidgets('Power-Auswahl und Spezialauswahl $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final doc = ws.current!.document;
        final ctx = _ctx(tester);
        showPowerSelect(ctx, doc, initial: TopicFilter(priorities: {1}));
        await _settle(tester);
        await _capture(tester, 'power_auswahl_$suffix');
        await tester.tap(find.byKey(const Key('power-select-matching')));
        await _settle(tester);
        await _capture(tester, 'power_auswahl_ergebnis_$suffix');
        showSpecialSelect(_ctx(tester), doc);
        await _settle(tester);
        await _capture(tester, 'spezialauswahl_$suffix');
      }, skip: !_enabled);

      testWidgets('Ein-/Ausblenden und Statistik $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final doc = ws.current!.document;
        setElementHidden(doc, MapElementClass.icons, true);
        setElementHidden(doc, MapElementClass.relationships, true);
        setElementHidden(doc, MapElementClass.floatingTopics, true);
        await _settle(tester);
        ws.current!.canvas.fitToView();
        await _settle(tester);
        await _capture(tester, 'ausgeblendet_map_$suffix');
        showElementVisibility(_ctx(tester), doc);
        await _settle(tester);
        await _capture(tester, 'einblenden_dialog_$suffix');
        Navigator.of(_ctx(tester)).pop();
        await _settle(tester);
        showMapStatistics(_ctx(tester), doc.map, title: doc.title);
        await _settle(tester);
        await _capture(tester, 'statistik_$suffix');
      }, skip: !_enabled);

      testWidgets('Fenster teilen und Mini-Ansicht $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        SplitViewState.of(tab)
          ..split(phone ? SplitMode.horizontal : SplitMode.vertical)
          ..showInSecond(kOutlineViewId);
        await _settle(tester);
        await _capture(tester, 'geteilt_gliederung_$suffix');
        SplitViewState.of(tab).showInSecond('map');
        await _settle(tester);
        SplitViewState.of(tab).secondCanvas.viewport.setScale(1.4);
        await _settle(tester);
        await _capture(tester, 'geteilt_map_$suffix');
        SplitViewState.of(tab).split(SplitMode.none);
        await _settle(tester);
        MiniViewState.of(tab).visible = true;
        tab.canvas.viewport.setScale(1.6);
        await _settle(tester);
        await _capture(tester, 'mini_ansicht_$suffix');
      }, skip: !_enabled);

      testWidgets('Folien $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        final doc = tab.document;
        autoCreateSlides(doc);
        final s = createSlide(doc, _t(doc.map, 'oben').id);
        renameSlide(doc, s.id, 'Kleidung oben – was fehlt?');
        await _settle(tester);
        tab.canvas.fitToView();
        await _settle(tester);
        await _capture(tester, 'folien_symbole_map_$suffix');
        ws.views.activate(tab, kSlidesViewId);
        SlidesViewState.of(tab).select(doc.map.views.slides[1].id);
        await _settle(tester);
        await _capture(tester, 'folienansicht_$suffix');
      }, skip: !_enabled);

      testWidgets('Analyse $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        final doc = tab.document;
        final ids = [for (final t in doc.map.root.children) t.id];
        final templates = analysisTemplates();
        final i = createAnalysis(doc, templates[1], ids);
        final spots = [
          (80.0, 80.0),
          (30.0, 70.0),
          (65.0, 30.0),
          (20.0, 20.0),
          (55.0, 60.0),
        ];
        for (var k = 0; k < spots.length; k++) {
          placeTopic(doc, i, ids[k], spots[k].$1, spots[k].$2);
        }
        final j = createAnalysis(doc, templates[2], ids.take(4));
        for (var k = 0; k < 3; k++) {
          placeTopic(doc, j, ids[k], 20.0 + 30 * k, 25.0 + 30 * k);
        }
        AnalysisState.of(tab).index = i;
        ws.views.activate(tab, kAnalysisViewId);
        await _settle(tester);
        await _capture(tester, 'analyse_quadranten_$suffix');
        AnalysisState.of(tab).index = j;
        await _settle(tester);
        await _capture(tester, 'analyse_baender_$suffix');
        showAnalysisConfigure(_ctx(tester), doc, j);
        await _settle(tester);
        await _capture(tester, 'analyse_konfigurieren_$suffix');
      }, skip: !_enabled);
    }
  }
}
