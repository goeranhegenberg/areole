// Aufgabeninfo bearbeiten (`ap:Task`): jede Änderung gilt für die ganze
// Auswahl und ist ein Undo-Schritt. Termine folgen dem Map-Kalender: ein
// Start an einem freien Tag rückt wie in der Referenz auf den nächsten
// Werktag, Fällig = Start + Dauer in Werktagen des Kalenders. Aufgerollte
// (berechnete) Werte bleiben unberührt; Aufrollen-Zweige rechnet
// `MapDocument.mutate` im selben Undo-Schritt nach.

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../../model/task_rollup.dart';
import '../../model/task_schedule.dart';

void _forSelection(
  MapDocument doc,
  String label,
  void Function(TaskInfo t, MapCalendar cal) f, {
  bool schedule = true,
}) {
  final sel = [
    for (final t in doc.selectedTopics)
      if (!schedule || !t.task.computed) t,
  ];
  if (sel.isEmpty) return;
  final cal = doc.map.workCalendar;
  doc.mutate(label, () {
    for (final t in sel) {
      f(t.task, cal);
    }
  });
}

DateTime? _day(DateTime? d) =>
    d == null ? null : DateTime(d.year, d.month, d.day);

/// Startdatum setzen; liegt Fällig davor, rückt Fällig mit (wie die Referenz).
void setStartDate(MapDocument doc, DateTime? date) =>
    _forSelection(doc, 'Startdatum', (t, cal) {
      t.startDate = date == null ? null : cal.onOrAfter(date);
      final s = t.startDate, d = t.dueDate;
      if (s != null && d != null && (d.isBefore(s) || t.milestone)) {
        t.dueDate = s;
      }
      t.durationMinutes = consistentDurationMinutes(t, cal);
    });

/// Fälligkeitsdatum setzen; liegt Start danach, rückt Start mit.
void setDueDate(MapDocument doc, DateTime? date) =>
    _forSelection(doc, 'Fälligkeitsdatum', (t, cal) {
      t.dueDate = _day(date);
      final s = t.startDate, d = t.dueDate;
      if (s != null && d != null && (s.isAfter(d) || t.milestone)) {
        t.startDate = d;
      }
      t.durationMinutes = consistentDurationMinutes(t, cal);
    });

/// Dauer setzen; mit Startdatum rückt Fällig mit (Referenz: Fällig =
/// Start + Dauer in Werktagen).
void setDuration(MapDocument doc, int? minutes) =>
    _forSelection(doc, 'Dauer', (t, cal) {
      t.durationMinutes = minutes == null || minutes <= 0 ? null : minutes;
      final s = t.startDate, m = t.durationMinutes;
      if (s != null && m != null && !t.milestone) {
        t.dueDate = cal.endAfterWorkdays(s, cal.workdaysFor(m));
      }
    });

void setEffort(MapDocument doc, int? minutes) => _forSelection(
  doc,
  'Aufwand',
  (t, _) => t.effortMinutes = minutes == null || minutes <= 0 ? null : minutes,
);

/// Meilenstein: wie in der Referenz ein Zeitpunkt – Start und Fällig fallen
/// zusammen (die Referenz setzt sonst beim Öffnen Fällig = Start).
void setMilestone(MapDocument doc, bool value) =>
    _forSelection(doc, 'Meilenstein', (t, _) {
      t.milestone = value;
      if (value && t.startDate != null && t.dueDate != null) {
        t.dueDate = t.startDate;
      }
    });

void removeResourceFromSelection(MapDocument doc, String name) =>
    _forSelection(doc, 'Ressource entfernen', schedule: false, (t, _) {
      t.assignResources([
        for (final r in t.resources)
          if (r != name) r,
      ]);
    });

/// Referenz-Befehl „Alle Aufgabeninfo-Textelemente entfernen": Termine, Dauer,
/// Aufwand, Ressourcen, Meilenstein (Priorität und Status bleiben).
void clearTaskInfo(MapDocument doc) =>
    _forSelection(doc, 'Aufgabeninfo entfernen', (t, _) {
      t
        ..startDate = null
        ..dueDate = null
        ..durationMinutes = null
        ..effortMinutes = null
        ..assignResources([])
        ..milestone = false;
    });

/// „Fortschritt berechnen": schreibt die berechneten Werte der Elternzweige
/// als echte `TaskPercentage` in die Map. Liefert die Zahl geänderter Zweige.
int writeRollupToFile(MapDocument doc) {
  var n = 0;
  final preview = TaskRollup.of(doc.map);
  final changes = doc.map.allTopics.where((t) {
    final v = preview.computed(t.id);
    return v != null && v != t.task.percentage;
  }).length;
  if (changes == 0) return 0;
  doc.mutate('Fortschritt berechnen', () {
    n = TaskRollup.writeComputed(doc.map);
  });
  return n;
}

/// „Aufgabeninfo bis hierhin aufrollen" an [id] ein- oder ausschalten.
/// Eingeschaltet berechnet der Zweig (und jeder Zwischenzweig darunter)
/// Termine, Dauer, Aufwand und Status aus seinen Unterzweigen; ausgeschaltet
/// verliert er die berechneten Werte (wie die Referenz).
void setRollup(MapDocument doc, String id, bool on) {
  final t = doc.findById(id);
  if (t == null || t.task.rollup == on) return;
  if (on && t.children.isEmpty) return;
  doc.mutate(
    on ? 'Aufgabeninfo aufrollen' : 'Aufrollen aufheben',
    () => t.task.rollup = on,
  );
}

/// Umschalter „Aufgabeninfo bis hierhin aufrollen" für die Auswahl (Befehl
/// `task.rollupHere`): alle gewählten Zweige mit Unterzweigen an bzw. aus –
/// ein Undo-Schritt, Werte wie die Referenz ([applyTaskRollups]).
void toggleTaskRollup(MapDocument doc) {
  final sel = [
    for (final t in doc.selectedTopics)
      if (t.children.isNotEmpty) t,
  ];
  if (sel.isEmpty) return;
  final on = !sel.every((t) => t.task.rollup);
  doc.mutate(on ? 'Aufgabeninfo aufrollen' : 'Aufrollen aufheben', () {
    for (final t in sel) {
      t.task.rollup = on;
    }
  });
}

/// Gemeinsamer Wert aller ausgewählten Zweige, sonst null (gemischt/leer).
T? commonValue<T>(MapDocument doc, T? Function(TaskInfo t) read) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return null;
  final first = read(sel.first.task);
  for (final t in sel.skip(1)) {
    if (read(t.task) != first) return null;
  }
  return first;
}
