// Screenshots des Bereichs „Ansichten" nach build/shots/ (Gliederung,
// Filter, Suche, Drill-down, Präsentation, Rechtschreibung) – hell/dunkel,
// Desktop und Handy.
//
//   flutter test test/shots/views_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/filter/filter_controller.dart';
import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/features/present/presentation_view.dart';
import 'package:areole/features/search/search_controller.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/views/map_view_state.dart';
import 'package:areole/features/views/register_views.dart';
import 'package:areole/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  // Echte weiche Schatten nur für das Bild (Test-Invariante danach wieder an).
  debugDisableShadows = false;
  await tester.pump();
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
  final doc = MapDocument(map: map, title: 'Winter Schweden');
  doc.select(map.allTopics.firstWhere((t) => t.text == select).id);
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

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
  });

  for (final d in [_desktop, _phone]) {
    for (final dark in [false, true]) {
      final mode = dark ? 'dunkel' : 'hell';
      final suffix = '${d.name}_$mode';

      testWidgets('Gliederung $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        // Ein paar Fälligkeiten/Ressourcen, damit die Spalten etwas zeigen.
        final doc = tab.document;
        final lampe = doc.map.allTopics.firstWhere(
          (t) => t.text == 'Stirnlampe',
        );
        lampe.task
          ..dueDate = DateTime(2026, 10, 30)
          ..resources = ['Göran'];
        doc.map.allTopics
            .firstWhere((t) => t.text == 'Reisepass')
            .task
            .dueDate = DateTime(
          2026,
          12,
          20,
        );
        ws.views.activate(tab, kOutlineViewId);
        await _settle(tester);
        await _capture(tester, 'gliederung_$suffix');
      }, skip: !_enabled);

      testWidgets('Filter $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        FilterController.of(tab).quick(
          (f) => f.progress.addAll({0, 25, 50, 75}),
          mode: FilterMode.fade,
        );
        await _settle(tester);
        tab.canvas.fitToView();
        await _settle(tester);
        await _capture(tester, 'filter_abblenden_$suffix');
        FilterController.of(tab).mode = FilterMode.show;
        await _settle(tester);
        tab.canvas.fitToView();
        await _settle(tester);
        await _capture(tester, 'filter_nur_treffer_$suffix');
      }, skip: !_enabled);

      testWidgets('Suche $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark, select: 'Kleidung');
        final tab = ws.current!;
        final s = MapSearchController.of(tab)..openBar(replace: true);
        ws.views.refresh();
        await _settle(tester);
        await tester.enterText(find.byKey(const Key('search-field')), 'socken');
        await tester.pump();
        s.next();
        await _settle(tester);
        await _capture(tester, 'suche_$suffix');
        ws.views.activate(tab, kOutlineViewId);
        await _settle(tester);
        await _capture(tester, 'suche_gliederung_$suffix');
      }, skip: !_enabled);

      testWidgets('Drill-down $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark, select: 'Kleidung');
        final tab = ws.current!;
        final doc = tab.document;
        MapViewState.of(tab).showBranchAlone(
          doc.map.allTopics.firstWhere((t) => t.text == 'Kleidung').id,
        );
        await _settle(tester);
        await _capture(tester, 'drilldown_$suffix');
      }, skip: !_enabled);

      testWidgets('Präsentation $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        final ctx = tester.element(find.byType(Scaffold).first);
        startPresentation(ctx, tab);
        await tester.pump();
        await _settle(tester);
        await _capture(tester, 'praesentation_uebersicht_$suffix');
        final page = tester.state<PresentationPageState>(
          find.byType(PresentationPage),
        );
        page.next();
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await _capture(tester, 'praesentation_zweig_$suffix');
        page.next();
        page.next();
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await _capture(tester, 'praesentation_unterzweig_$suffix');
        Navigator.of(ctx).pop();
        await _settle(tester);
      }, skip: !_enabled);
    }
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';
    testWidgets('Rechtschreibung desktop $mode', (tester) async {
      final ws = await _pump(tester, _desktop, dark: dark);
      if (AreoleSpelling.backend == null) return;
      AreoleSpelling.enabled.value = true;
      addTearDown(() => AreoleSpelling.enabled.value = false);
      final doc = ws.current!.document;
      final lampe = doc.map.allTopics.firstWhere((t) => t.text == 'Stirnlampe');
      doc.beginEdit(lampe.id, seed: 'Zahnbürtse und Handtuch');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      await _capture(tester, 'rechtschreibung_desktop_$mode');
    }, skip: !_enabled);
  }
}
