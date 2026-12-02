// Bedienung von Export-Dialog, Drucken, Vorlagen-Galerie, Neue Reise und
// Vergleichsansicht – mit echten Packlisten-Kopien. Mit
// `--dart-define=SHOTS=true` entstehen Screenshots in build/shots/export_*.png
// (hell/dunkel, Desktop 1440×900 und Handy 390×844).

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/compare/compare_view.dart';
import 'package:areole/features/compare/map_diff.dart';
import 'package:areole/features/export/dialog_frame.dart';
import 'package:areole/features/export/export_dialog.dart';
import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/features/export/print_dialog.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/templates/new_trip_dialog.dart';
import 'package:areole/features/templates/template_gallery.dart';
import 'package:areole/features/templates/template_logic.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/test_fonts.dart';
import 'export_formats_test.dart' show fileAsset;

const _shots = bool.fromEnvironment('SHOTS');
final _key = GlobalKey();

class _Device {
  const _Device(this.name, this.size, this.dpr);
  final String name;
  final Size size;
  final double dpr;
}

const _desktop = _Device('desktop', Size(1440, 900), 1);
const _phone = _Device('phone', Size(390, 844), 2);

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_shots) return;
  final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/export_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}

late Directory _tmp;

/// Kopie einer Fixture im Temp-Ordner (Originale nie anfassen).
String _copy(String name) {
  final path = p.join(_tmp.path, name);
  if (!File(path).existsSync()) {
    File(path).writeAsBytesSync(fixtureBytes(name));
  }
  return path;
}

Future<Workspace> _app(WidgetTester tester, _Device d,
    {bool dark = false, String fixture = '2025_Winter_Schweden.mmap'}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final path = _copy(fixture);
  final doc = MapDocument(map: MmapReader.read(File(path).readAsBytesSync()), path: path);
  doc.select(doc.map.root.id);
  ws.openDocument(doc);
  await tester.pumpWidget(RepaintBoundary(key: _key, child: AreoleApp(workspace: ws)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  return ws;
}

BuildContext _ctx(WidgetTester tester) => tester.element(find.byType(MapCanvas));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() => _tmp = Directory.systemTemp.createTempSync('areole_ui_'));
  tearDown(() {
    debugBytesSaver = null;
    debugPdfPrinter = null;
    try {
      _tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // Virenscanner hält frisch geschriebene Dateien kurz fest – egal.
    }
  });

  group('Befehle', () {
    testWidgets('Export, Drucken, Vorlagen, Vergleich sind registriert', (tester) async {
      final ws = await _app(tester, _desktop);
      for (final id in [
        'export.dialog', 'export.png', 'export.svg', 'export.pdf', 'export.docx',
        'export.html', 'export.markdown', 'export.opml', 'export.text', 'export.csv',
        'file.print', 'file.import', 'file.newFromTemplate', 'file.newTrip',
        'file.saveAsTemplate', 'view.compare',
      ]) {
        expect(ws.commands[id], isNotNull, reason: id);
      }
      expect(ws.commands['export.planned.0'], isNull);
      // Strg+P öffnet den Druckdialog.
      await tester.tap(find.byType(MapCanvas));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _settle(tester);
      expect(find.byType(PrintDialog), findsOneWidget);
    });
  }, skip: packlistenSkip);

  group('Export-Dialog', () {
    for (final (d, dark) in [(_desktop, false), (_desktop, true), (_phone, false)]) {
      final mode = dark ? 'dunkel' : 'hell';
      testWidgets('PDF/SVG/Word/CSV ${d.name} $mode', (tester) async {
        final ws = await _app(tester, d, dark: dark);
        unawaited(ws.commands['export.dialog']!.run(CommandContext(ws, _ctx(tester))));
        await _settle(tester);
        expect(find.byType(ExportDialog), findsOneWidget);
        await _shot(tester, 'pdf_${d.name}_$mode');
        if (d == _desktop && !dark) {
          for (final f in [ExportFormat.svg, ExportFormat.docx, ExportFormat.csv, ExportFormat.html]) {
            await tester.tap(find.byKey(ValueKey('export.format.${f.name}')));
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
            await _settle(tester);
            await _shot(tester, '${f.name}_${d.name}_$mode');
          }
        }
      });
    }

    testWidgets('Speichern schreibt gültige Datei über den Speichern-Dialog', (tester) async {
      final ws = await _app(tester, _desktop);
      final saved = <String, List<int>>{};
      debugBytesSaver = (name, bytes, mime) async {
        saved[name] = bytes;
        return p.join(_tmp.path, name);
      };
      final doc = ws.current!.document;
      await tester.pumpWidget(RepaintBoundary(
        key: _key,
        child: MaterialApp(
          home: Scaffold(
            body: ExportDialog(
              map: doc.map,
              mapName: doc.title,
              initial: ExportFormat.docx,
              exporter: MapExporter(doc.map, mapName: doc.title, loadAsset: fileAsset),
            ),
          ),
        ),
      ));
      await _settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('export.save')));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await _settle(tester);
      expect(saved.keys, ['2025_Winter_Schweden.docx']);
      expect(saved.values.single.sublist(0, 2), [0x50, 0x4B]); // ZIP
    });
  }, skip: packlistenSkip);

  group('Drucken', () {
    for (final (d, dark) in [(_desktop, false), (_phone, true)]) {
      final mode = dark ? 'dunkel' : 'hell';
      testWidgets('Seitenansicht ${d.name} $mode', (tester) async {
        final ws = await _app(tester, d, dark: dark);
        unawaited(ws.commands['file.print']!.run(CommandContext(ws, _ctx(tester))));
        await _settle(tester);
        expect(find.byType(PrintDialog), findsOneWidget);
        // Datei-Vorgabe: 2 Seiten nebeneinander (Druckoptionen im .mmap-Format).
        expect(find.text('Seite 1 von 2'), findsWidgets);
        await _shot(tester, 'print_${d.name}_$mode');
      });
    }

    testWidgets('Drucken übergibt ein PDF an den System-Dialog', (tester) async {
      final ws = await _app(tester, _desktop);
      List<int>? printed;
      debugPdfPrinter = (pdf, job) async {
        printed = pdf;
        return true;
      };
      final doc = ws.current!.document;
      await tester.pumpWidget(MaterialApp(
        home: PrintDialog(
          map: doc.map,
          mapName: doc.title,
          exporter: MapExporter(doc.map, mapName: doc.title, loadAsset: fileAsset),
        ),
      ));
      await _settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('print.go')));
        // PDF-Aufbau samt Schrift-Einbettung dauert je nach Rechner länger.
        for (var i = 0; i < 50 && printed == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
      await _settle(tester);
      expect(printed, isNotNull);
      expect(String.fromCharCodes(printed!.sublist(0, 5)), '%PDF-');
    });
  }, skip: packlistenSkip);

  group('Vorlagen', () {
    for (final (d, dark) in [(_desktop, false), (_desktop, true), (_phone, false)]) {
      final mode = dark ? 'dunkel' : 'hell';
      testWidgets('Galerie ${d.name} $mode', (tester) async {
        await _app(tester, d, dark: dark);
        final store = UserTemplateStore(Directory(p.join(_tmp.path, 'Vorlagen')));
        final mine = await tester.runAsync(() async {
          await store.save(MmapReader.read(fixtureBytes('2024_Winter_Schweden.mmap')),
              'Winterreise');
          return store.list();
        });
        final dir = installedTemplateDir();
        final installed = dir == null
            ? <File>[]
            : (dir.listSync(recursive: true).whereType<File>()
                .where((f) => f.path.endsWith('.mmat')).take(8).toList());
        GalleryResult? result;
        unawaited(showDialog<GalleryResult>(
          context: _ctx(tester),
          builder: (_) => TemplateGallery(userFiles: mine!, installedFiles: installed, installedDir: dir),
        ).then((r) => result = r));
        await _settle(tester);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await _settle(tester);
        await _shot(tester, 'vorlagen_${d.name}_$mode');
        if (d == _desktop && !dark) {
          await tester.tap(find.byKey(const ValueKey('template.Wochenplan')));
          await _settle(tester);
          await _shot(tester, 'vorlagen_wochenplan_${d.name}_$mode');
          await tester.tap(find.byKey(const ValueKey('template.create')));
          await _settle(tester);
          expect(result, isA<GalleryMap>());
          expect((result! as GalleryMap).map.root.text, 'Wochenplan');
        }
      });
    }

    testWidgets('Neue Reise: Vorschlag 2026_Winter_Schweden, Datei angelegt', (tester) async {
      final ws = await _app(tester, _desktop);
      final path = ws.current!.document.path!;
      NewTripResult? result;
      unawaited(showDialog<NewTripResult>(
        context: _ctx(tester),
        builder: (_) => NewTripDialog(
          sources: [TripSource(path, liveBytes: File(path).readAsBytesSync())],
          now: DateTime(2026, 11, 2),
        ),
      ).then((r) => result = r));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await _settle(tester);
      expect(find.text('2026_Winter_Schweden.mmap'), findsOneWidget);
      await _shot(tester, 'neue_reise_desktop_hell');
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('trip.create')));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await _settle(tester);
      expect(result, isNotNull);
      expect(p.basename(result!.path), '2026_Winter_Schweden.mmap');
      expect(File(result!.path).existsSync(), isTrue);
    });
  }, skip: packlistenSkip);

  group('Vergleich', () {
    for (final (d, dark) in [(_desktop, false), (_desktop, true), (_phone, false)]) {
      final mode = dark ? 'dunkel' : 'hell';
      testWidgets('2024 → 2025 ${d.name} $mode', (tester) async {
        await _app(tester, d, dark: dark);
        final a = CompareSide(MmapReader.read(fixtureBytes('2024_Winter_Schweden.mmap')),
            '2024_Winter_Schweden');
        final b = CompareSide(MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap')),
            '2025_Winter_Schweden');
        unawaited(Navigator.of(_ctx(tester)).push(MaterialPageRoute<void>(
            builder: (_) => CompareView(old: a, fresh: b))));
        await _settle(tester);
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(CompareView), findsOneWidget);
        final diff = compareMaps(a.map, b.map);
        expect(find.text('Anorak'), findsWidgets);
        await _shot(tester, 'vergleich_${d.name}_$mode');
        // Eintrag antippen → Map zentriert das Thema.
        await tester.tap(find.text('Daunenjacke').first);
        await _settle(tester);
        await tester.pump(const Duration(milliseconds: 500));
        await _shot(tester, 'vergleich_auswahl_${d.name}_$mode');
        expect(diff.count(DiffKind.removed), greaterThan(0));
      });
    }

    testWidgets('Auswahl-Dialog schlägt das Vorjahr vor', (tester) async {
      _copy('2024_Winter_Schweden.mmap');
      final ws = await _app(tester, _desktop);
      final path = ws.current!.document.path!;
      expect(p.basename(previousYearSibling(path)!), '2024_Winter_Schweden.mmap');
      unawaited(ws.commands['view.compare']!.run(CommandContext(ws, _ctx(tester))));
      await _settle(tester);
      expect(find.text('2024_Winter_Schweden'), findsWidgets);
      await _shot(tester, 'vergleich_auswahl_dialog_desktop_hell');
      await tester.tap(find.byKey(const ValueKey('compare.go')));
      // Die alte Map wird von der Platte gelesen: echte Ein-/Ausgabe und
      // Testuhr abwechselnd laufen lassen.
      for (var i = 0; i < 8 && find.byType(CompareView).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await _settle(tester);
      expect(find.byType(CompareView), findsOneWidget);
    });
  }, skip: packlistenSkip);

  testWidgets('Dialograhmen wird auf dem Handy zum Vollbild', (tester) async {
    await _app(tester, _phone);
    expect(isCompact(_ctx(tester)), isTrue);
  }, skip: packlistenSkip != null);
}
