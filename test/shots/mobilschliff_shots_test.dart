// Screenshots des Handy-Feinschliffs wie am Telefon (1080×2340, Dichte 2,5,
// 3-Tasten-Leiste, Android): Startansicht, Einpassen, Befehls-Sheets,
// Seitenleiste.
//
//   flutter test test/shots/mobilschliff_shots_test.dart --dart-define=SHOTS=true
//   → build/shots/mobilschliff_*.png

import 'dart:async';

import 'package:areole/features/shell/commands.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_harness.dart' show inlineEditor;
import '../support/shot_capture.dart';
import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Handy-Feinschliff', (tester) async {
    if (!_shots) return;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    debugSubstituteSegoeUi = true; // Selawik wie am Telefon
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    tester.view.viewPadding = const FakeViewPadding(top: 60, bottom: 120);
    tester.view.padding = const FakeViewPadding(top: 60, bottom: 120);
    addTearDown(tester.view.reset);
    final ws = createWorkspace();
    ws.themeMode = ThemeMode.light;
    ws.openSample();
    await tester.pumpWidget(shotApp(ws));
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_start');
    ws.current!.canvas.fitToView();
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_einpassen');
    for (final m in ['format', 'insert', 'view', 'tasks', 'file', 'export']) {
      await tester.tap(find.byKey(Key('mobile-menu-$m')));
      await _settle(tester);
      await captureApp(tester, 'mobilschliff_menu_$m');
      await tester.drag(
        find.byKey(Key('mobile-sheet-$m')),
        const Offset(0, -4000),
      );
      await _settle(tester);
      await captureApp(tester, 'mobilschliff_menu_${m}_ende');
      await tester.tapAt(const Offset(200, 80));
      await _settle(tester);
    }
    await tester.tap(find.byKey(const Key('mobile-properties')));
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_seitenleiste');
    await tester.tapAt(const Offset(200, 80));
    await _settle(tester);
    debugDefaultTargetPlatformOverride = null;
    debugSubstituteSegoeUi = null;
  });

  // Haarlinien bei Dichte 2,5: alt (immer 1 logisches px) · neu (mit dem
  // Zoom, mind. 1 Bildpunkt) · immer 1 Bildpunkt – je bei 35 %, 56 %, 100 %.
  testWidgets('Haarlinien-Vergleich', (tester) async {
    if (!_shots) return;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    debugSubstituteSegoeUi = true; // Selawik wie am Telefon
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final ws = createWorkspace();
    ws.themeMode = ThemeMode.light;
    ws.openSample();
    await tester.pumpWidget(shotApp(ws));
    await _settle(tester);
    final c = ws.current!.canvas;
    final root = c.layout[ws.current!.document.map.root.id]!.rect.center;
    for (final scale in [0.35, 0.56, 1.0]) {
      for (final (name, dpr, device) in [
        ('alt', 1.0, 1.0),
        ('neu', 2.5, 1.0),
        ('bildpunkt', 1.0, 2.5),
      ]) {
        c.viewport.set(scale, const Offset(216, 400) - root * scale);
        await tester.pump();
        c
          ..debugKeepScreenPixelRatio = true
          ..screenPixelRatio = dpr
          ..lineDeviceScale = device
          ..refresh();
        await tester.pump();
        await captureApp(
          tester,
          'mobilschliff_linien_${(scale * 100).round()}_$name',
        );
      }
    }
    c
      ..screenPixelRatio = 2.5
      ..lineDeviceScale = 1;
    debugDefaultTargetPlatformOverride = null;
    debugSubstituteSegoeUi = null;
  });

  // Weitere Bildschirme am Handy: Start, Gliederung, Gantt, Kanban, Export,
  // Bearbeiten mit Tastatur, quer, dunkel.
  testWidgets('Handy-Bildschirme', (tester) async {
    if (!_shots) return;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    debugSubstituteSegoeUi = true;
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    tester.view.viewPadding = const FakeViewPadding(top: 60, bottom: 120);
    tester.view.padding = const FakeViewPadding(top: 60, bottom: 120);
    addTearDown(tester.view.reset);
    final ws = createWorkspace();
    ws.themeMode = ThemeMode.light;
    await tester.pumpWidget(shotApp(ws));
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_s_startseite');
    ws.openSample();
    await _settle(tester);
    Future<void> run(String id) async {
      final ctx = CommandContext(
        ws,
        tester.element(find.byKey(const Key('mobile-menu-file'))),
      );
      await ws.commands[id]!.run(ctx);
      await _settle(tester);
    }

    await run('packing.toggle');
    await captureApp(tester, 'mobilschliff_s_packen');
    await run('packing.toggle');
    for (final v in ['outline', 'gantt', 'kanban', 'tasks', 'schedule']) {
      await run('view.mode.$v');
      await captureApp(tester, 'mobilschliff_s_$v');
    }
    await run('view.mode.map');
    // Zweig anlegen und tippen, Tastatur offen.
    await tester.tap(find.byKey(const Key('fab-subtopic')));
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 800);
    tester.view.padding = const FakeViewPadding(top: 60);
    await _settle(tester);
    await tester.enterText(inlineEditor(), 'Stirnlampe mit Akku');
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_s_tastatur');
    tester.view.viewInsets = FakeViewPadding.zero;
    tester.view.padding = const FakeViewPadding(top: 60, bottom: 120);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    // Dialog-Befehle kehren erst beim Schließen zurück: nicht abwarten.
    unawaited(
      ws.commands['export.dialog']!.run(
        CommandContext(
          ws,
          tester.element(find.byKey(const Key('mobile-menu-file'))),
        ),
      ),
    );
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_s_export');
    Navigator.of(tester.element(find.byKey(const Key('mobile-menu-file'))))
        .pop();
    await _settle(tester);
    // Quer.
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.viewPadding = const FakeViewPadding(top: 60, right: 120);
    tester.view.padding = const FakeViewPadding(top: 60, right: 120);
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_s_quer');
    await tester.tap(find.byKey(const Key('mobile-menu-format')));
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_s_quer_format');
    await tester.tapAt(const Offset(500, 30));
    await _settle(tester);
    // Dunkel, hochkant.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.viewPadding = const FakeViewPadding(top: 60, bottom: 120);
    tester.view.padding = const FakeViewPadding(top: 60, bottom: 120);
    ws.themeMode = ThemeMode.dark;
    ws.refresh();
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_s_dunkel');
    await tester.tap(find.byKey(const Key('mobile-menu-view')));
    await _settle(tester);
    await captureApp(tester, 'mobilschliff_s_dunkel_ansicht');
    debugDefaultTargetPlatformOverride = null;
    debugSubstituteSegoeUi = null;
  });
}
