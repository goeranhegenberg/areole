// Ressourcen-Auslastung wie in der Referenz 17 (Hilfe „Auslastung:
// Definitionen und Berechnungen"), reines Dart:
//
//   Arbeitsbedarf einer Aufgabe = Aufgabendauer in dieser Woche (bzw. an
//   diesem Tag) × Ressourcenbelastung
//   Wochenauslastung = Arbeitsbedarf der Woche / Verfügbarkeit × 100 %
//   Tagesauslastung  = Arbeitsbedarf des Tages / Arbeitsstunden pro Tag × 100 %
//
// Verfügbarkeit = Stunden je Woche der Ressource (Standard 40, aus
// `ap:ResourceAvailability`), Arbeitsstunden und Werktage aus dem
// Map-Kalender. Termine wie die Referenz sie rechnet (Fällig = Start + Dauer).
// Meilensteine und aufgerollte Zweige zählen nicht.

import 'dart:math' as math;

import '../../model/mind_map.dart';
import '../../model/task_schedule.dart';
import 'plan_dates.dart';

/// Standard-Verfügbarkeit neuer Ressourcen (Referenz: 40 h je Woche).
const defaultAvailability = 40;

class ResourceUsage {
  ResourceUsage(this.name, this.availability);
  final String name;

  /// Stunden je Woche.
  final int availability;

  /// Aufgaben mit dieser Ressource.
  final List<Topic> tasks = [];

  /// Arbeitsbedarf in Stunden je Woche (Montag) bzw. je Tag.
  final Map<DateTime, double> weekHours = {};
  final Map<DateTime, double> dayHours = {};

  double hoursIn(DateTime week) => weekHours[startOfWeek(week)] ?? 0;

  /// Wochenauslastung in Prozent (0, wenn keine Verfügbarkeit).
  double weekPercent(DateTime week) =>
      availability <= 0 ? 0 : hoursIn(week) / availability * 100;

  /// Höchste Wochenauslastung in Prozent.
  double get peakPercent => availability <= 0
      ? 0
      : weekHours.values.fold(0.0, math.max) / availability * 100;

  /// Wochen (Montag) über 100 %.
  Iterable<DateTime> get overloadedWeeks => [
    for (final e in weekHours.entries)
      if (availability > 0 && e.value > availability + 1e-6) e.key,
  ];
}

/// Verfügbarkeit der Ressource [name] laut Markierungsliste.
int availabilityOf(MindMap map, String name) {
  for (final r in map.markerList?.resources ?? const <NamedMarkerDef>[]) {
    if (r.name == name) return r.availability ?? defaultAvailability;
  }
  return defaultAvailability;
}

/// Alle Ressourcen der Map: zuerst die der Markierungsliste, dann die nur an
/// Aufgaben stehen (Reihenfolge der ersten Verwendung).
List<String> mapResources(MindMap map) {
  // Menge in Einfügereihenfolge statt `List.contains` je Ressource.
  final out = <String>{};
  for (final r in map.markerList?.resources ?? const <NamedMarkerDef>[]) {
    if (r.name.trim().isNotEmpty) out.add(r.name);
  }
  for (final t in map.allTopics) {
    out.addAll(t.task.resources);
  }
  return out.toList();
}

/// Auslastung aller Ressourcen der Map.
List<ResourceUsage> resourceUsage(MindMap map) {
  final cal = map.workCalendar;
  final usage = <String, ResourceUsage>{
    for (final r in mapResources(map)) r: ResourceUsage(r, availabilityOf(map, r)),
  };
  for (final topic in map.allTopics) {
    final t = topic.task;
    if (t.resources.isEmpty || t.milestone || t.computed) continue;
    for (final r in t.resources.toSet()) {
      usage[r]?.tasks.add(topic);
    }
    // Ohne Dauer: die, die beim Speichern zu Start und Fällig geschrieben
    // wird (ohne Fällig ein Tag).
    final minutes = t.durationMinutes ??
        (t.dueDate == null || t.startDate == null
            ? cal.minutesPerDay
            : consistentDurationMinutes(t, cal)!);
    if (minutes <= 0) continue;
    // Nur Fällig: Start so weit vorher, dass die Dauer passt.
    final s = t.startDate ??
        (t.dueDate == null
            ? null
            : cal.startBeforeWorkdays(t.dueDate!, cal.workdaysFor(minutes)));
    if (s == null) continue;
    final start = cal.isWorkingDay(s) ? s : cal.onOrAfter(s);
    final due = cal.dueAfter(start, minutes);
    // Stunden je Tag der Aufgabe.
    for (var d = dayOf(start); !d.isAfter(due); d = shiftDays(d, 1)) {
      final a = sameDay(d, start) ? start : d;
      final b = shiftDays(d, 1).isAfter(due) ? due : shiftDays(d, 1);
      final m = cal.workingMinutes(a, b);
      if (m <= 0) continue;
      for (final r in t.resources.toSet()) {
        final u = usage[r];
        if (u == null) continue;
        final h = m / 60 * t.loadOf(r) / 100;
        u.dayHours[d] = (u.dayHours[d] ?? 0) + h;
        final w = startOfWeek(d);
        u.weekHours[w] = (u.weekHours[w] ?? 0) + h;
      }
    }
  }
  return usage.values.toList();
}

/// Wochen (Montag), in denen mindestens eine Ressource überausgelastet ist
/// (Referenz: im Gantt rosa hinterlegt).
Set<DateTime> overloadedWeeks(MindMap map) => {
  for (final u in resourceUsage(map)) ...u.overloadedWeeks,
};
