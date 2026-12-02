// Export-Dialog mit den Office-Formaten: Kacheln je Formatgruppe, Dateityp-
// Wahl (Bild, Project), Vorschauen (Folien, Excel-Tabelle, Vorgänge, Pack &
// Go) und Speichern – mit echter Packliste. Screenshots (hell/dunkel,
// Desktop/Handy) nach build/shots/office_*.png mit `--dart-define=SHOTS=true`.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:areole/design/areole_theme.dart';
import 'package:areole/features/export/dialog_frame.dart';
import 'package:areole/features/export/export_dialog.dart';
import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/features/export/office_preview.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';
import '../support/test_fonts.dart';
import 'export_formats_test.dart' show fileAsset;

const _shots = bool.fromEnvironment('SHOTS');
final _key = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_shots) return;
  final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/office_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester tester, MindMap map, ExportFormat f,
    {Size size = const Size(1440, 900), double dpr = 1, bool dark = false, String? mapPath}) async {
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(RepaintBoundary(
    key: _key,
    child: MaterialApp(
      key: UniqueKey(),
      debugShowCheckedModeBanner: false,
      theme: buildAreoleTheme(dark ? Brightness.dark : Brightness.light),
      home: Scaffold(
        body: ExportDialog(
          map: map,
          mapName: '2025_Winter_Schweden',
          mapPath: mapPath,
          initial: f,
          exporter: MapExporter(map, mapName: '2025_Winter_Schweden', mapPath: mapPath, loadAsset: fileAsset,
              pngRenderer: (m, r, t) async => Uint8List(0)),
        ),
      ),
    ),
  ));
  await _settle(tester);
}

void main() {
  setUpAll(loadAppFonts);
  late MindMap map;
  setUp(() => map = MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap')));
  tearDown(() => debugBytesSaver = null);

  group('Export-Dialog Office', () {
    for (final (f, name) in [
      (ExportFormat.pptx, 'pptx'),
      (ExportFormat.xlsx, 'xlsx'),
      (ExportFormat.mspdi, 'project'),
      (ExportFormat.packAndGo, 'pack'),
      (ExportFormat.jpeg, 'bild'),
      (ExportFormat.html, 'html'),
    ]) {
      testWidgets('$name: Vorschau und Optionen (hell, dunkel, Handy)', (tester) async {
        await _pump(tester, map, f);
        expect(find.byType(ExportDialog), findsOneWidget);
        expect(find.text(familyLabel(f)), findsWidgets);
        if (f == ExportFormat.pptx) expect(find.byType(SlidesPreview), findsOneWidget);
        if (f == ExportFormat.packAndGo) {
          expect(find.byType(PackPreview), findsOneWidget);
          // Kennwort wird verdeckt eingegeben.
          final pw = find.descendant(
            of: find.byKey(const ValueKey('export.pack.password')),
            matching: find.byType(TextField),
          );
          await tester.enterText(pw, 'geheim');
          await tester.pump();
          expect(tester.widget<TextField>(pw).obscureText, isTrue);
        }
        if (f == ExportFormat.mspdi || f == ExportFormat.jpeg) {
          expect(find.text('DATEITYP'), findsOneWidget);
        }
        await _shot(tester, '${name}_desktop_hell');
        await _pump(tester, map, f, dark: true);
        await _shot(tester, '${name}_desktop_dunkel');
        await _pump(tester, map, f, size: const Size(390, 844), dpr: 2);
        await _shot(tester, '${name}_phone_hell');
      });
    }

    testWidgets('Dateityp wechseln: JPEG → GIF, Project-XML → MPX, Interaktive Map', (tester) async {
      await _pump(tester, map, ExportFormat.jpeg);
      await tester.tap(find.text('GIF'));
      await _settle(tester);
      expect(find.text('Als GIF speichern'), findsOneWidget);
      await _pump(tester, map, ExportFormat.mspdi);
      await tester.tap(find.text('MPX'));
      await _settle(tester);
      expect(find.text('Als MPX speichern'), findsOneWidget);
      await _pump(tester, map, ExportFormat.html);
      await tester.tap(find.text('Interaktive Map'));
      await _settle(tester);
      expect(find.textContaining('Interaktive Map ·'), findsOneWidget);
      await _shot(tester, 'html_interaktiv_desktop_hell');
    });

    testWidgets('Speichern schreibt PowerPoint, Excel und Pack & Go', (tester) async {
      final saved = <String, List<int>>{};
      debugBytesSaver = (name, bytes, mime) async {
        saved[name] = bytes;
        return name;
      };
      for (final f in [ExportFormat.xlsx, ExportFormat.mpx, ExportFormat.packAndGo]) {
        await _pump(tester, map, f);
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const ValueKey('export.save')));
          await Future<void>.delayed(const Duration(milliseconds: 800));
        });
        await _settle(tester);
      }
      expect(saved.keys, containsAll(['2025_Winter_Schweden.xlsx', '2025_Winter_Schweden.mpx', '2025_Winter_Schweden.zip']));
      final zip = ZipDecoder().decodeBytes(saved['2025_Winter_Schweden.zip']!);
      expect(zip.files.first.name, '2025_Winter_Schweden.areole', reason: 'ungespeichert: eigenes Format');
    });
  }, skip: packlistenSkip != null);
}
