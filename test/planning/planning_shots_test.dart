// Screenshots der Planungsansichten nach build/shots/planung_*.png (Gantt
// geteilt/allein, Zeitplan Woche/Monat, Kanban, Aufgabenliste) – hell/dunkel,
// Desktop 1440×900 und Handy 390×844.
//
//   flutter test test/planning/planning_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/features/planning/planning_feature.dart';
import 'package:areole/features/planning/planning_state.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';
import 'planning_sample.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  debugDisableShadows = false;
  await tester.pump();
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/planung_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

class _Device {
  const _Device(this.name, this.size, this.dpr);
  final String name;
  final Size size;
  final double dpr;
}

const _desktop = _Device('desktop', Size(1440, 900), 1);
const _phone = _Device('handy', Size(390, 844), 2);

Future<Workspace> _pump(
  WidgetTester tester,
  _Device d, {
  required bool dark,
  required String view,
  String select = 'Design',
}) async {
  SharedPreferences.setMockInitialValues({});
  usePlanningClock();
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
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
  await _settle(tester);
  return ws;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
  });

  for (final d in [_desktop, _phone]) {
    for (final dark in [false, true]) {
      final suffix = '${d.name}_${dark ? 'dunkel' : 'hell'}';

      testWidgets('Gantt $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark, view: kGanttViewId);
        if (d == _desktop) {
          ws.current!.canvas.fitToView();
          await _settle(tester);
        }
        await _capture(tester, 'gantt_$suffix');
        if (d == _desktop) {
          PlanningState.of(ws.current!).ganttAlone = true;
          await _settle(tester);
          await _capture(tester, 'gantt_allein_$suffix');
        }
      }, skip: !_enabled);

      testWidgets('Zeitplan $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark, view: kScheduleViewId);
        await _capture(tester, 'zeitplan_woche_$suffix');
        final st = PlanningState.of(ws.current!)..range = ScheduleRange.month;
        if (d == _phone) st.anchor = DateTime(2026, 11, 11);
        await _settle(tester);
        await _capture(tester, 'zeitplan_monat_$suffix');
      }, skip: !_enabled);

      testWidgets('Kanban $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark, view: kKanbanViewId);
        await _capture(tester, 'kanban_$suffix');
        PlanningState.of(ws.current!).grouping = KanbanGrouping.resource;
        await _settle(tester);
        await _capture(tester, 'kanban_ressource_$suffix');
      }, skip: !_enabled);

      testWidgets('Aufgaben $suffix', (tester) async {
        await _pump(tester, d, dark: dark, view: kTaskListViewId);
        await _capture(tester, 'aufgaben_$suffix');
      }, skip: !_enabled);
    }
  }
}
