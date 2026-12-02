// Änderungen aus den Planungsansichten. Jede Aktion ist genau ein
// Undo-Schritt (`MapDocument.mutate`) und arbeitet per ID auf dem echten
// Thema – Ansichten zeigen projizierte Kopien (Filter, Drill-down).
//
// Termine: Verschieben behält die Uhrzeit der Datei (die Referenz speichert
// Fälligkeiten oft mit 08:00), neue Termine sind Tagesdaten wie im Register
// „Aufgabe". Hängen Nachfolger über Abhängigkeiten an einer Aufgabe, rücken
// sie wie in der Referenz nach hinten, wenn die Bedingung sonst verletzt wäre
// (nur nach hinten, nie nach vorn).
//
// Regel der Referenz (per COM geprüft, tool/ref_planning_check.ps1):
// Die Referenz rechnet beim Öffnen Fällig = Start + Dauer in Werktagen des
// Map-Kalenders neu – ohne `DurationMinutes` wird aus jeder Aufgabe ein
// Ein-Tages-Termin. Deshalb schreibt jede Terminänderung die Dauer mit, und
// Verschieben behält die Zahl der Werktage (das Ende folgt dem Kalender über
// Wochenenden und Feiertage; ein Start an einem freien Tag rückt auf den
// nächsten Werktag). Aufgerollte (berechnete) Zweige werden nicht direkt
// verschoben, sondern nach jeder Änderung neu berechnet.

import 'dart:math' as math;

import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';
import '../../model/task_schedule.dart';
import 'plan_dates.dart';
import 'plan_model.dart';

/// Dauer = Werktage des Zeitraums × Arbeitsstunden (wie die Referenz),
/// sobald Start und Fällig gesetzt sind; eine passende Dauer (auch mit
/// Teil-Tag) bleibt. Meilensteine bleiben ohne Dauer.
void _syncDuration(TaskInfo t, MapCalendar cal) {
  if (t.milestone || t.startDate == null || t.dueDate == null) return;
  t.durationMinutes = consistentDurationMinutes(t, cal);
}

/// Verschiebt den Start um [days] Kalendertage; das Ende folgt mit gleicher
/// Zahl Werktage (Uhrzeiten der Datei bleiben).
void _shift(TaskInfo t, int days, MapCalendar cal) {
  if (days == 0 || t.computed) return;
  final span = taskSpan(t, cal);
  final s = t.startDate, d = t.dueDate;
  if (s != null) {
    // Starts liegen immer auf Werktagen (Referenz); beim Vorziehen auf den
    // vorigen, sonst auf den nächsten Werktag.
    final moved = shiftDays(s, days);
    final day = days < 0 ? cal.onOrBefore(moved) : cal.onOrAfter(moved);
    t.startDate =
        DateTime(day.year, day.month, day.day, s.hour, s.minute, s.second);
  }
  if (d != null) {
    if (s != null && span != null && !t.milestone) {
      final end =
          cal.endAfterWorkdays(t.startDate!, math.max(1, span.workdays));
      t.dueDate =
          DateTime(end.year, end.month, end.day, d.hour, d.minute, d.second);
    } else if (s != null && t.milestone) {
      t.dueDate = t.startDate;
    } else {
      t.dueDate = shiftDays(d, days);
    }
  }
  _syncDuration(t, cal);
}

/// Setzt den Zeitraum [start]..[end] (Uhrzeiten der Datei bleiben).
void _setSpan(TaskInfo t, DateTime start, DateTime end, MapCalendar cal) {
  final s = cal.onOrAfter(dayOf(start));
  var e = dayOf(end);
  if (e.isBefore(s) || t.milestone) e = s;
  final os = t.startDate, od = t.dueDate;
  t.startDate = os == null
      ? s
      : DateTime(s.year, s.month, s.day, os.hour, os.minute, os.second);
  t.dueDate = od == null
      ? e
      : DateTime(e.year, e.month, e.day, od.hour, od.minute, od.second);
  _syncDuration(t, cal);
}

/// Tage, um die der Nachfolger von [r] mindestens nach hinten muss (≤ 0 =
/// Bedingung erfüllt). null, wenn eine Seite keinen Termin hat.
int? _lag(MindMap map, Relationship r) {
  final cal = map.workCalendar;
  final pred = map.findById(r.fromId), succ = map.findById(r.toId);
  final ps = pred == null ? null : taskSpan(pred.task, cal);
  final ss = succ == null ? null : taskSpan(succ.task, cal);
  if (ps == null || ss == null) return null;
  return switch (r.dependency!) {
    TaskDependency.finishToStart =>
      daysBetween(ss.start, cal.nextWorkday(ps.end)),
    TaskDependency.startToStart => daysBetween(ss.start, ps.start),
    TaskDependency.finishToFinish => daysBetween(ss.end, ps.end),
    TaskDependency.startToFinish => daysBetween(ss.end, ps.start),
  };
}

/// Schiebt Nachfolger von [id] nach hinten, bis alle Abhängigkeiten erfüllt
/// sind (rekursiv, Zyklen werden nur einmal besucht).
void _pushSuccessors(MindMap map, String id, [Set<String>? seen]) {
  final visited = seen ?? <String>{id};
  for (final r in taskDependencies(map).toList()) {
    if (r.fromId != id) continue;
    final delta = _lag(map, r);
    if (delta == null || delta <= 0) continue;
    final succ = map.findById(r.toId)!;
    _shift(succ.task, delta, map.workCalendar);
    if (visited.add(succ.id)) _pushSuccessors(map, succ.id, visited);
  }
}

/// Wie die Referenz beim Neuberechnen: eine geänderte Aufgabe darf nicht vor
/// ihren Vorgängern liegen (sie rückt sonst nach hinten), danach rücken ihre
/// Nachfolger nach.
void _reschedule(MindMap map, String id) {
  var need = 0;
  for (final r in taskDependencies(map)) {
    if (r.toId != id) continue;
    final d = _lag(map, r);
    if (d != null && d > need) need = d;
  }
  final t = map.findById(id);
  if (need > 0 && t != null) _shift(t.task, need, map.workCalendar);
  _pushSuccessors(map, id);
}

/// Alle Abhängigkeiten neu einplanen (nach Kalenderänderung): Nachfolger
/// rücken hinter ihre Vorgänger. Aufrollen-Zweige rechnet
/// [MapDocument.mutate] danach ohnehin nach.
void rescheduleAll(MindMap map) {
  for (final r in taskDependencies(map).toList()) {
    _reschedule(map, r.toId);
  }
}

/// Map-Kalender setzen (Dialog „Map-Kalender"): ein Undo-Schritt, danach
/// wie die Referenz alle Aufgaben mit dem Kalender synchronisieren
/// (Fällig = Start + Dauer), Abhängigkeiten und Aufrollen-Zweige nachrechnen.
void setMapCalendar(MapDocument doc, MapCalendar cal) {
  final map = doc.map;
  if (map.workCalendar == cal && (map.calendar != null || cal.isStandard)) {
    return;
  }
  final previous = map.workCalendar;
  doc.mutate('Map-Kalender', () {
    map.calendar = cal;
    syncTasksToCalendar(map, previous: previous);
    rescheduleAll(map);
  });
}

/// Verschiebt die Aufgaben [ids] um [days] Tage (Gantt: Balken ziehen,
/// Mehrfachauswahl zieht mit). Zweige ohne Termin bleiben unverändert.
void moveTasks(MapDocument doc, Iterable<String> ids, int days) {
  final cal = doc.map.workCalendar;
  final topics = [
    for (final id in ids)
      if (doc.findById(id) case final t?
          when !t.task.computed && taskSpan(t.task, cal) != null)
        t,
  ];
  if (topics.isEmpty || days == 0) return;
  doc.mutate(topics.length == 1 ? 'Aufgabe verschieben' : 'Aufgaben verschieben', () {
    for (final t in topics) {
      _shift(t.task, days, cal);
    }
    for (final t in topics) {
      _reschedule(doc.map, t.id);
    }
  });
}

/// Setzt Start und Ende einer Aufgabe (Gantt: Rand ziehen, Termin aufziehen).
void setTaskSpan(MapDocument doc, String id, DateTime start, DateTime end) {
  final t = doc.findById(id);
  if (t == null || t.task.computed) return;
  final cal = doc.map.workCalendar;
  final old = taskSpan(t.task, cal);
  if (old != null && old == PlanSpan(start, end)) return;
  doc.mutate(old == null ? 'Termin festlegen' : 'Dauer ändern', () {
    _setSpan(t.task, start, end, cal);
    _reschedule(doc.map, t.id);
  });
}

/// Zeitplan: legt [id] auf [day] – mit Termin wird verschoben, sodass
/// Fällig (bzw. Start bei [byStart]) auf [day] fällt; ohne Termin wird
/// [day] Start und Fällig.
void scheduleOnDay(
  MapDocument doc,
  String id,
  DateTime day, {
  bool byStart = false,
}) {
  final t = doc.findById(id);
  if (t == null || t.task.computed) return;
  final cal = doc.map.workCalendar;
  final span = taskSpan(t.task, cal);
  if (span == null) {
    doc.mutate('Termin festlegen', () {
      final d = cal.onOrAfter(day);
      t.task
        ..startDate = d
        ..dueDate = d;
      _syncDuration(t.task, cal);
      _reschedule(doc.map, t.id);
    });
    return;
  }
  // Fällig auf [day]: Start so weit vorher, dass die Werktage bleiben.
  final start = byStart || t.task.milestone || t.task.startDate == null
      ? (byStart ? day : shiftDays(span.start, daysBetween(span.end, day)))
      : cal.startBeforeWorkdays(day, math.max(1, span.workdays));
  final delta = daysBetween(span.start, start);
  if (delta == 0) return;
  moveTasks(doc, [id], delta);
}

/// Termine einer Aufgabe entfernen (zurück nach „ohne Termin").
void clearSchedule(MapDocument doc, String id) {
  final t = doc.findById(id);
  if (t == null || t.task.computed || taskSpan(t.task) == null) return;
  doc.mutate('Termin entfernen', () {
    t.task
      ..startDate = null
      ..dueDate = null;
  });
}

// ---------------------------------------------------------------------------
// Abhängigkeiten
// ---------------------------------------------------------------------------

/// Hängt [toId] (transitiv) schon vor [fromId]? Dann wäre die neue
/// Abhängigkeit ein Zyklus.
bool _reaches(MindMap map, String fromId, String toId) {
  final seen = <String>{};
  final stack = [fromId];
  while (stack.isNotEmpty) {
    final id = stack.removeLast();
    if (id == toId) return true;
    if (!seen.add(id)) continue;
    for (final r in taskDependencies(map)) {
      if (r.fromId == id) stack.add(r.toId);
    }
  }
  return false;
}

/// Kann [fromId] → [toId] als Abhängigkeit angelegt werden?
bool canAddDependency(MindMap map, String fromId, String toId) =>
    fromId != toId &&
    map.findById(fromId) != null &&
    map.findById(toId) != null &&
    !_reaches(map, toId, fromId);

/// Legt die Abhängigkeit [fromId] (Vorgänger) → [toId] (Nachfolger) an.
/// Eine vorhandene Verbindung zwischen beiden wird zur Abhängigkeit; eine
/// vorhandene Abhängigkeit bekommt den neuen Typ. Liefert die Verbindung,
/// null bei Zyklus oder unbekannten Zweigen.
Relationship? addDependency(
  MapDocument doc,
  String fromId,
  String toId, {
  TaskDependency type = TaskDependency.finishToStart,
}) {
  final map = doc.map;
  if (!canAddDependency(map, fromId, toId)) return null;
  final existing = map.relationships
      .where((r) => r.fromId == fromId && r.toId == toId)
      .firstOrNull;
  if (existing != null && existing.dependency == type) return existing;
  return doc.mutate('Abhängigkeit einfügen', () {
    var rel = existing;
    if (rel == null) {
      rel = Relationship(id: newMmapId(), fromId: fromId, toId: toId);
      map.relationships.add(rel);
    }
    rel.dependency = type;
    _pushSuccessors(map, fromId);
    return rel;
  });
}

/// Typ einer Abhängigkeit ändern.
void setDependencyType(MapDocument doc, String relId, TaskDependency type) {
  final rel = doc.map.relationships.where((r) => r.id == relId).firstOrNull;
  if (rel == null || rel.dependency == type) return;
  doc.mutate('Abhängigkeit ändern', () {
    rel.dependency = type;
    _pushSuccessors(doc.map, rel.fromId);
  });
}

/// Abhängigkeit entfernen (Referenz: „Abhängigkeit entfernen" – die
/// Verbindung verschwindet mit).
void removeDependencies(MapDocument doc, Iterable<String> relIds) {
  final ids = relIds.toSet();
  if (!doc.map.relationships.any(
    (r) => ids.contains(r.id) && r.dependency != null,
  )) {
    return;
  }
  doc.mutate('Abhängigkeit entfernen', () {
    doc.map.relationships.removeWhere(
      (r) => ids.contains(r.id) && r.dependency != null,
    );
  });
}

/// Abhängigkeiten, die einen der Zweige [topicIds] berühren.
List<Relationship> dependenciesOf(MindMap map, Iterable<String> topicIds) {
  final ids = topicIds.toSet();
  return [
    for (final r in taskDependencies(map))
      if (ids.contains(r.fromId) || ids.contains(r.toId)) r,
  ];
}

// ---------------------------------------------------------------------------
// Kanban
// ---------------------------------------------------------------------------

/// Zieht [topicId] in der Gruppierung [g] aus Spalte [from] nach [to].
/// Fortschritt/Priorität: Wert setzen; Ressource/Tag: Wert der Quellspalte
/// gegen den der Zielspalte tauschen (ein Zweig kann mehrere haben).
void moveKanbanCard(
  MapDocument doc,
  String topicId,
  KanbanGrouping g,
  KanbanColumn from,
  KanbanColumn to,
) {
  final t = doc.findById(topicId);
  if (t == null || from.key == to.key) return;
  switch (g) {
    case KanbanGrouping.progress:
      doc.mutate('Fortschritt', () => t.task.percentage = to.value as int?);
    case KanbanGrouping.priority:
      doc.mutate('Priorität', () => t.task.priority = to.value as int?);
    case KanbanGrouping.resource:
      final add = to.value as String?;
      final remove = from.value as String?;
      doc.mutate('Ressource', () {
        final list = [
          for (final r in t.task.resources)
            if (r != remove && r != add) r,
        ];
        if (add != null) list.add(add);
        // Die Belastung wandert mit der Karte in die neue Spalte.
        t.task.assignResources(
          to.isNone ? [] : list,
          renamed: {if (remove != null && add != null) remove: add},
        );
      });
    case KanbanGrouping.tag:
      final add = to.value as String?;
      final remove = from.value as String?;
      doc.mutate('Tag', () {
        if (to.isNone) {
          // „Ohne Tag": nur die Tags der Spalten entfernen, andere bleiben.
          t.tags = [for (final x in t.tags) if (x != remove) x];
          return;
        }
        t.tags = [
          for (final x in t.tags)
            if (x != remove && x != add) x,
          add!,
        ];
      });
  }
}
