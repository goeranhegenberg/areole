// Änderungen der Planungsansichten am MapDocument: je ein Undo-Schritt,
// Uhrzeiten der Datei bleiben, Nachfolger rücken über Abhängigkeiten nach.

import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/plan_actions.dart';
import 'package:areole/features/planning/plan_model.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'planning_sample.dart';

MapDocument _doc() => MapDocument(map: planningSampleMap(), title: 'Projekt');

Topic _t(MapDocument d, String text) => byText(d.map, text);

void main() {
  setUp(usePlanningClock);

  test('Verschieben behält die Uhrzeit und ist ein Undo-Schritt', () {
    final d = _doc();
    _t(d, 'Inhalte schreiben').task.dueDate = DateTime(2026, 11, 13, 8);
    final id = _t(d, 'Inhalte schreiben').id;
    moveTasks(d, [id], 3);
    final t = _t(d, 'Inhalte schreiben').task;
    expect(t.startDate, DateTime(2026, 11, 12));
    // 5 Werktage bleiben: Do 12.11. – Mi 18.11. (Referenz-Regel), Dauer mit.
    expect(t.dueDate, DateTime(2026, 11, 18, 8));
    expect(t.durationMinutes, 5 * 480);
    expect(d.undoLabel, 'Aufgabe verschieben');
    d.undo();
    expect(_t(d, 'Inhalte schreiben').task.dueDate, DateTime(2026, 11, 13, 8));
  });

  test('Nachfolger rücken nach (Ende → Anfang über das Wochenende)', () {
    final d = _doc();
    // Design endet am Mi 11.11.; zwei Tage später = Fr 13.11. → Entwicklung
    // muss frühestens Mo 16.11. beginnen, Test entsprechend danach.
    moveTasks(d, [_t(d, 'Design').id], 2);
    final dev = taskSpan(_t(d, 'Entwicklung').task)!;
    expect(dev.start, DateTime(2026, 11, 16));
    expect(dev.end, DateTime(2026, 11, 24)); // Länge bleibt (9 Kalendertage)
    final test = taskSpan(_t(d, 'Test & Abnahme').task)!;
    expect(test.start, DateTime(2026, 11, 25));
    // Ein Schritt macht alles rückgängig.
    d.undo();
    expect(taskSpan(_t(d, 'Entwicklung').task)!.start, DateTime(2026, 11, 12));
    expect(taskSpan(_t(d, 'Test & Abnahme').task)!.start, DateTime(2026, 11, 23));
  });

  test('Vorziehen zieht Nachfolger nicht mit', () {
    final d = _doc();
    moveTasks(d, [_t(d, 'Inhalte schreiben').id], -2);
    // Mo 09.11. − 2 Tage = Sa 07.11. – frei, also auf den vorigen Werktag.
    expect(taskSpan(_t(d, 'Inhalte schreiben').task)!.start, DateTime(2026, 11, 6));
    expect(taskSpan(_t(d, 'Entwicklung').task)!.start, DateTime(2026, 11, 12));
  });

  test('Vorgänger halten fest: vor den Vorgänger gezogen rückt zurück', () {
    // So rechnet die Referenz beim Öffnen (COM-geprüft): „Test & Abnahme"
    // hängt Ende → Anfang an „Entwicklung" (bis Fr 20.11.).
    final d = _doc();
    final t = _t(d, 'Test & Abnahme');
    setTaskSpan(d, t.id, DateTime(2026, 11, 16), DateTime(2026, 11, 18));
    expect(taskSpan(_t(d, 'Test & Abnahme').task),
        PlanSpan(DateTime(2026, 11, 23), DateTime(2026, 11, 25)));
    moveTasks(d, [_t(d, 'Design').id], -2);
    expect(taskSpan(_t(d, 'Design').task)!.start, DateTime(2026, 11, 5));
  });

  test('Rand ziehen ändert Start/Ende, Dauer zieht mit', () {
    final d = _doc();
    final m = _t(d, 'Altdaten übernehmen');
    expect(taskSpan(m.task), PlanSpan(DateTime(2026, 10, 29), DateTime(2026, 10, 30)));
    setTaskSpan(d, m.id, DateTime(2026, 10, 28), DateTime(2026, 11, 3));
    final t = _t(d, 'Altdaten übernehmen').task;
    expect(t.startDate, DateTime(2026, 10, 28));
    expect(t.dueDate, DateTime(2026, 11, 3));
    expect(t.durationMinutes, 5 * 480);
    expect(d.undoLabel, 'Dauer ändern');
  });

  test('Termin aufziehen und Zeitplan-Tag', () {
    final d = _doc();
    final ideas = _t(d, 'Ideen für später');
    setTaskSpan(d, ideas.id, DateTime(2026, 11, 30), DateTime(2026, 12, 2));
    expect(taskSpan(_t(d, 'Ideen für später').task)!.workdays, 3);
    expect(d.undoLabel, 'Termin festlegen');
    // Zeitplan: Fälligkeit auf Fr 4.12. → ganze Aufgabe rückt um 2 Tage.
    scheduleOnDay(d, ideas.id, DateTime(2026, 12, 4));
    expect(taskSpan(_t(d, 'Ideen für später').task),
        PlanSpan(DateTime(2026, 12, 2), DateTime(2026, 12, 4)));
    scheduleOnDay(d, ideas.id, DateTime(2026, 12, 7), byStart: true);
    expect(taskSpan(_t(d, 'Ideen für später').task)!.start, DateTime(2026, 12, 7));
    clearSchedule(d, ideas.id);
    expect(taskSpan(_t(d, 'Ideen für später').task), isNull);
  });

  test('Abhängigkeit anlegen, Typ ändern, Kreis verhindern, entfernen', () {
    final d = _doc();
    final content = _t(d, 'Inhalte schreiben');
    final dev = _t(d, 'Entwicklung');
    final rel = addDependency(d, content.id, dev.id)!;
    expect(rel.dependency, TaskDependency.finishToStart);
    // Inhalte enden Fr 13.11. → Entwicklung ab Mo 16.11.
    expect(taskSpan(_t(d, 'Entwicklung').task)!.start, DateTime(2026, 11, 16));
    expect(d.undoLabel, 'Abhängigkeit einfügen');

    // Test → Konzept wäre ein Kreis (Konzept → Design → Entwicklung → Test).
    expect(addDependency(d, _t(d, 'Test & Abnahme').id, _t(d, 'Konzept').id), isNull);

    setDependencyType(d, rel.id, TaskDependency.finishToFinish);
    expect(d.map.relationships.firstWhere((r) => r.id == rel.id).dependency,
        TaskDependency.finishToFinish);

    final count = d.map.relationships.length;
    removeDependencies(d, [rel.id]);
    expect(d.map.relationships, hasLength(count - 1));
    d.undo();
    expect(d.map.relationships, hasLength(count));
  });

  test('vorhandene Verbindung wird zur Abhängigkeit', () {
    final d = _doc();
    final a = _t(d, 'Kickoff'), b = _t(d, 'Go-live');
    d.addRelationship(a.id, b.id);
    final n = d.map.relationships.length;
    final rel = addDependency(d, a.id, b.id, type: TaskDependency.startToStart)!;
    expect(d.map.relationships, hasLength(n));
    expect(rel.dependency, TaskDependency.startToStart);
  });

  test('Kanban: Fortschritt, Priorität, Ressource, Tag', () {
    final d = _doc();
    final map = d.map;
    final topics = planTopics(map);
    final content = _t(d, 'Inhalte schreiben');

    var cols = kanbanColumns(map, topics, KanbanGrouping.progress);
    moveKanbanCard(d, content.id, KanbanGrouping.progress,
        cols.firstWhere((c) => c.key == '0'), cols.firstWhere((c) => c.key == '100'));
    expect(_t(d, 'Inhalte schreiben').task.percentage, 100);

    cols = kanbanColumns(d.map, planTopics(d.map), KanbanGrouping.priority);
    moveKanbanCard(d, content.id, KanbanGrouping.priority,
        cols.firstWhere((c) => c.key == '3'), cols.first);
    expect(_t(d, 'Inhalte schreiben').task.priority, isNull);

    cols = kanbanColumns(d.map, planTopics(d.map), KanbanGrouping.resource);
    moveKanbanCard(d, content.id, KanbanGrouping.resource,
        cols.firstWhere((c) => c.label == 'Nik'), cols.firstWhere((c) => c.label == 'Anna'));
    expect(_t(d, 'Inhalte schreiben').task.resources, ['Anna']);

    cols = kanbanColumns(d.map, planTopics(d.map), KanbanGrouping.tag);
    moveKanbanCard(d, content.id, KanbanGrouping.tag,
        cols.firstWhere((c) => c.label == 'To Do'), cols.firstWhere((c) => c.label == 'Done'));
    expect(_t(d, 'Inhalte schreiben').tags, ['Done']);

    // Vier Schritte, vier Undos.
    for (var i = 0; i < 4; i++) {
      d.undo();
    }
    final back = _t(d, 'Inhalte schreiben');
    expect(back.task.percentage, 0);
    expect(back.task.priority, 3);
    expect(back.task.resources, ['Nik']);
    expect(back.tags, ['To Do']);
  });
}
