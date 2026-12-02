// Bedienung der Planungsansichten in der echten Shell: Gantt (Balken ziehen,
// Rand ziehen, verknüpfen, Pfeil löschen, einklappen synchron mit der Map),
// Kanban (Karte in andere Spalte), Zeitplan (Karte auf anderen Tag),
// Aufgabenliste (sortieren, suchen). Alles auf demselben MapDocument mit
// Undo.

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/gantt/gantt_view.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/features/planning/planning_feature.dart';
import 'package:areole/features/planning/planning_state.dart';
import 'package:areole/features/planning/task_list_view.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/features/views/view_registry.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_harness.dart' show pressKeys;
import '../support/test_fonts.dart';
import 'planning_sample.dart';

Future<Workspace> _app(
  WidgetTester tester, {
  String view = ViewRegistry.mapId,
  Size size = const Size(1440, 900),
}) async {
  SharedPreferences.setMockInitialValues({});
  usePlanningClock();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = ThemeMode.light;
  ws.openDocument(MapDocument(map: planningSampleMap(), title: 'Projekt'));
  ws.views.activate(ws.current!, view);
  await tester.pumpWidget(AreoleApp(workspace: ws));
  await _frames(tester);
  return ws;
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

MapDocument _doc(Workspace ws) => ws.current!.document;
Topic _t(Workspace ws, String text) => byText(_doc(ws).map, text);

GanttPanelState _gantt(WidgetTester tester) =>
    tester.state<GanttPanelState>(find.byType(GanttPanel));

/// Globale Position eines Punkts der Zeitachse.
Offset _onTimeline(WidgetTester tester, Offset local) =>
    tester.getTopLeft(find.byKey(const Key('gantt-timeline'))) + local;

Future<void> _mouseDrag(
  WidgetTester tester,
  Offset from,
  Offset to, {
  int steps = 8,
}) async {
  final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
  await tester.pump();
  for (var i = 1; i <= steps; i++) {
    await g.moveTo(Offset.lerp(from, to, i / steps)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await _frames(tester);
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
  });

  group('Gantt', () {
    testWidgets('Strg+Alt+G: Map oben, Gantt unten; Handy nur Gantt', (tester) async {
      final ws = await _app(tester);
      await tester.tap(find.byType(MapCanvas));
      await pressKeys(tester, LogicalKeyboardKey.keyG, ctrl: true, alt: true);
      await _frames(tester);
      expect(ws.views.activeId(ws.current!), kGanttViewId);
      expect(find.byType(GanttPanel), findsOneWidget);
      expect(find.byType(MapCanvas), findsOneWidget);
      // Allein zeigen.
      await tester.tap(find.byKey(const Key('gantt-alone')));
      await _frames(tester);
      expect(find.byType(MapCanvas), findsNothing);
      expect(PlanningState.of(ws.current!).ganttAlone, isTrue);
    });

    testWidgets('Handy: nur das Gantt-Diagramm', (tester) async {
      await _app(tester, view: kGanttViewId, size: const Size(390, 844));
      expect(find.byType(GanttPanel), findsOneWidget);
      expect(find.byType(MapCanvas), findsNothing);
    });

    testWidgets('Balken ziehen verschiebt, Strg+Z macht rückgängig', (tester) async {
      final ws = await _app(tester, view: kGanttViewId);
      PlanningState.of(ws.current!).ganttAlone = true;
      await _frames(tester);
      final g = _gantt(tester).geometry!;
      final id = _t(ws, 'Inhalte schreiben').id;
      final i = g.indexOf(id)!;
      final bar = g.rowBar(i)!;
      final from = _onTimeline(tester, bar.center);
      await _mouseDrag(tester, from, from + Offset(g.dayWidth * 3, 0));
      final span = taskSpan(_t(ws, 'Inhalte schreiben').task)!;
      expect(span.start, DateTime(2026, 11, 12));
      expect(span.end, DateTime(2026, 11, 18)); // 5 Werktage bleiben
      expect(_doc(ws).isSelected(id), isTrue);
      await pressKeys(tester, LogicalKeyboardKey.keyZ, ctrl: true);
      await _frames(tester);
      expect(taskSpan(_t(ws, 'Inhalte schreiben').task)!.start, DateTime(2026, 11, 9));
    });

    testWidgets('Rand ziehen ändert das Ende', (tester) async {
      final ws = await _app(tester, view: kGanttViewId);
      PlanningState.of(ws.current!).ganttAlone = true;
      await _frames(tester);
      final g = _gantt(tester).geometry!;
      final i = g.indexOf(_t(ws, 'Entwicklung').id)!;
      final bar = g.rowBar(i)!;
      final from = _onTimeline(tester, Offset(bar.right - 2, bar.center.dy));
      await _mouseDrag(tester, from, from + Offset(g.dayWidth * 2, 0));
      final span = taskSpan(_t(ws, 'Entwicklung').task)!;
      expect(span.start, DateTime(2026, 11, 12));
      expect(span.end, DateTime(2026, 11, 22));
      // Nachfolger „Test & Abnahme" rückt hinter das neue Ende (So → Mo).
      expect(taskSpan(_t(ws, 'Test & Abnahme').task)!.start, DateTime(2026, 11, 23));
      expect(_doc(ws).undoLabel, 'Dauer ändern');
    });

    testWidgets('Kreis am Balken auf anderen Balken = Abhängigkeit', (tester) async {
      final ws = await _app(tester, view: kGanttViewId);
      PlanningState.of(ws.current!).ganttAlone = true;
      final doc = _doc(ws);
      final from = _t(ws, 'Inhalte schreiben');
      doc.select(from.id);
      await _frames(tester);
      final g = _gantt(tester).geometry!;
      final a = g.indexOf(from.id)!;
      final b = g.indexOf(_t(ws, 'Test & Abnahme').id)!;
      final before = taskDependencies(doc.map).length;
      await _mouseDrag(
        tester,
        _onTimeline(tester, g.handleCenter(a)),
        _onTimeline(tester, g.rowBar(b)!.center),
      );
      final deps = taskDependencies(doc.map).toList();
      expect(deps, hasLength(before + 1));
      expect(deps.last.fromId, from.id);
      expect(deps.last.toId, _t(ws, 'Test & Abnahme').id);
      expect(deps.last.dependency, TaskDependency.finishToStart);
      // Neue Abhängigkeit ist ausgewählt → Entf entfernt sie wieder.
      expect(PlanningState.of(ws.current!).selectedDependency, deps.last.id);
      await pressKeys(tester, LogicalKeyboardKey.delete);
      await _frames(tester);
      expect(taskDependencies(doc.map), hasLength(before));
    });

    testWidgets('Pfeil anklicken wählt die Abhängigkeit', (tester) async {
      final ws = await _app(tester, view: kGanttViewId);
      PlanningState.of(ws.current!).ganttAlone = true;
      await _frames(tester);
      final g = _gantt(tester).geometry!;
      final rel = taskDependencies(_doc(ws).map).firstWhere(
        (r) => r.toId == _t(ws, 'Entwicklung').id,
      );
      final path = g.dependencyPath(
        g.indexOf(rel.fromId)!,
        g.indexOf(rel.toId)!,
        rel.dependency!,
      )!;
      // Ein Punkt auf dem Pfeil, der nicht in einem Balken liegt (Balken
      // gehen beim Klicken vor).
      Offset? spot;
      for (var s = 0; s < path.length - 1 && spot == null; s++) {
        for (var k = 1; k < 10; k++) {
          final q = Offset.lerp(path[s], path[s + 1], k / 10)!;
          if (g.hit(q, deps: [(rel.id, path)]).dependencyId == rel.id) {
            spot = q;
            break;
          }
        }
      }
      expect(spot, isNotNull);
      await tester.tapAt(_onTimeline(tester, spot!), kind: PointerDeviceKind.mouse);
      await _frames(tester);
      expect(PlanningState.of(ws.current!).selectedDependency, rel.id);
    });

    testWidgets('Einklappen in der Gliederung = eingeklappt in der Map', (tester) async {
      final ws = await _app(tester, view: kGanttViewId);
      final u = _t(ws, 'Umsetzung');
      await tester.tap(find.byKey(Key('gantt-toggle-${u.id}')));
      await _frames(tester);
      expect(_t(ws, 'Umsetzung').collapsed, isTrue);
      expect(_gantt(tester).geometry!.indexOf(_t(ws, 'Design').id), isNull);
      // Zeile anklicken wählt den Zweig.
      await tester.tap(find.byKey(Key('gantt-row-${_t(ws, 'Konzept').id}')));
      await _frames(tester);
      expect(_doc(ws).primaryId, _t(ws, 'Konzept').id);
      // ↓ geht zur nächsten Zeile.
      await pressKeys(tester, LogicalKeyboardKey.arrowDown);
      expect(_doc(ws).primaryId, u.id);
    });

    testWidgets('Zoom umschalten und Ohne-Termin-Zeilen', (tester) async {
      final ws = await _app(tester, view: kGanttViewId);
      final st = PlanningState.of(ws.current!);
      await tester.tap(find.byKey(const Key('gantt-zoom-Monat')));
      await _frames(tester);
      expect(st.zoom, GanttZoom.month);
      await tester.tap(find.byKey(const Key('gantt-undated')));
      await _frames(tester);
      final g = _gantt(tester).geometry!;
      expect(g.indexOf(_t(ws, 'Ideen für später').id), isNotNull);
    });
  });

  group('Kanban, Zeitplan, Liste', () {
    testWidgets('Kanban: Karte nach „50 %" ziehen setzt den Fortschritt', (tester) async {
      final ws = await _app(tester, view: kKanbanViewId);
      final t = _t(ws, 'Inhalte schreiben');
      final card = find.byKey(Key('kanban-card-0-${t.id}'));
      expect(card, findsOneWidget);
      final target = tester.getCenter(find.byKey(const Key('kanban-col-50')));
      await _mouseDrag(tester, tester.getCenter(card), target, steps: 12);
      expect(_t(ws, 'Inhalte schreiben').task.percentage, 50);
      expect(find.byKey(Key('kanban-card-50-${t.id}')), findsOneWidget);
      _doc(ws).undo();
      await _frames(tester);
      expect(_t(ws, 'Inhalte schreiben').task.percentage, 0);
    });

    testWidgets('Kanban nach Ressource: Karte umhängen', (tester) async {
      final ws = await _app(tester, view: kKanbanViewId);
      await tester.tap(find.byKey(const Key('kanban-group-Ressource')));
      await _frames(tester);
      final t = _t(ws, 'Inhalte schreiben');
      final card = find.byKey(Key('kanban-card-r:Nik-${t.id}'));
      await _mouseDrag(
        tester,
        tester.getCenter(card),
        tester.getCenter(find.byKey(const Key('kanban-col-r:Anna'))),
        steps: 12,
      );
      expect(_t(ws, 'Inhalte schreiben').task.resources, ['Anna']);
    });

    testWidgets('Zeitplan: Karte auf einen anderen Tag', (tester) async {
      final ws = await _app(tester, view: kScheduleViewId);
      expect(find.byKey(const Key('schedule-label')), findsOneWidget);
      final t = _t(ws, 'Konzept'); // fällig Mi 4.11.
      final card = find.byKey(Key('schedule-card-${t.id}'));
      final day = find.byKey(const Key('schedule-day-06.11.2026'));
      await _mouseDrag(tester, tester.getCenter(card), tester.getCenter(day), steps: 12);
      final span = taskSpan(_t(ws, 'Konzept').task)!;
      expect(span.end, DateTime(2026, 11, 6));
      expect(span.start, DateTime(2026, 11, 2)); // 5 Werktage bis Fr
      // Nächste Woche.
      await tester.tap(find.byKey(const Key('schedule-next')));
      await _frames(tester);
      expect(PlanningState.of(ws.current!).anchor, DateTime(2026, 11, 9));
    });

    testWidgets('Aufgabenliste: sortieren und suchen', (tester) async {
      final ws = await _app(tester, view: kTaskListViewId);
      final st = PlanningState.of(ws.current!);
      await tester.tap(find.byKey(const Key('tasks-sort-due')));
      await _frames(tester);
      var order = taskListTopics(_doc(ws).map, st).map((t) => t.text).toList();
      expect(order.first, 'Kickoff');
      expect(order.indexOf('Go-live'), greaterThan(order.indexOf('Entwicklung')));
      await tester.tap(find.byKey(const Key('tasks-sort-due')));
      await _frames(tester);
      order = taskListTopics(_doc(ws).map, st).map((t) => t.text).toList();
      expect(order.first, 'Go-live');
      await tester.enterText(find.byKey(const Key('tasks-search')), 'nik');
      await _frames(tester);
      order = taskListTopics(_doc(ws).map, st).map((t) => t.text).toList();
      expect(order.toSet(), {'Anforderungen', 'Inhalte schreiben', 'Altdaten übernehmen'});
      // Ressource anklicken filtert.
      await tester.enterText(find.byKey(const Key('tasks-search')), '');
      await tester.tap(find.byKey(const Key('tasks-resource-Tanya')));
      await _frames(tester);
      expect(st.resource, 'Tanya');
      order = taskListTopics(_doc(ws).map, st).map((t) => t.text).toList();
      // Sortierung „Fällig absteigend" gilt weiter.
      expect(order, ['Design', 'Konzept']);
    });
  });
}
