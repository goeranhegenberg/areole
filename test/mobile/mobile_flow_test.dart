// Mobile Bedienung im Handy-Format (390×844, quer 844×390) mit der echten
// Shell und dem Android-Dateidienst (Kanal nachgebildet, echte Packliste):
// Öffnen über die Systemauswahl → Abhak-Modus startet → abhaken → „Nur
// Offenes" → automatisch speichern → Zurück-Taste; Langdruck-Kontextmenü,
// Umbenennen mit Bildschirmtastatur, Pinch/Pan.
//
// Screenshots: flutter test test/mobile --dart-define=SHOTS=true
//   → build/shots/mobile_*.png

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/mobile/android_file_service.dart';
import 'package:areole/features/mobile/mobile_back_scope.dart';
import 'package:areole/features/mobile/mobile_feature.dart';
import 'package:areole/features/mobile/saf_path.dart';
import 'package:areole/features/packing/packing_mode.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/app_harness.dart';
import '../support/test_fonts.dart';
import 'fake_saf.dart';

const _shots = bool.fromEnvironment('SHOTS');
const _fixture = '2025_Winter_Schweden.mmap';
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_shots) return;
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/mobile_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}

class _App {
  _App(this.ws, this.saf, this.service, this.mobile, this.tmp);
  final Workspace ws;
  final FakeSafProvider saf;
  final AndroidMapFileService service;
  final MobileFeature mobile;
  final Directory tmp;
}

Future<_App> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool dark = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  // Echte Schatten nur für Screenshots (siehe [_testWidgets]).
  debugDisableShadows = !_shots;
  final tmp = Directory.systemTemp.createTempSync('areole_mobile_');
  addTearDown(() => tmp.deleteSync(recursive: true));
  final saf = FakeSafProvider();
  addTearDown(saf.dispose);
  final service = AndroidMapFileService(
    config: MmapFileConfig(
      backupDir: Directory(p.join(tmp.path, 'backups')),
      userName: 'Areole',
      writeLock: false,
    ),
    preview: (_) async => null,
    inboxDir: () async => Directory(p.join(tmp.path, 'Eingang')),
  );
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  registerFilesFeature(
    ws,
    service: service,
    lifecycle: false,
    quickFolders: false,
  );
  final mobile = registerMobileFeature(ws, service: service, lifecycle: false);
  addTearDown(() {
    mobile.dispose();
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    MapFileHooks.onPickOpenPath = null;
    RecentFiles.describeLocation = null;
  });
  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: AreoleApp(workspace: ws),
    ),
  );
  await tester.pump();
  return _App(ws, saf, service, mobile, tmp);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Öffnet die Packliste über „Öffnen …" (Systemauswahl).
Future<String> _openViaPicker(WidgetTester tester, _App app) async {
  final uri = app.saf.addFixture(_fixture);
  app.saf.nextPick = uri;
  await tester.tap(find.byKey(const Key('start-open')));
  await tester.runAsync(() async {
    for (var i = 0; i < 20 && app.ws.current == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  await _settle(tester);
  return uri;
}

/// testWidgets, das die Schatten-Einstellung vor der Invarianten-Prüfung
/// des Frameworks zurücksetzt (addTearDown liefe zu spät).
void _testWidgets(String name, WidgetTesterCallback body, {bool? skip}) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      debugDisableShadows = true;
    }
  }, skip: skip);
}

void main() {
  setUpAll(loadAppFonts);

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';
    _testWidgets(
      'Packliste am Handy: öffnen, abhaken, speichern, zurück ($mode)',
      (tester) async {
        final app = await _pump(tester, dark: dark);
        final ws = app.ws;
        await _capture(tester, 'start_$mode');

        final uri = await _openViaPicker(tester, app);
        final tab = ws.current!;
        expect(SafPath.tryParse(tab.document.path)!.uri, uri);
        expect(tab.document.title, '2025_Winter_Schweden');

        // Packliste → Abhak-Modus als Checkliste startet von selbst.
        final packing = PackingMode.of(tab);
        expect(packing.active, isTrue);
        expect(packing.listView, isTrue);
        expect(find.byKey(const Key('packing-list')), findsOneWidget);
        await _capture(tester, 'checkliste_$mode');

        // Großer Eintrag: ein Tipp = ein Haken (≥ 48 dp hoch).
        final doc = tab.document;
        final item = doc.map.allTopics.firstWhere((t) => t.text == 'Löffel');
        final row = find.byKey(Key('packing-item-${item.id}'));
        await tester.scrollUntilVisible(
          row,
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const Key('packing-list')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
        await tester.tap(row);
        await _settle(tester);
        expect(item.task.percentage, 100);
        expect(doc.dirty, isTrue);
        await _capture(tester, 'checkliste_abgehakt_$mode');

        // „Nur Offenes": der Eintrag verschwindet aus der Liste.
        await tester.tap(find.byKey(const Key('packing-only-open')));
        await _settle(tester);
        expect(row, findsNothing);
        await _capture(tester, 'checkliste_nur_offenes_$mode');

        // App geht in den Hintergrund → automatisch in dieselbe URI speichern.
        await tester.runAsync(app.mobile.saveAllDirty);
        expect(doc.dirty, isFalse);
        final saved = MmapReader.read(app.saf.files[uri]!);
        expect(
          saved.allTopics.firstWhere((t) => t.id == item.id).task.percentage,
          100,
        );

        // Zurück-Taste: Map → Startseite; dort beendet Zurück die App.
        expect(wouldHandleBack(ws), isTrue);
        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(ws.showingStart, isTrue);
        expect(wouldHandleBack(ws), isFalse);
        // Zuletzt geöffnet zeigt den Ort statt der content://-URI.
        expect(
          find.text('Interner Speicher › Download › Packlisten'),
          findsOneWidget,
        );
        await _capture(tester, 'start_zuletzt_$mode');
      },
      skip: packlistenSkip != null,
    );
  }

  _testWidgets(
    'Öffnen startet im Ordner der letzten Datei, Abbrechen tut nichts',
    (tester) async {
      final app = await _pump(tester);
      final uri = await _openViaPicker(tester, app);
      app.ws.showStart();
      await _settle(tester);
      app.saf.nextPick = null;
      await tester.tap(find.byKey(const Key('start-open')));
      await _settle(tester);
      expect(app.saf.lastInitialUri, uri);
      expect(app.ws.tabs, hasLength(1));
    },
    skip: packlistenSkip != null,
  );

  _testWidgets('Zurück auf der Startseite speichert erst, dann Beenden', (
    tester,
  ) async {
    final app = await _pump(tester);
    final uri = await _openViaPicker(tester, app);
    final doc = app.ws.current!.document;
    final item = doc.map.allTopics.firstWhere((t) => t.text == 'Pullover');
    doc.toggleDone(item.id);
    app.ws.showStart();
    await _settle(tester);
    expect(doc.dirty, isTrue);
    // Ungespeichert: Zurück beendet nicht sofort, sondern speichert zuerst.
    await tester.runAsync(() async {
      await tester.binding.handlePopRoute();
      for (var i = 0; i < 50 && doc.dirty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(doc.dirty, isFalse);
    final saved = MmapReader.read(app.saf.files[uri]!);
    expect(
      saved.allTopics.firstWhere((t) => t.id == item.id).task.percentage,
      100,
    );
  }, skip: packlistenSkip != null);

  _testWidgets('„Öffnen mit"/Teilen: nur lesbar → Kopie, Hinweis', (
    tester,
  ) async {
    final app = await _pump(tester);
    final uri = app.saf.addFixture(_fixture, writable: false);
    app.saf.incoming.add(uri);
    await tester.runAsync(app.mobile.openIncoming);
    await _settle(tester);
    final doc = app.ws.current!.document;
    expect(SafPath.isSaf(doc.path), isFalse);
    expect(p.basename(doc.path!), _fixture);
    expect(find.textContaining('nur zum Lesen freigegeben'), findsOneWidget);
  }, skip: packlistenSkip != null);

  _testWidgets('Map am Handy: Langdruck-Menü, Umbenennen mit Tastatur, Zurück', (
    tester,
  ) async {
    final app = await _pump(tester);
    final ws = app.ws;
    ws.openSample();
    await _settle(tester);
    final tab = ws.current!;
    expect(PackingMode.peek(tab)?.active ?? false, isFalse);
    expect(find.byKey(const Key('mobile-menu-file')), findsOneWidget);

    // Langdruck (Touch) auf einen Zweig → Bottom-Sheet mit Schnellaktionen.
    // Erst in den sichtbaren Bereich holen (Handy startet am Hauptthema).
    tab.canvas.centerOnTopic(topicByText(ws, 'Stirnlampe').id);
    await _settle(tester);
    final pos = topicCenter(tester, ws, 'Stirnlampe');
    expect(tester.getRect(find.byType(MapCanvas)).contains(pos), isTrue);
    await tester.longPressAt(pos);
    await _settle(tester);
    expect(find.byKey(const Key('ctx-quick-insert.subtopic')), findsOneWidget);
    expect(find.byKey(const Key('ctx-quick-edit.rename')), findsOneWidget);
    // „Formatierung löschen" steht neben „Format übertragen" im Menü.
    expect(
      find.byKey(const Key('ctx-format.clear'), skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('ctx-format.painter'), skipOffstage: false),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byKey(const Key('ctx-quick-edit.rename'))).height,
      greaterThanOrEqualTo(48),
    );
    await _capture(tester, 'kontextmenue_hell');

    // Umbenennen → Editor; Tastatur geht auf (unten 320 dp).
    await tester.tap(find.byKey(const Key('ctx-quick-edit.rename')));
    await _settle(tester);
    expect(inlineEditor(), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 640);
    addTearDown(tester.view.resetViewInsets);
    await _settle(tester);
    // Untere Befehlsleiste weg, Zweig im sichtbaren Bereich über der Tastatur.
    expect(find.byKey(const Key('mobile-menu-file')), findsNothing);
    final canvasRect = tester.getRect(find.byType(MapCanvas));
    final editorRect = tester.getRect(inlineEditor());
    expect(canvasRect.bottom, lessThanOrEqualTo(844 - 320 + 0.5));
    expect(editorRect.top, greaterThanOrEqualTo(canvasRect.top));
    expect(editorRect.bottom, lessThanOrEqualTo(canvasRect.bottom));
    await tester.enterText(inlineEditor(), 'Stirnlampe + Akku');
    await _settle(tester);
    await _capture(tester, 'editor_tastatur_hell');

    // Zurück übernimmt den Text (die Tastatur schließt Android vorher selbst).
    tester.view.resetViewInsets();
    await _settle(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(inlineEditor(), findsNothing);
    expect(
      tab.document.map.allTopics.any((t) => t.text == 'Stirnlampe + Akku'),
      isTrue,
    );
    expect(ws.showingStart, isFalse);
    expect(find.byKey(const Key('mobile-menu-file')), findsOneWidget);

    // Zurück bei offenem Bottom-Sheet schließt nur das Sheet.
    await tester.tap(find.byKey(const Key('mobile-menu-file')));
    await _settle(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(ws.showingStart, isFalse);
  });

  _testWidgets('Pinch zoomt, ein liegender Finger verschiebt danach weiter', (
    tester,
  ) async {
    final app = await _pump(tester);
    app.ws.openSample();
    await _settle(tester);
    final vp = app.ws.current!.canvas.viewport;
    final canvas = tester.getRect(find.byType(MapCanvas));
    final c = canvas.center;
    final a = await tester.startGesture(c - const Offset(40, 0));
    final b = await tester.startGesture(c + const Offset(40, 0));
    await tester.pump();
    final s0 = vp.scale;
    for (var i = 1; i <= 6; i++) {
      await a.moveTo(c - Offset(40.0 + i * 12, 0));
      await b.moveTo(c + Offset(40.0 + i * 12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(vp.scale, greaterThan(s0 * 1.5));
    await b.up();
    await tester.pump();
    final o0 = vp.offset;
    await a.moveBy(const Offset(0, 60));
    await tester.pump();
    await a.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(vp.offset.dy, greaterThan(o0.dy + 100));
    await a.up();
  });

  _testWidgets('Querformat: Handy-Aufbau, Checkliste und Map', (tester) async {
    final app = await _pump(tester, size: const Size(844, 390));
    await tester.runAsync(() async {
      final uri = app.saf.addFixture(_fixture);
      await app.ws.openPath(SafPath(uri, _fixture).path);
    });
    await _settle(tester);
    final tab = app.ws.current!;
    // Quer bleibt der Handy-Aufbau (untere Leiste), Packliste als Checkliste.
    expect(find.byKey(const Key('mobile-menu-file')), findsOneWidget);
    expect(PackingMode.of(tab).active, isTrue);
    expect(PackingMode.of(tab).listView, isTrue);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'quer_checkliste_hell');

    PackingMode.of(tab).listView = false;
    await _settle(tester);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'quer_abhaken_map_hell');
    final packing = app.ws.commands['packing.toggle']!;
    await packing.run(
      CommandContext(app.ws, tester.element(find.byType(MapCanvas))),
    );
    await _settle(tester);
    expect(PackingMode.of(tab).active, isFalse);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'quer_map_hell');
  }, skip: packlistenSkip != null);
}
