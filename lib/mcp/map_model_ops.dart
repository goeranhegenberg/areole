// Hilfen der KI-Werkzeuge am reinen Modell: Zweige finden, Pfade,
// JSON-Darstellung, Eingaben in Modellwerte übersetzen.

import '../format/markdown/ai_markdown.dart';
import '../format/markdown/icon_names.dart';
import '../format/notes_xhtml.dart';
import '../format/stock_icons.dart';
import '../model/mind_map.dart';
import 'mcp_protocol.dart';

/// Index einer Map: alle Zweige (auch Anmerkungen) mit Eltern.
class TopicIndex {
  TopicIndex(this.map) {
    void walk(Topic t, Topic? parent, {Topic? owner}) {
      byId[t.id] = t;
      parents[t] = parent;
      if (owner != null) calloutOwner[t] = owner;
      for (final c in t.children) {
        walk(c, t);
      }
      for (final c in t.callouts) {
        walk(c, null, owner: t);
      }
    }

    walk(map.root, null);
    for (final f in map.floatingTopics) {
      walk(f, null);
    }
  }

  final MindMap map;
  final byId = <String, Topic>{};
  final parents = <Topic, Topic?>{};
  final calloutOwner = <Topic, Topic>{};

  Iterable<Topic> get all => byId.values;

  bool isRoot(Topic t) => identical(t, map.root);
  bool isFloating(Topic t) => map.floatingTopics.contains(t);

  /// Zweig zu [ref]: ID, „root", sonst eindeutiger Text (Groß/Klein egal).
  Topic find(String? ref, {String what = 'Zweig'}) {
    final r = ref?.trim() ?? '';
    if (r.isEmpty || r == 'root') return map.root;
    final byIdHit = byId[r];
    if (byIdHit != null) return byIdHit;
    final lower = r.toLowerCase();
    final hits = all.where((t) => t.text.trim().toLowerCase() == lower).toList();
    if (hits.length == 1) return hits.single;
    if (hits.length > 1) {
      throw McpToolError(
        '$what „$r" ist nicht eindeutig: ${hits.length} Zweige heißen so '
        '(IDs: ${hits.take(5).map((t) => t.id).join(', ')}). '
        'Nächster Schritt: die ID aus find_topics oder get_map angeben.',
      );
    }
    throw McpToolError(
      '$what „$r" nicht gefunden – weder als ID noch als Zweigtext. '
      'Nächster Schritt: find_topics(query) oder get_map aufrufen und die ID '
      'des Zweigs verwenden (IDs stehen als <!-- id:… --> im Markdown).',
    );
  }

  /// Weg vom Hauptthema, z. B. „Winter › Kleidung › Mütze".
  String pathOf(Topic t) {
    final parts = <String>[];
    Topic? cur = t;
    while (cur != null) {
      parts.add(cur.text.replaceAll('\n', ' '));
      final owner = calloutOwner[cur];
      cur = owner ?? parents[cur];
    }
    return parts.reversed.join(' › ');
  }

  bool isAncestor(Topic ancestor, Topic t) {
    var p = parents[t];
    while (p != null) {
      if (identical(p, ancestor)) return true;
      p = parents[p];
    }
    return false;
  }

  /// Entfernt [t] aus Baum, freien Zweigen oder Anmerkungen.
  void detach(Topic t) {
    final p = parents[t];
    if (p != null) {
      p.children.remove(t);
    } else if (!map.floatingTopics.remove(t)) {
      calloutOwner[t]?.callouts.remove(t);
    }
  }
}

/// Ist [t] erledigt/offen/ohne Haken?
String? doneLabel(Topic t) => switch (t.task.percentage) {
      null => null,
      >= 100 => 'erledigt',
      0 => 'offen',
      final p => '$p %',
    };

String _date(DateTime d) => aiDate(d).replaceFirst(' ', 'T');

/// JSON eines Zweigs (leere Felder entfallen). [depth] < 0 = ohne Grenze.
Map<String, Object?> topicJson(Topic t, TopicIndex idx, {int depth = -1}) {
  final task = t.task;
  final boundaries = {for (final b in idx.map.boundaries) b.topicId};
  return {
    'id': t.id,
    'text': t.text,
    if (t.notesXhtml != null && notesToPlainText(t.notesXhtml!).trim().isNotEmpty)
      'notes': notesToPlainText(t.notesXhtml!).trim(),
    if (task.percentage != null) 'progress': task.percentage,
    if (task.percentage != null) 'done': task.percentage! >= 100,
    if (task.priority != null) 'priority': task.priority,
    if (task.startDate != null) 'start': _date(task.startDate!),
    if (task.dueDate != null) 'due': _date(task.dueDate!),
    if (task.durationMinutes != null) 'duration_minutes': task.durationMinutes,
    if (task.effortMinutes != null) 'effort_minutes': task.effortMinutes,
    if (task.resources.isNotEmpty) 'resources': task.resources,
    if (task.milestone) 'milestone': true,
    if (t.icons.isNotEmpty) 'icons': [for (final i in t.icons) stockIconNames[i] ?? i],
    if (t.tags.isNotEmpty) 'tags': t.tags,
    if (t.hyperlink != null) 'link': t.hyperlink!.url,
    if (t.attachments.isNotEmpty) 'attachments': [for (final a in t.attachments) a.name],
    if (t.image != null) 'image': true,
    if (t.properties.isNotEmpty)
      'properties': {for (final p in t.properties) p.name: p.value},
    if (t.formulas.isNotEmpty) 'formulas': t.formulas,
    if (boundaries.contains(t.id)) 'boundary': true,
    if (t.collapsed) 'collapsed': true,
    if (t.callouts.isNotEmpty)
      'callouts': [for (final c in t.callouts) topicJson(c, idx, depth: depth)],
    if (t.children.isNotEmpty)
      if (depth == 0)
        'children_count': t.children.length
      else
        'children': [for (final c in t.children) topicJson(c, idx, depth: depth - 1)],
  };
}

/// Ganze Map als JSON.
Map<String, Object?> mapJson(MindMap map, {Topic? topic, int depth = -1}) {
  final idx = TopicIndex(map);
  if (topic != null) return {'topic': topicJson(topic, idx, depth: depth)};
  String name(String id) => idx.byId[id]?.text ?? id;
  return {
    'title': map.metadata.title ?? map.root.text,
    if (map.metadata.displayAuthor != null) 'author': map.metadata.displayAuthor,
    'topics': map.allTopics.length,
    'root': topicJson(map.root, idx, depth: depth),
    if (map.floatingTopics.isNotEmpty)
      'floating': [for (final f in map.floatingTopics) topicJson(f, idx, depth: depth)],
    if (map.relationships.isNotEmpty)
      'relationships': [
        for (final r in map.relationships)
          {
            'id': r.id,
            'from': r.fromId,
            'to': r.toId,
            'from_text': name(r.fromId),
            'to_text': name(r.toId),
            if (r.label.isNotEmpty) 'label': r.label,
            if (r.dependency != null) 'dependency': dependencyKey(r.dependency!),
          },
      ],
  };
}

String dependencyKey(TaskDependency d) => switch (d) {
      TaskDependency.finishToStart => 'finish_to_start',
      TaskDependency.startToStart => 'start_to_start',
      TaskDependency.finishToFinish => 'finish_to_finish',
      TaskDependency.startToFinish => 'start_to_finish',
    };

TaskDependency? dependencyFromKey(String? k) {
  for (final d in TaskDependency.values) {
    if (dependencyKey(d) == k) return d;
  }
  return null;
}

/// Symbolname/Emoji/URN → URN, sonst Fehler mit gültigen Namen.
String iconUrn(String name) {
  final urn = stockIconFromName(name, mmapStockIconEmoji) ??
      (name.contains(' ')
          ? stockIconFromName(name.substring(name.indexOf(' ') + 1), mmapStockIconEmoji)
          : null);
  if (urn != null) return urn;
  throw McpToolError(
    'Symbol „$name" gibt es nicht. Gültig sind z. B.: '
    '${stockIconNames.values.take(24).join(', ')} … (alle ${stockIconNames.length}: '
    'siehe Ressource areole://icons). Nächster Schritt: einen dieser Namen verwenden.',
  );
}

/// Liste aller Symbolnamen (für die Ressource `areole://icons`).
String iconCatalogText() => [
      for (final e in stockIconNames.entries)
        '- ${mmapStockIconEmoji[e.key] ?? ''} ${e.value}'.replaceAll('-  ', '- '),
    ].join('\n');

/// Datum aus der KI-Eingabe (ISO oder deutsch), sonst Fehler.
DateTime parseToolDate(String field, String v) {
  final d = _parseDate(v);
  if (d == null) {
    throw McpToolError(
      '„$field" = „$v" ist kein Datum. Erwartet: JJJJ-MM-TT oder '
      'JJJJ-MM-TTThh:mm (z. B. 2026-12-03 oder 2026-12-03T08:00). '
      'Leerer Text entfernt den Termin.',
    );
  }
  return d;
}

DateTime? _parseDate(String v) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::\d{2}(?:\.\d+)?)?)?Z?$')
      .firstMatch(v.trim());
  if (m != null) {
    int g(int i) => int.parse(m.group(i) ?? '0');
    final d = DateTime(g(1), g(2), g(3), g(4), g(5));
    return d.month == g(2) && d.day == g(3) ? d : null;
  }
  final de = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(v.trim());
  if (de != null) {
    final d = DateTime(int.parse(de[3]!), int.parse(de[2]!), int.parse(de[1]!));
    return d.day == int.parse(de[1]!) ? d : null;
  }
  return null;
}
