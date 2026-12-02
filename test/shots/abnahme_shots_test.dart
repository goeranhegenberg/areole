// Screenshots zur Abnahme 2026-11-02 (build/shots/abnahme_ui_*.png):
// Seitenleiste mit Symbol-Registern, Bottom-Sheet am Handy, Abhak-Modus,
// Eigenschaften und Symbole am Zweig, Schriftarten aus der Datei.
//
//   flutter test test/shots/abnahme_shots_test.dart --dart-define=SHOTS=true

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/shot_capture.dart';
import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');

class _Device {
  const _Device(this.name, this.size, this.dpr);
  final String name;
  final Size size;
  final double dpr;
}

const _desktop = _Device('desktop', Size(1440, 900), 1);
const _phone = _Device('phone', Size(390, 844), 2);

/// Beispiel-Map mit Eigenschaften, Notiz, Link und Dateischriften.
MindMap _map() {
  final map = SampleMaps.winterSweden();
  final all = map.allTopics.toList();
  Topic t(String text) => all.firstWhere((x) => x.text == text);
  t('Stirnlampe')
    ..properties = [
      CustomProperty(name: 'Gewicht', value: '0.12', type: 'number'),
      CustomProperty(name: 'Akku', value: 'USB-C', type: 'text'),
    ]
    ..notesXhtml =
        '<html xmlns="http://www.w3.org/1999/xhtml"><p>Ersatzakku</p></html>'
    ..hyperlink = Hyperlink(url: 'https://intsode.com', absolute: true);
  t('Powerbank').font = FontSpec(family: 'Segoe UI', bold: true);
  t('Buch').font = FontSpec(family: 'Georgia', italic: true);
  return map;
}

Future<(dynamic, CommandContext)> _pump(
  WidgetTester tester,
  _Device d, {
  required bool dark,
  String select = 'Stirnlampe',
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  debugDisableShadows = false;
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final map = _map();
  final doc = MapDocument(map: map, title: 'Winter Schweden');
  doc.select(map.allTopics.firstWhere((t) => t.text == select).id);
  ws.openDocument(doc);
  await tester.pumpWidget(shotApp(ws));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  final ctx = CommandContext(ws, tester.element(find.byType(MapCanvas)));
  return (ws, ctx);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadAppFonts);

  /// Test mit echten Schatten; am Ende zurückgesetzt (Test-Invariante).
  void shot(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (tester) async {
        try {
          await body(tester);
        } finally {
          debugDisableShadows = true;
        }
      }, skip: !_enabled);

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';
    shot('Seitenleiste Desktop $mode', (tester) async {
      final (ws, _) = await _pump(tester, _desktop, dark: dark);
      await captureApp(tester, 'abnahme_ui_seitenleiste_notiz_$mode');
      ws.sidebarPanel = 'link';
      await _settle(tester);
      await captureApp(tester, 'abnahme_ui_seitenleiste_link_$mode');
      ws.sidebarPanel = 'tags';
      await _settle(tester);
      await captureApp(tester, 'abnahme_ui_seitenleiste_tags_$mode');
    });

    shot('Seitenleiste Handy $mode', (tester) async {
      await _pump(tester, _phone, dark: dark);
      await tester.tap(find.byKey(const Key('mobile-properties')));
      await _settle(tester);
      await captureApp(tester, 'abnahme_ui_handy_sheet_$mode');
    });

    shot('Abhak-Modus $mode', (tester) async {
      final (ws, ctx) = await _pump(tester, _desktop, dark: dark);
      await ws.commands['packing.toggle']!.run(ctx);
      await _settle(tester);
      await captureApp(tester, 'abnahme_ui_packen_desktop_$mode');
    });
  }

  shot('Abhak-Modus Handy (Map)', (tester) async {
    final (ws, ctx) = await _pump(tester, _phone, dark: false);
    await ws.commands['packing.toggle']!.run(ctx);
    await _settle(tester);
    await ws.commands['packing.list']!.run(ctx);
    await _settle(tester);
    await captureApp(tester, 'abnahme_ui_packen_handy_map');
  });
}
