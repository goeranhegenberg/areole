// renderMapPng: echtes PNG in Vorschau-Größe, gleiche Optik wie die Fläche.
// Schreibt die Bilder nach build/shots/render_*.png zum Ansehen.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/document/sample_maps.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';
import '../support/test_fonts.dart';

/// Breite/Höhe aus dem IHDR-Block eines PNG.
(int, int) pngSize(Uint8List png) {
  expect(png.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
  final d = ByteData.sublistView(png);
  return (d.getUint32(16), d.getUint32(20));
}

Future<void> _save(String name, Uint8List png) async {
  final f = File('build/shots/render_$name.png');
  await f.parent.create(recursive: true);
  await f.writeAsBytes(png);
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Beispiel-Map als Vorschau ≤ 320×220', (tester) async {
    await tester.runAsync(() async {
      final png = await renderMapPng(SampleMaps.winterSweden());
      final (w, h) = pngSize(png);
      expect(w, lessThanOrEqualTo(320));
      expect(h, lessThanOrEqualTo(220));
      expect(w, greaterThanOrEqualTo(16));
      expect(h, greaterThanOrEqualTo(16));
      expect(w == 320 || h == 220, isTrue, reason: 'eingepasst');
      await _save('sample_preview', png);
      final dark = await renderMapPng(
        SampleMaps.winterSweden(),
        maxSize: const Size(1200, 800),
        dark: true,
        pixelRatio: 2,
      );
      await _save('sample_dark_2x', dark);
    });
  });

  testWidgets('Packlisten-Fixture (große Map) passt ganz hinein',
      (tester) async {
    await tester.runAsync(() async {
      final bytes = await File(
        'test/fixtures/packlisten/2025_Winter_Schweden_Alle.mmap',
      ).readAsBytes();
      final map = MmapReader.read(bytes);
      final png = await renderMapPng(map);
      final (w, h) = pngSize(png);
      expect(w, lessThanOrEqualTo(320));
      expect(h, lessThanOrEqualTo(220));
      await _save('packliste_preview', png);
      final big = await renderMapPng(map, maxSize: const Size(1600, 1100));
      await _save('packliste_big', big);
    });
  }, skip: packlistenSkip != null);

  testWidgets('Vergleich mit der Referenz-Vorschau (freie Anmerkung, Callout)',
      (tester) async {
    await tester.runAsync(() async {
      for (final name in [
        '2015_Schweden_drei Wochen',
        '2023_Winterzelten',
      ]) {
        final bytes = await File(
          'test/fixtures/packlisten/$name.mmap',
        ).readAsBytes();
        final png = await renderMapPng(
          MmapReader.read(bytes),
          maxSize: const Size(1200, 900),
        );
        await _save('vergleich_${name.substring(0, 4)}', png);
      }
    });
  }, skip: packlistenSkip != null);

  testWidgets('leere Map ergibt mindestens 16×16', (tester) async {
    await tester.runAsync(() async {
      final map = SampleMaps.winterSweden()..root.children.clear();
      final png = await renderMapPng(map, maxSize: const Size(10, 10));
      final (w, h) = pngSize(png);
      expect(w, greaterThanOrEqualTo(16));
      expect(h, greaterThanOrEqualTo(16));
    });
  });
}
