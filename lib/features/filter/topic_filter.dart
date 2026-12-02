// Filterkriterien (reines Dart) – Schnellfilter und Power-Filter wie
// die Referenz 17: Markierungen (Symbole, Tags, Priorität, Fortschritt,
// Ressourcen), Aufgabeninfo (Start, Ende, Dauer, Aufwand, Meilenstein,
// Überfällig), Text und weitere Eigenschaften (Links, Notizen, Anhänge).
// Innerhalb einer Gruppe genügt ein Wert (ODER), zwischen den Gruppen
// entscheidet [TopicFilter.matchAll] (UND = „Alle", ODER = „Eine").
// [TopicFilter.toQuery]/[TopicFilter.loadQuery] übersetzen in die
// gespeicherte Abfrage der Datei (`TopicQuery`).

import '../../model/mind_map.dart';
import '../../model/task_schedule.dart';
import 'query_dates.dart';

export '../../model/task_schedule.dart' show isTaskOverdue;

/// Was mit Treffern bzw. Nicht-Treffern passiert (Referenz 24:
/// Show / Fade / Hide).
enum FilterMode {
  /// Nur Treffer (und der Weg dorthin) bleiben sichtbar.
  show('Nur Treffer', 'Einblenden'),

  /// Nicht-Treffer werden abgeblendet.
  fade('Abblenden', 'Abblenden'),

  /// Treffer werden ausgeblendet.
  hide('Treffer ausblenden', 'Ausblenden');

  const FilterMode(this.label, this.short);
  final String label;
  final String short;
}

/// Sofort-Aufgabenfilter nach Fälligkeit.
enum DueFilter {
  overdue('Überfällig'),
  today('Heute fällig'),
  thisWeek('Diese Woche fällig'),
  later('Später fällig'),
  none('Ohne Fälligkeit');

  const DueFilter(this.label);
  final String label;
}

/// Fortschritts-Stufen wie die Status-Symbole der Referenz.
const progressSteps = [0, 25, 50, 75, 100];

/// Stufe eines Fortschrittswerts (null = kein Fortschritt).
int? progressStep(int? percent) {
  if (percent == null) return null;
  if (percent <= 0) return 0;
  if (percent >= 100) return 100;
  var best = 25;
  for (final s in const [25, 50, 75]) {
    if ((percent - s).abs() < (percent - best).abs()) best = s;
  }
  return best;
}

DueFilter dueBucket(DateTime? due, DateTime now) {
  if (due == null) return DueFilter.none;
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(due.year, due.month, due.day);
  if (d.isBefore(today)) return DueFilter.overdue;
  if (d == today) return DueFilter.today;
  // Woche bis einschließlich Sonntag.
  final endOfWeek = today.add(Duration(days: DateTime.sunday - today.weekday));
  if (!d.isAfter(endOfWeek)) return DueFilter.thisWeek;
  return DueFilter.later;
}

/// Reiner Text einer XHTML-Notiz (für Text-Suche/-Filter).
String plainNotes(String? xhtml) {
  if (xhtml == null || xhtml.isEmpty) return '';
  return xhtml
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .trim();
}

class TopicFilter {
  TopicFilter({
    Set<String>? icons,
    Set<String>? tags,
    Set<int>? priorities,
    Set<int>? progress,
    Set<DueFilter>? due,
    Set<String>? resources,
    Set<QueryProperty>? properties,
    this.propertiesMatchAll = false,
    this.start = QueryDate.notUsed,
    this.startFrom,
    this.startTo,
    this.end = QueryDate.notUsed,
    this.endFrom,
    this.endTo,
    this.durationCompare,
    this.duration = 1,
    this.durationUnit = QueryDurationUnit.day,
    this.effortCompare,
    this.effort = 1,
    this.effortUnit = QueryDurationUnit.hour,
    this.milestone = false,
    this.pastDue = false,
    this.expandMatches = true,
    this.text = '',
    this.matchAll = true,
  }) : icons = icons ?? {},
       tags = tags ?? {},
       priorities = priorities ?? {},
       progress = progress ?? {},
       due = due ?? {},
       resources = resources ?? {},
       properties = properties ?? {};

  /// Symbol-URNs (`${kUrn}FlagRed`).
  final Set<String> icons;
  final Set<String> tags;

  /// 1…9; 0 = „ohne Priorität".
  final Set<int> priorities;

  /// Stufen aus [progressSteps]; -1 = „ohne Fortschritt".
  final Set<int> progress;
  final Set<DueFilter> due;
  final Set<String> resources;

  /// Weitere Eigenschaften (Links, Notizen, Angehängte Dateien …).
  final Set<QueryProperty> properties;

  /// „Aller Eigenschaften" statt „Einer Eigenschaft".
  bool propertiesMatchAll;

  /// Aufgabeninfo: Start- und Endtermin im Zeitraum.
  QueryDate start;
  DateTime? startFrom;
  DateTime? startTo;
  QueryDate end;
  DateTime? endFrom;
  DateTime? endTo;

  /// Dauer/Aufwand vergleichen (null = nicht verwendet).
  QueryCompare? durationCompare;
  int duration;
  QueryDurationUnit durationUnit;
  QueryCompare? effortCompare;
  int effort;
  QueryDurationUnit effortUnit;
  bool milestone;

  /// „Überfällig": fällig vor heute und nicht erledigt.
  bool pastDue;

  /// Zweige mit Treffern aufklappen.
  bool expandMatches;

  /// Text in Zweigtext, Notizen und Tags (ohne Groß-/Kleinschreibung).
  String text;

  /// true = alle Gruppen müssen passen (UND), false = eine genügt (ODER).
  bool matchAll;

  /// Teile einer geladenen Abfrage, die Areole nicht auswertet
  /// (Gefährdet, kritischer Pfad, Kategorien) – bleiben beim Speichern.
  TopicQuery? _kept;

  bool get hasTaskCriteria =>
      start != QueryDate.notUsed ||
      end != QueryDate.notUsed ||
      durationCompare != null ||
      effortCompare != null ||
      milestone ||
      pastDue;

  bool get isEmpty =>
      icons.isEmpty &&
      tags.isEmpty &&
      priorities.isEmpty &&
      progress.isEmpty &&
      due.isEmpty &&
      resources.isEmpty &&
      properties.isEmpty &&
      !hasTaskCriteria &&
      text.trim().isEmpty;

  TopicFilter copy() => TopicFilter(
    icons: {...icons},
    tags: {...tags},
    priorities: {...priorities},
    progress: {...progress},
    due: {...due},
    resources: {...resources},
    properties: {...properties},
    propertiesMatchAll: propertiesMatchAll,
    start: start,
    startFrom: startFrom,
    startTo: startTo,
    end: end,
    endFrom: endFrom,
    endTo: endTo,
    durationCompare: durationCompare,
    duration: duration,
    durationUnit: durationUnit,
    effortCompare: effortCompare,
    effort: effort,
    effortUnit: effortUnit,
    milestone: milestone,
    pastDue: pastDue,
    expandMatches: expandMatches,
    text: text,
    matchAll: matchAll,
  ).._kept = _kept;

  /// Setzt alle Kriterien und Schalter auf den Stand eines neuen Filters
  /// zurück (wie der Konstruktor) – auch Werte/Einheiten von Dauer und
  /// Aufwand, „Alle/Eine", „Aller/Einer Eigenschaft" und „Zweige erweitern".
  void clear() {
    final d = TopicFilter();
    icons.clear();
    tags.clear();
    priorities.clear();
    progress.clear();
    due.clear();
    resources.clear();
    properties.clear();
    propertiesMatchAll = d.propertiesMatchAll;
    start = d.start;
    startFrom = d.startFrom;
    startTo = d.startTo;
    end = d.end;
    endFrom = d.endFrom;
    endTo = d.endTo;
    durationCompare = d.durationCompare;
    duration = d.duration;
    durationUnit = d.durationUnit;
    effortCompare = d.effortCompare;
    effort = d.effort;
    effortUnit = d.effortUnit;
    milestone = d.milestone;
    pastDue = d.pastDue;
    expandMatches = d.expandMatches;
    text = d.text;
    matchAll = d.matchAll;
    _kept = null;
  }

  /// Passt [t]? [now] für die Termine (Tests setzen ein festes Datum).
  bool matches(Topic t, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final task = t.task;
    final checks = <bool>[
      if (icons.isNotEmpty) t.icons.any(icons.contains),
      if (tags.isNotEmpty) t.tags.any(tags.contains),
      if (priorities.isNotEmpty) priorities.contains(task.priority ?? 0),
      if (progress.isNotEmpty)
        progress.contains(progressStep(task.percentage) ?? -1),
      if (due.isNotEmpty) due.contains(dueBucket(task.dueDate, clock)),
      if (resources.isNotEmpty) task.resources.any(resources.contains),
      if (start != QueryDate.notUsed)
        _inSpan(task.startDate, start, startFrom, startTo, clock),
      if (end != QueryDate.notUsed)
        _inSpan(task.dueDate, end, endFrom, endTo, clock),
      if (durationCompare != null)
        compareDuration(
          task.durationMinutes,
          durationCompare!,
          duration,
          durationUnit,
        ),
      if (effortCompare != null)
        compareDuration(task.effortMinutes, effortCompare!, effort, effortUnit),
      if (milestone) task.milestone,
      if (pastDue) isTaskOverdue(task, clock),
      if (properties.isNotEmpty)
        propertiesMatchAll
            ? properties.every((p) => topicHasProperty(t, p))
            : properties.any((p) => topicHasProperty(t, p)),
      if (text.trim().isNotEmpty) _textMatches(t),
    ];
    if (checks.isEmpty) return false;
    return matchAll ? checks.every((c) => c) : checks.any((c) => c);
  }

  static bool _inSpan(
    DateTime? d,
    QueryDate c,
    DateTime? from,
    DateTime? to,
    DateTime now,
  ) {
    if (d == null) return false;
    return querySpan(c, now, from: from, to: to)?.contains(d) ?? false;
  }

  bool _textMatches(Topic t) {
    final q = text.trim().toLowerCase();
    if (t.text.toLowerCase().contains(q)) return true;
    if (t.tags.any((x) => x.toLowerCase().contains(q))) return true;
    return plainNotes(t.notesXhtml).toLowerCase().contains(q);
  }

  // ---------------------------------------------------- gespeicherte Abfrage

  /// Die Kriterien als gespeicherte Abfrage der Datei. Was die Referenz
  /// nicht kennt („ohne Priorität", „ohne Fortschritt", Fälligkeits-
  /// Häkchen außer Überfällig/Heute/Diese Woche), entfällt.
  TopicQuery toQuery() {
    final kept = _kept;
    var endC = end;
    DateTime? endF = endFrom, endT = endTo;
    if (endC == QueryDate.notUsed) {
      final buckets = due.where((d) => d != DueFilter.overdue).toList();
      if (buckets.length == 1) {
        endC = switch (buckets.first) {
          DueFilter.today => QueryDate.today,
          DueFilter.thisWeek => QueryDate.thisWeek,
          _ => QueryDate.notUsed,
        };
        endF = endT = null;
      }
    }
    return TopicQuery(
      icons: {...icons},
      tags: {...tags},
      priorities: {
        for (final p in priorities)
          if (p > 0) p,
      },
      percentages: {
        for (final p in progress)
          if (p >= 0) p,
      },
      resources: {...resources},
      categories: {...?kept?.categories},
      markersMatchAll: matchAll,
      start: start,
      startFrom: start == QueryDate.custom ? startFrom : null,
      startTo: start == QueryDate.custom ? startTo : null,
      end: endC,
      endFrom: endC == QueryDate.custom ? endF : null,
      endTo: endC == QueryDate.custom ? endT : null,
      duration: durationCompare == null ? null : duration,
      durationUnit: durationUnit,
      durationCompare: durationCompare,
      effort: effortCompare == null ? null : effort,
      effortUnit: effortUnit,
      effortCompare: effortCompare,
      milestone: milestone,
      pastDue: pastDue || due.contains(DueFilter.overdue),
      atRisk: kept?.atRisk ?? false,
      critical: kept?.critical ?? false,
      properties: {...properties},
      propertiesMatchAll: propertiesMatchAll,
      expandMatches: expandMatches,
      text: text.trim(),
    );
  }

  /// Ersetzt die Kriterien durch die gespeicherte Abfrage [q].
  void loadQuery(TopicQuery q) {
    clear();
    icons.addAll(q.icons);
    tags.addAll(q.tags);
    priorities.addAll(q.priorities);
    progress.addAll(q.percentages.map((p) => progressStep(p) ?? p));
    resources.addAll(q.resources);
    matchAll = q.markersMatchAll;
    start = q.start;
    startFrom = q.startFrom;
    startTo = q.startTo;
    end = q.end;
    endFrom = q.endFrom;
    endTo = q.endTo;
    durationCompare = q.duration == null ? null : q.durationCompare;
    duration = q.duration ?? 1;
    durationUnit = q.durationUnit;
    effortCompare = q.effort == null ? null : q.effortCompare;
    effort = q.effort ?? 1;
    effortUnit = q.effortUnit;
    milestone = q.milestone;
    pastDue = q.pastDue;
    properties.addAll(q.properties);
    propertiesMatchAll = q.propertiesMatchAll;
    expandMatches = q.expandMatches;
    text = q.text;
    _kept = q.copy();
  }
}

/// Hat [t] die Eigenschaft [p]? Lesezeichen und Beschriftungen sind in der
/// Datei dasselbe Element (`ap:Bookmark`, in Areole [Topic.label]); beide
/// Kriterien treffen Zweige mit Beschriftung. Erinnerungen = [Topic.reminder].
bool topicHasProperty(Topic t, QueryProperty p) => switch (p) {
  QueryProperty.hyperlink => t.hyperlink != null || t.moreLinks.isNotEmpty,
  QueryProperty.notes => plainNotes(t.notesXhtml).isNotEmpty,
  QueryProperty.attachments => t.attachments.isNotEmpty,
  QueryProperty.bookmarks ||
  QueryProperty.labels => t.label?.trim().isNotEmpty ?? false,
  QueryProperty.alert => t.reminder != null,
};
