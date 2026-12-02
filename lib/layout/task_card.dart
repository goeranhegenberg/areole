// Aufgabeninfo-Karte unter dem Zweigtext (wie die Aufgabeninfo der Referenz am
// Zweig: „07.09 - 11.09 : 5 Werktag(e)" und „R: Ressourcen").
//
// Reine Berechnung der Zeilen; Layout (Messung) und Painter (Zeichnen)
// benutzen dieselben Zeilen, damit Größe und Inhalt immer zusammenpassen.

import '../model/mind_map.dart';
import '../model/task_highlight.dart';
import '../model/task_schedule.dart';

export '../model/task_schedule.dart'
    show isTaskOverdue, minutesPerWorkday, workdaysBetween, MindMapCalendar;

/// Art einer Zeile (bestimmt das kleine Symbol davor).
enum TaskCardKind { dates, duration, effort, resources, milestone }

class TaskCardLine {
  const TaskCardLine(this.kind, this.text, {this.overdue = false});
  final TaskCardKind kind;
  final String text;

  /// Fällig und nicht erledigt (Hinweis-Orange).
  final bool overdue;
}

// Maße der Karte (Layout und Painter).
const taskCardFontSize = 11.0;
const taskCardLineH = taskCardFontSize * 1.3;
const taskCardPadH = 7.0;
const taskCardPadV = 4.0;
const taskCardIcon = 10.0;
const taskCardGap = 5.0;

/// Hat [t] Daten für die Aufgabeninfo-Karte (Termine, Dauer, Aufwand,
/// Ressourcen, Meilenstein)? Priorität und Fortschritt stehen als Symbole
/// vor dem Text und brauchen keine Karte.
bool hasTaskCard(TaskInfo t) =>
    t.startDate != null ||
    t.dueDate != null ||
    t.durationMinutes != null ||
    t.effortMinutes != null ||
    t.resources.isNotEmpty ||
    t.milestone;

String _two(int v) => v.toString().padLeft(2, '0');

/// Datum kurz deutsch: `07.09.`, mit Jahr wenn nicht [year] (`07.09.2027`).
String formatTaskDate(DateTime d, {int? year}) {
  final s = '${_two(d.day)}.${_two(d.month)}.';
  return year == null || d.year == year ? s : '$s${d.year}';
}

/// Dauer/Aufwand deutsch: `30 Min.`, `3 Std.`, `1 Werktag`, `5 Werktage`
/// (Werktag = Arbeitsstunden des Map-Kalenders, Standard 8 h).
String formatTaskMinutes(int minutes, [int perDay = minutesPerWorkday]) {
  if (minutes <= 0) return '0 Std.';
  if (minutes % perDay == 0) {
    final d = minutes ~/ perDay;
    return d == 1 ? '1 Werktag' : '$d Werktage';
  }
  if (minutes % 60 == 0) return '${minutes ~/ 60} Std.';
  if (minutes < 60) return '$minutes Min.';
  final h = minutes / 60;
  return '${h.toStringAsFixed(1).replaceAll('.', ',')} Std.';
}


/// Warnsymbol der Aufgaben-Hervorhebung im klassischen Design (Kalender mit
/// gelbem bzw. rotem Dreieck vor dem Text).
enum TaskAlert { none, atRisk, overdue }

/// Warnsymbol zur Hervorhebung [h] wie die Referenz: gefährdet gelb,
/// überfällig rot. Abgeschlossene Aufgaben bekommen nur die grüne Füllung
/// (`task_highlight.dart`), abgeschaltete Zustände gar nichts.
TaskAlert classicTaskAlert(TaskHighlight? h) {
  if (h == null || !h.warns) return TaskAlert.none;
  return h.kind == TaskHighlightKind.pastDue
      ? TaskAlert.overdue
      : TaskAlert.atRisk;
}

/// Datum im klassischen Design: `02.03` (ohne Jahr, ohne Schlusspunkt).
String formatClassicTaskDate(DateTime d) => '${_two(d.day)}.${_two(d.month)}';

/// Zeilen der Karte für [t]; [today] bestimmt Jahr-Anzeige und „überfällig".
/// [classic] = Schreibweise des Referenzprogramms im klassischen Design:
/// `02.03 - 06.03 : 5 Werktag(e)`, fehlende Termine als `___`, Ressourcen mit
/// Semikolon.
List<TaskCardLine> taskCardLines(
  TaskInfo t,
  DateTime today, {
  bool classic = false,
  MapCalendar calendar = MapCalendar.standard,
}) {
  final lines = <TaskCardLine>[];
  final y = today.year;
  final start = t.startDate, due = t.dueDate;
  if (classic && (start != null || due != null)) {
    final a = start == null ? '___' : formatClassicTaskDate(start);
    final b = due == null ? '___' : formatClassicTaskDate(due);
    final days = start != null && due != null
        ? ' : ${calendar.workdaysBetween(start, due)} Werktag(e)'
        : '';
    lines.add(TaskCardLine(TaskCardKind.dates, '$a - $b$days',
        overdue: isTaskOverdue(t, today)));
  } else if (start != null || due != null) {
    final String text;
    if (start != null && due != null) {
      final days = calendar.workdaysBetween(start, due);
      text =
          '${formatTaskDate(start, year: y)} – ${formatTaskDate(due, year: y)}'
          ' : ${days == 1 ? '1 Werktag' : '$days Werktage'}';
    } else if (due != null) {
      text = 'fällig ${formatTaskDate(due, year: y)}';
    } else {
      text = 'ab ${formatTaskDate(start!, year: y)}';
    }
    lines.add(
      TaskCardLine(TaskCardKind.dates, text, overdue: isTaskOverdue(t, today)),
    );
  }
  if (t.durationMinutes != null &&
      (classic ? start == null && due == null : start == null || due == null)) {
    lines.add(
      TaskCardLine(
        TaskCardKind.duration,
        'Dauer: ${formatTaskMinutes(t.durationMinutes!, calendar.minutesPerDay)}',
      ),
    );
  }
  if (t.effortMinutes != null) {
    lines.add(
      TaskCardLine(
        TaskCardKind.effort,
        'Aufwand: ${formatTaskMinutes(t.effortMinutes!, calendar.minutesPerDay)}',
      ),
    );
  }
  if (t.resources.isNotEmpty) {
    lines.add(
      TaskCardLine(
          TaskCardKind.resources, 'R: ${t.resources.join(classic ? '; ' : ', ')}'),
    );
  }
  if (t.milestone) {
    lines.add(const TaskCardLine(TaskCardKind.milestone, 'Meilenstein'));
  }
  return lines;
}
