// Aufgaben-Hervorhebung wie die Referenz 17 („Kalender- und Anzeigeoptionen"
// → Aufgabenanzeige): überfällige Aufgaben rosa, gefährdete gelb (beide mit
// Warnsymbol), abgeschlossene grün hinterlegt.
//
// Die Referenz schreibt die Farbe beim Öffnen und bei jeder Aufgabenänderung
// als gewöhnliche Füllfarbe in den Zweig (ohne die Map als geändert zu
// markieren, beim nächsten Speichern landet sie in der Datei) und vergisst
// dabei die eigene Füllfarbe. Areole leitet die Farbe beim Zeichnen ab: die
// eigene Füllfarbe bleibt im Modell und kommt zurück, sobald der Zustand
// endet. Regeln per COM an Referenz 17.1.178 gemessen:
//
// * Schalter „Nur aufgerollte Zweige hervorheben" aus
//   (`HighlightRollupOnly="0"`, [MindMap.taskHighlights]): alle Zweige. An
//   oder Attribut fehlt: nur aufgerollte Zweige und alles darunter.
// * Abgeschlossen: 100 %. Überfällig: Fälligkeitstag vor heute und < 100 %
//   (heute fällig ist nicht überfällig). Gefährdet: Start und Fällig gesetzt,
//   e = Werktage echt zwischen Start und heute, e > 0 und
//   Fortschritt ≤ e / Werktage(Start … Fällig) (z. B. Mo–Fr, heute Do: e = 2,
//   gefährdet bis 40 %). Ohne Start nie gefährdet.
// * Zustand mit abgeschalteter Farbe: automatische Füllung, kein Warnsymbol.
// * Kein Zustand: steht eine der drei Farben als Füllfarbe am Zweig (alte
//   Hervorhebung der Referenz), zeigt die Referenz die automatische Füllung
//   (sie räumt sie beim Öffnen weg) – auch an Zweigen ohne Aufgabe. Andere
//   eigene Farben bleiben.
// * Smart Fill geht weiter vor (die Referenz färbt erst beim Zeichnen).

import 'mind_map.dart';
import 'task_schedule.dart';

/// Zustand einer Aufgabe für die Hervorhebung.
enum TaskHighlightKind { pastDue, atRisk, completed }

/// Farben der Hervorhebung je Zustand, null = Zustand nicht hervorheben
/// (Referenz: `PtmHas…FillColor="0"`). Unveränderlich.
class TaskHighlightColors {
  const TaskHighlightColors({
    this.pastDue = defaultPastDue,
    this.atRisk = defaultAtRisk,
    this.completed = defaultCompleted,
  });

  /// Standardfarben der Referenz (per COM gemessen).
  static const Argb defaultPastDue = 0xffffcccc;
  static const Argb defaultAtRisk = 0xffffffb9;
  static const Argb defaultCompleted = 0xffabe595;
  static const standard = TaskHighlightColors();

  final Argb? pastDue;
  final Argb? atRisk;
  final Argb? completed;

  bool get isStandard => this == standard;

  Argb? colorOf(TaskHighlightKind k) => switch (k) {
        TaskHighlightKind.pastDue => pastDue,
        TaskHighlightKind.atRisk => atRisk,
        TaskHighlightKind.completed => completed,
      };

  static Argb defaultOf(TaskHighlightKind k) => switch (k) {
        TaskHighlightKind.pastDue => defaultPastDue,
        TaskHighlightKind.atRisk => defaultAtRisk,
        TaskHighlightKind.completed => defaultCompleted,
      };

  /// Kopie mit [color] für [k] (null = aus).
  TaskHighlightColors withColor(TaskHighlightKind k, Argb? color) =>
      TaskHighlightColors(
        pastDue: k == TaskHighlightKind.pastDue ? color : pastDue,
        atRisk: k == TaskHighlightKind.atRisk ? color : atRisk,
        completed: k == TaskHighlightKind.completed ? color : completed,
      );

  /// Ist [argb] eine Farbe der Hervorhebung (eingestellt bzw. bei
  /// abgeschaltetem Zustand die Standardfarbe)? Solche Füllfarben stammen
  /// aus einer früheren Hervorhebung der Referenz.
  bool isHighlightColor(Argb argb) => TaskHighlightKind.values
      .any((k) => (colorOf(k) ?? defaultOf(k)) == argb);

  @override
  bool operator ==(Object other) =>
      other is TaskHighlightColors &&
      other.pastDue == pastDue &&
      other.atRisk == atRisk &&
      other.completed == completed;

  @override
  int get hashCode => Object.hash(pastDue, atRisk, completed);
}

/// Zustand von [t] am Tag von [now] (null = keiner).
TaskHighlightKind? taskHighlightKind(
  TaskInfo t,
  DateTime now, [
  MapCalendar cal = MapCalendar.standard,
]) {
  final pct = t.percentage ?? 0;
  if (pct >= 100) return TaskHighlightKind.completed;
  if (isTaskOverdue(t, now)) return TaskHighlightKind.pastDue;
  final start = t.startDate, due = t.dueDate;
  if (start == null || due == null) return null;
  // Werktage echt zwischen Start und heute (DateTime normalisiert Tag ± 1).
  final elapsed = cal.workdaysBetween(
    DateTime(start.year, start.month, start.day + 1),
    DateTime(now.year, now.month, now.day - 1),
  );
  final total = cal.workdaysBetween(start, due);
  if (elapsed <= 0 || total <= 0) return null;
  return pct * total <= 100 * elapsed ? TaskHighlightKind.atRisk : null;
}

/// Hervorhebung eines Zweigs.
class TaskHighlight {
  const TaskHighlight(this.kind, this.fill);

  /// Zustand, null = nur eine alte Hervorhebungsfarbe wird ausgeblendet.
  final TaskHighlightKind? kind;

  /// Füllfarbe statt der eigenen, null = automatische Füllung (Ebene).
  final Argb? fill;

  /// Warnsymbol (Kalender mit Dreieck) vor dem Text: überfällig/gefährdet
  /// mit eingeschalteter Farbe.
  bool get warns =>
      fill != null &&
      (kind == TaskHighlightKind.pastDue || kind == TaskHighlightKind.atRisk);

  /// Schlüssel für Inhalts-Caches.
  String get cacheKey => '${kind?.index}/$fill';
}

/// Wertet die Hervorhebung einer Map für einen Zeitpunkt aus (pro Layout
/// einmal gebaut).
class TaskHighlighter {
  TaskHighlighter._(this.colors, this._scope, this._now, this._calendar);

  /// null = nichts hervorzuheben (nur aufgerollte Zweige, aber keine da).
  static TaskHighlighter? of(MindMap map, {DateTime? now}) {
    Set<String>? scope;
    if (!map.taskHighlights) {
      final ids = <String>{};
      void walk(Topic t, bool inside) {
        final inBranch = inside || t.task.rollup;
        if (inBranch) ids.add(t.id);
        for (final c in [...t.children, ...t.callouts]) {
          walk(c, inBranch);
        }
      }

      walk(map.root, false);
      for (final f in map.floatingTopics) {
        walk(f, false);
      }
      if (ids.isEmpty) return null;
      scope = ids;
    }
    return TaskHighlighter._(
      map.taskHighlightColors,
      scope,
      now ?? DateTime.now(),
      map.workCalendar,
    );
  }

  final TaskHighlightColors colors;

  /// Zweige, die hervorgehoben werden (null = alle).
  final Set<String>? _scope;
  final DateTime _now;
  final MapCalendar _calendar;

  /// Hervorhebung von [t], null = keine (eigene Füllfarbe gilt).
  TaskHighlight? highlightOf(Topic t) {
    if (_scope != null && !_scope.contains(t.id)) return null;
    final kind = taskHighlightKind(t.task, _now, _calendar);
    if (kind != null) return TaskHighlight(kind, colors.colorOf(kind));
    final own = t.fillColor;
    if (own != null && colors.isHighlightColor(own)) {
      return const TaskHighlight(null, null);
    }
    return null;
  }
}

/// Wirksame Füllfarbe mit Hervorhebung [h]: Smart Fill vor der
/// Hervorhebung vor der eigenen Füllfarbe (null = automatisch).
Argb? highlightedFill(Topic t, TaskHighlight? h) =>
    smartFillColor(t) ?? (h == null ? t.fillColor : h.fill);
