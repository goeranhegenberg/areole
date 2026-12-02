// Konzept-Maps und Flussdiagramme der Referenz 17 (installierte Vorlagen):
// unsichtbares Hauptthema, frei platzierte Formen, Verbindungen.
// SHOTS=true → build/shots/gestaltung_flow_*.png (+ Vorschau der Referenz).

import 'dart:io';

import 'package:areole/features/gestaltung/design_files.dart';
import 'package:areole/features/templates/builtin_templates.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/features/templates/template_logic.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/canvas/map_design.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

void main() {
  setUpAll(loadAppFonts);
  final styles = installedDesignDir();
  final templates = styles == null
      ? null
      : Directory('${styles.parent.path}/Templates/Lokale Vorlagen/Flussdiagramme');

  testWidgets('Flussdiagramm-Vorlagen: Hauptthema unsichtbar, Formen da',
      (tester) async {
    await tester.runAsync(() async {
      for (final f in templates!.listSync().whereType<File>()) {
        if (!f.path.endsWith('.mmat')) continue;
        final bytes = f.readAsBytesSync();
        final map = mapFromTemplateBytes(bytes);
        expect(map.style?.flowchart, isTrue, reason: f.path);
        final layout = (LayoutEngine(measurer: PainterTextMeasurer())
              ..style = resolveDesign(map).layout)
            .layout(map);
        final root = layout.boxes[map.root.id]!;
        expect(root.hidden, isTrue, reason: f.path);
        if (_shots) {
          final name = f.uri.pathSegments.last.replaceAll('.mmat', '');
          final png = await renderMapPng(map,
              maxSize: const Size(1400, 1000), pixelRatio: 1.5);
          await File('build/shots/gestaltung_flow_$name.png').writeAsBytes(png);
          final prev = MmapPackage.decode(bytes).entry('Preview.png')?.bytes;
          if (prev != null) {
            await File('build/shots/gestaltung_flow_${name}_ref.png')
                .writeAsBytes(prev);
          }
        }
      }
    });
  }, skip: templates == null || !templates.existsSync());

  testWidgets('Eigene Vorlagen Flussdiagramm/Konzept-Map: Runde + Bild',
      (tester) async {
    await tester.runAsync(() async {
      for (final (name, build) in [
        ('flussdiagramm', BuiltinTemplates.flussdiagramm),
        ('konzeptmap', BuiltinTemplates.konzeptMap),
      ]) {
        final m = build();
        final xml = MmapWriter.writeDocumentXml(m);
        expect(xml, contains('SubTopicsAlignment="urn:'), reason: name);
        final back = MmapReader.read(MmapWriter.write(m));
        expect(back.style!.flowchart, isTrue);
        expect(back.style!.central.shape, TopicShape.none);
        final layout = (LayoutEngine(measurer: PainterTextMeasurer())
              ..style = resolveDesign(back).layout)
            .layout(back);
        expect(layout.boxes[back.root.id]!.hidden, isTrue);
        if (_shots) {
          for (final dark in [false, true]) {
            final png = await renderMapPng(back,
                maxSize: const Size(1200, 1000), pixelRatio: 1.5, dark: dark);
            await File('build/shots/gestaltung_flow_${name}_${dark ? 'dunkel' : 'hell'}.png')
                .writeAsBytes(png);
          }
        }
      }
    });
  });

  test('Gewöhnliche Map ist kein Flussdiagramm', () {
    expect(MapStyle().flowchart, isNull);
  });
}
