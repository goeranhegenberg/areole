// Export zum Ansehen: PNG (200 %), SVG und PDF jeder Map aus einem Ordner
// (Standard: Packlisten-Fixtures; sonst `--dart-define=EXPORT_SRC=<Ordner>`
// mit KOPIEN echter Maps) nach build/shots/export/<name>.{png,svg,pdf}.
// Dazu `alles_referenz.mmap` (Packliste mit Tags, Aufgabeninfo,
// Zeichenformat pro Wort, Symbolen, Verbindung, Umrandung) als Vorlage für
// den Referenz-Vergleich (`tool/ref_render.ps1`).
//
//   flutter test test/shots/export_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/features/export/export_feature.dart' show exportPng;
import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';
import '../render/export_parity_test.dart' show allFeatures;
import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');
const _src = String.fromEnvironment('EXPORT_SRC');

Future<ByteData> _asset(String asset) async =>
    ByteData.sublistView(await File(asset).readAsBytes());

void main() {
  setUpAll(loadAppFonts);

  testWidgets('PNG/SVG/PDF aus Kopien echter Maps', (tester) async {
    await tester.runAsync(() async {
      final out = Directory('build/shots/export')..createSync(recursive: true);
      final files = <String, Uint8List>{};
      if (_src.isNotEmpty) {
        for (final f in Directory(_src).listSync().whereType<File>()) {
          if (f.path.toLowerCase().endsWith('.mmap')) {
            files[p.basenameWithoutExtension(f.path)] = f.readAsBytesSync();
          }
        }
      } else {
        for (final n in ['2025_Winter_Schweden', '2024_Zeitz mit Robin']) {
          files[n] = File('test/fixtures/packlisten/$n.mmap').readAsBytesSync();
        }
      }
      final all = allFeatures();
      final allBytes = MmapWriter.write(all);
      File('${out.path}/alles_referenz.mmap').writeAsBytesSync(allBytes);
      files['alles_referenz'] = allBytes;

      for (final e in files.entries) {
        final map = MmapReader.read(e.value);
        final ex = MapExporter(map, mapName: e.key, loadAsset: _asset);
        final o = ExportOptions();
        File('${out.path}/${e.key}.png')
            .writeAsBytesSync(await exportPng(map, 2, false));
        File('${out.path}/${e.key}.svg')
            .writeAsBytesSync(await ex.export(ExportFormat.svg, o));
        File('${out.path}/${e.key}.pdf')
            .writeAsBytesSync(await ex.export(ExportFormat.pdf, o));
      }
    });
  },
      skip: !_shots || packlistenSkip != null,
      timeout: const Timeout(Duration(minutes: 5)));
}
