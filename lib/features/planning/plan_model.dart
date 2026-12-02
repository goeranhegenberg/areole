// Daten der Planungsansichten (reines Dart, keine Flutter-Imports): Zeitraum
// einer Aufgabe, Gantt-Zeilen mit Sammelbalken, Abhängigkeiten,
// Kanban-Spalten, Zeitplan-Tage und Ressourcen-Auslastung.
//
// Alles wird aus derselben (bereits gefilterten/projizierten) `MindMap`
// berechnet, die auch Map und Gliederung zeigen – es gibt keine eigene
// Planungs-Datenhaltung. Geändert wird nur über `plan_actions.dart`.

import 'dart:math' as math;

import '../../model/mind_map.dart';
import '../../model/task_rollup.dart';
import '../../model/task_schedule.dart';
import 'plan_dates.dart';
import 'resource_model.dart';

export '../../model/task_schedule.dart' show MindMapCalendar;

/// Zeitraum einer Aufgabe in ganzen Tagen (beide Enden einschließlich).
class PlanSpan {
  PlanSpan(
    DateTime start,
    DateTime end, [
    this.calendar = MapCalendar.standard,
  ]) : start = dayOf(start),
       end = dayOf(end).isBefore(dayOf(start)) ? dayOf(start) : dayOf(end);

  final DateTime start;
  final DateTime end;

  /// Kalender, nach dem [workdays] zählt (Map-Kalender).
  final MapCalendar calendar;

  /// Kalendertage (mindestens 1).
  int get days => daysBetween(start, end) + 1;
  int get workdays => calendar.workdaysBetween(start, end);

  bool contains(DateTime d) {
    final x = dayOf(d);
    return !x.isBefore(start) && !x.isAfter(end);
  }

  PlanSpan union(PlanSpan o) => PlanSpan(
    start.isBefore(o.start) ? start : o.start,
    end.isAfter(o.end) ? end : o.end,
    calendar,
  );

  @override
  bool operator ==(Object other) =>
      other is PlanSpan && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => '${formatDay(start, year: true)}–'
      '${formatDay(end, year: true)}';
}

/// Dauer in Werktagen des Kalenders [cal] (aufgerundet), null = keine Dauer.
int? durationWorkdays(TaskInfo t, [MapCalendar cal = MapCalendar.standard]) {
  final m = t.durationMinutes;
  if (m == null || m <= 0) return null;
  return math.max(1, (m / cal.minutesPerDay).ceil());
}

/// Zeitraum einer Aufgabe wie in der Referenz: Start und Fällig, sonst aus
/// einem Datum plus Dauer im Kalender [cal] (ohne Dauer 1 Tag). Meilensteine
/// sind ein Tag. null = ohne Termin.
PlanSpan? taskSpan(TaskInfo t, [MapCalendar cal = MapCalendar.standard]) {
  final s = t.startDate, d = t.dueDate;
  if (t.milestone && (s != null || d != null)) {
    final day = d ?? s!;
    return PlanSpan(day, day, cal);
  }
  // Fällig um 00:00 nach einem früheren Start heißt in der Referenz „Ende des
  // Vortags" (0 Stunden an diesem Tag) – nur bei berechneten Werten.
  if (s != null && d != null) {
    final end = t.computed && d.hour == 0 && d.minute == 0 && d.isAfter(s)
        ? shiftDays(d, -1)
        : d;
    return PlanSpan(s, end, cal);
  }
  final n = durationWorkdays(t, cal) ?? 1;
  if (s != null) return PlanSpan(s, cal.endAfterWorkdays(s, n), cal);
  if (d != null) return PlanSpan(cal.startBeforeWorkdays(d, n), d, cal);
  return null;
}

bool isDone(TaskInfo t) => (t.percentage ?? 0) >= 100;

/// Überfällig: Ende vor [today] und nicht erledigt.
bool isOverdueSpan(TaskInfo t, PlanSpan? span, DateTime today) =>
    span != null && !isDone(t) && span.end.isBefore(dayOf(today));

// ---------------------------------------------------------------------------
// Gantt
// ---------------------------------------------------------------------------

class GanttRow {
  GanttRow({
    required this.topic,
    required this.depth,
    required this.parentId,
    required this.own,
    required this.summary,
    required this.hasChildRows,
    required this.progress,
    required this.computedProgress,
  });

  /// Thema der projizierten Map (teilt alle Werte mit dem echten Thema).
  final Topic topic;
  String get id => topic.id;
  final int depth;
  final String? parentId;

  /// Eigene Termine des Zweigs.
  final PlanSpan? own;

  /// Sammelbalken: Zeitraum aller Unterzweige mit Terminen.
  final PlanSpan? summary;
  final bool hasChildRows;

  /// Angezeigter Fortschritt (eigener oder aus den Unterzweigen berechnet).
  final int? progress;
  final bool computedProgress;

  bool get collapsed => topic.collapsed && hasChildRows;
  bool get isSummary => summary != null;
  bool get isMilestone => !isSummary && topic.task.milestone && own != null;

  /// Balken, der gezeichnet wird.
  PlanSpan? get bar => summary ?? own;
}

/// Gantt-Zeilen aus der (projizierten) Map: Zweige mit Terminen und ihre
/// übergeordneten Zweige (Referenz: „Zwischenzweige anzeigen"), in
/// Map-Reihenfolge, eingeklappte Zweige ohne Unterzeilen. Das Hauptthema
/// erscheint nur mit eigenen Terminen. [showUndated] zeigt alle Zweige.
List<GanttRow> ganttRows(MindMap map, {bool showUndated = false}) {
  final rollup = TaskRollup.of(map);
  final cal = map.workCalendar;
  final ownSpan = <String, PlanSpan?>{};
  final subSpan = <String, PlanSpan?>{};

  PlanSpan? walk(Topic t) {
    final own = ownSpan[t.id] = taskSpan(t.task, cal);
    PlanSpan? sub;
    for (final c in t.children) {
      final s = walk(c);
      if (s != null) sub = sub == null ? s : sub.union(s);
    }
    subSpan[t.id] = sub;
    if (own == null) return sub;
    return sub == null ? own : own.union(sub);
  }

  walk(map.root);
  for (final f in map.floatingTopics) {
    walk(f);
  }

  bool include(Topic t) =>
      showUndated || ownSpan[t.id] != null || subSpan[t.id] != null;

  final rows = <GanttRow>[];
  void add(Topic t, int depth, String? parent) {
    final kids = t.children.where(include).toList();
    final computed = rollup.computed(t.id);
    rows.add(
      GanttRow(
        topic: t,
        depth: depth,
        parentId: parent,
        own: ownSpan[t.id],
        // Aufgerollte Zweige: die berechneten Termine (wie die Referenz).
        summary: t.task.computed && ownSpan[t.id] != null && subSpan[t.id] != null
            ? ownSpan[t.id]
            : subSpan[t.id],
        hasChildRows: kids.isNotEmpty,
        progress: rollup.effective(t.id) ?? t.task.percentage,
        computedProgress: computed != null,
      ),
    );
    if (t.collapsed) return;
    for (final c in kids) {
      add(c, depth + 1, t.id);
    }
  }

  final root = map.root;
  final rootShown = ownSpan[root.id] != null;
  if (rootShown) {
    add(root, 0, null);
  } else {
    for (final c in root.children.where(include)) {
      add(c, 0, null);
    }
  }
  for (final f in map.floatingTopics.where(include)) {
    add(f, 0, null);
  }
  return rows;
}

/// Gesamtzeitraum aller Zeilen (null = keine Termine).
PlanSpan? projectSpan(Iterable<GanttRow> rows) {
  PlanSpan? all;
  for (final r in rows) {
    final b = r.bar;
    if (b != null) all = all == null ? b : all.union(b);
  }
  return all;
}

/// Aufgaben-Abhängigkeiten der Map (Verbindungen mit `dependency`).
Iterable<Relationship> taskDependencies(MindMap map) =>
    map.relationships.where((r) => r.dependency != null);

/// Deutsche Bezeichnung wie in der Referenz.
String dependencyLabel(TaskDependency d) => switch (d) {
  TaskDependency.finishToStart => 'Ende → Anfang',
  TaskDependency.startToStart => 'Anfang → Anfang',
  TaskDependency.finishToFinish => 'Ende → Ende',
  TaskDependency.startToFinish => 'Anfang → Ende',
};

/// Kurzform (EA, AA, EE, AE) wie in deutschen Projektplänen.
String dependencyShort(TaskDependency d) => switch (d) {
  TaskDependency.finishToStart => 'EA',
  TaskDependency.startToStart => 'AA',
  TaskDependency.finishToFinish => 'EE',
  TaskDependency.startToFinish => 'AE',
};

// ---------------------------------------------------------------------------
// Aufgaben (Kanban, Zeitplan, Liste)
// ---------------------------------------------------------------------------

/// Hat [t] irgendeine Aufgabeninfo (Priorität, Status, Termin …)?
bool hasTaskData(Topic t) => !t.task.isEmpty;

/// Hat [t] Termine, Dauer, Ressourcen oder ist Meilenstein (mehr als nur
/// Priorität/Status – die tragen in Packlisten fast alle Zweige)?
bool hasScheduleData(Topic t) {
  final k = t.task;
  return k.startDate != null ||
      k.dueDate != null ||
      k.durationMinutes != null ||
      k.resources.isNotEmpty ||
      k.milestone;
}

/// Zweige der (projizierten) Map ohne Hauptthema, in Map-Reihenfolge.
/// [leavesOnly]: nur Zweige ohne Unterzweige (plus Oberzweige mit eigenen
/// Terminen/Ressourcen).
List<Topic> planTopics(MindMap map, {bool leavesOnly = true}) {
  final out = <Topic>[];
  void walk(Topic t) {
    if (!leavesOnly || t.children.isEmpty || hasScheduleData(t)) out.add(t);
    t.children.forEach(walk);
  }

  map.root.children.forEach(walk);
  map.floatingTopics.forEach(walk);
  return out;
}

/// Weg zum Zweig ohne Hauptthema („Kleidung › Oben").
String topicPath(MindMap map, Topic t, {int max = 2}) {
  final names = <String>[];
  Topic? p = map.parentOf(t);
  while (p != null && !identical(p, map.root) && names.length < max) {
    names.insert(0, p.text.replaceAll('\n', ' ').trim());
    p = map.parentOf(p);
  }
  return names.join(' › ');
}

enum KanbanGrouping {
  progress('Fortschritt'),
  priority('Priorität'),
  resource('Ressource'),
  tag('Tags');

  const KanbanGrouping(this.label);
  final String label;
}

class KanbanColumn {
  KanbanColumn({required this.key, required this.label, this.value});

  /// Eindeutig in der Gruppierung; [noneKey] = „ohne".
  final String key;
  final String label;

  /// Wert, den ein hineingezogener Zweig bekommt (int, String oder null).
  final Object? value;
  final List<Topic> topics = [];

  bool get isNone => key == noneKey;
  static const noneKey = '∅';
}

const progressSteps = [0, 25, 50, 75, 100];

String progressLabel(int v) => switch (v) {
  0 => 'Nicht begonnen',
  100 => 'Erledigt',
  _ => '$v %',
};

/// Spalte eines Fortschrittswerts (30 % → 25 %).
int progressBucket(int v) =>
    progressSteps.lastWhere((s) => s <= v, orElse: () => 0);

/// Alle Tags, die häufigsten zuerst (bei Gleichstand Map-Reihenfolge).
List<String> allTags(MindMap map) {
  final count = <String, int>{};
  for (final t in map.allTopics) {
    for (final tag in t.tags) {
      count[tag] = (count[tag] ?? 0) + 1;
    }
  }
  final order = count.keys.toList();
  return order..sort((a, b) {
    final c = count[b]!.compareTo(count[a]!);
    return c != 0 ? c : order.indexOf(a).compareTo(order.indexOf(b));
  });
}

/// Kanban-Spalten für [topics]. Ressourcen/Tags: ein Zweig mit mehreren
/// Werten steht in mehreren Spalten (wie die Tag-Ansicht der Referenz).
/// [tagColumns] begrenzt die Tag-Spalten (null = alle Tags der Map).
List<KanbanColumn> kanbanColumns(
  MindMap map,
  List<Topic> topics,
  KanbanGrouping grouping, {
  List<String>? tagColumns,
}) {
  final none = KanbanColumn(
    key: KanbanColumn.noneKey,
    label: switch (grouping) {
      KanbanGrouping.progress => 'Ohne Status',
      KanbanGrouping.priority => 'Ohne Priorität',
      KanbanGrouping.resource => 'Ohne Ressource',
      KanbanGrouping.tag => 'Ohne Tag',
    },
  );
  final cols = <KanbanColumn>[none];
  switch (grouping) {
    case KanbanGrouping.progress:
      for (final v in progressSteps) {
        cols.add(KanbanColumn(key: '$v', label: progressLabel(v), value: v));
      }
      for (final t in topics) {
        final p = t.task.percentage;
        final key = p == null ? KanbanColumn.noneKey : '${progressBucket(p)}';
        cols.firstWhere((c) => c.key == key).topics.add(t);
      }
    case KanbanGrouping.priority:
      final used = {
        for (final t in topics)
          if (t.task.priority != null) t.task.priority!,
      };
      final prios = {1, 2, 3, 4, 5, ...used}.toList()..sort();
      for (final v in prios) {
        cols.add(KanbanColumn(key: '$v', label: 'Priorität $v', value: v));
      }
      for (final t in topics) {
        final p = t.task.priority;
        cols
            .firstWhere(
              (c) => c.key == (p == null ? KanbanColumn.noneKey : '$p'),
            )
            .topics
            .add(t);
      }
    case KanbanGrouping.resource:
      for (final r in mapResources(map)) {
        cols.add(KanbanColumn(key: 'r:$r', label: r, value: r));
      }
      for (final t in topics) {
        if (t.task.resources.isEmpty) {
          none.topics.add(t);
          continue;
        }
        for (final r in t.task.resources.toSet()) {
          cols.firstWhere((c) => c.key == 'r:$r').topics.add(t);
        }
      }
    case KanbanGrouping.tag:
      final tags = tagColumns ?? allTags(map);
      for (final tag in tags) {
        cols.add(KanbanColumn(key: 't:$tag', label: tag, value: tag));
      }
      for (final t in topics) {
        final mine = t.tags.where(tags.contains).toSet();
        if (mine.isEmpty) {
          none.topics.add(t);
          continue;
        }
        for (final tag in mine) {
          cols.firstWhere((c) => c.key == 't:$tag').topics.add(t);
        }
      }
  }
  return cols;
}

// ---------------------------------------------------------------------------
// Zeitplan
// ---------------------------------------------------------------------------

/// Tag, an dem ein Zweig im Zeitplan steht (Fällig bzw. Start), null = ohne
/// Termin.
DateTime? scheduleDay(
  TaskInfo t, {
  bool byStart = false,
  MapCalendar cal = MapCalendar.standard,
}) {
  final s = taskSpan(t, cal);
  if (s == null) return null;
  return byStart ? s.start : s.end;
}

/// Zweige je Tag im Bereich [from]..[to] und die Zweige ohne Termin.
class ScheduleBuckets {
  ScheduleBuckets(this.byDay, this.unscheduled);
  final Map<DateTime, List<Topic>> byDay;
  final List<Topic> unscheduled;

  List<Topic> on(DateTime d) => byDay[dayOf(d)] ?? const [];
}

ScheduleBuckets scheduleBuckets(
  List<Topic> topics,
  DateTime from,
  DateTime to, {
  bool byStart = false,
  MapCalendar cal = MapCalendar.standard,
}) {
  final byDay = <DateTime, List<Topic>>{};
  final unscheduled = <Topic>[];
  final a = dayOf(from), b = dayOf(to);
  for (final t in topics) {
    final d = scheduleDay(t.task, byStart: byStart, cal: cal);
    if (d == null) {
      unscheduled.add(t);
    } else if (!d.isBefore(a) && !d.isAfter(b)) {
      (byDay[d] ??= []).add(t);
    }
  }
  return ScheduleBuckets(byDay, unscheduled);
}

// ---------------------------------------------------------------------------
// Ressourcen-Auslastung
// ---------------------------------------------------------------------------

class ResourceLoad {
  ResourceLoad(this.name);
  final String name;
  final List<Topic> tasks = [];
  int open = 0;
  int overdue = 0;

  /// Werktage aller offenen Aufgaben (Zeitraum, sonst Dauer).
  int workdays = 0;

  /// Aufwand in Minuten (Summe `ap:Task EffortMinutes`).
  int effortMinutes = 0;

  /// Belegte Werktage je Woche (Montag → Tage), nur offene Aufgaben.
  final Map<DateTime, int> perWeek = {};

  /// Höchste Wochenlast.
  int get peakWeek => perWeek.values.fold(0, math.max);
}

/// Auslastung je Ressource (offene Aufgaben); [weeks] Wochen ab der Woche
/// von [from]. Aufgaben ohne Ressource laufen unter „Ohne Ressource" (leer).
List<ResourceLoad> resourceLoads(
  MindMap map, {
  required DateTime from,
  int weeks = 8,
  DateTime? today,
}) {
  final now = dayOf(today ?? PlanningClock.now());
  final cal = map.workCalendar;
  final firstWeek = startOfWeek(from);
  final loads = <String, ResourceLoad>{
    for (final r in mapResources(map)) r: ResourceLoad(r),
  };
  for (final t in map.allTopics) {
    if (t.task.resources.isEmpty) continue;
    final span = taskSpan(t.task, cal);
    final open = !isDone(t.task);
    for (final r in t.task.resources.toSet()) {
      final l = loads.putIfAbsent(r, () => ResourceLoad(r));
      l.tasks.add(t);
      l.effortMinutes += t.task.effortMinutes ?? 0;
      if (!open) continue;
      l.open++;
      if (isOverdueSpan(t.task, span, now)) l.overdue++;
      if (span != null) {
        l.workdays += span.workdays;
        for (var w = 0; w < weeks; w++) {
          final mon = shiftDays(firstWeek, w * 7);
          final sun = shiftDays(mon, 6);
          final a = span.start.isAfter(mon) ? span.start : mon;
          final b = span.end.isBefore(sun) ? span.end : sun;
          final n = b.isBefore(a) ? 0 : cal.workdaysBetween(a, b);
          if (n > 0) l.perWeek[mon] = (l.perWeek[mon] ?? 0) + n;
        }
      } else {
        l.workdays += durationWorkdays(t.task, cal) ?? 0;
      }
    }
  }
  return loads.values.toList();
}
