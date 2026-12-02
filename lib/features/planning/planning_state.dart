// Sitzungszustand der Planungsansichten je Map (Zoom des Gantt, geteilte
// Ansicht, Kanban-Gruppierung, Zeitplan-Woche …). Wird nicht gespeichert –
// die Daten selbst stehen ausschließlich in der Map.

import 'package:flutter/foundation.dart';

import '../../model/mind_map.dart';
import '../shell/workspace.dart';
import 'plan_dates.dart';
import 'plan_model.dart';

/// Zeitachse des Gantt-Diagramms.
enum GanttZoom {
  day('Tag', 30),
  week('Woche', 13),
  month('Monat', 3.6);

  const GanttZoom(this.label, this.dayWidth);
  final String label;

  /// Breite eines Tages in logischen Pixeln.
  final double dayWidth;
}

/// Lage des Gantt-Diagramms neben der Map (Referenz: Ansicht → Gantt ▾ →
/// Position oben/unten/links/rechts).
enum GanttDock {
  bottom('Unten'),
  top('Oben'),
  left('Links'),
  right('Rechts');

  const GanttDock(this.label);
  final String label;

  bool get vertical => this == bottom || this == top;
}

enum ScheduleRange {
  week('Woche'),
  month('Monat');

  const ScheduleRange(this.label);
  final String label;
}

/// Sortierung der Aufgabenliste.
enum TaskSortKey { map, name, priority, progress, start, due, duration, resources }

/// Schnellfilter der Aufgabenliste.
enum TaskQuickFilter {
  all('Alle'),
  open('Offen'),
  overdue('Überfällig'),
  thisWeek('Diese Woche'),
  done('Erledigt');

  const TaskQuickFilter(this.label);
  final String label;
}

class PlanningState extends ChangeNotifier {
  PlanningState._();

  static final Expando<PlanningState> _all = Expando('planning');

  /// Zustand der Map [tab] (wird beim ersten Zugriff angelegt).
  static PlanningState of(OpenMap tab) => _all[tab] ??= PlanningState._();

  // ---------------------------------------------------------------- Gantt
  GanttZoom _zoom = GanttZoom.day;
  GanttZoom get zoom => _zoom;
  set zoom(GanttZoom z) {
    if (z == _zoom) return;
    _zoom = z;
    notifyListeners();
  }

  /// Zoom beim Einpassen setzen, ohne neu aufzubauen (läuft im Aufbau).
  void applyZoomSilently(GanttZoom z) => _zoom = z;

  /// Zweige ohne Termine zeigen (zum Aufziehen eines Termins).
  bool _showUndated = false;
  bool get showUndated => _showUndated;
  set showUndated(bool v) {
    if (v == _showUndated) return;
    _showUndated = v;
    notifyListeners();
  }

  /// Gantt unter der Map (Referenz-Standard) oder allein.
  bool _ganttAlone = false;
  bool get ganttAlone => _ganttAlone;
  set ganttAlone(bool v) {
    if (v == _ganttAlone) return;
    _ganttAlone = v;
    notifyListeners();
  }

  /// Lage des Gantt-Bereichs neben der Map.
  GanttDock _dock = GanttDock.bottom;
  GanttDock get dock => _dock;
  set dock(GanttDock d) {
    if (d == _dock && !_ganttAlone) return;
    _dock = d;
    _ganttAlone = false;
    notifyListeners();
  }

  /// Überausgelastete Wochen im Gantt hinterlegen (Referenz: Option
  /// „Überausgelastete Wochen in Gantt-Diagramm anzeigen").
  bool _showOverload = false;
  bool get showOverload => _showOverload;
  set showOverload(bool v) {
    if (v == _showOverload) return;
    _showOverload = v;
    notifyListeners();
  }

  /// Größe des Gantt-Bereichs in der geteilten Ansicht (Anteil 0.2–0.8 der
  /// Höhe bzw. – links/rechts – der Breite).
  double _split = 0.46;
  double get split => _split;
  set split(double v) {
    final c = v.clamp(0.2, 0.8);
    if (c == _split) return;
    _split = c;
    notifyListeners();
  }

  /// Ausgewählte Abhängigkeit im Gantt (Entf entfernt sie).
  String? _dependencyId;
  String? get selectedDependency => _dependencyId;
  set selectedDependency(String? id) {
    if (id == _dependencyId) return;
    _dependencyId = id;
    notifyListeners();
  }

  /// Sprungwunsch (Heute/Einpassen), den die Zeitachse beim nächsten Bau
  /// ausführt.
  DateTime? pendingReveal;
  bool pendingFit = true;

  void revealDay(DateTime d) {
    pendingReveal = dayOf(d);
    notifyListeners();
  }

  void fit() {
    pendingFit = true;
    notifyListeners();
  }

  // ---------------------------------------------------------------- Zeitplan
  ScheduleRange _range = ScheduleRange.week;
  ScheduleRange get range => _range;
  set range(ScheduleRange r) {
    if (r == _range) return;
    _range = r;
    notifyListeners();
  }

  DateTime? _anchor;

  /// Tag, dessen Woche/Monat der Zeitplan zeigt (Standard heute).
  DateTime get anchor => _anchor ?? PlanningClock.today();
  set anchor(DateTime d) {
    _anchor = dayOf(d);
    notifyListeners();
  }

  /// Zweige nach Start statt nach Fälligkeit einordnen (Referenz:
  /// „Zweige anzeigen am: Start | Fällig").
  bool _byStart = false;
  bool get byStart => _byStart;
  set byStart(bool v) {
    if (v == _byStart) return;
    _byStart = v;
    notifyListeners();
  }

  void step(int dir) {
    final a = anchor;
    anchor = _range == ScheduleRange.week
        ? shiftDays(a, 7 * dir)
        : DateTime(a.year, a.month + dir, 1);
  }

  // ---------------------------------------------------------------- Kanban
  KanbanGrouping _grouping = KanbanGrouping.progress;
  KanbanGrouping get grouping => _grouping;
  set grouping(KanbanGrouping g) {
    if (g == _grouping) return;
    _grouping = g;
    notifyListeners();
  }

  /// Auch Oberzweige als Karten (Standard: nur Zweige ohne Unterzweige).
  bool _withParents = false;
  bool get withParents => _withParents;
  set withParents(bool v) {
    if (v == _withParents) return;
    _withParents = v;
    notifyListeners();
  }

  /// Gewählte Tag-Spalten (null = alle Tags der Map).
  List<String>? _tagColumns;
  List<String>? get tagColumns => _tagColumns;
  set tagColumns(List<String>? v) {
    _tagColumns = v;
    notifyListeners();
  }

  // ---------------------------------------------------------------- Liste
  TaskSortKey _sort = TaskSortKey.map;
  bool _ascending = true;
  TaskSortKey get sort => _sort;
  bool get ascending => _ascending;

  /// Sortieren nach [k]; nochmal dieselbe Spalte dreht die Richtung.
  void sortBy(TaskSortKey k) {
    if (k == _sort) {
      _ascending = !_ascending;
    } else {
      _sort = k;
      _ascending = true;
    }
    notifyListeners();
  }

  TaskQuickFilter _quick = TaskQuickFilter.all;
  TaskQuickFilter get quick => _quick;
  set quick(TaskQuickFilter q) {
    if (q == _quick) return;
    _quick = q;
    notifyListeners();
  }

  String _text = '';
  String get text => _text;
  set text(String v) {
    if (v == _text) return;
    _text = v;
    notifyListeners();
  }

  /// Nur Aufgaben dieser Ressource (null = alle).
  String? _resource;
  String? get resource => _resource;
  set resource(String? r) {
    if (r == _resource) return;
    _resource = r;
    notifyListeners();
  }

  /// Auch Zweige ohne Aufgabeninfo in der Liste.
  bool _allTopics = false;
  bool get allTopics => _allTopics;
  set allTopics(bool v) {
    if (v == _allTopics) return;
    _allTopics = v;
    notifyListeners();
  }

  /// Hilfe für Tests/Ansichten: Abhängigkeit nach ID.
  Relationship? dependencyIn(MindMap map) => _dependencyId == null
      ? null
      : map.relationships.where((r) => r.id == _dependencyId).firstOrNull;
}
