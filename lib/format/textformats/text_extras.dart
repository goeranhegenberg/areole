// Areole-Zusatzdaten in Text-Formaten (Mermaid `%% areole: {…}`, PlantUML
// `' areole: {…}`). Reines Dart.
//
// Mermaid und PlantUML tragen nur Text, Baum, Form und teils Farbe und Symbol.
// Alles Weitere (Notiz, Link, Aufgabe, Tags, Eigenschaften, Anmerkungen,
// Verbindungen, Umrandungen …) schreibt Areole als einzeiliges JSON in einen
// Kommentar direkt unter den Zweig bzw. an den Dateianfang. Die
// Originalprogramme ignorieren Kommentare, Areole liest sie beim Öffnen
// zurück. JSON-Schlüssel = die von `.areole` (`areole_json.dart`).
//
// Regeln:
// - Was die Datei sichtbar trägt (Text, Baum, Form, Symbol …), steht nicht
//   doppelt im Kommentar. Beim Lesen gewinnt immer das Sichtbare: Stimmt der
//   sichtbare Teil nicht mehr zum Kommentar (in einem anderen Programm
//   geändert), werden die Kommentarwerte dieser Gruppe verworfen.
// - IDs stehen nur drin, wenn etwas auf den Zweig verweist (Verbindung,
//   Umrandung, Link auf den Zweig).
// - Bilder und Anhänge (Mediendaten) gehen verloren.

import 'dart:convert';

import '../../model/mind_map.dart';
import '../areole/areole_json.dart';
import '../codec/map_format.dart';

/// Kennung im Kommentar eines Zweigs (`%% areole: {…}`).
const topicExtrasTag = 'areole:';

/// Kennung im Kommentar der Map (`%% areole-map: {…}`).
const mapExtrasTag = 'areole-map:';

/// Version der Zusatzdaten (Schlüssel `v` im Map-Kommentar).
const extrasVersion = 1;

/// Schlüsselgruppen, die ein Format teils sichtbar trägt. Beim Lesen werden
/// sie nur übernommen, wenn das Sichtbare dazu passt.
enum ExtrasGroup {
  shape({'shape'}),
  icons({'icons'}),
  font({'font', 'textRanges'}),
  fill({'fill'}),
  link({'link'}),
  offset({'offset'});

  const ExtrasGroup(this.keys);
  final Set<String> keys;
}

/// Zusatzdaten eines Zweigs: alle Felder von [topicToJson] ohne Text,
/// Unterzweige, Medien und ohne die Schlüssel in [visible] (trägt das Format
/// selbst). null = nichts zu ergänzen.
Map<String, Object?>? topicExtras(
  Topic t, {
  Set<String> visible = const {},
  bool keepId = false,
  bool floating = false,
}) {
  final m = _withoutMedia(topicToJson(t))
    ..remove('children')
    ..remove('text');
  if (!keepId) m.remove('id');
  for (final k in visible) {
    m.remove(k);
  }
  // Zeichenformate gelten für genau diesen Text (Prüfung beim Lesen).
  if (m.containsKey('textRanges')) m['text'] = t.text;
  if (floating) m['floating'] = true;
  return m.isEmpty ? null : m;
}

Map<String, Object?> _withoutMedia(Map<String, Object?> m) {
  m.remove('attachments');
  m.remove('image');
  final callouts = m['callouts'];
  if (callouts is List) {
    m['callouts'] = [
      for (final c in callouts)
        if (c is Map<String, Object?>) _withoutMedia(c),
    ];
  }
  final children = m['children'];
  if (children is List) {
    m['children'] = [
      for (final c in children)
        if (c is Map<String, Object?>) _withoutMedia(c),
    ];
  }
  return m;
}

/// Zusatzdaten der Map (Verbindungen, Umrandungen, Dokumenteigenschaften,
/// Design, Markierungsliste). [visibleTitle]: das Format trägt den Titel
/// selbst. null = nichts zu ergänzen.
Map<String, Object?>? mapExtras(MindMap map, {bool visibleTitle = false}) {
  final m = mapToJson(map)
    ..remove('root')
    ..remove('floating');
  final meta = m['metadata'];
  if (visibleTitle && meta is Map<String, Object?>) {
    meta.remove('title');
    if (meta.isEmpty) m.remove('metadata');
  }
  if (m.isEmpty) return null;
  return {'v': extrasVersion, ...m};
}

/// IDs, auf die etwas verweist (Verbindungen, Umrandungen, Links in die Map).
Set<String> referencedIds(MindMap map) {
  final ids = <String>{
    for (final r in map.relationships) ...[r.fromId, r.toId],
    for (final b in map.boundaries) b.topicId,
  };
  final urls = [
    for (final t in map.allTopicsDeep)
      if (t.hyperlink?.url case final u? when !u.contains('://')) u,
  ];
  if (urls.isNotEmpty) {
    for (final t in map.allTopicsDeep) {
      if (urls.any((u) => u.contains(t.id))) ids.add(t.id);
    }
  }
  return ids;
}

// ---------------------------------------------------------------- Text

/// Einzeiliges JSON mit sortierten Schlüsseln; Prozentzeichen als
/// Unicode-Escape, damit kein Programm darin eine Direktive (`%%{`) oder Variable sieht.
String encodeExtras(Map<String, Object?> m) =>
    jsonEncode(_sorted(m)).replaceAll('%', r'\u0025');

Object? _sorted(Object? v) {
  if (v is Map) {
    final keys = [for (final k in v.keys) '$k']..sort();
    return {for (final k in keys) k: _sorted(v[k])};
  }
  if (v is List) return [for (final e in v) _sorted(e)];
  return v;
}

/// Liest den JSON-Teil hinter der Kennung (null = kaputt oder kein Objekt).
Map<String, Object?>? decodeExtras(String json) {
  try {
    final v = jsonDecode(json.trim());
    return v is Map<String, Object?> ? v : null;
  } on FormatException {
    return null;
  }
}

/// Liest eine Kommentarzeile ohne Kommentarzeichen: `areole: {…}` bzw.
/// `areole-map: {…}`. Ergebnis (istMap, Daten) oder null.
(bool, Map<String, Object?>)? parseExtrasComment(String body) {
  final s = body.trim();
  final isMap = s.startsWith(mapExtrasTag);
  if (!isMap && !s.startsWith(topicExtrasTag)) return null;
  final data = decodeExtras(
      s.substring(isMap ? mapExtrasTag.length : topicExtrasTag.length));
  return data == null ? null : (isMap, data);
}

// ---------------------------------------------------------------- Lesen

/// Übernimmt Zusatzdaten [json] in den sichtbar gelesenen Zweig [t].
///
/// [signature] beschreibt je Gruppe, was das Format sichtbar zeigt; eine
/// Gruppe aus dem Kommentar wird nur übernommen, wenn sie dasselbe Sichtbare
/// ergäbe wie die Datei (sonst wurde die Datei woanders geändert).
/// [ids] = schon vergebene IDs (doppelte werden nicht übernommen).
void applyTopicExtras(
  Topic t,
  Map<String, Object?> json,
  Set<String> ids, {
  required String Function(Topic t, ExtrasGroup group) signature,
}) {
  final full = <String, Object?>{...json, 'text': t.text}
    ..remove('children')
    ..remove('id');
  final from = topicFromJson(full, <String>{});
  _clearSources(from);
  bool has(String k) => json.containsKey(k);
  bool group(ExtrasGroup g) =>
      g.keys.any(has) && signature(from, g) == signature(t, g);

  final id = json['id'];
  if (id is String && id.isNotEmpty && !ids.contains(id)) {
    ids.remove(t.id);
    t.id = id;
    ids.add(id);
  }
  if (has('textMissing')) t.textMissing = from.textMissing;
  if (group(ExtrasGroup.font) &&
      (!has('textRanges') || json['text'] == t.text)) {
    t
      ..font = from.font
      ..fontRanges = from.fontRanges;
  }
  if (has('notes')) t.notesXhtml = from.notesXhtml;
  if (group(ExtrasGroup.link)) t.hyperlink = from.hyperlink;
  if (group(ExtrasGroup.icons)) t.icons = from.icons;
  if (has('tags')) t.tags = from.tags;
  if (has('task')) t.task = from.task;
  if (has('properties')) t.properties = from.properties;
  if (has('formulas')) t.formulas = from.formulas;
  if (group(ExtrasGroup.fill)) t.fillColor = from.fillColor;
  if (has('line')) t.lineColor = from.lineColor;
  if (group(ExtrasGroup.shape)) t.shape = from.shape;
  if (has('layout')) t.layout = from.layout;
  if (has('collapsed')) t.collapsed = from.collapsed;
  if (has('hidden')) t.hidden = from.hidden;
  if (has('faded')) t.faded = from.faded;
  if (group(ExtrasGroup.offset)) {
    t
      ..offsetX = from.offsetX
      ..offsetY = from.offsetY
      ..offsetPinned = from.offsetPinned;
  }
  if (has('numbering')) t.numbering = from.numbering;
  if (has('branchLine')) t.branchLine = from.branchLine;
  if (has('width')) t.width = from.width;
  if (has('childSpacing')) t.childSpacing = from.childSpacing;
  if (has('siblingSpacing')) t.siblingSpacing = from.siblingSpacing;
  if (has('callouts')) {
    t.callouts = from.callouts;
    for (final c in t.callouts) {
      _registerIds(c, ids);
    }
  }
}

void _registerIds(Topic t, Set<String> ids) {
  ids.add(t.id);
  for (final c in [...t.callouts, ...t.children]) {
    _registerIds(c, ids);
  }
}

void _clearSources(Topic t) {
  t.source = null;
  for (final c in [...t.callouts, ...t.children]) {
    _clearSources(c);
  }
}

/// Ist der Zweig laut Zusatzdaten ein freier Zweig?
bool extrasFloating(Map<String, Object?>? json) => json?['floating'] == true;

/// Übernimmt Map-Zusatzdaten (Verbindungen, Umrandungen …) in [map].
/// Verweise auf unbekannte Zweige fallen weg.
void applyMapExtras(MindMap map, Map<String, Object?> json) {
  final from = mapFromJson({...json}..remove('root')..remove('floating'));
  final ids = {for (final t in map.allTopicsDeep) t.id};
  map
    ..relationships = [
      for (final r in from.relationships)
        if (ids.contains(r.fromId) && ids.contains(r.toId)) r..source = null,
    ]
    ..boundaries = [
      for (final b in from.boundaries)
        if (ids.contains(b.topicId)) b..source = null,
    ]
    ..backgroundColor = from.backgroundColor
    ..designId = from.designId
    ..style = from.style
    ..markerList = from.markerList
    ..tagColors = from.tagColors
    ..taskHighlights = from.taskHighlights
    ..taskHighlightColors = from.taskHighlightColors;
  if (json.containsKey('metadata')) {
    final title = map.metadata.title;
    map.metadata = from.metadata..title ??= title;
  }
}

// ---------------------------------------------------------------- Übernehmen

/// Wie [adoptByIds], aber über die Lage im Baum: Text-Formate vergeben beim
/// Lesen neue IDs für Zweige ohne Kommentar-ID.
void adoptByPosition(MindMap target, MindMap written) {
  final w = {for (final e in topicPaths(written).entries) e.value: e.key};
  for (final e in topicPaths(target).entries) {
    final src = w[e.value];
    if (src != null) e.key.source = src.source;
  }
  target.source = written.source;
}
