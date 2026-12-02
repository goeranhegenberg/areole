// Termine einer Aufgabe wie in der Referenz: Fällig = Start + Dauer in
// Werktagen des Map-Kalenders (Standard Mo–Fr, 8 h). Die Referenz rechnet
// beim Öffnen das Fälligkeitsdatum aus Start und Dauer neu (fehlt die Dauer,
// nimmt sie einen Tag) – geprüft per COM mit Referenz 17.1.178. Areole hält
// die drei Werte deshalb stimmig, damit die Termine in beiden Programmen
// gleich sind. Alle Funktionen nehmen den Kalender der Map
// (`map.workCalendar`); ohne Angabe gilt der Standardkalender.

import 'dart:math' as math;

import 'mind_map.dart';

/// Ein Werktag des Standardkalenders in Minuten.
const minutesPerWorkday = 8 * 60;

extension MindMapCalendar on MindMap {
  /// Kalender der Map (ohne Angabe in der Datei der Standardkalender).
  MapCalendar get workCalendar => calendar ?? MapCalendar.standard;
}

/// Überfällig wie die Referenz: Fälligkeit an einem Tag vor dem Tag von
/// [now] und nicht erledigt (100 %). Gilt für Termin-Hinweise, Aufgabenkarte,
/// Aufgaben-Register und den Filter „Überfällig". Der Map-Kalender spielt
/// keine Rolle: Ob ein Termin vorbei ist, hängt nicht an Werk- oder
/// Feiertagen (eine am Samstag fällige Aufgabe ist am Montag überfällig).
bool isTaskOverdue(TaskInfo t, DateTime now) {
  final due = t.dueDate;
  if (due == null || (t.percentage ?? 0) >= 100) return false;
  return DateTime(due.year, due.month, due.day)
      .isBefore(DateTime(now.year, now.month, now.day));
}

/// Werktage von [start] bis [end] einschließlich.
int workdaysBetween(
  DateTime start,
  DateTime end, [
  MapCalendar cal = MapCalendar.standard,
]) => cal.workdaysBetween(start, end);

/// Datum [workdays] Werktage nach [start] (0 = [start] selbst).
DateTime addWorkdays(
  DateTime start,
  int workdays, [
  MapCalendar cal = MapCalendar.standard,
]) => cal.addWorkdays(start, workdays);

/// Dauer, die zu Start und Fällig passt (so schreibt die Referenz sie):
/// stimmt die vorhandene Dauer in Werktagen, bleibt sie (auch Teil-Tage),
/// sonst Werktage × Arbeitsstunden. Ohne beide Termine die vorhandene Dauer.
/// Berechnete Werte (Aufrollen) bleiben, wie sie sind.
int? consistentDurationMinutes(
  TaskInfo t, [
  MapCalendar cal = MapCalendar.standard,
]) {
  final s = t.startDate, d = t.dueDate;
  final cur = t.durationMinutes;
  // Meilenstein = Zeitpunkt (Start = Fällig), keine Dauer nötig.
  if (s == null || d == null || t.milestone || t.computed) return cur;
  final days = math.max(1, cal.workdaysBetween(s, d));
  if (cur != null && cur > 0 && (cur / cal.minutesPerDay).ceil() == days) {
    return cur;
  }
  return days * cal.minutesPerDay;
}

/// „Aufgaben mit Map-Kalender synchronisieren" (die Referenz macht das nach
/// jeder Kalenderänderung): Starts an freien Tagen rücken auf den nächsten
/// Werktag, Fällig = Start + Dauer im neuen Kalender. Die Dauer in Minuten
/// bleibt. Liefert die Zahl geänderter Aufgaben.
///
/// Aufgaben ohne gespeicherte Dauer (nur in Areole angelegt; beim Speichern
/// käme die zu Start und Fällig passende Dauer dazu) bekommen zuerst diese
/// Dauer im bisherigen Kalender [previous].
int syncTasksToCalendar(MindMap map, {MapCalendar? previous}) {
  final cal = map.workCalendar;
  final old = previous ?? MapCalendar.standard;
  var changed = 0;
  for (final topic in map.allTopics) {
    final t = topic.task;
    if (t.computed) continue;
    final s = t.startDate;
    if (s == null) continue;
    final start = cal.onOrAfter(s);
    final startDay = DateTime(start.year, start.month, start.day);
    final keepTime = sameDayAs(start, s) ? s : startDay;
    DateTime? due = t.dueDate;
    if (t.milestone) {
      due = due == null ? null : keepTime;
    } else {
      final m = t.durationMinutes ??
          (t.dueDate == null ? null : consistentDurationMinutes(t, old));
      if (m != null && m > 0) {
        due = cal.dueAfter(keepTime, m);
        t.durationMinutes = m;
      }
    }
    if (t.startDate != keepTime || t.dueDate != due) {
      t.startDate = keepTime;
      t.dueDate = due;
      changed++;
    }
  }
  return changed;
}
