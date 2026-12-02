// Erzeugt Maps mit allen Gestaltungs-Funktionen für die Gegenprobe mit der
// Referenz (tool/ref_check_gestaltung.ps1):
//   flutter test test/gestaltung/ref_maps_test.dart --dart-define=GESTALTUNG_OUT=<ordner>

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/document/map_document.dart';
import 'package:areole/features/content/content_store.dart';
import 'package:areole/features/gestaltung/design_editor.dart';
import 'package:areole/features/gestaltung/design_files.dart';
import 'package:areole/features/gestaltung/free_images.dart';
import 'package:areole/features/gestaltung/image_collection.dart';
import 'package:areole/features/gestaltung/legend.dart';
import 'package:areole/features/templates/builtin_templates.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/mmap/mmas_format.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/model/task_rollup.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _out = String.fromEnvironment('GESTALTUNG_OUT');

Topic _t(String text) => Topic(id: newMmapId(), text: text);

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Gestaltungs-Maps für die Referenz schreiben', (tester) async {
    await tester.runAsync(() async {
      final dir = Directory(_out)..createSync(recursive: true);
      Future<void> save(String name, MindMap m) =>
          File('${dir.path}/$name.mmap').writeAsBytes(MmapWriter.write(m));

      // 1) Aufrollen + Smart Fill + Legende + freies Bild + Formen.
      final m = MmapTemplate.newMap(rootText: 'Gestaltung');
      Topic item(String n, int p, String g) => _t(n)
        ..task.percentage = p
        ..properties.add(CustomProperty(name: 'Gewicht', value: g, type: 'number'));
      final packen = _t('Packen')
        ..task.rollup = true
        ..children.addAll([item('Zelt', 100, '2.4'), item('Kocher', 0, '0.4')]);
      packen.children.first.smartFill = [
        SmartFillRule(property: 'Gewicht', op: SmartFillOp.greater, value: 2,
            color: 0xffff0000),
      ];
      final formen = _t('Formen')
        ..children.addAll([
          _t('Raute')..shape = TopicShape.diamond,
          _t('Daten')..shape = TopicShape.data,
          _t('Datenbank')..shape = TopicShape.database,
          _t('Vorgang')..shape = TopicShape.predefinedProcess,
          _t('Dokument')..shape = TopicShape.document,
          _t('Achteck')..shape = TopicShape.octagon,
          _t('Kreis')..shape = TopicShape.circle,
        ]);
      m.root.children.addAll([packen, formen, _t('Flagge')..icons = ['${kUrn}FlagRed']]);
      m.root.children.last.callouts.add(_t('Blase')..shape = TopicShape.ellipse);
      final doc = MapDocument(map: m);
      applyTaskRollups(doc.map);
      insertLegend(doc, offsetXmm: 120);
      await insertFreeImage(doc,
          await renderMotif(kCollection['Natur & Wetter']![5], size: 96),
          centerMm: (x: -90, y: -40));
      final bg = ContentStore.addBin(
          doc.map, await renderBackground(CollectionBackground.grid, size: 64));
      doc.map
        ..backgroundColor = 0xfffdf1e7
        ..backgroundImage = MapBackgroundImage(
            binId: bg, tile: BackgroundTile.noFlip, transparency: 30);
      await save('gestaltung_alles', doc.map);

      // 2) Wasserzeichen.
      final w = MmapTemplate.newMap(rootText: 'Wasserzeichen')
        ..root.children.add(_t('A'));
      w.backgroundImage = MapBackgroundImage(
          binId: ContentStore.addBin(w,
              await renderMotif(kCollection['Symbole']!.first, size: 128)),
          tile: BackgroundTile.watermark);
      await save('gestaltung_wasserzeichen', w);

      // 3) Eigenes Design (Editor) + als .mmas.
      final d = MapDocument(map: MmapTemplate.newMap(rootText: 'Design')
        ..root.children.addAll([_t('Eins')..children.add(_t('a')), _t('Zwei')]));
      editLevel(d, DesignLevel.main, 'x', (s) => s
        ..fillColor = 0xffffcccc
        ..shape = TopicShape.capsule
        ..fontFamily = 'Georgia'
        ..bold = true);
      editLevel(d, DesignLevel.central, 'x', (s) => s.shape = TopicShape.hexagon);
      await save('gestaltung_design', d.map);
      await File('${dir.path}/gestaltung_design.mmas')
          .writeAsBytes(writeMmas(d.map));

      // 4) Design der Referenz zugewiesen (Weltraum).
      final ref = installedDesignDir();
      if (ref != null) {
        final wd = MapDocument(map: MmapTemplate.newMap(rootText: 'Weltraum')
          ..root.children.addAll([_t('Sterne')..children.add(_t('Sonne')), _t('Planeten')]));
        assignDesignBytes(wd,
            File('${ref.path}/Motiv - Weltraum.mmas').readAsBytesSync(), 'W');
        await save('gestaltung_weltraum', wd.map);
      }

      // 5) Flussdiagramm.
      await save('gestaltung_fluss', BuiltinTemplates.flussdiagramm());
    });
  }, skip: _out.isEmpty);

  test('Von der Referenz gespeicherte Maps zurücklesen', () {
    final dir = Directory('$_out/ref');
    final alles = MmapReader.read(
        File('${dir.path}/gestaltung_alles.ref.mmap').readAsBytesSync());
    final packen = alles.root.children.first;
    expect(packen.task.rollup, isTrue);
    expect(packen.children.first.smartFill.single.formulaText, '[Gewicht]>2');
    expect(alles.backgroundImage!.tile, BackgroundTile.noFlip);
    expect(alles.backgroundImage!.transparency, 30);
    expect([for (final t in alles.root.children[1].children) t.shape], [
      TopicShape.diamond,
      TopicShape.data,
      TopicShape.database,
      TopicShape.predefinedProcess,
      TopicShape.document,
      TopicShape.octagon,
      TopicShape.circle,
    ]);
    final free = alles.floatingTopics.where((t) => t.image != null).single;
    expect(free.shape, TopicShape.none);
    expect(alles.floatingTopics.any((t) => t.text == 'Legende'), isTrue);
    final wz = MmapReader.read(File('${dir.path}/gestaltung_wasserzeichen.ref.mmap')
        .readAsBytesSync());
    expect(wz.backgroundImage!.tile, BackgroundTile.watermark);
    final design = MmapReader.read(
        File('${dir.path}/gestaltung_design.ref.mmap').readAsBytesSync());
    expect(design.style!.main.fillColor, 0xffffcccc);
    expect(design.style!.main.shape, TopicShape.capsule);
    final fluss = MmapReader.read(
        File('${dir.path}/gestaltung_fluss.ref.mmap').readAsBytesSync());
    expect(fluss.style!.flowchart, isTrue);
  }, skip: _out.isEmpty || !File('$_out/ref/gestaltung_alles.ref.mmap').existsSync());

  testWidgets('Bilder der von der Referenz gespeicherten Maps (Areole)',
      (tester) async {
    await tester.runAsync(() async {
      for (final f in Directory('$_out/ref').listSync().whereType<File>()) {
        if (!f.path.endsWith('.ref.mmap')) continue;
        final m = MmapReader.read(f.readAsBytesSync());
        final images = <String, ui.Image>{};
        for (final id in m.referencedMediaIds) {
          final b = m.media?.read(id);
          if (b == null) continue;
          try {
            final c = await ui.instantiateImageCodec(b);
            images[id] = (await c.getNextFrame()).image;
          } catch (_) {}
        }
        final png = await renderMapPng(m,
            maxSize: const Size(2400, 1600),
            maxScale: 1.5,
            pixelRatio: 1,
            imageResolver: (t) => images[t.image?.binId]);
        final name = f.uri.pathSegments.last.replaceAll('.ref.mmap', '');
        await File('build/shots/gestaltung_ref_$name.png').writeAsBytes(png);
      }
    });
  }, skip: _out.isEmpty || !Directory('$_out/ref').existsSync());
}
