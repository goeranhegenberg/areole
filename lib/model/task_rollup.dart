// Fortschritts-Rollup wie „Fortschritt berechnen" der Referenz: Elternzweige
// zeigen den Durchschnitt ihrer Unterzweige. Reines Dart.
//
// Regeln (nah an der Referenz, ohne Gewichtung nach Dauer):
//  * Hat mindestens ein Unterzweig einen (eigenen oder berechneten) Fortschritt,
//    ist der Fortschritt des Elternzweigs der Durchschnitt dieser Werte -
//    Unterzweige ohne Fortschrittsmarker zählen nicht mit.
//  * Sonst gilt der eigene `TaskPercentage` (oder keiner).
// Die Werte sind eine Anzeige; in die Datei schreibt nur
// [TaskRollup.writeComputed] (Befehl „Fortschritt berechnen").

import 'mind_map.dart';
import 'task_schedule.dart';

class TaskRollup {
  TaskRollup._(this._computed, this._effective, this._done, this._total);

  /// Berechnet alle Werte für [map] in einem Durchlauf (O(n)).
  factory TaskRollup.of(MindMap map) {
    final computed = <String, int>{};
    final effective = <String, int>{};
    final done = <String, int>{};
    final total = <String, int>{};

    int? walk(Topic t) {
      var sum = 0, n = 0, d = 0, all = 0;
      for (final c in t.children) {
        final v = walk(c);
        if (v != null) {
          sum += v;
          n++;
        }
        d += done[c.id] ?? 0;
        all += total[c.id] ?? 0;
      }
      int? value;
      if (t.task.computed && t.task.percentage != null) {
        // Aufrollen-Zweig: Wert der Referenz (nach Dauer gewichtet).
        value = t.task.percentage;
        computed[t.id] = value!;
      } else if (n > 0) {
        value = (sum / n).round();
        computed[t.id] = value;
      } else {
        value = t.task.percentage;
        if (value != null) {
          // Blatt mit Fortschritt = ein abhakbarer Eintrag.
          all += 1;
          if (value >= 100) d += 1;
        }
      }
      if (value != null) effective[t.id] = value;
      done[t.id] = d;
      total[t.id] = all;
      return value;
    }

    walk(map.root);
    for (final f in map.floatingTopics) {
      walk(f);
    }
    return TaskRollup._(computed, effective, done, total);
  }

  final Map<String, int> _computed;
  final Map<String, int> _effective;
  final Map<String, int> _done;
  final Map<String, int> _total;

  /// Aus den Unterzweigen berechneter Fortschritt, null = nicht berechnet
  /// (Blatt oder keine Unterzweige mit Fortschritt).
  int? computed(String id) => _computed[id];

  /// Angezeigter Fortschritt: berechnet, sonst eigener Wert.
  int? effective(String id) => _effective[id];

  /// Abgehakte Einträge (Blätter mit 100 %) im Teilbaum von [id].
  int doneCount(String id) => _done[id] ?? 0;

  /// Alle Einträge mit Fortschrittsmarker im Teilbaum von [id].
  int totalCount(String id) => _total[id] ?? 0;

  /// Angezeigter Fortschritt von [t] und ob er als berechnet (Areole-Ring
  /// mit Kranz) erscheint. [show] = Ansicht „Berechneten Fortschritt
  /// anzeigen". Aufgerollte Zweige der Referenz ([TaskInfo.rollup]) zeigen
  /// immer den berechneten Wert – wie dort als gewöhnliches Symbol.
  (int?, bool) displayed(Topic t, {required bool show}) {
    final v = _computed[t.id];
    if (v != null && t.task.rollup) return (v, false);
    if (v != null && show) return (v, true);
    return (t.task.percentage, false);
  }

  /// Ist der Teilbaum von [id] vollständig erledigt?
  bool isDone(String id) => (_effective[id] ?? -1) >= 100;

  /// Schreibt die berechneten Werte als echte `TaskPercentage` in die
  /// Elternzweige („Fortschritt berechnen" der Referenz). Liefert die Zahl der
  /// geänderten Zweige.
  static int writeComputed(MindMap map) {
    final r = TaskRollup.of(map);
    var changed = 0;
    for (final t in map.allTopics) {
      final v = r.computed(t.id);
      if (v != null && t.task.percentage != v) {
        t.task.percentage = v;
        changed++;
      }
    }
    return changed;
  }
}

// ---------------------------------------------------------------------------
// Aufrollen-Zweige der Referenz („Aufgabeninfo bis hierhin aufrollen")
// ---------------------------------------------------------------------------

/// Berechnet die Aufgabeninfo aller Aufrollen-Zweige und ihrer Zwischenzweige
/// wie Referenz 17 (per COM gemessen, `tool/ref_calendar_check.ps1`):
///
///  * Start = frühester, Fällig = spätester Termin der Unterzweige; Termine
///    der Unterzweige so, wie die Referenz sie rechnet (Fällig = Start + Dauer
///    im Map-Kalender, nur Start = ein Tag).
///  * Dauer = gearbeitete Minuten zwischen Start und Fällig (Map-Kalender).
///  * Fortschritt = nach Dauer gewichteter Mittelwert der Unterzweige mit
///    Fortschritt (Unterzweige ohne Fortschritt zählen nicht).
///  * Aufwand = Summe der Unterzweige (ohne eigenen Aufwand zählt die Dauer).
///  * Ressourcen und Priorität bleiben frei bearbeitbar.
///
/// [applyTaskRollups] nur, wenn die Map Aufrollen-Zweige oder berechnete
/// Werte hat (günstig für die meisten Maps). Liefert true bei Änderung.
bool updateTaskRollups(MindMap map) =>
    map.allTopics.any((t) => t.task.rollup || t.task.computed) &&
    applyTaskRollups(map);

/// Zweige, die nicht mehr berechnet werden, verlieren die berechneten Werte.
/// Liefert true, wenn sich etwas geändert hat.
bool applyTaskRollups(MindMap map) {
  final cal = map.workCalendar;
  var changed = false;

  void setIfDifferent(TaskInfo t, _Rolled r) {
    if (t.startDate != r.start ||
        t.dueDate != r.due ||
        t.durationMinutes != r.duration ||
        t.effortMinutes != r.effort ||
        t.percentage != r.percentage ||
        !t.computed ||
        t.milestone) {
      t
        ..startDate = r.start
        ..dueDate = r.due
        ..durationMinutes = r.duration
        ..effortMinutes = r.effort
        ..percentage = r.percentage
        ..milestone = false
        ..computed = true;
      changed = true;
    }
  }

  void clearComputed(TaskInfo t) {
    if (!t.computed) return;
    t
      ..startDate = null
      ..dueDate = null
      ..durationMinutes = null
      ..effortMinutes = null
      ..percentage = null
      ..computed = false;
    changed = true;
  }

  /// Werte eines Zweigs, wie sein Oberzweig sie sieht (null = keine Daten).
  _Rolled? walk(Topic t, bool inRollup) {
    final branch = inRollup || t.task.rollup;
    final kids = <_Rolled>[];
    for (final c in t.children) {
      final r = walk(c, branch);
      if (r != null) kids.add(r);
    }
    if (branch && kids.isNotEmpty && t.children.isNotEmpty) {
      final r = _combine(kids, cal);
      setIfDifferent(t.task, r);
      return r;
    }
    clearComputed(t.task);
    return branch ? _Rolled.of(t.task, cal) : null;
  }

  walk(map.root, false);
  for (final f in map.floatingTopics) {
    walk(f, false);
  }
  return changed;
}

/// Ist [t] Aufrollen-Zweig oder liegt darunter? [parentOf] ersetzt die
/// Suche über die ganze Map (z. B. der Index des Dokuments); er muss wie
/// [MindMap.parentOf] nur Unterzweig-Beziehungen kennen.
bool isInRollupBranch(
  MindMap map,
  Topic t, {
  Topic? Function(Topic t)? parentOf,
}) {
  final up = parentOf ?? map.parentOf;
  for (Topic? p = t; p != null; p = up(p)) {
    if (p.task.rollup) return true;
  }
  return false;
}

class _Rolled {
  _Rolled({this.start, this.due, this.duration, this.effort, this.percentage});

  final DateTime? start;
  final DateTime? due;
  final int? duration;
  final int? effort;
  final int? percentage;

  bool get isEmpty =>
      start == null && due == null && effort == null && percentage == null;

  /// Werte eines (nicht berechneten) Zweigs so, wie die Referenz sie rechnet.
  static _Rolled? of(TaskInfo t, MapCalendar cal) {
    if (t.computed) {
      return _Rolled(
        start: t.startDate,
        due: t.dueDate,
        duration: t.durationMinutes,
        effort: t.effortMinutes,
        percentage: t.percentage,
      );
    }
    DateTime? s = t.startDate, d = t.dueDate;
    int? minutes = t.durationMinutes;
    if (t.milestone) {
      var day = d ?? s;
      // Die Referenz legt Meilensteine ans Ende des Arbeitstags (Standard:
      // 08:00 im 0–8-Uhr-Modell, per COM gemessen). Areole speichert sie
      // tagesgenau (00:00) – das hieße im Rollup „Ende des Vortags", der
      // aufgerollte Zeitraum endete einen Tag zu früh.
      if (day != null && day.hour == 0 && day.minute == 0 && day.second == 0) {
        day = day.add(Duration(minutes: cal.minutesPerDay));
      }
      s = day;
      d = day;
      minutes = 0;
    } else if (s != null) {
      if (!cal.isWorkingDay(s)) s = cal.onOrAfter(s);
      // Wie die Referenz: Fällig = Start + Dauer. Fehlt die Dauer, gilt die,
      // die Areole beim Speichern zu Start und Fällig schreibt (ohne Fällig
      // ein Tag).
      final m = minutes ??
          (d == null ? cal.minutesPerDay : consistentDurationMinutes(t, cal)!);
      d = cal.dueAfter(s, m);
      minutes = m;
    } else {
      // Ohne Start zählt der Zweig für die Termine nicht (per COM geprüft:
      // nur Fällig + Dauer verschiebt den aufgerollten Start nicht), sein
      // Fortschritt geht mit der Dauer gewichtet ein.
      d = null;
    }
    final r = _Rolled(
      start: s,
      due: d,
      duration: minutes,
      effort: t.effortMinutes ?? (s == null ? null : minutes),
      percentage: t.percentage,
    );
    return r.isEmpty ? null : r;
  }
}

_Rolled _combine(List<_Rolled> kids, MapCalendar cal) {
  DateTime? start, due;
  int? effort;
  var weighted = 0, weight = 0, plain = 0, withProgress = 0;
  for (final k in kids) {
    final s = k.start, d = k.due;
    if (s != null && (start == null || s.isBefore(start))) start = s;
    if (d != null && (due == null || d.isAfter(due))) due = d;
    if (k.effort != null) effort = (effort ?? 0) + k.effort!;
    final p = k.percentage;
    if (p != null) {
      final w = k.duration ?? 0;
      weighted += p * w;
      weight += w;
      plain += p;
      withProgress++;
    }
  }
  final int? pct = withProgress == 0
      ? null
      : weight > 0
      ? (weighted / weight).round()
      : (plain / withProgress).round();
  final duration = start != null && due != null
      ? cal.workingMinutes(start, due)
      : null;
  return _Rolled(
    start: start,
    due: due,
    duration: duration,
    effort: effort,
    percentage: pct,
  );
}
