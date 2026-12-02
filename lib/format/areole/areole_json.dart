// Areole-Modell ↔ JSON für `areole.json` (Spezifikation:
// `docs/format/areole_format.md`, Schema `docs/format/areole.schema.json`).
//
// Regeln:
// - Schlüssel werden beim Schreiben überall alphabetisch sortiert, Einrückung
//   2 Leerzeichen, `\n`, abschließender Zeilenumbruch – gleiche Map, gleiche
//   Datei (Git-Diffs bleiben klein).
// - Standardwerte (false, leer, null, `inherit`) werden weggelassen.
// - Unbekannte Schlüssel (aus neueren Versionen oder anderen Programmen)
//   bleiben erhalten: Beim Lesen hängt das Roh-JSON als `ForeignSource('areole',
//   …)` am Objekt, beim Schreiben werden alle Schlüssel, die diese Version nicht
//   kennt, unverändert zurückgeschrieben ([mergeUnknown]).
// Reines Dart.

import 'dart:collection';
import 'dart:convert';

import '../../model/mind_map.dart';
import '../codec/icon_mapping.dart';
import '../mmap/mmap_ids.dart';
import '../notes_xhtml.dart';

/// Format-ID von .areole (auch in `ForeignSource.formatId`).
const areoleFormatId = 'areole';

/// Aktuelle Version des Formats: `<major>.<minor>`.
const areoleFormatVersion = (major: 1, minor: 1);

// ---------------------------------------------------------------- Schema der bekannten Schlüssel

/// Bekannte Schlüssel eines JSON-Objekts (für das Erhalten unbekannter).
class KeySpec {
  const KeySpec(this.keys, {this.nested = const {}, this.items = const {}});

  /// Alle Schlüssel, die diese Version liest und schreibt.
  final Set<String> keys;

  /// Bekannte Unterobjekte (Schlüssel → Schema).
  final Map<String, KeySpec> nested;

  /// Listen von Objekten ohne eigene Quelle (Schlüssel → Schema je Eintrag);
  /// unbekannte Schlüssel bleiben erhalten, solange die Liste gleich lang ist.
  final Map<String, KeySpec> items;
}

const _font = KeySpec(
    {'bold', 'color', 'family', 'italic', 'size', 'strikethrough', 'underline'});

const _styleDefaults = KeySpec({
  'bold', 'branchLine', 'centerText', 'fill', 'fontColor', 'fontFamily', //
  'fontSize', 'italic', 'line', 'marginBottom', 'marginLeft', 'marginRight',
  'marginTop', 'padding', 'shape', 'siblingDistance', 'width',
});

const _point = KeySpec({'x', 'y'});

/// Schema eines Zweigs (`children`/`callouts` tragen eigene Quellen).
const topicSpec = KeySpec({
  'attachments', 'branchLine', 'callouts', 'childSpacing', 'children', //
  'collapsed', 'comments', 'faded', 'fill', 'font', 'formulas', 'hidden',
  'icons', 'id', 'ignoreFilters', 'image', 'label', 'layout', 'line', 'link',
  'moreLinks',
  'notes', 'numbering', 'offset', 'properties', 'reminder', 'shape',
  'siblingSpacing', 'smartFill', 'tags', 'task', 'text', 'textMissing',
  'textRanges', 'width',
}, nested: {
  'font': _font,
  'image': KeySpec({'height', 'media', 'position', 'width'}),
  'link': KeySpec({'absolute', 'url'}),
  'notes': KeySpec({'html', 'text'}),
  'numbering':
      KeySpec({'depth', 'levelTexts', 'repeat', 'separators', 'styles'}),
  'offset': KeySpec({'pinned', 'x', 'y'}),
  'reminder': KeySpec({
    'dismissed', 'due', 'leadMinutes', 'recurrence', 'snoozeUntil', 'subject',
  }),
  'task': KeySpec({
    'computed', 'due', 'durationMinutes', 'effortMinutes', 'milestone', //
    'priority', 'progress', 'resourceLoads', 'resources', 'rollup', 'start',
  }),
}, items: {
  'attachments': KeySpec({'media', 'name'}),
  'comments': KeySpec({'author', 'date', 'email', 'text'}),
  'moreLinks': KeySpec({'absolute', 'id', 'url'}),
  'properties': KeySpec({'name', 'type', 'value'}),
  'smartFill': KeySpec({'color', 'formula'}),
  'textRanges': KeySpec({'font', 'from', 'to'}, nested: {'font': _font}),
});

const relationshipSpec = KeySpec({
  'autoRoute', 'color', 'control1', 'control2', 'dash', 'dependency', //
  'endArrow', 'from', 'id', 'label', 'labelId', 'lineShape', 'lineWidth',
  'startArrow', 'to',
}, nested: {
  'control1': _point,
  'control2': _point,
});

/// Schema einer Umrandung (`summary` trägt als Zweig eine eigene Quelle).
const boundarySpec = KeySpec(
    {'dash', 'fill', 'id', 'line', 'lineWidth', 'shape', 'summary', 'topic'});

const _markerItem =
    KeySpec({'availability', 'color', 'icon', 'id', 'name', 'value'});
const _markerSection = KeySpec({'items', 'name'}, items: {'items': _markerItem});

const markerListSpec = KeySpec({
  'fillColors', 'groups', 'priorities', 'progress', 'resources', //
  'singleIcons', 'textColors',
}, nested: {
  'fillColors': _markerSection,
  'priorities': _markerSection,
  'progress': _markerSection,
  'resources': _markerSection,
  'singleIcons': _markerSection,
  'textColors': _markerSection,
}, items: {
  'groups': KeySpec({'exclusive', 'id', 'items', 'name'},
      items: {'items': _markerItem}),
});

const _styleSpec = KeySpec({
  'boundary', 'callout', 'calloutSub', 'central', 'deep', 'floating', //
  'floatingDeep', 'floatingSub', 'flowchart', 'hideCollapseSign', 'main',
  'orgChart',
  'relationship', 'sub', 'timeline',
}, nested: {
  'boundary': KeySpec({'dash', 'shape', 'width'}),
  'callout': _styleDefaults,
  'calloutSub': _styleDefaults,
  'central': _styleDefaults,
  'deep': _styleDefaults,
  'floating': _styleDefaults,
  'floatingDeep': _styleDefaults,
  'floatingSub': _styleDefaults,
  'main': _styleDefaults,
  'relationship': KeySpec({'color', 'dash', 'end', 'shape', 'start', 'width'}),
  'sub': _styleDefaults,
}, items: {
  'orgChart': _styleDefaults,
  'timeline': _styleDefaults,
});

const _axisSpec = KeySpec({'high', 'highIsGood', 'low', 'name'});

const _querySpec = KeySpec({
  'atRisk', 'categories', 'critical', 'duration', 'durationCompare', //
  'durationUnit', 'effort', 'effortCompare', 'effortUnit', 'end', 'endFrom',
  'endTo', 'expandMatches', 'icons', 'markersMatchAll', 'milestone', 'pastDue',
  'percentages', 'priorities', 'properties', 'propertiesMatchAll', 'resources',
  'start', 'startFrom', 'startTo', 'tags', 'text',
});

/// Ansichtsdaten (`map.views`): Ein-/Ausblenden, gespeicherte Abfragen,
/// Folien, Analyseansichten.
const viewsSpec = KeySpec({
  'analyses', 'hiddenElements', 'queries', 'slides', //
}, items: {
  'analyses': KeySpec({
    'areas', 'extra', 'icons', 'level', 'name', 'placements', 'settings', //
    'type', 'x', 'y',
  }, nested: {'x': _axisSpec, 'y': _axisSpec}),
  'queries': KeySpec({'id', 'name', 'query'}, nested: {'query': _querySpec}),
  'slides': KeySpec({
    'id', 'name', 'offsetX', 'offsetY', 'scale', 'topic', 'viewIndex', //
  }),
});

/// Schema des Map-Objekts (`root`, `floating`, `relationships`,
/// `boundaries`, `markers` tragen eigene Quellen).
const mapSpec = KeySpec({
  'background', 'backgroundImage', 'boundaries', 'calendar', 'customIcons', //
  'design', 'floating', 'markers', 'metadata', 'relationships', 'root',
  'style', 'tagColors', 'taskHighlightColors', 'taskHighlights', 'views',
}, nested: {
  'taskHighlightColors': KeySpec({'atRisk', 'completed', 'pastDue'}),
  'calendar': KeySpec({'days', 'workHours'}),
  'backgroundImage': KeySpec({'media', 'tile', 'transparency'}),
  'metadata': KeySpec({
    'author', 'company', 'created', 'description', 'keywords', 'modified', //
    'title',
  }),
  'style': _styleSpec,
  'views': viewsSpec,
});

/// Schema des ganzen Dokuments (`areole.json`).
const documentSpec = KeySpec(
  {'format', 'generator', 'map', 'media', 'version'},
  nested: {'map': mapSpec},
);

/// [fresh] (aus dem Modell) plus alle Schlüssel aus [raw] (gelesene Datei),
/// die [spec] nicht kennt – auch in bekannten Unterobjekten.
Map<String, Object?> mergeUnknown(
    Map<String, Object?> fresh, Object? raw, KeySpec spec) {
  if (raw is! Map) return fresh;
  final out = Map<String, Object?>.of(fresh);
  for (final e in raw.entries) {
    final k = '${e.key}';
    if (!spec.keys.contains(k)) {
      out[k] = e.value;
      continue;
    }
    final nested = spec.nested[k];
    final f = out[k];
    if (nested != null && e.value is Map && (f == null || f is Map<String, Object?>)) {
      // Auch wenn das Objekt jetzt leer ist: unbekannte Teile bleiben.
      final merged = mergeUnknown(
          f as Map<String, Object?>? ?? <String, Object?>{}, e.value, nested);
      if (merged.isNotEmpty || f != null) out[k] = merged;
      continue;
    }
    final items = spec.items[k];
    final v = e.value;
    if (items != null && f is List && v is List && f.length == v.length) {
      out[k] = [
        for (var i = 0; i < f.length; i++)
          f[i] is Map<String, Object?>
              ? mergeUnknown(f[i] as Map<String, Object?>, v[i], items)
              : f[i],
      ];
    }
  }
  return out;
}

// ---------------------------------------------------------------- Ausgabe

/// JSON-Text mit alphabetisch sortierten Schlüsseln, 2 Leerzeichen
/// Einrückung, `\n` und abschließendem Zeilenumbruch.
String encodeSortedJson(Object? value) =>
    '${const JsonEncoder.withIndent('  ').convert(_sorted(value))}\n';

Object? _sorted(Object? v) {
  if (v is Map) {
    final keys = [for (final k in v.keys) '$k']..sort();
    return LinkedHashMap<String, Object?>.fromEntries(
        [for (final k in keys) MapEntry(k, _sorted(v[k]))]);
  }
  if (v is List) return [for (final e in v) _sorted(e)];
  return v;
}

// ---------------------------------------------------------------- Werte

/// Farbe als CSS-Hex: `#rrggbb` (deckend) oder `#rrggbbaa`.
String colorToJson(Argb argb) {
  String h(int v) => v.toRadixString(16).padLeft(2, '0');
  final a = (argb >> 24) & 0xff, r = (argb >> 16) & 0xff;
  final g = (argb >> 8) & 0xff, b = argb & 0xff;
  return a == 0xff ? '#${h(r)}${h(g)}${h(b)}' : '#${h(r)}${h(g)}${h(b)}${h(a)}';
}

/// CSS-Hex (`#rgb`, `#rrggbb`, `#rrggbbaa`) → ARGB; null bei Fehlern.
Argb? colorFromJson(Object? v) {
  if (v is! String) return null;
  var s = v.trim();
  if (!s.startsWith('#')) return null;
  s = s.substring(1);
  if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
  if (s.length != 6 && s.length != 8) return null;
  final n = int.tryParse(s, radix: 16);
  if (n == null) return null;
  if (s.length == 6) return 0xff000000 | n;
  final rgb = n >> 8, a = n & 0xff;
  return (a << 24) | rgb;
}

/// Datum als ISO 8601 ohne Zone (wie im Modell); UTC mit `Z`. Millisekunden
/// nur, wenn vorhanden.
String dateToJson(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  final y = d.year.toString().padLeft(4, '0');
  var s = '$y-${two(d.month)}-${two(d.day)}T${two(d.hour)}:${two(d.minute)}:'
      '${two(d.second)}';
  if (d.millisecond != 0 || d.microsecond != 0) {
    s += '.${d.millisecond.toString().padLeft(3, '0')}';
    if (d.microsecond != 0) s += d.microsecond.toString().padLeft(3, '0');
  }
  return d.isUtc ? '${s}Z' : s;
}

DateTime? dateFromJson(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// Zahl für JSON: ganze Werte ohne `.0`, nicht endliche weglassen.
num? numToJson(double? v) {
  if (v == null || !v.isFinite) return null;
  return v == v.truncateToDouble() && v.abs() < 1e15 ? v.toInt() : v;
}

double? _double(Object? v) => v is num ? v.toDouble() : null;
int? _int(Object? v) => v is num ? v.toInt() : null;
bool _bool(Object? v) => v == true;
bool? _boolOrNull(Object? v) => v is bool ? v : null;
String? _str(Object? v) => v is String ? v : null;
List<String> _strings(Object? v) =>
    v is List ? [for (final e in v) if (e is String) e] : <String>[];
Map<String, Object?>? _obj(Object? v) =>
    v is Map ? {for (final e in v.entries) '${e.key}': e.value} : null;
List<Map<String, Object?>> _objs(Object? v) =>
    v is List ? [for (final e in v) ?_obj(e)] : const [];

T? _enum<T extends Enum>(List<T> values, Object? v) {
  if (v is! String) return null;
  for (final e in values) {
    if (e.name == v) return e;
  }
  return null;
}

/// Fügt [key] nur ein, wenn [value] einen Wert hat (nicht null, keine leere
/// Liste/Map). Leere Texte bleiben – `""` und „fehlt" sind verschieden.
void _put(Map<String, Object?> m, String key, Object? value) {
  if (value == null) return;
  if (value is List && value.isEmpty) return;
  if (value is Map && value.isEmpty) return;
  m[key] = value;
}

// ---------------------------------------------------------------- Modell → JSON

Map<String, Object?>? fontToJson(FontSpec f) {
  final m = <String, Object?>{};
  _put(m, 'family', f.family);
  _put(m, 'size', numToJson(f.size));
  _put(m, 'bold', f.bold);
  _put(m, 'italic', f.italic);
  _put(m, 'underline', f.underline);
  _put(m, 'strikethrough', f.strikethrough);
  if (f.color != null) m['color'] = colorToJson(f.color!);
  return m.isEmpty ? null : m;
}

FontSpec fontFromJson(Object? v) {
  final m = _obj(v) ?? const {};
  return FontSpec(
    family: _str(m['family']),
    size: _double(m['size']),
    bold: _boolOrNull(m['bold']),
    italic: _boolOrNull(m['italic']),
    underline: _boolOrNull(m['underline']),
    strikethrough: _boolOrNull(m['strikethrough']),
    color: colorFromJson(m['color']),
  );
}

/// Symbol am Zweig: Name aus dem Areole-Katalog (`FlagRed`), andere Werte
/// unverändert.
String iconToJson(String urn) => areoleIconName(urn);
String iconFromJson(String name) => areoleIconUrn(name);

Map<String, Object?> taskToJson(TaskInfo t) {
  final m = <String, Object?>{};
  _put(m, 'progress', t.percentage);
  _put(m, 'priority', t.priority);
  if (t.startDate != null) m['start'] = dateToJson(t.startDate!);
  if (t.dueDate != null) m['due'] = dateToJson(t.dueDate!);
  _put(m, 'durationMinutes', t.durationMinutes);
  _put(m, 'effortMinutes', t.effortMinutes);
  _put(m, 'resources', t.resources);
  if (t.milestone) m['milestone'] = true;
  if (t.rollup) m['rollup'] = true;
  if (t.computed) m['computed'] = true;
  if (t.resourceLoads.isNotEmpty) {
    m['resourceLoads'] = Map<String, Object?>.of(t.resourceLoads);
  }
  return m;
}

TaskInfo taskFromJson(Object? v) {
  final m = _obj(v) ?? const {};
  return TaskInfo(
    percentage: _int(m['progress']),
    priority: _int(m['priority']),
    startDate: dateFromJson(m['start']),
    dueDate: dateFromJson(m['due']),
    durationMinutes: _int(m['durationMinutes']),
    effortMinutes: _int(m['effortMinutes']),
    resources: _strings(m['resources']),
    milestone: _bool(m['milestone']),
    rollup: _bool(m['rollup']),
    computed: _bool(m['computed']),
    resourceLoads: {
      for (final e in (_obj(m['resourceLoads']) ?? const {}).entries)
        e.key: ?_int(e.value),
    },
  );
}

/// Ein Zweig samt Unterzweigen und Anmerkungen.
Map<String, Object?> topicToJson(Topic t) {
  final m = <String, Object?>{'id': t.id, 'text': t.text};
  if (t.textMissing) m['textMissing'] = true;
  _put(m, 'font', fontToJson(t.font));
  _put(m, 'textRanges', [
    for (final r in t.fontRanges)
      {'from': r.from, 'to': r.to, 'font': fontToJson(r.font) ?? {}},
  ]);
  final notes = t.notesXhtml;
  if (notes != null) {
    // `text` ist abgeleitet (lesbare Diffs, einfache Werkzeuge); `html` gilt.
    m['notes'] = {'html': notes, 'text': notesToPlainText(notes)};
  }
  final link = t.hyperlink;
  if (link != null) {
    m['link'] = {'url': link.url, if (!link.absolute) 'absolute': false};
  }
  _put(m, 'moreLinks', [
    for (final l in t.moreLinks)
      {
        'url': l.url,
        if (!l.absolute) 'absolute': false,
        if (l.id != null) 'id': l.id,
      },
  ]);
  _put(m, 'label', t.label);
  _put(m, 'comments', [
    for (final c in t.comments)
      {
        'text': c.text,
        'date': dateToJson(c.dateTime),
        if (c.author.isNotEmpty) 'author': c.author,
        if (c.email.isNotEmpty) 'email': c.email,
      },
  ]);
  final r = t.reminder;
  if (r != null) {
    m['reminder'] = {
      'due': dateToJson(r.due),
      if (r.subject.isNotEmpty) 'subject': r.subject,
      'leadMinutes': r.leadMinutes,
      if (r.recurrence != ReminderRecurrence.none)
        'recurrence': r.recurrence.name,
      if (r.snoozeUntil != null) 'snoozeUntil': dateToJson(r.snoozeUntil!),
      if (r.dismissed) 'dismissed': true,
    };
  }
  _put(m, 'attachments', [
    for (final a in t.attachments) {'name': a.name, 'media': a.binId},
  ]);
  final img = t.image;
  final image = <String, Object?>{};
  if (img != null) {
    image['media'] = img.binId;
    _put(image, 'width', numToJson(img.width));
    _put(image, 'height', numToJson(img.height));
  }
  _put(image, 'position', t.imagePosition?.name);
  _put(m, 'image', image);
  _put(m, 'icons', [for (final i in t.icons) iconToJson(i)]);
  _put(m, 'tags', t.tags);
  _put(m, 'task', taskToJson(t.task));
  _put(m, 'properties', [
    for (final p in t.properties)
      {'name': p.name, 'value': p.value, 'type': p.type},
  ]);
  _put(m, 'formulas', t.formulas);
  _put(m, 'smartFill', [
    for (final r in t.smartFill)
      {'formula': r.formulaText, 'color': colorToJson(r.color)},
  ]);
  if (t.fillColor != null) m['fill'] = colorToJson(t.fillColor!);
  if (t.lineColor != null) m['line'] = colorToJson(t.lineColor!);
  if (t.shape != TopicShape.inherit) m['shape'] = t.shape.name;
  if (t.layout != TopicLayout.inherit) m['layout'] = t.layout.name;
  if (t.collapsed) m['collapsed'] = true;
  if (t.hidden) m['hidden'] = true;
  if (t.faded) m['faded'] = true;
  if (t.ignoreFilters) m['ignoreFilters'] = true;
  if (t.offsetX != null || t.offsetY != null || t.offsetPinned) {
    final o = <String, Object?>{};
    _put(o, 'x', numToJson(t.offsetX));
    _put(o, 'y', numToJson(t.offsetY));
    if (t.offsetPinned) o['pinned'] = true;
    m['offset'] = o;
  }
  final n = t.numbering;
  if (n != null) {
    m['numbering'] = {
      'depth': n.depth,
      'styles': n.styles,
      'separators': n.separators,
      'levelTexts': n.levelTexts,
      'repeat': n.repeat,
    };
  }
  if (t.branchLine != null) m['branchLine'] = t.branchLine!.name;
  _put(m, 'width', numToJson(t.width));
  _put(m, 'childSpacing', numToJson(t.childSpacing));
  _put(m, 'siblingSpacing', numToJson(t.siblingSpacing));
  _put(m, 'callouts', [for (final c in t.callouts) topicToJsonMerged(c)]);
  _put(m, 'children', [for (final c in t.children) topicToJsonMerged(c)]);
  return m;
}

/// [topicToJson] plus die unbekannten Schlüssel der gelesenen Quelle.
Map<String, Object?> topicToJsonMerged(Topic t) =>
    mergeUnknown(topicToJson(t), sourceOf(t.source, areoleFormatId), topicSpec);

/// Liest einen Zweig. [ids] sammelt vergebene IDs (doppelte/fehlende werden
/// ersetzt).
Topic topicFromJson(Object? v, Set<String> ids) {
  final m = _obj(v) ?? const <String, Object?>{};
  var id = _str(m['id']) ?? '';
  if (id.isEmpty || ids.contains(id)) id = newMmapId();
  ids.add(id);
  final t = Topic(id: id, text: _str(m['text']) ?? '')
    ..source = v is Map ? ForeignSource(areoleFormatId, v) : null
    ..textMissing = _bool(m['textMissing'])
    ..font = fontFromJson(m['font'])
    ..fontRanges = [
      for (final r in _objs(m['textRanges']))
        FontRange(
          from: _int(r['from']) ?? 0,
          to: _int(r['to']) ?? 0,
          font: fontFromJson(r['font']),
        ),
    ];
  final notes = _obj(m['notes']);
  if (notes != null) {
    final html = _str(notes['html']);
    final text = _str(notes['text']);
    t.notesXhtml = html ?? (text == null ? null : notesFromPlainText(text));
  }
  final link = _obj(m['link']);
  if (link != null && _str(link['url']) != null) {
    t.hyperlink = Hyperlink(
        url: _str(link['url'])!, absolute: link['absolute'] != false);
  }
  t.moreLinks = [
    for (final l in _objs(m['moreLinks']))
      if (_str(l['url']) case final url?)
        Hyperlink(url: url, absolute: l['absolute'] != false, id: _str(l['id'])),
  ];
  t.label = _str(m['label']);
  t.comments = [
    for (final c in _objs(m['comments']))
      TopicComment(
        text: _str(c['text']) ?? '',
        dateTime: dateFromJson(c['date']) ?? DateTime(2000),
        author: _str(c['author']) ?? '',
        email: _str(c['email']) ?? '',
      ),
  ];
  final rem = _obj(m['reminder']);
  final remDue = rem == null ? null : dateFromJson(rem['due']);
  if (rem != null && remDue != null) {
    t.reminder = TopicReminder(
      due: remDue,
      subject: _str(rem['subject']) ?? '',
      leadMinutes: _int(rem['leadMinutes']) ?? 0,
      recurrence: _enum(ReminderRecurrence.values, rem['recurrence']) ??
          ReminderRecurrence.none,
      snoozeUntil: dateFromJson(rem['snoozeUntil']),
      dismissed: _bool(rem['dismissed']),
    );
  }
  t.attachments = [
    for (final a in _objs(m['attachments']))
      if (_str(a['media']) case final media?)
        Attachment(name: _str(a['name']) ?? '', binId: media),
  ];
  final img = _obj(m['image']);
  if (img != null) {
    final media = _str(img['media']);
    if (media != null) {
      t.image = TopicImage(
        binId: media,
        width: _double(img['width']),
        height: _double(img['height']),
      );
    }
    t.imagePosition = _enum(ImagePosition.values, img['position']);
  }
  t
    ..icons = [for (final i in _strings(m['icons'])) iconFromJson(i)]
    ..tags = _strings(m['tags'])
    ..task = taskFromJson(m['task'])
    ..properties = [
      for (final p in _objs(m['properties']))
        CustomProperty(
          name: _str(p['name']) ?? '',
          value: _str(p['value']) ?? '',
          type: _str(p['type']) ?? 'text',
        ),
    ]
    ..formulas = _strings(m['formulas'])
    ..smartFill = [
      for (final r in _objs(m['smartFill']))
        if (_str(r['formula']) case final f?)
          SmartFillRule.parse(f, colorFromJson(r['color']) ?? 0) ??
              SmartFillRule.raw(f, colorFromJson(r['color']) ?? 0),
    ]
    ..fillColor = colorFromJson(m['fill'])
    ..lineColor = colorFromJson(m['line'])
    ..shape = _enum(TopicShape.values, m['shape']) ?? TopicShape.inherit
    ..layout = _enum(TopicLayout.values, m['layout']) ?? TopicLayout.inherit
    ..collapsed = _bool(m['collapsed'])
    ..hidden = _bool(m['hidden'])
    ..faded = _bool(m['faded'])
    ..ignoreFilters = _bool(m['ignoreFilters']);
  final o = _obj(m['offset']);
  if (o != null) {
    t
      ..offsetX = _double(o['x'])
      ..offsetY = _double(o['y'])
      ..offsetPinned = _bool(o['pinned']);
  }
  final n = _obj(m['numbering']);
  if (n != null) {
    t.numbering = TopicNumbering(
      depth: _int(n['depth']) ?? 1,
      styles: n['styles'] is List ? _strings(n['styles']) : null,
      separators: n['separators'] is List ? _strings(n['separators']) : null,
      levelTexts: n['levelTexts'] is List ? _strings(n['levelTexts']) : null,
      repeat: _int(n['repeat']) ?? 3,
    );
  }
  t
    ..branchLine = _enum(BranchLineStyle.values, m['branchLine'])
    ..width = _double(m['width'])
    ..childSpacing = _double(m['childSpacing'])
    ..siblingSpacing = _double(m['siblingSpacing'])
    ..callouts = [for (final c in _objs(m['callouts'])) topicFromJson(c, ids)]
    ..children = [for (final c in _objs(m['children'])) topicFromJson(c, ids)];
  return t;
}

Map<String, Object?> relationshipToJson(Relationship r) {
  final m = <String, Object?>{'id': r.id, 'from': r.fromId, 'to': r.toId};
  if (r.label.isNotEmpty) m['label'] = r.label;
  if (r.color != null) m['color'] = colorToJson(r.color!);
  _put(m, 'lineShape', r.lineShape?.name);
  _put(m, 'startArrow', r.startArrow?.name);
  _put(m, 'endArrow', r.endArrow?.name);
  _put(m, 'dash', r.dash?.name);
  _put(m, 'lineWidth', numToJson(r.lineWidth));
  for (final (key, p) in [('control1', r.control1), ('control2', r.control2)]) {
    if (p != null) m[key] = {'x': numToJson(p.x) ?? 0, 'y': numToJson(p.y) ?? 0};
  }
  _put(m, 'autoRoute', r.autoRoute);
  _put(m, 'dependency', r.dependency?.name);
  _put(m, 'labelId', r.labelId);
  return mergeUnknown(m, sourceOf(r.source, areoleFormatId), relationshipSpec);
}

Relationship relationshipFromJson(Map<String, Object?> m) {
  MmPoint? point(Object? v) {
    final p = _obj(v);
    if (p == null) return null;
    return MmPoint(_double(p['x']) ?? 0, _double(p['y']) ?? 0);
  }

  return Relationship(
    id: _str(m['id']) ?? newMmapId(),
    fromId: _str(m['from']) ?? '',
    toId: _str(m['to']) ?? '',
    label: _str(m['label']) ?? '',
    color: colorFromJson(m['color']),
    lineShape: _enum(RelationshipLineShape.values, m['lineShape']),
    startArrow: _enum(ArrowHead.values, m['startArrow']),
    endArrow: _enum(ArrowHead.values, m['endArrow']),
    dash: _enum(LineDash.values, m['dash']),
    lineWidth: _double(m['lineWidth']),
    control1: point(m['control1']),
    control2: point(m['control2']),
    autoRoute: _boolOrNull(m['autoRoute']),
    dependency: _enum(TaskDependency.values, m['dependency']),
    labelId: _str(m['labelId']),
    source: ForeignSource(areoleFormatId, m),
  );
}

Map<String, Object?> boundaryToJson(Boundary b) {
  final m = <String, Object?>{'topic': b.topicId};
  _put(m, 'id', b.id);
  final summary = b.summary;
  if (summary != null) m['summary'] = topicToJsonMerged(summary);
  if (b.fillColor != null) m['fill'] = colorToJson(b.fillColor!);
  if (b.lineColor != null) m['line'] = colorToJson(b.lineColor!);
  _put(m, 'shape', b.shape?.name);
  _put(m, 'dash', b.dash?.name);
  _put(m, 'lineWidth', numToJson(b.lineWidth));
  return mergeUnknown(m, sourceOf(b.source, areoleFormatId), boundarySpec);
}

/// Liest eine Umrandung; [ids] wie bei [topicFromJson] (für den Zweig der
/// Zusammenfassung).
Boundary boundaryFromJson(Map<String, Object?> m, [Set<String>? ids]) =>
    Boundary(
      topicId: _str(m['topic']) ?? '',
      id: _str(m['id']),
      summary: _obj(m['summary']) == null
          ? null
          : topicFromJson(m['summary'], ids ?? <String>{}),
      fillColor: colorFromJson(m['fill']),
      lineColor: colorFromJson(m['line']),
      shape: _enum(BoundaryShape.values, m['shape']),
      dash: _enum(LineDash.values, m['dash']),
      lineWidth: _double(m['lineWidth']),
      source: ForeignSource(areoleFormatId, m),
    );

Map<String, Object?> styleDefaultsToJson(TopicStyleDefaults s) {
  final m = <String, Object?>{};
  if (s.fillColor != null) m['fill'] = colorToJson(s.fillColor!);
  if (s.lineColor != null) m['line'] = colorToJson(s.lineColor!);
  if (s.fontColor != null) m['fontColor'] = colorToJson(s.fontColor!);
  _put(m, 'fontSize', numToJson(s.fontSize));
  _put(m, 'fontFamily', s.fontFamily);
  _put(m, 'bold', s.bold);
  _put(m, 'italic', s.italic);
  _put(m, 'shape', s.shape?.name);
  _put(m, 'branchLine', s.branchLine?.name);
  _put(m, 'marginLeft', numToJson(s.marginLeft));
  _put(m, 'marginRight', numToJson(s.marginRight));
  _put(m, 'marginTop', numToJson(s.marginTop));
  _put(m, 'marginBottom', numToJson(s.marginBottom));
  _put(m, 'padding', numToJson(s.padding));
  _put(m, 'width', numToJson(s.width));
  _put(m, 'siblingDistance', numToJson(s.siblingDistance));
  _put(m, 'centerText', s.centerText);
  return m;
}

TopicStyleDefaults styleDefaultsFromJson(Object? v) {
  final m = _obj(v) ?? const {};
  return TopicStyleDefaults(
    fillColor: colorFromJson(m['fill']),
    lineColor: colorFromJson(m['line']),
    fontColor: colorFromJson(m['fontColor']),
    fontSize: _double(m['fontSize']),
    fontFamily: _str(m['fontFamily']),
    bold: _boolOrNull(m['bold']),
    italic: _boolOrNull(m['italic']),
    shape: _enum(TopicShape.values, m['shape']),
    branchLine: _enum(BranchLineStyle.values, m['branchLine']),
    marginLeft: _double(m['marginLeft']),
    marginRight: _double(m['marginRight']),
    marginTop: _double(m['marginTop']),
    marginBottom: _double(m['marginBottom']),
    padding: _double(m['padding']),
    width: _double(m['width']),
    siblingDistance: _double(m['siblingDistance']),
    centerText: _boolOrNull(m['centerText']),
  );
}

Map<String, Object?> mapStyleToJson(MapStyle s) {
  final m = <String, Object?>{};
  for (final (k, d) in [
    ('central', s.central),
    ('main', s.main),
    ('sub', s.sub),
    ('deep', s.deep),
    ('callout', s.callout),
    ('floating', s.floating),
    ('calloutSub', s.calloutSub),
    ('floatingSub', s.floatingSub),
    ('floatingDeep', s.floatingDeep),
  ]) {
    _put(m, k, styleDefaultsToJson(d));
  }
  _put(m, 'orgChart', [for (final d in s.orgChart) styleDefaultsToJson(d)]);
  _put(m, 'timeline', [for (final d in s.timeline) styleDefaultsToJson(d)]);
  _put(m, 'hideCollapseSign', s.hideCollapseSign);
  _put(m, 'flowchart', s.flowchart);
  final rel = <String, Object?>{};
  if (s.relationshipColor != null) {
    rel['color'] = colorToJson(s.relationshipColor!);
  }
  _put(rel, 'dash', s.relationshipDash?.name);
  _put(rel, 'width', numToJson(s.relationshipWidth));
  _put(rel, 'shape', s.relationshipShape?.name);
  _put(rel, 'start', s.relationshipStart?.name);
  _put(rel, 'end', s.relationshipEnd?.name);
  _put(m, 'relationship', rel);
  final b = <String, Object?>{};
  _put(b, 'shape', s.boundaryShape?.name);
  _put(b, 'dash', s.boundaryDash?.name);
  _put(b, 'width', numToJson(s.boundaryWidth));
  _put(m, 'boundary', b);
  return m;
}

MapStyle mapStyleFromJson(Object? v) {
  final m = _obj(v) ?? const {};
  final rel = _obj(m['relationship']) ?? const {};
  final b = _obj(m['boundary']) ?? const {};
  return MapStyle(
    central: styleDefaultsFromJson(m['central']),
    main: styleDefaultsFromJson(m['main']),
    sub: styleDefaultsFromJson(m['sub']),
    deep: styleDefaultsFromJson(m['deep']),
    callout: styleDefaultsFromJson(m['callout']),
    floating: styleDefaultsFromJson(m['floating']),
    calloutSub: styleDefaultsFromJson(m['calloutSub']),
    floatingSub: styleDefaultsFromJson(m['floatingSub']),
    floatingDeep: styleDefaultsFromJson(m['floatingDeep']),
    orgChart: [for (final d in _objs(m['orgChart'])) styleDefaultsFromJson(d)],
    timeline: [for (final d in _objs(m['timeline'])) styleDefaultsFromJson(d)],
    hideCollapseSign: _boolOrNull(m['hideCollapseSign']),
    flowchart: _boolOrNull(m['flowchart']),
    relationshipColor: colorFromJson(rel['color']),
    relationshipDash: _enum(LineDash.values, rel['dash']),
    relationshipWidth: _double(rel['width']),
    relationshipShape: _enum(RelationshipLineShape.values, rel['shape']),
    relationshipStart: _enum(ArrowHead.values, rel['start']),
    relationshipEnd: _enum(ArrowHead.values, rel['end']),
    boundaryShape: _enum(BoundaryShape.values, b['shape']),
    boundaryDash: _enum(LineDash.values, b['dash']),
    boundaryWidth: _double(b['width']),
  );
}

Map<String, Object?> markerListToJson(MarkerList l) {
  Map<String, Object?> icon(IconMarkerDef d) =>
      {'icon': iconToJson(d.urn), 'name': d.name, if (d.id != null) 'id': d.id};
  Map<String, Object?> color(ColorMarkerDef d) =>
      {'color': colorToJson(d.color), 'name': d.name, if (d.id != null) 'id': d.id};
  Map<String, Object?> value(ValueMarkerDef d) =>
      {'value': d.value, 'name': d.name, if (d.id != null) 'id': d.id};
  Map<String, Object?> named(NamedMarkerDef d) => {
    'name': d.name,
    if (d.id != null) 'id': d.id,
    'availability': ?d.availability,
  };
  Map<String, Object?> section(String? name, List<Map<String, Object?>> items) =>
      {'name': ?name, 'items': items};
  final m = <String, Object?>{
    'groups': [
      for (final g in l.groups)
        {
          'name': g.name,
          'exclusive': g.exclusive,
          if (g.id != null) 'id': g.id,
          'items': [for (final d in g.markers) icon(d)],
        },
    ],
    'singleIcons': section(l.singleIconsName, [for (final d in l.singleIcons) icon(d)]),
    'fillColors': section(l.fillColorsName, [for (final d in l.fillColors) color(d)]),
    'textColors': section(l.textColorsName, [for (final d in l.textColors) color(d)]),
    'progress': section(l.progressName, [for (final d in l.progress) value(d)]),
    'priorities': section(l.priorityName, [for (final d in l.priorities) value(d)]),
    'resources': section(l.resourcesName, [for (final d in l.resources) named(d)]),
  };
  return mergeUnknown(m, sourceOf(l.source, areoleFormatId), markerListSpec);
}

MarkerList markerListFromJson(Map<String, Object?> m) {
  IconMarkerDef icon(Map<String, Object?> d) => IconMarkerDef(
      urn: iconFromJson(_str(d['icon']) ?? 'Unknown'),
      name: _str(d['name']) ?? '',
      id: _str(d['id']));
  ColorMarkerDef color(Map<String, Object?> d) => ColorMarkerDef(
      color: colorFromJson(d['color']) ?? 0xff000000,
      name: _str(d['name']) ?? '',
      id: _str(d['id']));
  ValueMarkerDef value(Map<String, Object?> d) => ValueMarkerDef(
      value: _int(d['value']) ?? 0, name: _str(d['name']) ?? '', id: _str(d['id']));
  NamedMarkerDef named(Map<String, Object?> d) => NamedMarkerDef(
    name: _str(d['name']) ?? '',
    id: _str(d['id']),
    availability: _int(d['availability']),
  );
  Map<String, Object?> sec(String k) => _obj(m[k]) ?? const {};
  List<Map<String, Object?>> items(String k) => _objs(sec(k)['items']);
  return MarkerList(
    groups: [
      for (final g in _objs(m['groups']))
        IconMarkerGroup(
          name: _str(g['name']) ?? '',
          exclusive: g['exclusive'] != false,
          id: _str(g['id']),
          markers: [for (final d in _objs(g['items'])) icon(d)],
        ),
    ],
    singleIcons: [for (final d in items('singleIcons')) icon(d)],
    fillColors: [for (final d in items('fillColors')) color(d)],
    textColors: [for (final d in items('textColors')) color(d)],
    progress: [for (final d in items('progress')) value(d)],
    priorities: [for (final d in items('priorities')) value(d)],
    resources: [for (final d in items('resources')) named(d)],
    singleIconsName: _str(sec('singleIcons')['name']),
    fillColorsName: _str(sec('fillColors')['name']),
    textColorsName: _str(sec('textColors')['name']),
    progressName: _str(sec('progress')['name']),
    priorityName: _str(sec('priorities')['name']),
    resourcesName: _str(sec('resources')['name']),
    source: ForeignSource(areoleFormatId, m),
  );
}

Map<String, Object?> metadataToJson(MapMetadata md) {
  final m = <String, Object?>{};
  _put(m, 'title', md.title);
  _put(m, 'author', md.author);
  _put(m, 'company', md.company);
  _put(m, 'keywords', md.keywords);
  _put(m, 'description', md.description);
  if (md.created != null) m['created'] = dateToJson(md.created!);
  if (md.modified != null) m['modified'] = dateToJson(md.modified!);
  return m;
}

MapMetadata metadataFromJson(Object? v) {
  final m = _obj(v) ?? const {};
  return MapMetadata()
    ..title = _str(m['title'])
    ..author = _str(m['author'])
    ..company = _str(m['company'])
    ..keywords = _str(m['keywords'])
    ..description = _str(m['description'])
    ..created = dateFromJson(m['created'])
    ..modified = dateFromJson(m['modified']);
}

// ---------------------------------------------------------------- Ansichten

List<String> _sortedStrings(Iterable<String> v) => v.toList()..sort();
List<int> _sortedInts(Iterable<int> v) => v.toList()..sort();

/// Gespeicherte Abfrage (Kriterien des Power-Filters).
Map<String, Object?> queryToJson(TopicQuery q) {
  final m = <String, Object?>{};
  _put(m, 'icons', _sortedStrings(q.icons.map(iconToJson)));
  _put(m, 'tags', _sortedStrings(q.tags));
  _put(m, 'priorities', _sortedInts(q.priorities));
  _put(m, 'percentages', _sortedInts(q.percentages));
  _put(m, 'resources', _sortedStrings(q.resources));
  _put(m, 'categories', _sortedStrings(q.categories));
  if (q.markersMatchAll) m['markersMatchAll'] = true;
  for (final (k, d, from, to) in [
    ('start', q.start, q.startFrom, q.startTo),
    ('end', q.end, q.endFrom, q.endTo),
  ]) {
    if (d != QueryDate.notUsed) m[k] = d.name;
    if (from != null) m['${k}From'] = dateToJson(from);
    if (to != null) m['${k}To'] = dateToJson(to);
  }
  _put(m, 'duration', q.duration);
  if (q.durationUnit != QueryDurationUnit.hour) {
    m['durationUnit'] = q.durationUnit.name;
  }
  _put(m, 'durationCompare', q.durationCompare?.name);
  _put(m, 'effort', q.effort);
  if (q.effortUnit != QueryDurationUnit.hour) m['effortUnit'] = q.effortUnit.name;
  _put(m, 'effortCompare', q.effortCompare?.name);
  if (q.milestone) m['milestone'] = true;
  if (q.pastDue) m['pastDue'] = true;
  if (q.atRisk) m['atRisk'] = true;
  if (q.critical) m['critical'] = true;
  _put(m, 'properties', _sortedStrings(q.properties.map((p) => p.name)));
  if (q.propertiesMatchAll) m['propertiesMatchAll'] = true;
  if (!q.expandMatches) m['expandMatches'] = false;
  if (q.text.isNotEmpty) m['text'] = q.text;
  return m;
}

TopicQuery queryFromJson(Object? v) {
  final m = _obj(v) ?? const {};
  Set<int> ints(Object? x) =>
      x is List ? {for (final e in x) ?_int(e)} : <int>{};
  return TopicQuery(
    icons: {for (final i in _strings(m['icons'])) iconFromJson(i)},
    tags: _strings(m['tags']).toSet(),
    priorities: ints(m['priorities']),
    percentages: ints(m['percentages']),
    resources: _strings(m['resources']).toSet(),
    categories: _strings(m['categories']).toSet(),
    markersMatchAll: _bool(m['markersMatchAll']),
    start: _enum(QueryDate.values, m['start']) ?? QueryDate.notUsed,
    startFrom: dateFromJson(m['startFrom']),
    startTo: dateFromJson(m['startTo']),
    end: _enum(QueryDate.values, m['end']) ?? QueryDate.notUsed,
    endFrom: dateFromJson(m['endFrom']),
    endTo: dateFromJson(m['endTo']),
    duration: _int(m['duration']),
    durationUnit: _enum(QueryDurationUnit.values, m['durationUnit']) ??
        QueryDurationUnit.hour,
    durationCompare: _enum(QueryCompare.values, m['durationCompare']),
    effort: _int(m['effort']),
    effortUnit: _enum(QueryDurationUnit.values, m['effortUnit']) ??
        QueryDurationUnit.hour,
    effortCompare: _enum(QueryCompare.values, m['effortCompare']),
    milestone: _bool(m['milestone']),
    pastDue: _bool(m['pastDue']),
    atRisk: _bool(m['atRisk']),
    critical: _bool(m['critical']),
    properties: {
      for (final p in _strings(m['properties']))
        ?_enum(QueryProperty.values, p),
    },
    propertiesMatchAll: _bool(m['propertiesMatchAll']),
    expandMatches: m['expandMatches'] != false,
    text: _str(m['text']) ?? '',
  );
}

Map<String, Object?> _axisToJson(AnalysisAxis a) => {
      'name': a.name,
      'high': a.high,
      'low': a.low,
      'highIsGood': a.highIsGood,
    };

AnalysisAxis _axisFromJson(Object? v) {
  final m = _obj(v) ?? const {};
  return AnalysisAxis(
    name: _str(m['name']) ?? '',
    high: _str(m['high']) ?? 'Hoch',
    low: _str(m['low']) ?? 'Niedrig',
    highIsGood: m['highIsGood'] != false,
  );
}

/// Ansichtsdaten der Map ([MapViews]); leer = Vorgaben.
Map<String, Object?> viewsToJson(MapViews v) {
  final m = <String, Object?>{};
  // Nur abweichend von der Vorgabe – dann vollständig (leer = alles sichtbar).
  if (v.visibility.isCustomized) {
    m['hiddenElements'] = [
      for (final c in MapElementClass.values)
        if (v.visibility.isHidden(c)) c.name,
    ];
  }
  _put(m, 'queries', [
    for (final q in v.queries)
      {'id': q.id, 'name': q.name, 'query': queryToJson(q.query)},
  ]);
  _put(m, 'slides', [
    for (final s in v.slides)
      {
        'id': s.id,
        'name': s.name,
        'topic': ?s.topicId,
        if (s.viewIndex != 0) 'viewIndex': s.viewIndex,
        'offsetX': ?numToJson(s.offsetX),
        'offsetY': ?numToJson(s.offsetY),
        'scale': ?numToJson(s.scale),
      },
  ]);
  _put(m, 'analyses', [
    for (final a in v.analyses)
      {
        'name': a.name,
        'type': a.type.name,
        'settings': a.settings,
        'x': _axisToJson(a.x),
        'y': _axisToJson(a.y),
        'areas': a.areas,
        'icons': a.icons,
        'level': a.level,
        if (a.extra.isNotEmpty)
          'extra': {for (final k in _sortedStrings(a.extra.keys)) k: a.extra[k]},
        if (a.placements.isNotEmpty)
          'placements': {
            for (final k in _sortedStrings(a.placements.keys))
              k: {
                'x': numToJson(a.placements[k]!.x) ?? 0,
                'y': numToJson(a.placements[k]!.y) ?? 0,
                'status': a.placements[k]!.status,
              },
          },
      },
  ]);
  return m;
}

MapViews viewsFromJson(Object? v) {
  final m = _obj(v) ?? const {};
  final hidden = m['hiddenElements'];
  return MapViews(
    visibility: hidden is List
        ? ElementVisibility(hidden: {
            for (final h in _strings(hidden)) ?_enum(MapElementClass.values, h),
          })
        : null,
    queries: [
      for (final q in _objs(m['queries']))
        SavedQuery(
          id: _str(q['id']) ?? newMmapId(),
          name: _str(q['name']) ?? '',
          query: queryFromJson(q['query']),
        ),
    ],
    slides: [
      for (final s in _objs(m['slides']))
        MapSlide(
          id: _str(s['id']) ?? newMmapId(),
          name: _str(s['name']) ?? '',
          topicId: _str(s['topic']),
          viewIndex: _int(s['viewIndex']) ?? 0,
          offsetX: _double(s['offsetX']),
          offsetY: _double(s['offsetY']),
          scale: _double(s['scale']),
        ),
    ],
    analyses: [
      for (final a in _objs(m['analyses']))
        AnalysisView(
          name: _str(a['name']) ?? '',
          type: _enum(AnalysisType.values, a['type']) ?? AnalysisType.segmented,
          settings: _str(a['settings']) ?? 'markertype=quadrants',
          x: _axisFromJson(a['x']),
          y: _axisFromJson(a['y']),
          areas: a['areas'] is List ? _strings(a['areas']) : null,
          icons: a['icons'] is List ? _strings(a['icons']) : null,
          level: _str(a['level']) ?? ':::::::',
          extra: {
            for (final e in (_obj(a['extra']) ?? const {}).entries)
              if (e.value is String) e.key: e.value as String,
          },
          placements: {
            for (final e in (_obj(a['placements']) ?? const {}).entries)
              if (_obj(e.value) case final p?)
                e.key: AnalysisPlacement(
                  x: _double(p['x']) ?? 50,
                  y: _double(p['y']) ?? 50,
                  status: _str(p['status']) ?? AnalysisPlacement.inUse,
                ),
          },
        ),
    ],
  );
}

/// Map-Kalender: `days` wie im .mmap-Format, `workHours`.
Map<String, Object?> calendarToJson(MapCalendar c) =>
    {'days': c.encode(), 'workHours': c.workHours};

MapCalendar? calendarFromJson(Object? v) {
  final c = _obj(v);
  if (c == null) return null;
  return MapCalendar.decode(_str(c['days']), '${_int(c['workHours']) ?? 8}');
}

/// Das Map-Objekt (ohne Medienverzeichnis).
Map<String, Object?> mapToJson(MindMap map) {
  final m = <String, Object?>{'root': topicToJsonMerged(map.root)};
  _put(m, 'floating', [for (final f in map.floatingTopics) topicToJsonMerged(f)]);
  _put(m, 'relationships', [for (final r in map.relationships) relationshipToJson(r)]);
  _put(m, 'boundaries', [for (final b in map.boundaries) boundaryToJson(b)]);
  _put(m, 'metadata', metadataToJson(map.metadata));
  if (map.backgroundColor != null) {
    m['background'] = colorToJson(map.backgroundColor!);
  }
  final bg = map.backgroundImage;
  if (bg != null) {
    m['backgroundImage'] = {
      'media': bg.binId,
      'tile': bg.tile.name,
      'transparency': ?bg.transparency,
    };
  }
  _put(m, 'design', map.designId);
  if (map.style != null) m['style'] = mapStyleToJson(map.style!);
  if (map.markerList != null) m['markers'] = markerListToJson(map.markerList!);
  final tags = map.tagColors.keys.toList()..sort();
  _put(m, 'tagColors', {for (final k in tags) k: colorToJson(map.tagColors[k]!)});
  if (map.taskHighlights) m['taskHighlights'] = true;
  _put(m, 'taskHighlightColors', taskHighlightColorsToJson(map.taskHighlightColors));
  final cal = map.calendar;
  if (cal != null) m['calendar'] = calendarToJson(cal);
  _put(m, 'views', viewsToJson(map.views));
  return m;
}

/// Farben der Aufgaben-Hervorhebung: je Zustand die Farbe, false = nicht
/// hervorheben; null bei Standardfarben (Schlüssel entfällt).
Map<String, Object?>? taskHighlightColorsToJson(TaskHighlightColors c) =>
    c.isStandard
        ? null
        : {
            for (final k in TaskHighlightKind.values)
              k.name: c.colorOf(k) == null ? false : colorToJson(c.colorOf(k)!),
          };

/// Gegenstück zu [taskHighlightColorsToJson] (fehlt ein Zustand:
/// Standardfarbe).
TaskHighlightColors taskHighlightColorsFromJson(Object? v) {
  final o = _obj(v);
  if (o == null) return TaskHighlightColors.standard;
  var c = TaskHighlightColors.standard;
  for (final k in TaskHighlightKind.values) {
    final x = o[k.name];
    if (x == false) {
      c = c.withColor(k, null);
    } else if (colorFromJson(x) case final argb?) {
      c = c.withColor(k, argb);
    }
  }
  return c;
}

/// Liest das Map-Objekt; Medien löst der Aufrufer auf.
MindMap mapFromJson(Map<String, Object?> m, {String? fallbackTitle}) {
  final ids = <String>{};
  final rootJson = _obj(m['root']);
  final root = rootJson == null
      ? Topic(id: newMmapId(), text: fallbackTitle ?? 'Hauptthema')
      : topicFromJson(m['root'], ids);
  final map = MindMap(root: root)
    ..floatingTopics = [for (final f in _objs(m['floating'])) topicFromJson(f, ids)]
    ..relationships = [for (final r in _objs(m['relationships'])) relationshipFromJson(r)]
    ..boundaries = [
      for (final b in _objs(m['boundaries'])) boundaryFromJson(b, ids),
    ]
    ..metadata = metadataFromJson(m['metadata'])
    ..backgroundColor = colorFromJson(m['background'])
    ..backgroundImage = switch (_obj(m['backgroundImage'])) {
      final b? when _str(b['media']) != null => MapBackgroundImage(
          binId: _str(b['media'])!,
          tile: _enum(BackgroundTile.values, b['tile']) ?? BackgroundTile.center,
          transparency: _int(b['transparency']),
        ),
      _ => null,
    }
    ..designId = _str(m['design'])
    ..style = m['style'] is Map ? mapStyleFromJson(m['style']) : null
    ..markerList = _obj(m['markers']) == null ? null : markerListFromJson(_obj(m['markers'])!)
    ..taskHighlights = _bool(m['taskHighlights'])
    ..taskHighlightColors = taskHighlightColorsFromJson(m['taskHighlightColors'])
    ..calendar = calendarFromJson(m['calendar'])
    ..views = viewsFromJson(m['views']);
  final tags = _obj(m['tagColors']) ?? const {};
  for (final e in tags.entries) {
    final c = colorFromJson(e.value);
    if (c != null) map.tagColors[e.key] = c;
  }
  return map;
}
