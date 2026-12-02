// Erzeugt PNG-Screenshots der Shell mit der Beispiel-Map nach build/shots/.
//
// Läuft nur mit `--dart-define=SHOTS=true`:
//   flutter test test/shots --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> capture(WidgetTester tester, String name) async {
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

Future<void> _pumpApp(
  WidgetTester tester,
  _Device d, {
  required bool dark,
  MindMap? map,
  String? select,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  // Echte (weiche) Schatten statt der Test-Ersatzdarstellung.
  debugDisableShadows = false;
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  if (map != null) {
    final doc = MapDocument(map: map, title: 'Winter Schweden');
    final target = select == null
        ? map.root
        : map.allTopics.firstWhere((t) => t.text == select);
    doc.select(target.id);
    ws.openDocument(doc);
  }
  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: AreoleApp(workspace: ws),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(loadAppFonts);

  const layouts = {
    'map': TopicLayout.map,
    'baum': TopicLayout.treeRight,
    'organigramm': TopicLayout.orgChartDown,
    'zeitleiste': TopicLayout.timeline,
  };

  for (final d in [_desktop, _phone]) {
    for (final dark in [false, true]) {
      final mode = dark ? 'dunkel' : 'hell';
      testWidgets('Start ${d.name} $mode', (tester) async {
        await _pumpApp(tester, d, dark: dark);
        await capture(tester, 'start_${d.name}_$mode');
      }, skip: !_enabled);
      for (final e in layouts.entries) {
        testWidgets('${e.key} ${d.name} $mode', (tester) async {
          final map = SampleMaps.winterSweden()..root.layout = e.value;
          await _pumpApp(tester, d, dark: dark, map: map, select: 'Stirnlampe');
          await capture(tester, '${e.key}_${d.name}_$mode');
        }, skip: !_enabled);
      }
    }
  }
}
