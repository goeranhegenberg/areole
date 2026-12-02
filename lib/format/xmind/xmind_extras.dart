// Unsichtbare Areole-Zusatzdaten in XMind-Dateien.
//
// XMind trägt an Topics und Blättern eine Liste `extensions` mit Einträgen
// `{provider, content, resourceRefs}`. Unbekannte Anbieter lässt XMind beim
// eigenen Speichern stehen (geprüft mit XMind 27.01, auch Ressourcen, die nur
// über `resourceRefs` verwiesen sind). Areole legt dort unter dem Anbieter
// `com.intsode.areole` ab, was XMind nicht selbst darstellen kann – Termine,
// Eigenschaften, Formeln, Zeichenformate, weitere Anhänge, Callout-Unterzweige
// usw.:
//
//   {"provider": "com.intsode.areole",
//    "content": {"version": 1,
//                "values": {"task.due": "2027-05-01T17:00:00", "properties": [...]},
//                "absent": ["icons"],
//                "base":   {"icons": ["FlagRed"]}},
//    "resourceRefs": ["xap:resources/<datei>"]}
//
// `values` sind die Areole-Werte (Schlüssel wie in `.areole`, zusammengesetzte
// wie `task.due` einzeln), `absent` Felder, die in Areole fehlen, XMind aber
// zeigt, `base` die Werte, die XMind beim Schreiben nativ zeigte (fehlt =
// leer; XMind entfernt `null` beim Speichern). Beim Lesen gilt ein
// Wert nur, solange XMind dort noch `base` zeigt – wer das Feld in XMind
// geändert hat, behält seine Änderung. Reines Dart.

import '../../model/mind_map.dart';
import '../areole/areole_json.dart';
import 'xmind_json.dart';


/// Unterschiede zwischen Areole-Feldern [areole] und den nativ
/// zurückgelesenen [native]; null = keine.
Map<String, Object?>? deltaOf(
    Map<String, Object?> areole, Map<String, Object?> native) {
  final values = <String, Object?>{}, base = <String, Object?>{};
  final absent = <String>[];
  final keys = {...areole.keys, ...native.keys}.toList()..sort();
  for (final k in keys) {
    if (jsonSame(areole[k], native[k])) continue;
    if (areole[k] == null) {
      absent.add(k);
    } else {
      values[k] = areole[k];
    }
    if (native[k] != null) base[k] = native[k];
  }
  if (values.isEmpty && absent.isEmpty) return null;
  // XMind entfernt beim Speichern `null`-Werte – deshalb steht „fehlt in
  // Areole" als eigene Liste da, und ein fehlender `base`-Wert heißt
  // „XMind zeigte nichts".
  return {
    if (values.isNotEmpty) 'values': values,
    if (absent.isNotEmpty) 'absent': absent,
    if (base.isNotEmpty) 'base': base,
  };
}

/// Wendet [delta] auf die nativ gelesenen Felder [native] an (nur Felder,
/// die XMind seit dem Schreiben nicht geändert hat).
Map<String, Object?> applyDelta(
    Map<String, Object?> native, Map<String, Object?>? delta) {
  final values = {
    ...?jObj(delta?['values']),
    for (final k in (delta?['absent'] is List ? delta!['absent'] as List : const []))
      '$k': null,
  };
  final base = jObj(delta?['base']) ?? const {};
  if (values.isEmpty) return native;
  final out = Map<String, Object?>.of(native);
  for (final e in values.entries) {
    if (!jsonSame(native[e.key], base[e.key])) continue;
    if (e.value == null) {
      out.remove(e.key);
    } else {
      out[e.key] = e.value;
    }
  }
  return out;
}

/// Eintrag des Areole-Anbieters in `extensions` von [j], null = keiner.
Map<String, Object?>? areoleExtensionOf(Map<String, Object?>? j) {
  for (final e in jObjs(j?['extensions'])) {
    if (e['provider'] != areoleExtensionProvider) continue;
    final c = jObj(e['content']);
    final v = jNum(c?['version']);
    // Neuere Hauptversion: nicht verstehen, aber erhalten.
    if (c == null || (v != null && v.floor() > areoleExtensionVersion)) return null;
    return c;
  }
  return null;
}

/// Setzt (oder entfernt bei [content] == null) den Areole-Eintrag in
/// `extensions` von [out]; ein inhaltlich gleicher Eintrag aus der Quelle
/// bleibt unverändert stehen.
void putAreoleExtension(Map<String, Object?> out, Map<String, Object?>? content,
    {List<String> resourceRefs = const []}) {
  final list = [for (final e in jObjs(out['extensions'])) e];
  final i = list.indexWhere((e) => e['provider'] == areoleExtensionProvider);
  if (content == null) {
    if (i < 0) return;
    list.removeAt(i);
  } else {
    final entry = <String, Object?>{
      'provider': areoleExtensionProvider,
      'content': {'version': areoleExtensionVersion, ...content},
      if (resourceRefs.isNotEmpty) 'resourceRefs': resourceRefs,
    };
    if (i >= 0 && jsonSame(list[i], entry)) return;
    if (i >= 0) {
      list[i] = entry;
    } else {
      list.add(entry);
    }
  }
  if (list.isEmpty) {
    out.remove('extensions');
  } else {
    out['extensions'] = list;
  }
}

// ---------------------------------------------------------------- Zweige

/// Felder eines Zweigs wie in `.areole` (ohne ID, ohne Unterzweige und
/// Anmerkungen; mit [withChildren] samt Unterzweigen – für Anmerkungen, deren
/// Unterzweige XMind nicht kennt). [boundaries] = Umrandungen am Zweig.
Map<String, Object?> topicFields(Topic t,
    {bool withChildren = false, List<Boundary> boundaries = const []}) {
  final kids = t.children, calls = t.callouts;
  if (!withChildren) t.children = [];
  t.callouts = [];
  final Map<String, Object?> m;
  try {
    m = topicToJson(t)..remove('id');
  } finally {
    t
      ..children = kids
      ..callouts = calls;
  }
  // Zusammengesetzte Werte einzeln vergleichen: ändert jemand in XMind die
  // Priorität, bleiben die Termine aus den Zusatzdaten trotzdem gültig.
  for (final k in _flat) {
    final v = m.remove(k);
    if (v is Map) {
      for (final e in v.entries) {
        m['$k.${e.key}'] = e.value;
      }
    }
  }
  if (boundaries.isNotEmpty) {
    m['@boundaries'] = [
      for (final b in boundaries) boundaryToJson(b)..remove('topic'),
    ];
  }
  return m;
}

const _flat = ['task', 'image', 'offset', 'font'];

/// Zweig aus Feldern ([topicFields]) – ID bleibt [id]; Umrandungen in
/// [boundaries].
Topic topicFromFields(String id, Map<String, Object?> fields,
    List<Boundary> boundaries) {
  final json = <String, Object?>{'id': id};
  for (final e in fields.entries) {
    final dot = e.key.indexOf('.');
    if (dot > 0 && _flat.contains(e.key.substring(0, dot))) {
      ((json[e.key.substring(0, dot)] ??= <String, Object?>{}) as Map)[
          e.key.substring(dot + 1)] = e.value;
    } else if (e.key != 'id') {
      json[e.key] = e.value;
    }
  }
  final t = topicFromJson(json, <String>{});
  for (final b in jObjs(fields['@boundaries'])) {
    boundaries.add(boundaryFromJson({...b, 'topic': id}));
  }
  return t;
}

/// Medien, auf die Felder [fields] verweisen (Bilder und Anhänge, auch in
/// mitgeschriebenen Unterzweigen).
Set<String> mediaInFields(Object? fields) {
  final out = <String>{};
  void walk(Object? v) {
    if (v is Map) {
      final media = v['media'];
      if (media is String) out.add(media);
      v.values.forEach(walk);
    } else if (v is List) {
      v.forEach(walk);
    }
  }

  walk(fields);
  return out;
}

// ---------------------------------------------------------------- Map

/// Map-weite Felder wie in `.areole` (ohne Zweige, Verbindungen,
/// Umrandungen; ohne Änderungsdatum).
Map<String, Object?> mapFields(MindMap map) {
  final m = <String, Object?>{};
  final md = metadataToJson(map.metadata)..remove('modified');
  if (md.isNotEmpty) m['metadata'] = md;
  if (map.backgroundColor != null) {
    m['background'] = colorToJson(map.backgroundColor!);
  }
  if (map.designId != null) m['design'] = map.designId;
  if (map.style != null) m['style'] = mapStyleToJson(map.style!);
  if (map.markerList != null) m['markers'] = markerListToJson(map.markerList!);
  final tags = map.tagColors.keys.toList()..sort();
  if (tags.isNotEmpty) {
    m['tagColors'] = {for (final k in tags) k: colorToJson(map.tagColors[k]!)};
  }
  if (map.taskHighlights) m['taskHighlights'] = true;
  final hc = taskHighlightColorsToJson(map.taskHighlightColors);
  if (hc != null) m['taskHighlightColors'] = hc;
  if (map.calendar != null) m['calendar'] = calendarToJson(map.calendar!);
  final views = viewsToJson(map.views);
  if (views.isNotEmpty) m['views'] = views;
  return m;
}

/// Übernimmt map-weite Felder [fields] in [map].
void applyMapFields(MindMap map, Map<String, Object?> fields) {
  final tmp = mapFromJson({...fields, 'root': {'id': 'r', 'text': ''}});
  final modified = map.metadata.modified;
  map
    ..metadata = (tmp.metadata..modified = modified)
    ..backgroundColor = tmp.backgroundColor
    ..designId = tmp.designId
    ..style = tmp.style
    ..markerList = tmp.markerList
    ..tagColors = tmp.tagColors
    ..taskHighlights = tmp.taskHighlights
    ..taskHighlightColors = tmp.taskHighlightColors
    ..calendar = tmp.calendar
    ..views = tmp.views;
}

// ---------------------------------------------------------------- Verbindungen

Map<String, Object?> relationshipFields(Relationship r) =>
    relationshipToJson(r)..remove('id');

Relationship relationshipFromFields(String id, Map<String, Object?> fields) =>
    relationshipFromJson({...fields, 'id': id});
