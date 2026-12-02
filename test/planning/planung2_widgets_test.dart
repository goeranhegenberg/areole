// Bedienung der neuen Planungsteile in der echten Shell: Map-Kalender-Dialog
// (Arbeitstage, Stunden, Feiertagsvorschlag, Übernehmen, Undo), Ressourcen
// verwalten (anlegen, Verfügbarkeit, umbenennen = zusammenführen), Gantt
// exportieren/kopieren, Gantt rechts angedockt, Aufrollen im Register.
// Mit SHOTS=true entstehen dabei Bilder unter build/shots/planung2_*.png:
//
//   flutter test test/planning/planung2_widgets_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/export/dialog_frame.dart';
import 'package:areole/features/planning/gantt/gantt_export.dart';
import 'package:areole/features/planning/gantt/gantt_print_dialog.dart';
import 'package:areole/features/planning/gantt/gantt_view.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/features/planning/planning_feature.dart';
import 'package:areole/features/planning/planning_state.dart';
import 'package:areole/features/planning/resource_dialog.dart';
import 'package:areole/features/planning/resource_model.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/main.dart';
import 'package:areole/model/task_rollup.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';
import 'planning_sample.dart';

const _shots = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_shots) return;
  debugDisableShadows = false;
  await tester.pump();
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/planung2_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

Future<Workspace> _app(
  WidgetTester tester, {
  String view = kGanttViewId,
  Size size = const Size(1440, 900),
  double dpr = 1,
  bool dark = false,
  String select = 'Design',
}) async {
  SharedPreferences.setMockInitialValues({});
  usePlanningClock();
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final map = planningSampleMap();
  final doc = MapDocument(map: map, title: 'Website-Relaunch');
  doc.select(byText(map, select).id);
  ws.openDocument(doc);
  ws.views.activate(ws.current!, view);
  await tester.pumpWidget(
    RepaintBoundary(key: _shotKey, child: AreoleApp(workspace: ws)),
  );
  await _frames(tester);
  return ws;
}

Future<void> _frames(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

Future<void> _run(WidgetTester tester, Workspace ws, String id) async {
  final context = tester.element(find.byType(Scaffold).first);
  // Nicht abwarten: Dialoge bleiben offen.
  ws.commands[id]!.run(CommandContext(ws, context));
  await _frames(tester);
}

MapDocument _doc(Workspace ws) => ws.current!.document;

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
  });

  testWidgets('Map-Kalender: Samstag, 6 h, Feiertage Sachsen, Undo', (tester) async {
    final ws = await _app(tester);
    await _run(tester, ws, 'task.calendar');
    expect(find.text('Map-Kalender'), findsOneWidget);
    await tester.tap(find.byKey(const Key('calendar-day-5'))); // Sa
    await tester.tap(find.byKey(const Key('calendar-day-4'))); // Fr frei
    await _frames(tester, 2);
    final minus = find.descendant(
      of: find.byKey(const Key('calendar-hours')),
      matching: find.byIcon(Icons.remove_rounded),
    );
    await tester.tap(minus);
    await _frames(tester, 2);
    await tester.tap(minus);
    await _frames(tester, 2);
    await tester.tap(find.byKey(const Key('calendar-suggest')));
    await _frames(tester, 3);
    expect(find.byKey(const Key('calendar-suggestions')), findsOneWidget);
    await _capture(tester, 'kalender_vorschlag_desktop_hell');
    await tester.tap(find.byKey(const Key('calendar-take')));
    await _frames(tester, 3);
    expect(find.byKey(const Key('calendar-suggestions')), findsNothing);
    await _capture(tester, 'kalender_desktop_hell');
    await tester.tap(find.byKey(const Key('calendar-apply')));
    await _frames(tester);
    final cal = _doc(ws).map.calendar!;
    expect(cal.workHours, 6);
    expect(cal.isWorkWeekday(DateTime.saturday), isTrue);
    expect(cal.isWorkWeekday(DateTime.friday), isFalse);
    expect(cal.isHoliday(DateTime(2026, 11, 18)), isTrue);
    // Termine folgen dem Kalender: keine Aufgabe beginnt an einem freien Tag.
    for (final t in _doc(ws).map.allTopics) {
      final s = t.task.startDate;
      if (s != null && !t.task.computed) {
        expect(cal.isWorkingDay(s), isTrue, reason: t.text);
      }
    }
    // Dauer bleibt (5 Werktage à 8 h = 40 h = 7 Werktage à 6 h).
    final design = byText(_doc(ws).map, 'Design').task;
    expect(design.durationMinutes, 2400);
    expect(taskSpan(design, cal)!.workdays, 7);
    await _capture(tester, 'gantt_kalender_desktop_hell');
    _doc(ws).undo();
    await _frames(tester);
    expect(_doc(ws).map.calendar, isNull);
  });

  testWidgets('Ressourcen verwalten: anlegen, Verfügbarkeit, zusammenführen', (tester) async {
    final ws = await _app(tester, view: kTaskListViewId);
    await _run(tester, ws, 'task.resources.manage');
    expect(find.text('Ressourcen verwalten'), findsOneWidget);
    await tester.tap(find.byKey(const Key('resource-new')));
    await _frames(tester, 3);
    await tester.enterText(find.byKey(const Key('prompt-field')), 'Team Technik');
    await tester.tap(find.byKey(const Key('prompt-ok')));
    await _frames(tester, 3);
    await tester.tap(find.byKey(const Key('resource-hours-20')));
    await _frames(tester, 3);
    final entry = _doc(ws).map.markerList!.resources.firstWhere((r) => r.name == 'Team Technik');
    expect(entry.availability, 20);
    // Tanya auswählen und auf Christophe umbenennen = zusammenführen.
    await tester.tap(find.byKey(const Key('resource-row-Tanya')));
    await _frames(tester, 3);
    await _capture(tester, 'ressourcen_desktop_hell');
    await tester.enterText(
      find.descendant(of: find.byType(ResourceDialog), matching: find.byType(TextField)).first,
      'Christophe',
    );
    await _frames(tester, 2);
    expect(find.text('Zusammenführen'), findsOneWidget);
    await tester.tap(find.byKey(const Key('resource-rename')));
    await _frames(tester, 3);
    final names = mapResources(_doc(ws).map);
    expect(names, isNot(contains('Tanya')));
    final design = byText(_doc(ws).map, 'Design');
    expect(design.task.resources.where((r) => r == 'Christophe'), hasLength(1));
    await tester.tap(find.byKey(const Key('resource-close')));
    await _frames(tester);
    await _capture(tester, 'aufgaben_auslastung_desktop_hell');
  });

  testWidgets('Gantt exportieren (PNG) und kopieren', (tester) async {
    final ws = await _app(tester);
    final saved = <String, Uint8List>{};
    debugBytesSaver = (name, bytes, mime) async {
      saved[name] = bytes;
      return 'C:/Temp/$name';
    };
    Uint8List? clip;
    debugGanttClipboard = (png) async => clip = png;
    addTearDown(() {
      debugBytesSaver = null;
      debugGanttClipboard = null;
    });
    await _run(tester, ws, 'export.gantt');
    expect(find.text('Gantt-Diagramm drucken / exportieren'), findsOneWidget);
    await _capture(tester, 'gantt_export_dialog_desktop_hell');
    await tester.tap(find.text('PNG'));
    await _frames(tester, 3);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('gantt-export-go')));
      for (var i = 0; i < 20 && saved.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    });
    await _frames(tester);
    expect(saved.keys.single, 'Website-Relaunch Gantt.png');
    expect(saved.values.single.length, greaterThan(1000));
    // Kopieren über die Gantt-Leiste.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('gantt-copy')));
      for (var i = 0; i < 20 && clip == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    });
    expect(clip, isNotNull);
    if (_shots) {
      final sheet = GanttSheet.of(
        _doc(ws).map,
        GanttSheetOptions(title: 'Website-Relaunch'),
      );
      await tester.runAsync(() async {
        await File('build/shots/planung2_gantt_export.png')
            .writeAsBytes(await sheet.png());
        final dark = GanttSheet.of(
          _doc(ws).map,
          GanttSheetOptions(title: 'Website-Relaunch', dark: true, zoom: GanttZoom.week),
        );
        await File('build/shots/planung2_gantt_export_woche_dunkel.png')
            .writeAsBytes(await dark.png());
        await File('build/shots/planung2_gantt_export.svg').writeAsString(sheet.svg());
      });
    }
  });

  for (final dark in [false, true]) {
    final suffix = dark ? 'dunkel' : 'hell';
    testWidgets('Gantt rechts und oben angedockt ($suffix)', (tester) async {
      final ws = await _app(tester, dark: dark);
      final st = PlanningState.of(ws.current!);
      st.dock = GanttDock.right;
      st.showOverload = true;
      await _frames(tester);
      final gantt = tester.getRect(find.byType(GanttPanel));
      final map = tester.getRect(find.byType(MapCanvas).first);
      expect(gantt.left, greaterThan(map.left));
      expect(gantt.height, greaterThan(500));
      await _capture(tester, 'gantt_rechts_desktop_$suffix');
      // Teiler ziehen verbreitert das Gantt.
      final before = gantt.width;
      await tester.drag(find.byKey(const Key('gantt-split-handle')), const Offset(-120, 0));
      await _frames(tester);
      expect(tester.getRect(find.byType(GanttPanel)).width, greaterThan(before + 60));
      st.dock = GanttDock.top;
      await _frames(tester);
      expect(
        tester.getRect(find.byType(GanttPanel)).top,
        lessThan(tester.getRect(find.byType(MapCanvas).first).top),
      );
      await _capture(tester, 'gantt_oben_desktop_$suffix');
    });
  }

  testWidgets('Aufrollen im Register Aufgabe', (tester) async {
    final ws = await _app(tester, select: 'Umsetzung');
    ws.sidebarPanel = 'task';
    await _frames(tester);
    await tester.dragUntilVisible(
      find.byKey(const Key('rollup-switch')),
      find.byKey(const Key('task-panel')),
      const Offset(0, -200),
    );
    await _frames(tester, 2);
    await tester.tap(find.byKey(const Key('rollup-switch')));
    await _frames(tester);
    final t = byText(_doc(ws).map, 'Umsetzung').task;
    expect(t.rollup, isTrue);
    expect(t.computed, isTrue);
    expect(t.startDate, isNotNull);
    expect(find.byKey(const Key('computed-hint')), findsOneWidget);
    // Fortschritt nach Dauer gewichtet, wie die Referenz.
    expect(t.percentage, isNotNull);
    expect(TaskRollup.of(_doc(ws).map).effective(byText(_doc(ws).map, 'Umsetzung').id), t.percentage);
    await _capture(tester, 'aufrollen_desktop_hell');
  });

  testWidgets('Handy: Kalender und Ressourcen als Vollbild', (tester) async {
    final ws = await _app(tester, size: const Size(390, 844), dpr: 2);
    await _run(tester, ws, 'task.calendar');
    // Am Handy steht der Vorschlag-Knopf unter der Aufgabenanzeige – erst
    // hinrollen, dann tippen.
    await tester.ensureVisible(find.byKey(const Key('calendar-suggest')));
    await _frames(tester, 3);
    await tester.tap(find.byKey(const Key('calendar-suggest')));
    await _frames(tester, 3);
    await _capture(tester, 'kalender_handy_hell');
    Navigator.of(tester.element(find.byType(AreoleDialogFrame))).pop();
    await _frames(tester);
    await _run(tester, ws, 'task.resources.manage');
    await _capture(tester, 'ressourcen_handy_hell');
    expect(find.text('Ressourcen verwalten'), findsOneWidget);
  });

  testWidgets('Dunkel: Kalender und Ressourcen', (tester) async {
    final ws = await _app(tester, dark: true);
    await _run(tester, ws, 'task.calendar');
    await tester.tap(find.byKey(const Key('calendar-suggest')));
    await _frames(tester, 3);
    await _capture(tester, 'kalender_desktop_dunkel');
    Navigator.of(tester.element(find.byType(AreoleDialogFrame))).pop();
    await _frames(tester);
    await _run(tester, ws, 'task.resources.manage');
    await _capture(tester, 'ressourcen_desktop_dunkel');
  });

  test('Rollup-Hilfe isInRollupBranch', () {
    final map = planningSampleMap();
    final p = byText(map, 'Umsetzung')..task.rollup = true;
    expect(isInRollupBranch(map, byText(map, 'Design')), isTrue);
    expect(isInRollupBranch(map, byText(map, 'Kickoff')), isFalse);
    expect(p.task.rollup, isTrue);
  });
}
