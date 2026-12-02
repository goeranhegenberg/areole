// Die KI-Werkzeuge (MCP „tools"): Beschreibung, JSON-Schema und Ausführung.
// Reines Dart; arbeitet nur über [MapBackend] und das Modell.

import 'dart:convert';

import '../format/markdown/ai_markdown.dart';
import '../format/mmap/mmap_ids.dart';
import '../format/notes_xhtml.dart';
import '../model/mind_map.dart';
import '../model/task_schedule.dart';
import 'map_backend.dart';
import 'map_model_ops.dart';
import 'mcp_protocol.dart';

/// Ergebnis eines Werkzeugs.
class McpToolResult {
  const McpToolResult(this.text, {this.structured});
  final String text;
  final Map<String, Object?>? structured;
}

typedef McpToolHandler = Future<McpToolResult> Function(McpToolCall call);

/// Ein Aufruf mit Argumenten und Zugriff aufs Backend.
class McpToolCall {
  McpToolCall(this.backend, this.args, {this.onChange});
  final MapBackend backend;
  final Map<String, Object?> args;

  /// Meldet eine Änderung (Statushinweis der App).
  final void Function(String change, String mapTitle)? onChange;

  bool has(String k) => args.containsKey(k);

  String? str(String k, {bool required = false}) {
    final v = args[k];
    if (v == null) {
      if (required) {
        throw McpToolError('Parameter „$k" fehlt. Nächster Schritt: „$k" angeben.');
      }
      return null;
    }
    if (v is String) return v;
    if (v is num || v is bool) return '$v';
    throw McpToolError('Parameter „$k" muss Text sein, ist aber ${_type(v)}.');
  }

  bool? boolean(String k) {
    final v = args[k];
    if (v == null) return null;
    if (v is bool) return v;
    if (v == 'true' || v == 'false') return v == 'true';
    throw McpToolError('Parameter „$k" muss true oder false sein, ist aber ${_type(v)}.');
  }

  num? number(String k, {num? min, num? max}) {
    final v = args[k];
    if (v == null) return null;
    final n = v is num ? v : num.tryParse('$v'.replaceAll(',', '.'));
    if (n == null) {
      throw McpToolError('Parameter „$k" muss eine Zahl sein, ist aber ${_type(v)}.');
    }
    if ((min != null && n < min) || (max != null && n > max)) {
      throw McpToolError('Parameter „$k" = $n liegt außerhalb von ${min ?? '-∞'} bis ${max ?? '∞'}.');
    }
    return n;
  }

  List<String>? strings(String k) {
    final v = args[k];
    if (v == null) return null;
    if (v is String) return v.trim().isEmpty ? [] : [v];
    if (v is List) return [for (final e in v) '$e'];
    throw McpToolError('Parameter „$k" muss eine Liste von Texten sein.');
  }

  /// `id` oder `ids` (mehrere Zweige in einem Schritt).
  List<String> ids() {
    final list = strings('ids') ?? [];
    final one = str('id');
    if (one != null) list.insert(0, one);
    if (list.isEmpty) {
      throw McpToolError('Kein Zweig angegeben. Nächster Schritt: „id" (oder „ids" '
          'als Liste) mit der Zweig-ID aus get_map/find_topics angeben.');
    }
    return list;
  }

  /// Map und ihr Titel; Änderung als ein Schritt.
  Future<T> edit<T>(String label, T Function(MindMap map, TopicIndex idx) change) async {
    final info = backend.resolve(str('map'));
    final r = await backend.edit(info.id, label, (m) => change(m, TopicIndex(m)));
    onChange?.call(label, info.title);
    return r;
  }

  McpMapInfo get mapInfo => backend.resolve(str('map'));
}

String _type(Object v) => switch (v) {
      String() => 'Text',
      num() => 'eine Zahl',
      bool() => 'ein Wahrheitswert',
      List() => 'eine Liste',
      Map() => 'ein Objekt',
      _ => v.runtimeType.toString(),
    };

class McpTool {
  const McpTool({
    required this.name,
    required this.title,
    required this.description,
    required this.properties,
    this.required = const [],
    this.writes = false,
    this.destructive = false,
    required this.run,
  });

  final String name;
  final String title;
  final String description;
  final Map<String, Object?> properties;
  final List<String> required;

  /// Ändert Maps oder Dateien (im Modus „nur lesen" gesperrt).
  final bool writes;
  final bool destructive;
  final McpToolHandler run;

  Map<String, Object?> toJson() => {
        'name': name,
        'title': title,
        'description': description,
        'inputSchema': {
          'type': 'object',
          'properties': properties,
          if (required.isNotEmpty) 'required': required,
          'additionalProperties': false,
        },
        'annotations': {
          'title': title,
          'readOnlyHint': !writes,
          'destructiveHint': destructive,
          'idempotentHint': !writes,
          'openWorldHint': false,
        },
      };
}

// ------------------------------------------------------------ Schemas

const _mapParam = {
  'type': 'string',
  'description': 'Welche Map: ID aus list_maps (z. B. "m1"), Dateipfad oder Titel. '
      'Weglassen = die gerade angezeigte bzw. einzige offene Map.',
};

const _idParam = {
  'type': 'string',
  'description': 'Zweig-ID (aus get_map/find_topics, im Markdown als <!-- id:… -->), '
      '"root" für das Hauptthema; ein eindeutiger Zweigtext geht auch.',
};

const _idsParam = {
  'type': 'array',
  'items': {'type': 'string'},
  'description': 'Mehrere Zweig-IDs auf einmal (statt „id"); alles ist ein Bearbeitungsschritt.',
};

Map<String, Object?> _topicSpecSchema(int depth) => {
      'type': 'object',
      'properties': {
        'text': {'type': 'string', 'description': 'Zweigtext'},
        'notes': {'type': 'string', 'description': 'Notiz (Klartext, Zeilenumbrüche erlaubt)'},
        'done': {'type': 'boolean', 'description': 'Haken: true = erledigt, false = offen (Checkbox)'},
        'progress': {'type': 'integer', 'minimum': 0, 'maximum': 100},
        'priority': {'type': 'integer', 'minimum': 1, 'maximum': 9},
        'icons': {'type': 'array', 'items': {'type': 'string'}, 'description': 'Symbolnamen, z. B. "Flagge rot"'},
        'tags': {'type': 'array', 'items': {'type': 'string'}},
        'link': {'type': 'string', 'description': 'URL oder Dateipfad'},
        if (depth > 0)
          'children': {
            'type': 'array',
            'description': 'Unterzweige: Texte oder Objekte gleicher Form',
            'items': {
              'anyOf': [
                {'type': 'string'},
                _topicSpecSchema(depth - 1),
              ],
            },
          },
      },
      'required': ['text'],
    };

// ------------------------------------------------------------ Werkzeuge

/// Alle Werkzeuge in fester Reihenfolge.
List<McpTool> buildMcpTools(MapBackend backend) => [
      McpTool(
        name: 'list_maps',
        title: 'Maps auflisten',
        description:
            'Listet die geöffneten Mindmaps (ID, Titel, Pfad, ungespeicherte Änderungen, '
            'Zweigzahl) und die zuletzt verwendeten Dateien. Ausgangspunkt: die ID '
            'aus dieser Liste ist der Parameter „map" aller anderen Werkzeuge.',
        properties: const {},
        run: _listMaps,
      ),
      McpTool(
        name: 'open_map',
        title: 'Map öffnen',
        description:
            'Öffnet eine Mindmap-Datei (.mmap; .md/.opml/.txt werden als neue, '
            'ungespeicherte Map eingelesen) und liefert ihre ID. Ist die Datei '
            'schon offen, kommt die vorhandene ID zurück.',
        properties: const {
          'path': {'type': 'string', 'description': 'Absoluter Dateipfad'},
          'reload': {
            'type': 'boolean',
            'description': 'Schon geöffnete Map neu von der Platte laden (verwirft '
                'ungespeicherte Änderungen der KI; nur Konsolen-Modus).',
          },
          'ignore_lock': {
            'type': 'boolean',
            'description': 'Konsolen-Modus: fremde Sperrdatei ignorieren (nur wenn sicher '
                'ist, dass die Datei nirgends mehr offen ist).',
          },
        },
        required: const ['path'],
        run: _openMap,
      ),
      McpTool(
        name: 'new_map',
        title: 'Neue Map',
        description:
            'Legt eine neue, leere Mindmap mit Hauptthema „title" an und liefert ihre ID. '
            'Mit „path" wird sie gleich als .mmap gespeichert (Datei darf noch nicht '
            'existieren), sonst später mit save_map(path).',
        properties: const {
          'title': {'type': 'string', 'description': 'Text des Hauptthemas'},
          'path': {'type': 'string', 'description': 'Optional: Zielpfad .mmap'},
        },
        required: const ['title'],
        writes: true,
        run: _newMap,
      ),
      McpTool(
        name: 'get_map',
        title: 'Map lesen',
        description:
            'Liefert eine Map oder einen Zweig vollständig: als Markdown (Standard; '
            'Hierarchie als Überschriften/Liste, Haken als [x]/[ ], Eigenschaftszeilen '
            'wie „Priorität: 2", „Fällig: 2026-12-03", „Symbole: 🚩 Flagge rot", '
            'Notizen als Zitat, Beziehungen am Ende, Zweig-IDs als <!-- id:… -->) oder '
            'als JSON. Die IDs braucht man für alle ändernden Werkzeuge.',
        properties: {
          'map': _mapParam,
          'format': const {
            'type': 'string',
            'enum': ['markdown', 'json'],
            'description': 'markdown (Standard) oder json',
          },
          'topic': const {
            'type': 'string',
            'description': 'Nur diesen Zweig samt Unterzweigen (ID oder eindeutiger Text)',
          },
          'include_ids': const {'type': 'boolean', 'description': 'Zweig-IDs ausgeben (Standard true)'},
          'hierarchy': const {
            'type': 'string',
            'enum': ['list', 'main_headings', 'headings'],
            'description': 'Markdown: nur Liste, Hauptzweige als Überschriften (Standard) '
                'oder Überschriften bis Ebene 6',
          },
          'depth': const {
            'type': 'integer',
            'minimum': 0,
            'description': 'JSON: höchstens so viele Ebenen unter dem Zweig',
          },
        },
        run: _getMap,
      ),
      McpTool(
        name: 'find_topics',
        title: 'Zweige suchen',
        description:
            'Sucht Zweige nach Text (auch in Notizen und Tags, Groß/Klein egal) und '
            'liefert ID, Weg vom Hauptthema und Status. Mit status="open" z. B. alle '
            'noch nicht abgehakten Einträge einer Packliste.',
        properties: {
          'map': _mapParam,
          'query': const {'type': 'string', 'description': 'Suchtext; leer = alle Zweige'},
          'status': const {
            'type': 'string',
            'enum': ['any', 'open', 'done'],
            'description': 'open = mit Haken, nicht erledigt; done = erledigt',
          },
          'limit': const {'type': 'integer', 'minimum': 1, 'maximum': 500},
        },
        run: _findTopics,
      ),
      McpTool(
        name: 'add_topic',
        title: 'Zweig hinzufügen',
        description:
            'Fügt einen Zweig (oder mit „topics" mehrere) unter „parent" ein – mit '
            'beliebig tiefen Unterzweigen („children": Texte oder Objekte). Alles '
            'zusammen ist ein Bearbeitungsschritt (in der App ein Undo-Schritt). '
            'Liefert die neuen IDs. Die Map ist danach ungespeichert (save_map).',
        properties: {
          'map': _mapParam,
          'parent': {
            ..._idParam,
            'description': 'Elternzweig (ID, "root" = Hauptthema → neuer Hauptzweig). '
                'Weglassen = Hauptthema.',
          },
          'kind': const {
            'type': 'string',
            'enum': ['subtopic', 'callout', 'floating'],
            'description': 'subtopic (Standard), callout = Anmerkung am Elternzweig, '
                'floating = freier Zweig ohne Eltern',
          },
          'index': const {
            'type': 'integer',
            'minimum': 0,
            'description': 'Position unter den Geschwistern (0 = zuerst; Standard: am Ende)',
          },
          ...(_topicSpecSchema(4)['properties']! as Map<String, Object?>),
          'topics': {
            'type': 'array',
            'description': 'Statt „text": mehrere Geschwister auf einmal',
            'items': {
              'anyOf': [
                {'type': 'string'},
                _topicSpecSchema(4),
              ],
            },
          },
        },
        writes: true,
        run: _addTopic,
      ),
      McpTool(
        name: 'update_topic',
        title: 'Zweig ändern',
        description:
            'Ändert Text, Notiz, Link, Eigenschaften oder Einklappen eines Zweigs. '
            'Nur angegebene Felder ändern sich; leerer Text bei notes/link entfernt sie.',
        properties: {
          'map': _mapParam,
          'id': _idParam,
          'text': const {'type': 'string'},
          'notes': const {'type': 'string', 'description': 'Neue Notiz (ersetzt die alte; "" löscht)'},
          'append_notes': const {'type': 'string', 'description': 'An die Notiz anhängen'},
          'link': const {'type': 'string', 'description': 'URL/Pfad; "" entfernt den Link'},
          'collapsed': const {'type': 'boolean'},
          'properties': const {
            'type': 'object',
            'description': 'Eigenschaften setzen: {"Gewicht": "1.5"}; null entfernt',
            'additionalProperties': {
              'type': ['string', 'number', 'boolean', 'null'],
            },
          },
        },
        required: const ['id'],
        writes: true,
        run: _updateTopic,
      ),
      McpTool(
        name: 'move_topic',
        title: 'Zweig verschieben',
        description:
            'Hängt einen oder mehrere Zweige samt Unterzweigen unter einen anderen '
            'Elternzweig (optional an Position „index").',
        properties: {
          'map': _mapParam,
          'id': _idParam,
          'ids': _idsParam,
          'parent': {..._idParam, 'description': 'Neuer Elternzweig'},
          'index': const {'type': 'integer', 'minimum': 0},
        },
        required: const ['parent'],
        writes: true,
        run: _moveTopic,
      ),
      McpTool(
        name: 'delete_topic',
        title: 'Zweig löschen',
        description:
            'Löscht Zweige samt Unterzweigen (keep_children=true: nur den Zweig, die '
            'Unterzweige rücken nach oben). Das Hauptthema lässt sich nicht löschen. '
            'In der App mit Strg+Z rückgängig zu machen.',
        properties: {
          'map': _mapParam,
          'id': _idParam,
          'ids': _idsParam,
          'keep_children': const {'type': 'boolean'},
        },
        writes: true,
        destructive: true,
        run: _deleteTopic,
      ),
      McpTool(
        name: 'set_task',
        title: 'Aufgabe setzen',
        description:
            'Setzt Haken/Fortschritt, Priorität, Termine und Ressourcen an einem oder '
            'mehreren Zweigen (z. B. Packliste abhaken: ids + done=true). null bzw. "" '
            'entfernt einen Wert. Termine als JJJJ-MM-TT; Start, Fällig und Dauer '
            '(Werktage à 8 h) werden stimmig gehalten.',
        properties: {
          'map': _mapParam,
          'id': _idParam,
          'ids': _idsParam,
          'done': const {'type': ['boolean', 'null'], 'description': 'true = 100 %, false = 0 % (offener Haken), null = Haken entfernen'},
          'progress': const {'type': ['integer', 'null'], 'minimum': 0, 'maximum': 100},
          'priority': const {'type': ['integer', 'null'], 'minimum': 1, 'maximum': 9},
          'start': const {'type': ['string', 'null'], 'description': 'Startdatum'},
          'due': const {'type': ['string', 'null'], 'description': 'Fälligkeitsdatum'},
          'duration_days': const {'type': ['number', 'null'], 'minimum': 0, 'description': 'Dauer in Werktagen'},
          'resources': const {'type': ['array', 'null'], 'items': {'type': 'string'}},
          'milestone': const {'type': 'boolean'},
        },
        writes: true,
        run: _setTask,
      ),
      McpTool(
        name: 'set_markers',
        title: 'Symbole und Tags setzen',
        description:
            'Setzt Symbole (z. B. "Flagge rot", "Erledigt", "Frage", "Idee" oder das '
            'Emoji) und Tags an einem oder mehreren Zweigen: „icons"/„tags" ersetzen, '
            '„add_…"/„remove_…" ergänzen bzw. entfernen.',
        properties: {
          'map': _mapParam,
          'id': _idParam,
          'ids': _idsParam,
          'icons': const {'type': 'array', 'items': {'type': 'string'}},
          'add_icons': const {'type': 'array', 'items': {'type': 'string'}},
          'remove_icons': const {'type': 'array', 'items': {'type': 'string'}},
          'tags': const {'type': 'array', 'items': {'type': 'string'}},
          'add_tags': const {'type': 'array', 'items': {'type': 'string'}},
          'remove_tags': const {'type': 'array', 'items': {'type': 'string'}},
        },
        writes: true,
        run: _setMarkers,
      ),
      McpTool(
        name: 'add_relationship',
        title: 'Verbindung einfügen',
        description:
            'Verbindet zwei Zweige mit einem Pfeil (optional beschriftet) oder als '
            'Aufgaben-Abhängigkeit („dependency"; from = Vorgänger).',
        properties: {
          'map': _mapParam,
          'from': {..._idParam, 'description': 'Start-Zweig'},
          'to': {..._idParam, 'description': 'Ziel-Zweig'},
          'label': const {'type': 'string'},
          'dependency': const {
            'type': 'string',
            'enum': ['finish_to_start', 'start_to_start', 'finish_to_finish', 'start_to_finish'],
          },
        },
        required: const ['from', 'to'],
        writes: true,
        run: _addRelationship,
      ),
      McpTool(
        name: 'save_map',
        title: 'Map speichern',
        description:
            'Speichert die Map als .mmap (mit Sicherung der alten Fassung, atomar). '
            'Ohne „path" in ihre Datei; neue Maps brauchen „path".',
        properties: {
          'map': _mapParam,
          'path': const {'type': 'string', 'description': 'Optional: speichern unter (.mmap)'},
        },
        writes: true,
        run: _saveMap,
      ),
      McpTool(
        name: 'export_map',
        title: 'Map exportieren',
        description:
            'Exportiert die Map in eine Datei (Format nach „format" oder Dateiendung). '
            'Vorhandene Dateien werden nur mit overwrite=true ersetzt.',
        properties: {
          'map': _mapParam,
          'format': {
            'type': 'string',
            'enum': backend.exportFormats.keys.toList(),
            'description': backend.exportFormats.entries
                .map((e) => '${e.key} = ${e.value}')
                .join('; '),
          },
          'path': const {'type': 'string', 'description': 'Absoluter Zielpfad'},
          'overwrite': const {'type': 'boolean'},
        },
        required: const ['path'],
        writes: true,
        run: _exportMap,
      ),
    ];

// ------------------------------------------------------------ Ausführung

const _unsaved = 'Die Map ist ungespeichert – save_map speichert sie.';

Future<McpToolResult> _listMaps(McpToolCall c) async {
  final maps = c.backend.listMaps();
  final recent = await c.backend.recentFiles();
  final b = StringBuffer();
  if (maps.isEmpty) {
    b.writeln('Keine Map geöffnet. Nächster Schritt: open_map(path) oder new_map(title).');
  } else {
    b.writeln('Geöffnete Maps:');
    for (final m in maps) {
      b.writeln('- ${m.id}: „${m.title}"${m.active ? ' (angezeigt)' : ''} · '
          '${m.topics} Zweige · ${m.path ?? 'noch nicht gespeichert'}'
          '${m.dirty ? ' · ungespeichert' : ''}${m.lockNote != null ? ' · ${m.lockNote}' : ''}');
    }
  }
  if (recent.isNotEmpty) {
    b.writeln('\nZuletzt verwendet (mit open_map öffnen):');
    for (final r in recent.take(12)) {
      b.writeln('- $r');
    }
  }
  return McpToolResult(b.toString().trim(), structured: {
    'maps': [for (final m in maps) m.toJson()],
    'recent': recent,
  });
}

Future<McpToolResult> _openMap(McpToolCall c) async {
  final info = await c.backend.open(c.str('path', required: true)!,
      ignoreLock: c.boolean('ignore_lock') ?? false, reload: c.boolean('reload') ?? false);
  return McpToolResult(
    'Geöffnet: ${info.id} „${info.title}" (${info.topics} Zweige)'
    '${info.lockNote != null ? '\nAchtung: ${info.lockNote}' : ''}\n'
    'Nächster Schritt: get_map(map: "${info.id}").',
    structured: info.toJson(),
  );
}

Future<McpToolResult> _newMap(McpToolCall c) async {
  final title = c.str('title', required: true)!;
  final info = await c.backend.create(title);
  final path = c.str('path');
  if (path != null && path.trim().isNotEmpty) {
    final saved = await c.backend.save(info.id, path: path);
    return McpToolResult('Neue Map ${info.id} „$title" gespeichert unter $saved.');
  }
  return McpToolResult('Neue Map ${info.id} „$title" angelegt (Hauptthema-ID: '
      '${c.backend.read(info.id).root.id}). $_unsaved');
}

Future<McpToolResult> _getMap(McpToolCall c) async {
  final info = c.mapInfo;
  final map = c.backend.read(info.id);
  final idx = TopicIndex(map);
  final topicRef = c.str('topic');
  final topic = topicRef == null ? null : idx.find(topicRef);
  final format = c.str('format') ?? 'markdown';
  if (format == 'json') {
    final depth = c.number('depth', min: 0)?.toInt() ?? -1;
    final json = mapJson(map, topic: topic, depth: depth);
    return McpToolResult(const JsonEncoder.withIndent(' ').convert(json), structured: json);
  }
  if (format != 'markdown') {
    throw McpToolError('Format „$format" gibt es nicht. Möglich: markdown, json.');
  }
  final hierarchy = switch (c.str('hierarchy') ?? 'main_headings') {
    'list' => AiMarkdownHierarchy.list,
    'headings' => AiMarkdownHierarchy.headings,
    _ => AiMarkdownHierarchy.mainHeadings,
  };
  final md = AiMarkdownExport.export(
    map,
    branch: topic != null && !idx.isRoot(topic) ? topic : null,
    title: info.title,
    options: AiMarkdownOptions(
      hierarchy: hierarchy,
      includeIds: c.boolean('include_ids') ?? true,
    ),
  );
  return McpToolResult(md);
}

Future<McpToolResult> _findTopics(McpToolCall c) async {
  final info = c.mapInfo;
  final idx = TopicIndex(c.backend.read(info.id));
  final q = (c.str('query') ?? '').trim().toLowerCase();
  final status = c.str('status') ?? 'any';
  final limit = c.number('limit', min: 1, max: 500)?.toInt() ?? 50;
  final hits = <Topic>[];
  for (final t in idx.all) {
    final p = t.task.percentage;
    if (status == 'open' && (p == null || p >= 100)) continue;
    if (status == 'done' && (p == null || p < 100)) continue;
    if (q.isNotEmpty) {
      final notes = t.notesXhtml == null ? '' : notesToPlainText(t.notesXhtml!);
      final hay = '${t.text}\n$notes\n${t.tags.join(' ')}'.toLowerCase();
      if (!hay.contains(q)) continue;
    }
    hits.add(t);
  }
  if (hits.isEmpty) {
    return McpToolResult('Keine Treffer für „$q" in ${info.id} „${info.title}". '
        'Nächster Schritt: anderen Suchtext oder get_map für die ganze Map.');
  }
  final b = StringBuffer('${hits.length} Treffer in ${info.id} „${info.title}"'
      '${hits.length > limit ? ' (erste $limit)' : ''}:\n');
  for (final t in hits.take(limit)) {
    final d = doneLabel(t);
    b.writeln('- ${t.id} · ${idx.pathOf(t)}${d == null ? '' : ' · $d'}');
  }
  return McpToolResult(b.toString().trim(), structured: {
    'map': info.id,
    'total': hits.length,
    'topics': [
      for (final t in hits.take(limit))
        {'id': t.id, 'text': t.text, 'path': idx.pathOf(t), 'status': ?doneLabel(t)},
    ],
  });
}

/// Ein neuer Zweig aus der KI-Eingabe (vor der Änderung geprüft).
Topic _specTopic(Object? spec, String where) {
  if (spec is String) return Topic(id: newMmapId(), text: spec);
  if (spec is! Map) {
    throw McpToolError('$where: Erwartet Text oder Objekt {"text": …}, nicht ${_type(spec ?? 'null')}.');
  }
  final call = McpToolCall(_NoBackend.instance, Map<String, Object?>.from(spec));
  final t = Topic(id: newMmapId(), text: call.str('text', required: true)!);
  _applySpec(t, call, where);
  final kids = spec['children'];
  if (kids != null) {
    if (kids is! List) throw McpToolError('$where: „children" muss eine Liste sein.');
    for (final (i, k) in kids.indexed) {
      t.children.add(_specTopic(k, '$where › children[$i]'));
    }
  }
  return t;
}

void _applySpec(Topic t, McpToolCall s, String where) {
  final notes = s.str('notes');
  if (notes != null && notes.trim().isNotEmpty) t.notesXhtml = notesFromPlainText(notes.trim());
  final done = s.boolean('done');
  if (done != null) t.task.percentage = done ? 100 : 0;
  final progress = s.number('progress', min: 0, max: 100);
  if (progress != null) t.task.percentage = progress.round();
  final prio = s.number('priority', min: 1, max: 9);
  if (prio != null) t.task.priority = prio.round();
  for (final i in s.strings('icons') ?? const <String>[]) {
    final urn = iconUrn(i);
    if (!t.icons.contains(urn)) t.icons.add(urn);
  }
  t.tags = [...?s.strings('tags')];
  final link = s.str('link');
  if (link != null && link.trim().isNotEmpty) t.hyperlink = Hyperlink(url: link.trim());
}

Future<McpToolResult> _addTopic(McpToolCall c) async {
  final kind = c.str('kind') ?? 'subtopic';
  if (!const {'subtopic', 'callout', 'floating'}.contains(kind)) {
    throw McpToolError('„kind" = „$kind" gibt es nicht. Möglich: subtopic, callout, floating.');
  }
  final topics = <Topic>[];
  if (c.has('topics')) {
    final list = c.args['topics'];
    if (list is! List || list.isEmpty) {
      throw McpToolError('„topics" muss eine nicht leere Liste sein.');
    }
    for (final (i, s) in list.indexed) {
      topics.add(_specTopic(s, 'topics[$i]'));
    }
  }
  if (c.has('text')) {
    final t = Topic(id: newMmapId(), text: c.str('text')!);
    _applySpec(t, c, 'Zweig');
    final kids = c.args['children'];
    if (kids is List) {
      for (final (i, k) in kids.indexed) {
        t.children.add(_specTopic(k, 'children[$i]'));
      }
    }
    topics.insert(0, t);
  }
  if (topics.isEmpty) {
    throw McpToolError('Nichts zum Einfügen. Nächster Schritt: „text" (ein Zweig) '
        'oder „topics" (mehrere) angeben.');
  }
  final index = c.number('index', min: 0)?.toInt();
  final count = topics.fold<int>(0, (n, t) => n + 1 + t.descendants.length);
  final parentText = await c.edit(
      count == 1 ? 'Zweig hinzufügen' : '$count Zweige hinzufügen', (map, idx) {
    final parent = idx.find(c.str('parent'), what: 'Elternzweig');
    switch (kind) {
      case 'floating':
        var dy = 0.0;
        for (final t in topics) {
          t
            ..offsetX = 0
            ..offsetY = 80 + dy;
          dy += 15;
          map.floatingTopics.add(t);
        }
      case 'callout':
        if (idx.isRoot(parent)) {
          throw McpToolError('Am Hauptthema gibt es keine Anmerkungen. Nächster Schritt: '
              'einen Hauptzweig als „parent" wählen oder kind="floating".');
        }
        parent.callouts.addAll(topics);
      default:
        parent.collapsed = false;
        final at = (index ?? parent.children.length).clamp(0, parent.children.length);
        parent.children.insertAll(at, topics);
    }
    return parent.text;
  });
  final b = StringBuffer(kind == 'floating'
      ? 'Freie Zweige hinzugefügt:\n'
      : '$count ${count == 1 ? 'Zweig' : 'Zweige'} unter „$parentText" hinzugefügt:\n');
  void list(Topic t, String indent) {
    b.writeln('$indent- ${t.text} <!-- id:${t.id} -->');
    for (final k in t.children) {
      list(k, '$indent  ');
    }
  }

  for (final t in topics) {
    list(t, '');
  }
  b.write(_unsaved);
  return McpToolResult(b.toString(), structured: {
    'ids': [for (final t in topics) t.id],
  });
}

Future<McpToolResult> _updateTopic(McpToolCall c) async {
  final id = c.str('id', required: true)!;
  final text = c.str('text');
  final notes = c.str('notes');
  final append = c.str('append_notes');
  final link = c.str('link');
  final collapsed = c.boolean('collapsed');
  final props = c.args['properties'];
  if (props != null && props is! Map) throw McpToolError('„properties" muss ein Objekt sein.');
  if (text == null && notes == null && append == null && link == null &&
      collapsed == null && props == null) {
    throw McpToolError('Nichts zu ändern. Nächster Schritt: text, notes, append_notes, '
        'link, collapsed oder properties angeben.');
  }
  final name = await c.edit('Zweig ändern', (map, idx) {
    final t = idx.find(id);
    if (text != null) t.text = text;
    if (notes != null) t.notesXhtml = notes.trim().isEmpty ? null : notesFromPlainText(notes.trim());
    if (append != null && append.trim().isNotEmpty) {
      final old = t.notesXhtml == null ? '' : notesToPlainText(t.notesXhtml!).trim();
      t.notesXhtml = notesFromPlainText(old.isEmpty ? append.trim() : '$old\n${append.trim()}');
    }
    if (link != null) t.hyperlink = link.trim().isEmpty ? null : Hyperlink(url: link.trim());
    if (collapsed != null && t.children.isNotEmpty) t.collapsed = collapsed;
    if (props is Map) {
      for (final e in props.entries) {
        final key = '${e.key}';
        final i = t.properties.indexWhere((p) => p.name == key);
        if (e.value == null) {
          if (i >= 0) t.properties.removeAt(i);
        } else if (i >= 0) {
          t.properties[i].value = '${e.value}';
        } else {
          t.properties.add(CustomProperty(
            name: key,
            value: '${e.value}',
            type: e.value is num ? 'number' : e.value is bool ? 'boolean' : 'text',
          ));
        }
      }
    }
    return t.text;
  });
  return McpToolResult('Zweig „$name" ($id) geändert. $_unsaved');
}

Future<McpToolResult> _moveTopic(McpToolCall c) async {
  final ids = c.ids();
  final index = c.number('index', min: 0)?.toInt();
  final parentName = await c.edit('Zweig verschieben', (map, idx) {
    final np = idx.find(c.str('parent'), what: 'Neuer Elternzweig');
    final topics = [for (final id in ids) idx.find(id)];
    for (final t in topics) {
      if (idx.isRoot(t)) {
        throw McpToolError('Das Hauptthema lässt sich nicht verschieben.');
      }
      if (identical(t, np) || idx.isAncestor(t, np)) {
        throw McpToolError('„${t.text}" kann nicht unter sich selbst bzw. einen eigenen '
            'Unterzweig („${np.text}") verschoben werden. Nächster Schritt: anderen '
            'Elternzweig wählen.');
      }
    }
    var at = index ?? np.children.length;
    for (final t in topics) {
      if (identical(idx.parents[t], np) && np.children.indexOf(t) < at) at--;
      idx.detach(t);
      t
        ..offsetX = null
        ..offsetY = null
        ..offsetPinned = false;
      at = at.clamp(0, np.children.length);
      np.children.insert(at++, t);
      idx.parents[t] = np;
    }
    np.collapsed = false;
    return np.text;
  });
  return McpToolResult('${ids.length} Zweig(e) unter „$parentName" verschoben. $_unsaved');
}

Future<McpToolResult> _deleteTopic(McpToolCall c) async {
  final ids = c.ids();
  final keep = c.boolean('keep_children') ?? false;
  final names = await c.edit(ids.length == 1 ? 'Zweig löschen' : '${ids.length} Zweige löschen',
      (map, idx) {
    final topics = [for (final id in ids) idx.find(id)];
    if (topics.any(idx.isRoot)) {
      throw McpToolError('Das Hauptthema lässt sich nicht löschen. Nächster Schritt: '
          'update_topic(id: "root", text: …) ändert seinen Text.');
    }
    final removed = <String>{};
    for (final t in topics) {
      if (!idx.byId.containsKey(t.id) || removed.contains(t.id)) continue;
      final parent = idx.parents[t];
      if (keep) {
        final list = parent?.children ?? map.floatingTopics;
        final i = list.indexOf(t);
        if (i >= 0) {
          list
            ..removeAt(i)
            ..insertAll(i, t.children);
        } else {
          idx.detach(t);
        }
        removed.add(t.id);
      } else {
        idx.detach(t);
        removed
          ..add(t.id)
          ..addAll(t.descendants.map((d) => d.id));
      }
    }
    map.relationships.removeWhere((r) => removed.contains(r.fromId) || removed.contains(r.toId));
    map.boundaries.removeWhere((b) => removed.contains(b.topicId));
    return topics.map((t) => '„${t.text}"').join(', ');
  });
  return McpToolResult('Gelöscht: $names${keep ? ' (Unterzweige behalten)' : ''}. '
      'In der App mit Strg+Z rückgängig. $_unsaved');
}

Future<McpToolResult> _setTask(McpToolCall c) async {
  final ids = c.ids();
  // Alle Eingaben vor der Änderung prüfen.
  int? pct;
  var setPct = false;
  if (c.has('done')) {
    setPct = true;
    final d = c.boolean('done');
    pct = d == null ? null : (d ? 100 : 0);
  }
  if (c.has('progress')) {
    setPct = true;
    pct = c.number('progress', min: 0, max: 100)?.round();
  }
  final setPrio = c.has('priority');
  final prio = c.number('priority', min: 0, max: 9)?.round();
  DateTime? dateArg(String k) {
    final v = c.str(k);
    return v == null || v.trim().isEmpty ? null : parseToolDate(k, v);
  }

  final setStart = c.has('start'), setDue = c.has('due');
  final start = dateArg('start'), due = dateArg('due');
  final setDuration = c.has('duration_days');
  final days = c.number('duration_days', min: 0);
  final setRes = c.has('resources');
  final res = c.strings('resources');
  final milestone = c.boolean('milestone');
  if (!setPct && !setPrio && !setStart && !setDue && !setDuration && !setRes && milestone == null) {
    throw McpToolError('Nichts zu setzen. Nächster Schritt: done, progress, priority, '
        'start, due, duration_days, resources oder milestone angeben.');
  }
  await c.edit(ids.length == 1 ? 'Aufgabe setzen' : 'Aufgabe setzen (${ids.length} Zweige)',
      (map, idx) {
    final topics = [for (final id in ids) idx.find(id)];
    final cal = map.workCalendar;
    for (final t in topics) {
      final task = t.task;
      if (setPct) task.percentage = pct;
      if (setPrio) task.priority = (prio == null || prio == 0) ? null : prio;
      if (setStart) task.startDate = start;
      if (setDue) task.dueDate = due;
      if (milestone != null) task.milestone = milestone;
      if (setRes) task.resources = [...?res];
      if (setDuration) {
        if (days == null || days == 0) {
          task.durationMinutes = null;
        } else {
          task.durationMinutes = (days * cal.minutesPerDay).round();
          if (task.startDate != null && !setDue) {
            final s = task.startDate!;
            final end = addWorkdays(s, days.ceil() - 1, cal);
            task.dueDate = DateTime(end.year, end.month, end.day, s.hour, s.minute);
          }
        }
      }
      // Start, Fällig und Dauer passen zusammen (wie die Planung der App).
      if (task.startDate != null && task.dueDate != null) {
        if (task.dueDate!.isBefore(task.startDate!)) {
          throw McpToolError('„${t.text}": Fällig (${aiDate(task.dueDate!)}) liegt vor dem '
              'Start (${aiDate(task.startDate!)}). Nächster Schritt: Termine prüfen.');
        }
        task.durationMinutes = consistentDurationMinutes(task, cal);
      }
    }
  });
  return McpToolResult('Aufgabe an ${ids.length} Zweig(en) gesetzt. $_unsaved');
}

Future<McpToolResult> _setMarkers(McpToolCall c) async {
  final ids = c.ids();
  List<String>? urns(String k) => c.strings(k)?.map(iconUrn).toList();
  final icons = urns('icons'), addI = urns('add_icons'), remI = urns('remove_icons');
  final tags = c.strings('tags'), addT = c.strings('add_tags'), remT = c.strings('remove_tags');
  if ([icons, addI, remI, tags, addT, remT].every((l) => l == null)) {
    throw McpToolError('Nichts zu setzen. Nächster Schritt: icons/add_icons/remove_icons '
        'oder tags/add_tags/remove_tags angeben.');
  }
  await c.edit('Symbole/Tags setzen', (map, idx) {
    for (final t in [for (final id in ids) idx.find(id)]) {
      if (icons != null) t.icons = icons.toSet().toList();
      for (final u in addI ?? const <String>[]) {
        if (!t.icons.contains(u)) t.icons.add(u);
      }
      t.icons.removeWhere((u) => remI?.contains(u) ?? false);
      if (tags != null) t.tags = tags.toSet().toList();
      for (final g in addT ?? const <String>[]) {
        if (!t.tags.contains(g)) t.tags.add(g);
      }
      t.tags.removeWhere((g) => remT?.any((r) => r.toLowerCase() == g.toLowerCase()) ?? false);
    }
  });
  return McpToolResult('Symbole/Tags an ${ids.length} Zweig(en) gesetzt. $_unsaved');
}

Future<McpToolResult> _addRelationship(McpToolCall c) async {
  final depKey = c.str('dependency');
  final dep = dependencyFromKey(depKey);
  if (depKey != null && dep == null) {
    throw McpToolError('„dependency" = „$depKey" gibt es nicht. Möglich: finish_to_start, '
        'start_to_start, finish_to_finish, start_to_finish.');
  }
  final label = c.str('label') ?? '';
  final id = newMmapId();
  final names = await c.edit(dep == null ? 'Verbindung einfügen' : 'Abhängigkeit einfügen',
      (map, idx) {
    final a = idx.find(c.str('from', required: true), what: 'Start-Zweig');
    final b = idx.find(c.str('to', required: true), what: 'Ziel-Zweig');
    if (identical(a, b)) {
      throw McpToolError('Start und Ziel sind derselbe Zweig. Nächster Schritt: zwei '
          'verschiedene Zweige angeben.');
    }
    map.relationships.add(Relationship(
      id: id,
      fromId: a.id,
      toId: b.id,
      label: dep == null ? label : '',
      dependency: dep,
    ));
    return '„${a.text}" → „${b.text}"';
  });
  return McpToolResult('Verbindung $names eingefügt (ID $id). $_unsaved');
}

Future<McpToolResult> _saveMap(McpToolCall c) async {
  final info = c.mapInfo;
  final path = await c.backend.save(info.id, path: c.str('path'));
  c.onChange?.call('gespeichert', info.title);
  return McpToolResult('Gespeichert: $path');
}

Future<McpToolResult> _exportMap(McpToolCall c) async {
  final info = c.mapInfo;
  final path = c.str('path', required: true)!;
  var format = c.str('format');
  if (format == null) {
    final dot = path.lastIndexOf('.');
    final ext = dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
    format = c.backend.exportFormats.containsKey(ext) ? ext : null;
    if (format == null) {
      throw McpToolError('Format unklar (Endung „$ext"). Nächster Schritt: „format" angeben: '
          '${c.backend.exportFormats.keys.join(', ')}.');
    }
  }
  if (!c.backend.exportFormats.containsKey(format)) {
    throw McpToolError('Format „$format" gibt es hier nicht. Möglich: '
        '${c.backend.exportFormats.keys.join(', ')}.');
  }
  final out = await c.backend.export(info.id, format, path, overwrite: c.boolean('overwrite') ?? false);
  return McpToolResult('Exportiert ($format): $out');
}

/// Backend-Platzhalter für die Prüfung verschachtelter Eingaben.
class _NoBackend implements MapBackend {
  static final instance = _NoBackend();
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Kein Backend für verschachtelte Eingaben.');
}
