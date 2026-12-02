// Export-Parität: Map-Fläche (`MapPainter`) und Vektorszene (`SceneBuilder`
// → SVG/PDF/Vorschau) zeichnen über denselben Maler und müssen pixelnah
// gleich aussehen – auch Tags, Aufgabeninfo, Zeichenformat pro Wort,
// Symbole, Bilder, Notiz-/Link-Symbole, Verbindungen und Umrandungen.
//
// Mit `--dart-define=SHOTS=true` landen die Bilder (Fläche | Szene |
// Unterschied) unter build/shots/export_parity_<name>.png.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:areole/canvas/canvas_controller.dart';
import 'package:areole/canvas/map_painter.dart';
import 'package:areole/design/areole_theme.dart';
import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/files/bin_images.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/vector/scene_builder.dart';
import 'package:areole/render/vector/scene_painter.dart';
import 'package:areole/render/vector/vector_scene.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';
import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

MindMap _fixture(String name) => MmapReader.read(
    File('test/fixtures/packlisten/$name.mmap').readAsBytesSync());

/// Packliste (klassisches Design) mit allem, was der Export zeigen muss.
/// Liest eine private Packliste: nur in Tests mit [packlistenSkip].
MindMap allFeatures() {
  final map = _fixture('2024_Zeitz mit Robin');
  final main = map.root.children;
  final a = main.first, b = main[1];
  final t1 = a.children.first, t2 = a.children[1], t3 = b.children.first;
  t1
    ..icons = [StockIcons.flagRed, StockIcons.smileyHappy]
    ..task.priority = 2
    ..task.startDate = DateTime(2026, 3, 2)
    ..task.dueDate = DateTime(2026, 3, 6)
    ..task.resources = ['Göran', 'Jaspal']
    ..notesXhtml = '<html xmlns="http://www.w3.org/1999/xhtml"><p>Notiz</p></html>'
    ..hyperlink = Hyperlink(url: 'https://intsode.com');
  t2
    ..text = 'Fett kursiv und Übergröße'
    ..fontRanges = [
      FontRange(from: 0, to: 3, font: FontSpec(bold: true)),
      FontRange(from: 5, to: 10, font: FontSpec(italic: true, color: 0xffc00000)),
      FontRange(
          from: 16, to: 24, font: FontSpec(size: 16, family: 'Georgia', underline: true)),
    ];
  t3.tags = ['Göran', 'Küche'];
  // Bild am Zweig (eingebettet wie vom Referenzprogramm, 12 × 12 mm).
  final pkg = map.package as MmapPackage;
  final bin = pkg.addBin(File('assets/icon/areole_icon_256.png').readAsBytesSync());
  main[2].children.first.image = TopicImage(binId: bin, width: 12, height: 12);
  map.relationships.add(Relationship(
      id: 'rel-parity', fromId: t1.id, toId: t3.id, label: 'gehört zu'));
  map.boundaries.add(Boundary(topicId: b.id));
  return map;
}

class _Raster {
  _Raster(this.pixels, this.width, this.height);
  final Uint8List pixels;
  final int width, height;
}

Future<_Raster> _toRaster(ui.Picture picture, int w, int h) async {
  final img = await picture.toImage(w, h);
  picture.dispose();
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  img.dispose();
  return _Raster(data!.buffer.asUint8List(), w, h);
}

/// Map-Fläche bei Zoom 1, Ausschnitt [window] (Map-Koordinaten).
Future<_Raster> _mapRaster(MindMap map, Rect window) async {
  await BinImageCache.preload(map);
  final doc = MapDocument(map: map);
  final c = MapCanvasController(document: doc)
    ..sproutEnabled = false
    ..showGrid = false
    ..showCollapseButtons = false;
  doc.takeFreshTopics();
  final w = window.width.ceil(), h = window.height.ceil();
  c.viewport
    ..size = Size(w.toDouble(), h.toDouble())
    ..set(1, -window.topLeft);
  final texts = TextPainterCache();
  final rec = ui.PictureRecorder();
  MapPainter(
    controller: c,
    palette: AreolePalette.light,
    texts: texts,
    imageResolver: binImageResolver(() => map, () {}),
  ).paint(Canvas(rec), Size(w.toDouble(), h.toDouble()));
  final r = await _toRaster(rec.endRecording(), w, h);
  texts.clear();
  c.dispose();
  doc.dispose();
  return r;
}

Future<_Raster> _sceneRaster(VectorScene scene, Rect window) async {
  final images = <VImage, ui.Image>{};
  for (final v in scene.items.whereType<VImage>()) {
    final codec = await ui.instantiateImageCodec(v.bytes);
    images[v] = (await codec.getNextFrame()).image;
  }
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec)..translate(-window.left, -window.top);
  // Ganzer Ausschnitt in Hintergrundfarbe (die Szene endet auf Bruchteilen).
  if (scene.background != null) {
    canvas.drawRect(window, Paint()..color = scene.background!);
  }
  paintVectorScene(canvas, scene, images: images);
  return _toRaster(rec.endRecording(), window.width.ceil(), window.height.ceil());
}

VectorScene _scene(MindMap map) {
  final pkg = map.package;
  return SceneBuilder(
    palette: AreolePalette.light,
    imageBytes: (t) => t.image == null || pkg is! MmapPackage
        ? null
        : pkg.binBytes(t.image!.binId),
  ).build(layoutMap(map), map);
}

/// Anteil abweichender Pixel an allen gezeichneten Pixeln. Ein Pixel weicht
/// ab, wenn das andere Bild in seiner 3×3-Nachbarschaft keinen ähnlichen hat
/// (Subpixel-Lage der Glyphen darf sich unterscheiden).
(double, Uint8List) _compare(_Raster a, _Raster b) {
  final w = a.width, h = a.height;
  final pa = a.pixels, pb = b.pixels;
  int dist(Uint8List p, int i, Uint8List q, int j) => math.max(
      (p[i] - q[j]).abs(),
      math.max((p[i + 1] - q[j + 1]).abs(), (p[i + 2] - q[j + 2]).abs()));
  bool matched(Uint8List p, Uint8List q, int x, int y) {
    final i = (y * w + x) * 4;
    for (var dy = -1; dy <= 1; dy++) {
      final yy = y + dy;
      if (yy < 0 || yy >= h) continue;
      for (var dx = -1; dx <= 1; dx++) {
        final xx = x + dx;
        if (xx < 0 || xx >= w) continue;
        if (dist(p, i, q, (yy * w + xx) * 4) <= 64) return true;
      }
    }
    return false;
  }

  final diff = Uint8List(pa.length);
  var ink = 0, off = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final drawn = dist(pa, i, pa, 0) > 24 || dist(pb, i, pb, 0) > 24;
      if (drawn) ink++;
      final bad = drawn && (!matched(pa, pb, x, y) || !matched(pb, pa, x, y));
      if (bad) off++;
      for (var k = 0; k < 3; k++) {
        diff[i + k] = bad
            ? (k == 0 ? 220 : 20)
            : (pa[i + k] * 0.25 + 190).round().clamp(0, 255);
      }
      diff[i + 3] = 255;
    }
  }
  return (ink == 0 ? 0 : off / ink, diff);
}

Future<void> _saveTriptych(
    String name, _Raster a, _Raster b, Uint8List diff) async {
  final w = a.width, h = a.height;
  final out = Uint8List(w * 3 * h * 4);
  for (var y = 0; y < h; y++) {
    for (var (k, src) in [a.pixels, b.pixels, diff].indexed) {
      out.setRange((y * w * 3 + k * w) * 4, (y * w * 3 + k * w + w) * 4,
          src, y * w * 4);
    }
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(out);
  final desc = ui.ImageDescriptor.raw(buffer,
      width: w * 3, height: h, pixelFormat: ui.PixelFormat.rgba8888);
  final codec = await desc.instantiateCodec();
  final img = (await codec.getNextFrame()).image;
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File('build/shots/export_parity_$name.png');
  await f.parent.create(recursive: true);
  await f.writeAsBytes(png!.buffer.asUint8List());
}

Future<double> _parity(String name, MindMap map) async {
  final scene = _scene(map);
  final sb = scene.bounds;
  // Ganze Pixel, damit beide Bilder denselben Rand haben.
  final window = Rect.fromLTRB(sb.left.floorToDouble(), sb.top.floorToDouble(),
      sb.right.floorToDouble(), sb.bottom.floorToDouble());
  final a = await _mapRaster(map, window);
  final b = await _sceneRaster(scene, window);
  final (ratio, diff) = _compare(a, b);
  if (_shots) await _saveTriptych(name, a, b, diff);
  return ratio;
}

void main() {
  setUpAll(loadAppFonts);

  final cases = <String, MindMap Function()>{
    'alles_referenz': allFeatures,
    'beispiel_intsode': SampleMaps.winterSweden,
    'winter_schweden': () => _fixture('2025_Winter_Schweden'),
    'teneriffa_bild': () => _fixture('2022_Teneriffa mit Elke'),
  };
  for (final e in cases.entries) {
    testWidgets('Fläche und Export gleich: ${e.key}', (tester) async {
      await tester.runAsync(() async {
        final ratio = await _parity(e.key, e.value());
        // Text steht im klassischen Design auf Bruchteilen von Pixeln
        // (Laufweite, ungerundete Breiten): einzelne Glyphen rastern in
        // Fläche und Szene um einen Subpixel verschieden.
        expect(ratio, lessThan(0.015),
            reason: '${(ratio * 100).toStringAsFixed(2)} % der Pixel weichen ab');
      });
      // Nur die Beispiel-Map kommt ohne private Packliste aus.
    }, skip: e.key != 'beispiel_intsode' && packlistenSkip != null);
  }

  test('Szene enthält Tags, Aufgabeninfo und Formatläufe', () {
    final map = allFeatures();
    final scene = _scene(map);
    final texts = scene.texts.toList();
    String all(String s) => texts.map((t) => t.text).join(' ');
    expect(all(''), contains('Küche'));
    expect(all(''), contains('Göran; Jaspal'));
    expect(all(''), contains('gehört zu'));
    final fett = texts.firstWhere((t) => t.text.startsWith('Fett'));
    expect(fett.weight.value, greaterThanOrEqualTo(700));
    final kursiv = texts.firstWhere((t) => t.text.contains('kursiv'));
    expect(kursiv.italic, isTrue);
    expect(kursiv.color.toARGB32(), 0xffc00000);
    final gross = texts.firstWhere((t) => t.text.contains('Übergröße'));
    expect(gross.family, 'Georgia');
    expect(gross.underline, isTrue);
    expect(gross.fontSize, greaterThan(fett.fontSize));
    expect(scene.items.whereType<VImage>(), hasLength(1));
    // Klassisches Design: Thementexte in Segoe UI wie auf der Fläche;
    // außerhalb von Windows zeichnet Selawik als Ersatz (layout/host_os.dart).
    final segoe = Platform.isWindows ? 'Segoe UI' : 'Selawik';
    expect(texts.where((t) => t.family == segoe), isNotEmpty);
  }, skip: packlistenSkip);
}
