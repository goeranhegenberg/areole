// Farbmodus für Druck/Export (render/vector/print_colors.dart): Graustufen und
// Schwarzweiß mit hohem Kontrast – Flaggen/Markierer mit Mustern,
// Aufgaben-Hervorhebungen als Rahmen, Legende, lesbare Schrift.
//
// Vergleichsbilder: flutter test test/export/print_colors_test.dart
//   --dart-define=SHOTS=true  → build/shots/druck_farbmodus_*.png

import 'dart:io';

import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/design/areole_theme.dart';
import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/features/export/print_dialog.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/vector/print_colors.dart';
import 'package:areole/render/vector/scene_builder.dart';
import 'package:areole/render/vector/scene_raster.dart';
import 'package:areole/render/vector/vector_scene.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

Future<ByteData> _asset(String asset) async {
  final b = await File(asset).readAsBytes();
  return ByteData.view(b.buffer);
}

/// Beispiel-Map mit allen Farbcodes und Hervorhebungen.
MindMap _map() {
  final map = SampleMaps.winterSweden()..taskHighlights = true;
  final topics = map.root.children.expand((c) => [c, ...c.children]).toList();
  final now = DateTime.now();
  DateTime day(int d) => DateTime(now.year, now.month, now.day + d, 8);
  // Überfällig, gefährdet, erledigt.
  topics[1].task
    ..startDate = day(-20)
    ..dueDate = day(-5)
    ..percentage = 25;
  topics[2].task
    ..startDate = day(-10)
    ..dueDate = day(10)
    ..percentage = 0;
  topics[3].task.percentage = 100;
  // Farbcodes, die sich nur durch die Farbe unterscheiden.
  topics[4].icons = [StockIcons.flagRed, StockIcons.flagGreen];
  topics[5].icons = [StockIcons.flagYellow, StockIcons.marker1];
  topics[6].icons = [StockIcons.flagBlue, StockIcons.marker2];
  return map;
}

bool _isGray(Color c) =>
    (c.r - c.g).abs() < 0.01 && (c.g - c.b).abs() < 0.01;

Iterable<Color> _colors(VectorScene s) sync* {
  if (s.background != null) yield s.background!;
  for (final it in s.items) {
    switch (it) {
      case VShape(:final fill, :final stroke):
        if (fill != null) yield fill;
        if (stroke != null) yield stroke;
      case VText(:final color):
        yield color;
      case VImage():
        break;
    }
  }
}

void main() {
  setUpAll(loadAppFonts);

  VectorScene scene(MindMap map, PrintColorMode mode,
          {SceneBackground bg = SceneBackground.white}) =>
      MapExporter(map, loadAsset: _asset)
          .scene(background: bg, colorMode: mode);

  test('Farbig: unverändert, Schwarzweiß-Schalter bleibt aus', () {
    final map = _map();
    final a = scene(map, PrintColorMode.color);
    expect(StockIcons.monochrome, isFalse);
    expect(_colors(a).any((c) => !_isGray(c)), isTrue,
        reason: 'die Beispiel-Map ist bunt');
    expect(a.texts.any((t) => t.text == 'Legende'), isFalse);
  });

  test('Graustufen: nur Grautöne, gleiche Elemente wie farbig', () {
    final map = _map();
    final color = scene(map, PrintColorMode.color);
    final gray = scene(map, PrintColorMode.grayscale);
    expect(gray.items.length, color.items.length);
    for (final c in _colors(gray)) {
      expect(_isGray(c), isTrue, reason: '$c ist nicht grau');
    }
  });

  test('Schwarzweiß: keine Farbe, Schrift schwarz, Legende erklärt Muster',
      () {
    final map = _map();
    final s = scene(map, PrintColorMode.highContrast,
        bg: SceneBackground.map);
    expect(s.background, const Color(0xFFFFFFFF));
    for (final c in _colors(s)) {
      expect(_isGray(c), isTrue, reason: '$c ist nicht grau');
    }
    // Thementexte schwarz (nur Ziffern/Haken in Symbolen dürfen weiß sein).
    for (final t in map.root.children) {
      final line = s.texts.firstWhere((v) => v.text.length > 2 && t.text.startsWith(v.text));
      expect(line.color.toARGB32(), 0xFF000000, reason: '„${line.text}"');
    }
    // Flächen bleiben hell: Schrift steht schwarz auf hell.
    for (final v in s.items.whereType<VShape>()) {
      final f = v.fill;
      if (f == null || f.a < 0.5) continue;
      final l = f.computeLuminance();
      expect(l > 0.6 || l < 0.01, isTrue,
          reason: 'Fläche $f ist weder hell noch ein schwarzes Symbol');
    }
    final legend = s.texts.map((t) => t.text).toList();
    expect(legend, contains('Legende'));
    for (final label in [
      'Flagge rot',
      'Flagge grün',
      'Flagge gelb',
      'Flagge blau',
      'Markierer blau',
      'Markierer rot',
      'Aufgabe überfällig',
      'Aufgabe gefährdet',
      'Aufgabe erledigt',
    ]) {
      expect(legend, contains(label));
    }
    // Überfällig/gefährdet: schwarzer Rahmen (gefährdet gestrichelt).
    final rings = s.items.whereType<VShape>().where((v) =>
        v.fill == null && v.stroke == const Color(0xFF000000) && v.strokeWidth >= 2);
    expect(rings.where((r) => r.dash == null), isNotEmpty);
    expect(rings.where((r) => r.dash != null), isNotEmpty);
    // Die Legende liegt unter der Map und gehört zum Bereich.
    final title = s.texts.firstWhere((t) => t.text == 'Legende');
    expect(s.bounds.contains(title.origin), isTrue);
    expect(StockIcons.monochrome, isFalse);
  });

  test('Schwarzweiß ohne Farbcodes: keine Legende', () {
    final map = SampleMaps.winterSweden();
    void clear(Topic t) {
      t.icons = [];
      t.children.forEach(clear);
      t.callouts.forEach(clear);
    }
    clear(map.root);
    map.floatingTopics.forEach(clear);
    final s = scene(map, PrintColorMode.highContrast);
    expect(s.texts.any((t) => t.text == 'Legende'), isFalse);
  });

  test('Muster: jede Flaggenfarbe sieht anders aus', () {
    final looks = <String>{};
    for (final urn in [
      StockIcons.flagRed,
      StockIcons.flagOrange,
      StockIcons.flagYellow,
      StockIcons.flagGreen,
      StockIcons.flagBlue,
      StockIcons.flagPurple,
      StockIcons.flagBlack,
    ]) {
      final map = MindMap(root: Topic(id: 'r', text: 'X'))..root.icons = [urn];
      final s = scene(map, PrintColorMode.highContrast);
      // Fingerabdruck der Symbol-Formen vor der Legende (Punkte, Füllungen).
      final shapes = s.items
          .takeWhile((v) => !(v is VText && v.text == 'Legende'))
          .whereType<VShape>();
      looks.add(shapes
          .map((v) => '${v.fill?.toARGB32()}:${v.path.cmds.length}:'
              '${v.path.bounds.left.toStringAsFixed(1)}/${v.path.bounds.top.toStringAsFixed(1)}')
          .join(','));
    }
    expect(looks.length, 7, reason: 'zwei Flaggenfarben sehen gleich aus');
  });

  testWidgets('PDF, PNG, SVG im Schwarzweiß-Modus', (tester) async {
    final map = _map();
    final ex = MapExporter(map, loadAsset: _asset);
    final o = ExportOptions()..colorMode = PrintColorMode.highContrast;
    final pdf = await tester.runAsync(() => ex.export(ExportFormat.pdf, o));
    expect(String.fromCharCodes(pdf!.take(5)), '%PDF-');
    final svg = await tester.runAsync(() => ex.export(ExportFormat.svg, o));
    expect(String.fromCharCodes(svg!), contains('Legende'));
    final png = await tester.runAsync(() => ex.export(ExportFormat.png, o..pngScale = 1));
    expect(png!.sublist(1, 4), 'PNG'.codeUnits);

    if (_shots) {
      final dir = Directory('build/shots')..createSync(recursive: true);
      for (final mode in PrintColorMode.values) {
        final bytes = await tester.runAsync(() => rasterizeScene(
            scene(map, mode, bg: SceneBackground.map), 1.5));
        File('${dir.path}/druck_farbmodus_${mode.name}.png')
            .writeAsBytesSync(bytes!);
      }
    }
  });

  testWidgets('Druckdialog: „Schwarzweiß“ wählen schaltet die Vorschau um',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final map = _map();
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: buildAreoleTheme(Brightness.light),
      home: RepaintBoundary(
        key: key,
        child: PrintDialog(
          map: map,
          mapName: 'Winter Schweden',
          exporter: MapExporter(map, mapName: 'Winter Schweden', loadAsset: _asset),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('export.colorMode'));
    expect(row, findsOneWidget);
    await tester.tap(find.descendant(of: row, matching: find.text('Schwarzweiß')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gut lesbar auf Schwarzweiß-Druckern'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (_shots) {
      await tester.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await b.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/shots/druck_farbmodus_dialog.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
  });
}
