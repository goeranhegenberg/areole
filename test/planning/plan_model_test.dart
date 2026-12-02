// Planungsdaten ohne Oberfläche: Zeiträume, Werktage, Gantt-Zeilen mit
// Sammelbalken, Kanban-Spalten, Zeitplan-Tage und Ressourcen-Auslastung.

import 'package:areole/features/planning/plan_dates.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'planning_sample.dart';

void main() {
  setUp(usePlanningClock);

  group('Datum', () {
    test('Werktage über das Wochenende', () {
      // Fr 6.11. + 3 Werktage = Di 10.11.
      const cal = MapCalendar.standard;
      expect(cal.endAfterWorkdays(DateTime(2026, 11, 6), 3), DateTime(2026, 11, 10));
      expect(cal.startBeforeWorkdays(DateTime(2026, 11, 10), 3), DateTime(2026, 11, 6));
      expect(cal.nextWorkday(DateTime(2026, 11, 6)), DateTime(2026, 11, 9));
      expect(daysBetween(DateTime(2026, 10, 24), DateTime(2026, 10, 26)), 2);
    });

    test('Kalenderwoche nach ISO', () {
      expect(isoWeek(DateTime(2026, 11, 2)), 45);
      expect(isoWeek(DateTime(2027, 1, 1)), 53);
      expect(isoWeek(DateTime(2026, 1, 1)), 1);
      expect(startOfWeek(DateTime(2026, 11, 8)), DateTime(2026, 11, 2));
    });

    test('Zeitraum deutsch', () {
      expect(formatRange(DateTime(2026, 11, 2), DateTime(2026, 11, 8)), '2.–8. Nov. 2026');
      expect(
        formatRange(DateTime(2026, 11, 30), DateTime(2026, 12, 6)),
        '30. Nov. – 6. Dez. 2026',
      );
    });
  });

  group('Zeitraum einer Aufgabe', () {
    test('Start und Fällig (Uhrzeit egal)', () {
      final s = taskSpan(
        TaskInfo(startDate: DateTime(2026, 11, 2), dueDate: DateTime(2026, 11, 4, 8)),
      )!;
      expect(s.start, DateTime(2026, 11, 2));
      expect(s.end, DateTime(2026, 11, 4));
      expect(s.workdays, 3);
    });

    test('nur Start + Dauer, nur Fällig + Dauer, Meilenstein, ohne', () {
      expect(
        taskSpan(TaskInfo(startDate: DateTime(2026, 11, 5), durationMinutes: 3 * 480)),
        PlanSpan(DateTime(2026, 11, 5), DateTime(2026, 11, 9)),
      );
      expect(
        taskSpan(TaskInfo(dueDate: DateTime(2026, 10, 30), durationMinutes: 960)),
        PlanSpan(DateTime(2026, 10, 29), DateTime(2026, 10, 30)),
      );
      expect(
        taskSpan(TaskInfo(startDate: DateTime(2026, 11, 26), milestone: true)),
        PlanSpan(DateTime(2026, 11, 26), DateTime(2026, 11, 26)),
      );
      expect(taskSpan(TaskInfo(percentage: 50)), isNull);
    });
  });

  group('Gantt-Zeilen', () {
    test('Phasen mit Sammelbalken, Hauptthema ohne Termin fehlt', () {
      final map = planningSampleMap();
      final rows = ganttRows(map);
      expect(rows.first.topic.text, 'Planung');
      expect(rows.map((r) => r.topic.text), isNot(contains('Website-Relaunch')));
      expect(rows.map((r) => r.topic.text), isNot(contains('Ideen für später')));
      final planung = rows.first;
      expect(planung.isSummary, isTrue);
      expect(planung.summary, PlanSpan(DateTime(2026, 10, 26), DateTime(2026, 11, 4)));
      expect(planung.depth, 0);
      final kickoff = rows.firstWhere((r) => r.topic.text == 'Kickoff');
      expect(kickoff.isMilestone, isTrue);
      expect(kickoff.depth, 1);
      // Fortschritt der Phase = Durchschnitt (100, 100, 75).
      expect(planung.progress, 92);
      expect(planung.computedProgress, isTrue);
    });

    test('eingeklappt = keine Unterzeilen, Balken bleibt', () {
      final map = planningSampleMap();
      byText(map, 'Umsetzung').collapsed = true;
      final rows = ganttRows(map);
      expect(rows.map((r) => r.topic.text), isNot(contains('Design')));
      final u = rows.firstWhere((r) => r.topic.text == 'Umsetzung');
      expect(u.collapsed, isTrue);
      expect(u.summary!.end, DateTime(2026, 11, 20));
    });

    test('Zweige ohne Termin auf Wunsch', () {
      final map = planningSampleMap();
      final rows = ganttRows(map, showUndated: true);
      final ideas = rows.firstWhere((r) => r.topic.text == 'Ideen für später');
      expect(ideas.bar, isNull);
    });

    test('Abhängigkeiten der Map', () {
      final deps = taskDependencies(planningSampleMap()).toList();
      expect(deps, hasLength(4));
      expect(deps.first.dependency, TaskDependency.startToStart);
      expect(dependencyLabel(TaskDependency.finishToStart), 'Ende → Anfang');
    });
  });

  group('Kanban', () {
    test('Fortschritt in Stufen, Ressourcen und Tags mehrfach', () {
      final map = planningSampleMap();
      final topics = planTopics(map);
      expect(topics.map((t) => t.text), isNot(contains('Planung')));
      final prog = kanbanColumns(map, topics, KanbanGrouping.progress);
      expect(prog.map((c) => c.label), [
        'Ohne Status',
        'Nicht begonnen',
        '25 %',
        '50 %',
        '75 %',
        'Erledigt',
      ]);
      expect(prog.firstWhere((c) => c.key == '100').topics.map((t) => t.text), [
        'Kickoff',
        'Anforderungen',
      ]);
      expect(prog.first.topics.map((t) => t.text), ['Go-live']);

      final res = kanbanColumns(map, topics, KanbanGrouping.resource);
      final anna = res.firstWhere((c) => c.label == 'Anna');
      expect(anna.topics.map((t) => t.text), [
        'Kickoff',
        'Anforderungen',
        'Test & Abnahme',
      ]);
      final nik = res.firstWhere((c) => c.label == 'Nik');
      expect(nik.topics.map((t) => t.text), contains('Anforderungen'));

      final tags = kanbanColumns(map, topics, KanbanGrouping.tag);
      expect(tags.map((c) => c.label).skip(1), ['To Do', 'Doing', 'Done']);
      final prio = kanbanColumns(map, topics, KanbanGrouping.priority);
      expect(prio.map((c) => c.label).skip(1).take(5), [
        'Priorität 1',
        'Priorität 2',
        'Priorität 3',
        'Priorität 4',
        'Priorität 5',
      ]);
      expect(progressBucket(30), 25);
    });
  });

  group('Zeitplan & Auslastung', () {
    test('Zweige am Fälligkeitstag bzw. Start', () {
      final map = planningSampleMap();
      final topics = planTopics(map);
      final week = scheduleBuckets(topics, DateTime(2026, 11, 2), DateTime(2026, 11, 8));
      expect(week.on(DateTime(2026, 11, 4)).map((t) => t.text), ['Konzept']);
      expect(week.unscheduled.map((t) => t.text), ['Ideen für später']);
      final byStart = scheduleBuckets(
        topics,
        DateTime(2026, 11, 2),
        DateTime(2026, 11, 8),
        byStart: true,
      );
      expect(byStart.on(DateTime(2026, 11, 5)).map((t) => t.text), ['Design']);
    });

    test('Ressourcen-Auslastung je Woche', () {
      final map = planningSampleMap();
      final loads = resourceLoads(map, from: planningToday, weeks: 4);
      final tanya = loads.firstWhere((l) => l.name == 'Tanya');
      // Konzept 2.–4.11. (3 Werktage in KW 45) + Design 5.–11.11.
      expect(tanya.perWeek[DateTime(2026, 11, 2)], 5);
      expect(tanya.perWeek[DateTime(2026, 11, 9)], 3);
      expect(tanya.open, 2);
      final nik = loads.firstWhere((l) => l.name == 'Nik');
      expect(nik.overdue, 1); // Altdaten übernehmen, fällig 30.10., 50 %
    });
  });
}
