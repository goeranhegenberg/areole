// Map-Hintergrund, Legende, freie Bilder, Bilder-Sammlung und
// Flussdiagramm-Formen: .mmap-Runde wie die Referenz und Bilder
// (SHOTS=true → build/shots/gestaltung_*.png).

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:areole/canvas/background_paint.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/content/content_store.dart';
import 'package:areole/features/gestaltung/free_images.dart';
import 'package:areole/features/gestaltung/image_collection.dart';
import 'package:areole/features/gestaltung/legend.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

Future<void> _save(String name, Uint8List png) async {
  final f = File('build/shots/gestaltung_$name.png');
  await f.parent.create(recursive: true);
  await f.writeAsBytes(png);
}

/// Resolver mit vorab dekodierten Bildern aus dem Medienspeicher.
Future<ui.Image? Function(Topic)> _resolver(MindMap m) async {
  final images = <String, ui.Image>{};
  for (final id in m.referencedMediaIds) {
    final bytes = m.media?.read(id);
    if (bytes == null) continue;
    final codec = await ui.instantiateImageCodec(bytes);
    images[id] = (await codec.getNextFrame()).image;
  }
  return (t) => images[t.image?.binId];
}

Topic _t(String text) => Topic(id: newMmapId(), text: text);

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Hintergrundbild + Farbe: Runde wie die Referenz', (tester) async {
    await tester.runAsync(() async {
      final m = MmapTemplate.newMap(rootText: 'Sommerfest');
      m.root.children.addAll([_t('Essen'), _t('Musik'), _t('Spiele')]);
      final bytes = await renderBackground(CollectionBackground.grid, size: 64);
      final id = ContentStore.addBin(m, bytes);
      m
        ..backgroundColor = 0xfffff0c8
        ..backgroundImage = MapBackgroundImage(
            binId: id, tile: BackgroundTile.noFlip, transparency: 40);
      final xml = MmapWriter.writeDocumentXml(m);
      expect(xml, contains('ImageTileOption="${kUrn}NoFlip"'));
      expect(xml, contains('Transparency="40"'));
      expect(xml, contains('FillColor="fffff0c8"'));
      final file = MmapWriter.write(m);
      final back = MmapReader.read(file);
      expect(back.backgroundColor, 0xfffff0c8);
      expect(back.backgroundImage!.tile, BackgroundTile.noFlip);
      expect(back.backgroundImage!.transparency, 40);
      expect(back.media!.read(back.backgroundImage!.binId), isNotNull);
      // Entfernen: Element und Bin fallen weg.
      back.backgroundImage = null;
      final again = MmapReader.read(MmapWriter.write(back));
      expect(again.backgroundImage, isNull);
      expect(MmapWriter.writeDocumentXml(again), isNot(contains('BackgroundImageData')));
    });
  });

  test('Kachel-Lagen: Mitte am Hauptthema, Wasserzeichen unten rechts', () {
    final bg = MapBackgroundImage(binId: 'x', tile: BackgroundTile.center);
    const img = Size(100, 50);
    final view = const Rect.fromLTWH(-400, -300, 800, 600);
    final c = backgroundPlacements(bg, img, mapBounds: view, view: view);
    expect(c.single.rect.center, Offset.zero);
    bg.tile = BackgroundTile.watermark;
    final w = backgroundPlacements(bg, img, mapBounds: view, view: view);
    expect(w.single.rect.right, closeTo(384, 0.01));
    expect(w.single.rect.bottom, closeTo(284, 0.01));
    bg.tile = BackgroundTile.flipXY;
    final tiles = backgroundPlacements(bg, img, mapBounds: view, view: view);
    expect(tiles.length, greaterThan(40));
    expect(tiles.any((t) => t.flipX && t.flipY), isTrue);
    expect(imageSizeOf(_png1x2), const Size(1, 2));
  });

  test('Legende: Gruppen und benannte Markierungen als Zweige', () {
    final m = MmapTemplate.newMap(rootText: 'Projekt');
    m.root.children.addAll([
      _t('A')..icons = ['${kUrn}FlagRed'],
      _t('B')
        ..task.priority = 1
        ..task.percentage = 50,
      _t('C')..tags = ['Einkauf'],
    ]);
    final doc = MapDocument(map: m);
    expect(insertLegend(doc), isTrue);
    final legend = doc.map.floatingTopics.single;
    expect(legend.text, 'Legende');
    final names = [for (final g in legend.children) g.text];
    expect(names, ['Priorität', 'Status', 'Flaggen', 'Allgemeine Tags']);
    final flag = legend.children[2].children.single;
    expect(flag.text, 'Risiko');
    expect(flag.icons, ['${kUrn}FlagRed']);
    expect(legend.children[1].children.single.task.percentage, 50);
    // Alle Markierungen: ganze Liste.
    final full = buildLegend(m, usedOnly: false);
    expect(full.children.length, greaterThanOrEqualTo(7));
    // Übersteht die .mmap-Runde.
    final back = MmapReader.read(MmapWriter.write(doc.map));
    expect(back.floatingTopics.single.children.length, 4);
    // Undo entfernt sie wieder.
    doc.undo();
    expect(doc.map.floatingTopics, isEmpty);
  });

  testWidgets('Freies Bild: freie Anmerkung mit Bild, ohne Text und Rahmen',
      (tester) async {
    await tester.runAsync(() async {
      final m = MmapTemplate.newMap(rootText: 'Reise');
      final doc = MapDocument(map: m);
      final bytes = await renderMotif(kCollection['Reise & Packen']!.first, size: 96);
      final id = await insertFreeImage(doc, bytes, centerMm: (x: 80, y: -20));
      final t = doc.map.findById(id!)!;
      expect(isFreeImage(doc.map, t), isTrue);
      final xml = MmapWriter.writeDocumentXml(doc.map);
      expect(xml, contains('LabelFloatingTopicShape="${kUrn}None"'));
      final back = MmapReader.read(MmapWriter.write(doc.map));
      final f = back.floatingTopics.single;
      expect(f.image, isNotNull);
      expect(f.shape, TopicShape.none);
      expect(f.text, '');
    });
  });

  test('Flussdiagramm-Formen: Runde an Zweig, freier Anmerkung, Anmerkung', () {
    final m = MmapTemplate.newMap(rootText: 'Ablauf');
    final shapes = [
      TopicShape.diamond,
      TopicShape.data,
      TopicShape.database,
      TopicShape.predefinedProcess,
      TopicShape.document,
      TopicShape.octagon,
      TopicShape.circle,
    ];
    for (final s in shapes) {
      m.root.children.add(_t(s.name)..shape = s);
    }
    m.floatingTopics.add(_t('Start')
      ..shape = TopicShape.capsule
      ..offsetX = 0
      ..offsetY = -60);
    m.root.children.first.callouts.add(_t('Hinweis')..shape = TopicShape.ellipse);
    final xml = MmapWriter.writeDocumentXml(m);
    expect(xml, contains('SubTopicShape="${kUrn}Diamond"'));
    expect(xml, contains('LabelFloatingTopicShape="${kUrn}Capsule"'));
    expect(xml, contains('CalloutFloatingTopicShape="${kUrn}OvalBalloon"'));
    final back = MmapReader.read(MmapWriter.write(m));
    expect([for (final t in back.root.children) t.shape], shapes);
    expect(back.floatingTopics.single.shape, TopicShape.capsule);
    expect(back.root.children.first.callouts.single.shape, TopicShape.ellipse);
  });

  testWidgets('Bilder: Hintergrund, Legende, freies Bild, Formen', (tester) async {
    if (!_shots) return;
    await tester.runAsync(() async {
      final m = MmapTemplate.newMap(rootText: 'Wochenende');
      m.root.children.addAll([
        _t('Wandern')..icons = ['${kUrn}FlagGreen'],
        _t('Picknick')..task.priority = 2,
        _t('Fotos')..task.percentage = 75,
      ]);
      final doc = MapDocument(map: m);
      insertLegend(doc, offsetXmm: 95);
      await insertFreeImage(doc,
          await renderMotif(kCollection['Natur & Wetter']![5], size: 128),
          centerMm: (x: -75, y: -35));
      final id = ContentStore.addBin(doc.map,
          await renderBackground(CollectionBackground.dots, size: 64));
      doc.map.backgroundImage =
          MapBackgroundImage(binId: id, tile: BackgroundTile.noFlip);
      for (final (name, dark) in [('hell', false), ('dunkel', true)]) {
        final png = await renderMapPng(doc.map,
            maxSize: const Size(1400, 800),
            pixelRatio: 2,
            dark: dark,
            imageResolver: await _resolver(doc.map));
        await _save('extras_$name', png);
      }
      // Wasserzeichen + Formen.
      final f = MmapTemplate.newMap(rootText: 'Bestellung');
      for (final s in [
        TopicShape.diamond,
        TopicShape.data,
        TopicShape.database,
        TopicShape.predefinedProcess,
        TopicShape.document,
        TopicShape.octagon,
        TopicShape.circle,
      ]) {
        f.root.children.add(_t('Form ${s.name}')..shape = s);
      }
      final wm = ContentStore.addBin(
          f, await renderMotif(kCollection['Arbeit & Projekt']!.first, size: 160));
      f.backgroundImage = MapBackgroundImage(
          binId: wm, tile: BackgroundTile.watermark);
      final png = await renderMapPng(f,
          maxSize: const Size(1400, 900),
          pixelRatio: 2,
          imageResolver: await _resolver(f));
      await _save('formen', png);
    });
  });
}

/// 1×2-PNG-Kopf für die Größenerkennung.
final _png1x2 = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 2, 8, 6, 0, 0,
]);
