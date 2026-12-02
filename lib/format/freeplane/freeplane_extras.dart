// Areole-Zusatzdaten in .mm-Dateien – unsichtbar für FreeMind/Freeplane.
//
// Freeplane-Attribute (`<attribute>`) sieht der Nutzer am Knoten, deshalb
// legt Areole seine Extras NICHT dort ab, sondern als eigenes XML-Attribut
// `AREOLE` am `node` bzw. `map`-Element. Freeplane 1.13 lässt unbekannte
// Attribute beim Laden stehen und schreibt sie beim Speichern wieder (geprüft
// mit Freeplane 1.13.4); FreeMind 1.0.1 ignoriert sie (und lässt sie beim
// Speichern weg). Unbekannte Kind-Elemente dagegen bringen FreeMind zum
// Absturz („XMLElement cannot be cast to NodeAdapter") – deshalb Attribute.
//
// Inhalt: kompaktes JSON `{"<feld>": [<Areole-Wert>, "<Prüfsumme>"], …}`.
// Ein Feld steht nur drin, wenn Freeplane es nicht (genau) selbst trägt. Die
// Prüfsumme ist die des nativen Werts beim Schreiben: Hat jemand den Knoten
// in Freeplane geändert (anderer nativer Wert), gilt Freeplanes Stand und
// der Areole-Wert wird verworfen. Die Werte nutzen die Schreibweise von
// `.areole` (`docs/format/areole_format.md`).

import 'dart:convert';

import '../../model/mind_map.dart';
import '../areole/areole_json.dart';
import '../codec/icon_mapping.dart';
import '../notes_xhtml.dart';
import '../codec/map_features.dart' show noteHasFormatting;
import 'freeplane_native.dart';

/// Name des XML-Attributs mit den Areole-Zusatzdaten.
const extrasAttribute = 'AREOLE';

/// Kennzeichen „Areole-Anmerkung" (Callout) an einem Unterknoten.
const calloutKey = 'callout';

/// FNV-1a (32 Bit) als Hex – kurze Prüfsumme eines nativen Werts.
String checksum(String s) {
  var h = 0x811c9dc5;
  for (final b in utf8.encode(s)) {
    h ^= b;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// Ein Feld eines Zweigs: Wert lesen/setzen (JSON wie `.areole`).
class FpField {
  const FpField(this.key, this.get, this.set, {this.same, this.sig});
  final String key;

  /// Wert von [item] (null = nicht gesetzt). [ids] übersetzt Areole-IDs in
  /// Freeplane-IDs (Links, Verbindungen).
  final Object? Function(FpItem item, String Function(String id) ids) get;
  final void Function(FpItem item, Object? value) set;

  /// Vergleichswert für „trägt Freeplane genau" (Standard: [get]).
  final Object? Function(FpItem item, String Function(String id) ids)? same;

  /// Wert für die Prüfsumme (Standard: [get]). Gröber, wo Freeplane beim
  /// Speichern selbst normalisiert (Verbindungen: Standardpfeile,
  /// umgerechnete Kontrollpunkte).
  final Object? Function(FpItem item)? sig;
}

String _id(String id) => id;

Object? _j(Object? v) => v is Map && v.isEmpty ? null : v;

List<Object?> _list(Object? v) => v is List ? v : const [];

/// Alle Felder eines Zweigs, die Areole hält.
final List<FpField> topicFields = [
  FpField('text', (i, _) => [i.topic.text, if (i.topic.textMissing) true], (i, v) {
    final l = _list(v);
    i.topic
      ..text = l.isNotEmpty && l[0] is String ? l[0] as String : i.topic.text
      ..textMissing = l.length > 1 && l[1] == true;
  }),
  FpField('font', (i, _) => fontToJson(i.topic.font),
      (i, v) => i.topic.font = fontFromJson(v)),
  FpField(
      'ranges',
      (i, _) => [
            for (final r in i.topic.fontRanges)
              [r.from, r.to, fontToJson(r.font)],
          ],
      (i, v) => i.topic.fontRanges = [
            for (final r in _list(v))
              if (r is List && r.length == 3 && r[0] is int && r[1] is int)
                FontRange(from: r[0] as int, to: r[1] as int, font: fontFromJson(r[2])),
          ]),
  FpField('notes', (i, _) => i.topic.notesXhtml,
      (i, v) => i.topic.notesXhtml = v is String ? v : null,
      same: (i, _) {
        final n = i.topic.notesXhtml;
        return n == null ? null : [notesToPlainText(n), noteHasFormatting(n)];
      }),
  FpField('link', (i, ids) {
    final l = i.topic.hyperlink;
    if (l == null) return null;
    final target = topicIdOfLink(l.url);
    return [target == null ? l.url : topicLinkUrl(ids(target)), l.absolute];
  }, (i, v) {
    final l = _list(v);
    i.topic.hyperlink = l.length == 2 && l[0] is String
        ? Hyperlink(url: l[0] as String, absolute: l[1] != false)
        : null;
  }),
  FpField('icons', (i, _) => [for (final u in i.topic.icons) areoleIconName(u)],
      (i, v) => i.topic.icons = [
            for (final n in _list(v))
              if (n is String) areoleIconUrn(n),
          ]),
  FpField('tags', (i, _) => i.topic.tags,
      (i, v) => i.topic.tags = [for (final s in _list(v)) if (s is String) s]),
  FpField('task', (i, _) => _j(taskToJson(i.topic.task)),
      (i, v) => i.topic.task = taskFromJson(v)),
  FpField(
      'properties',
      (i, _) => [
            for (final p in i.topic.properties) [p.name, p.value, p.type],
          ],
      (i, v) => i.topic.properties = [
            for (final p in _list(v))
              if (p is List && p.length == 3)
                CustomProperty(name: '${p[0]}', value: '${p[1]}', type: '${p[2]}'),
          ]),
  FpField('formulas', (i, _) => i.topic.formulas,
      (i, v) => i.topic.formulas = [for (final s in _list(v)) if (s is String) s]),
  FpField('colors', (i, _) {
    final t = i.topic;
    if (t.fillColor == null && t.lineColor == null) return null;
    return [
      t.fillColor == null ? null : colorToJson(t.fillColor!),
      t.lineColor == null ? null : colorToJson(t.lineColor!),
    ];
  }, (i, v) {
    final l = _list(v);
    i.topic
      ..fillColor = l.isEmpty ? null : colorFromJson(l[0])
      ..lineColor = l.length < 2 ? null : colorFromJson(l[1]);
  }),
  FpField('shape', (i, _) => i.topic.shape == TopicShape.inherit ? null : i.topic.shape.name,
      (i, v) => i.topic.shape = _enum(TopicShape.values, v) ?? TopicShape.inherit),
  FpField('layout', (i, _) => i.topic.layout == TopicLayout.inherit ? null : i.topic.layout.name,
      (i, v) => i.topic.layout = _enum(TopicLayout.values, v) ?? TopicLayout.inherit),
  FpField('collapsed', (i, _) => i.topic.collapsed ? true : null,
      (i, v) => i.topic.collapsed = v == true),
  FpField('filter', (i, _) {
    final t = i.topic;
    return t.hidden || t.faded ? [t.hidden, t.faded] : null;
  }, (i, v) {
    final l = _list(v);
    i.topic
      ..hidden = l.isNotEmpty && l[0] == true
      ..faded = l.length > 1 && l[1] == true;
  }),
  FpField('offset', (i, _) {
    final t = i.topic;
    if (t.offsetX == null && t.offsetY == null && !t.offsetPinned) return null;
    return [numToJson(t.offsetX), numToJson(t.offsetY), t.offsetPinned];
  }, (i, v) {
    final l = _list(v);
    i.topic
      ..offsetX = l.isEmpty ? null : _d(l[0])
      ..offsetY = l.length < 2 ? null : _d(l[1])
      ..offsetPinned = l.length > 2 && l[2] == true;
  }),
  FpField('numbering', (i, _) {
    final n = i.topic.numbering;
    if (n == null) return null;
    return [n.depth, n.styles, n.separators, n.levelTexts, n.repeat];
  }, (i, v) {
    final l = _list(v);
    i.topic.numbering = l.length == 5
        ? TopicNumbering(
            depth: l[0] is int ? l[0] as int : 1,
            styles: _strings(l[1]),
            separators: _strings(l[2]),
            levelTexts: _strings(l[3]),
            repeat: l[4] is int ? l[4] as int : 3,
          )
        : null;
  }),
  FpField('branch', (i, _) {
    final t = i.topic;
    if (t.branchLine == null && t.width == null && t.childSpacing == null && t.siblingSpacing == null) {
      return null;
    }
    return [t.branchLine?.name, numToJson(t.width), numToJson(t.childSpacing), numToJson(t.siblingSpacing)];
  }, (i, v) {
    final l = _list(v);
    i.topic
      ..branchLine = l.isEmpty ? null : _enum(BranchLineStyle.values, l[0])
      ..width = l.length < 2 ? null : _d(l[1])
      ..childSpacing = l.length < 3 ? null : _d(l[2])
      ..siblingSpacing = l.length < 4 ? null : _d(l[3]);
  }),
  // Bildmaße und -lage (die Bilddaten selbst liegen als Nachbardatei).
  FpField('image', (i, _) {
    final t = i.topic, img = t.image;
    if (img?.width == null && img?.height == null && t.imagePosition == null) {
      return null;
    }
    return [numToJson(img?.width), numToJson(img?.height), t.imagePosition?.name];
  }, (i, v) {
    final l = _list(v);
    final img = i.topic.image;
    if (img != null && l.length == 3) {
      img
        ..width = _d(l[0])
        ..height = _d(l[1]);
    }
    if (l.length == 3) i.topic.imagePosition = _enum(ImagePosition.values, l[2]);
  }),
  FpField('relationships', (i, ids) => [
        for (final r in i.rels) _relJson(r, ids),
      ], sig: (i) => [
        for (final r in i.rels)
          [
            r.toId, r.label, r.color, r.dash?.name, r.lineShape?.name,
            (r.startArrow ?? ArrowHead.none).name, (r.endArrow ?? ArrowHead.arrow).name,
            r.lineWidth?.round(),
          ],
      ], (i, v) {
    final from = i.topic.id;
    final old = List.of(i.rels);
    i.rels
      ..clear()
      ..addAll([
        for (final (n, m) in _list(v).indexed)
          if (m is Map)
            relationshipFromJson({
              ...m.cast<String, Object?>(),
              'from': from,
              'id': '$from~$n',
            })
              ..source = n < old.length ? old[n].source : null,
      ]);
  }),
  FpField('boundaries', (i, _) => [
        for (final b in i.bounds) (boundaryToJson(b)..remove('topic')),
      ], (i, v) {
    final id = i.topic.id;
    final old = List.of(i.bounds);
    i.bounds
      ..clear()
      ..addAll([
        for (final (n, m) in _list(v).indexed)
          if (m is Map)
            boundaryFromJson({...m.cast<String, Object?>(), 'topic': id})
              ..source = n < old.length ? old[n].source : null,
      ]);
  }),
];

Map<String, Object?> _relJson(Relationship r, String Function(String id) ids) {
  final m = relationshipToJson(r)
    ..remove('id')
    ..remove('from');
  m['to'] = ids(r.toId);
  return m;
}

double? _d(Object? v) => v is num ? v.toDouble() : null;

List<String> _strings(Object? v) => [for (final s in _list(v)) if (s is String) s];

T? _enum<T extends Enum>(List<T> values, Object? v) {
  for (final e in values) {
    if (e.name == v) return e;
  }
  return null;
}

String _enc(Object? v) => jsonEncode(v);

Object? _sig(FpField f, FpItem native) => f.sig?.call(native) ?? f.get(native, _id);

/// Zusatzdaten eines Zweigs: was [model] hat, [native] aber nicht genau.
Map<String, Object?> topicExtras(FpItem model, FpItem native,
    String Function(String id) ids) {
  final out = <String, Object?>{};
  for (final f in topicFields) {
    final same = f.same ?? f.get;
    if (_enc(same(model, ids)) == _enc(same(native, _id))) continue;
    out[f.key] = [f.get(model, ids), checksum(_enc(_sig(f, native)))];
  }
  return out;
}

/// Wendet gelesene Zusatzdaten auf [item] an (nur Felder, deren nativer
/// Wert seit dem Schreiben gleich geblieben ist).
void applyTopicExtras(FpItem item, Map<String, Object?> extras) {
  for (final f in topicFields) {
    final e = extras[f.key];
    if (e is! List || e.length != 2) continue;
    if (e[1] != checksum(_enc(_sig(f, item)))) continue;
    f.set(item, e[0]);
  }
}

/// JSON aus dem Attribut (leer bei Fehlern).
Map<String, Object?> decodeExtras(String? raw) {
  if (raw == null || raw.isEmpty) return const {};
  try {
    final v = jsonDecode(raw);
    return v is Map ? v.cast<String, Object?>() : const {};
  } on FormatException {
    return const {};
  }
}

String encodeExtras(Map<String, Object?> extras) => jsonEncode(extras);

// ---------------------------------------------------------------- Map

/// Felder der ganzen Map (am `map`-Element).
class FpMapField {
  const FpMapField(this.key, this.get, this.set);
  final String key;
  final Object? Function(MindMap map) get;
  final void Function(MindMap map, Object? value) set;
}

final List<FpMapField> mapFields = [
  FpMapField('metadata', (m) {
    final j = metadataToJson(m.metadata)..remove('modified');
    return _j(j);
  }, (m, v) {
    final modified = m.metadata.modified;
    m.metadata = metadataFromJson(v)..modified = modified;
  }),
  FpMapField('background', (m) => m.backgroundColor == null ? null : colorToJson(m.backgroundColor!),
      (m, v) => m.backgroundColor = colorFromJson(v)),
  FpMapField('design', (m) => m.designId, (m, v) => m.designId = v is String ? v : null),
  FpMapField('style', (m) => m.style == null ? null : mapStyleToJson(m.style!),
      (m, v) => m.style = v is Map ? mapStyleFromJson(v) : null),
  FpMapField('markers', (m) => m.markerList == null ? null : markerListToJson(m.markerList!),
      (m, v) => m.markerList = v is Map ? markerListFromJson(v.cast<String, Object?>()) : null),
  FpMapField('tagColors', (m) {
    final keys = m.tagColors.keys.toList()..sort();
    return _j({for (final k in keys) k: colorToJson(m.tagColors[k]!)});
  }, (m, v) {
    m.tagColors = {
      if (v is Map)
        for (final e in v.entries)
          '${e.key}': ?colorFromJson(e.value),
    };
  }),
  FpMapField('taskHighlights', (m) => m.taskHighlights ? true : null,
      (m, v) => m.taskHighlights = v == true),
  FpMapField('taskHighlightColors',
      (m) => taskHighlightColorsToJson(m.taskHighlightColors),
      (m, v) => m.taskHighlightColors = taskHighlightColorsFromJson(v)),
];

Map<String, Object?> mapExtras(MindMap model, MindMap native) {
  final out = <String, Object?>{};
  for (final f in mapFields) {
    if (_enc(f.get(model)) == _enc(f.get(native))) continue;
    out[f.key] = [f.get(model), checksum(_enc(f.get(native)))];
  }
  return out;
}

void applyMapExtras(MindMap map, Map<String, Object?> extras) {
  for (final f in mapFields) {
    final e = extras[f.key];
    if (e is! List || e.length != 2) continue;
    if (e[1] != checksum(_enc(f.get(map)))) continue;
    f.set(map, e[0]);
  }
}
