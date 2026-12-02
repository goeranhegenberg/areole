// Gliederung einer Map für Text-Exporte (Word, HTML, PDF-Gliederung, CSV):
// Zweige in Dokumentreihenfolge mit Ebene, Markierungen als Text und Notizen.

import '../../design/icons/stock_icons.dart';
import '../../format/notes_xhtml.dart';
import '../../model/mind_map.dart';

class OutlineEntry {
  OutlineEntry({
    required this.topic,
    required this.level,
    required this.path,
    required this.number,
  });

  final Topic topic;

  /// 0 = Hauptthema, 1 = Hauptzweig …; freie Anmerkungen beginnen bei 1.
  final int level;

  /// Text-Pfad ab dem Hauptthema (ohne dieses), z. B. `Kleidung › Socken`.
  final List<String> path;

  /// Gliederungsnummer `1.2.3` (leer beim Hauptthema).
  final String number;

  String get text => topicDisplayText(topic);

  /// Notiz als Klartext, null = keine.
  String? get notes => topicPlainNotes(topic);

  /// Markierungen als lesbare Stichworte (Fortschritt, Priorität, Symbole,
  /// Tags, Termine, Ressourcen).
  List<String> get markers => describeMarkers(topic);

  /// Wie [markers], aber ohne Fortschritt (der steht als Kästchen davor).
  List<String> get markersWithoutProgress =>
      describeMarkers(topic, progress: false);
}

/// Text eines Zweigs für Exporte; leer = „(ohne Text)".
String topicDisplayText(Topic t) =>
    t.text.trim().isEmpty ? '(ohne Text)' : t.text;

/// Notiz von [t] als Klartext, null = keine.
String? topicPlainNotes(Topic t) {
  final x = t.notesXhtml;
  if (x == null || x.trim().isEmpty) return null;
  final s = notesToPlainText(x).trim();
  return s.isEmpty ? null : s;
}

/// Markierungen eines Themas als deutsche Stichworte.
List<String> describeMarkers(Topic t, {bool progress = true}) {
  final out = <String>[];
  final task = t.task;
  if (progress && task.percentage != null) {
    out.add(task.percentage == 100 ? 'erledigt' : '${task.percentage} %');
  }
  if (task.priority != null) out.add('Priorität ${task.priority}');
  out.addAll(t.icons.map(iconLabel));
  for (final tag in t.tags) {
    out.add('#$tag');
  }
  if (task.startDate != null) out.add('Start ${formatDate(task.startDate!)}');
  if (task.dueDate != null) out.add('fällig ${formatDate(task.dueDate!)}');
  if (task.resources.isNotEmpty) out.add('@${task.resources.join(', @')}');
  if (task.milestone) out.add('Meilenstein');
  return out;
}

/// Abhak-Kästchen für Text-Exporte: ☐ offen, ☑ erledigt, ◐ teilweise;
/// leer ohne Fortschrittsmarker.
String checkboxOf(Topic t) => switch (t.task.percentage) {
      null => '',
      100 => '☑',
      0 => '☐',
      final p => '◐ $p %',
    };

/// Deutscher Name eines Stock-Icons (unbekannte: letzter URN-Teil).
String iconLabel(String urn) =>
    StockIcons.info(urn)?.label ?? urn.split(':').last;

String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

/// Gliederung der ganzen Map. [visibleOnly] lässt Unterzweige eingeklappter
/// Zweige weg (Referenz: „so wie angezeigt").
List<OutlineEntry> buildOutline(MindMap map, {bool visibleOnly = false}) {
  final out = <OutlineEntry>[];
  void walk(Topic t, int level, List<String> path, String number) {
    out.add(OutlineEntry(topic: t, level: level, path: path, number: number));
    if (visibleOnly && t.collapsed) return;
    for (var i = 0; i < t.children.length; i++) {
      final c = t.children[i];
      final n = number.isEmpty ? '${i + 1}' : '$number.${i + 1}';
      walk(c, level + 1, [...path, c.text], n);
    }
  }

  walk(map.root, 0, const [], '');
  for (final f in map.floatingTopics) {
    walk(f, 1, [f.text], '');
  }
  return out;
}

/// Alle Themen mit Aufgabendaten (für CSV/Aufgabenliste).
Iterable<OutlineEntry> taskEntries(List<OutlineEntry> outline) =>
    outline.where((e) => !e.topic.task.isEmpty);
