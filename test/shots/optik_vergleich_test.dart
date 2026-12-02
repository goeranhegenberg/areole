// Optik-Vergleich mit Referenz 17: rendert Packlisten (und, falls
// installiert, Referenz-Vorlagen mit Organigramm/Zeitachse) bei 200 %
// nach build/shots/areole_ref/<name>.png. Die Gegenstücke aus der Referenz
// erzeugt `tool/ref_render.ps1` (build/ref_render/), die Montagen
// `python tool/optik_vergleich.py` (build/shots/optik_vergleich_*.png).
//
//   flutter test test/shots/optik_vergleich_test.dart --dart-define=SHOTS=true

import 'dart:io';

import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';
import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

/// Zusätzlicher Ordner mit Maps (z. B. Temp-Kopien für Experimente):
/// `--dart-define=EXTRA=<ordner>` rendert jede `.mmap` darin mit.
const _extra = String.fromEnvironment('EXTRA');

/// Maps für den Vergleich (Name = Dateiname ohne Endung).
const optikFixtures = [
  '2025_Winter_Schweden',
  '2023_Winterzelten',
  '2015_Camporee_eine Woche',
  '2025_Fahrradtour mit Freunden',
  '2022_Teneriffa mit Elke',
  '2024_Zeitz mit Robin',
  '2018_Packliste JugendForscht Bundeswettbewerb',
  '2015_Schweden_drei Wochen',
];

String get _templates =>
    [Platform.environment['LOCALAPPDATA'], ...refLibraryPath, 'GER', 'Templates']
        .join('/');

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Packlisten bei 200 % wie die Referenz', (tester) async {
    await tester.runAsync(() async {
      final files = <String, String>{
        for (final n in optikFixtures) n: 'test/fixtures/packlisten/$n.mmap',
        'Organigramm': '$_templates/Lokale Vorlagen/Management/Organigramm.mmat',
        'Quartal': '$_templates/Lokale Vorlagen/Zeitachsen/Quartal.mmat',
        'abhaengigkeiten_ref17': 'test/planning/fixtures/abhaengigkeiten_ref17.mmap',
      };
      if (_extra.isNotEmpty) {
        for (final f in Directory(_extra).listSync().whereType<File>()) {
          if (!f.path.endsWith('.mmap')) continue;
          final name = f.uri.pathSegments.last.replaceAll('.mmap', '');
          files[Uri.decodeComponent(name)] = f.path;
        }
      }
      for (final e in files.entries) {
        final f = File(e.value);
        if (!f.existsSync()) continue;
        final map = MmapReader.read(await f.readAsBytes());
        final png = await renderMapPng(
          map,
          maxSize: const Size(4000, 4000),
          padding: 8,
          pixelRatio: 2,
        );
        final out = File('build/shots/areole_ref/${e.key}.png');
        await out.parent.create(recursive: true);
        await out.writeAsBytes(png);
      }
    });
  }, skip: !_shots || packlistenSkip != null);
}
