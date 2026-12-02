// Merkmale einer Map, die ein Dateiformat tragen kann oder nicht – Grundlage
// der Verlustliste („3 Termine, 1 Anmerkung") und der Rundlauf-Tests.
//
// Jedes Merkmal kann (a) gezählt werden ([countFeature]) und (b) als
// Fingerabdruck verglichen werden ([featurePrints]). Der Test-Bausatz unter
// `test/formats/_shared/` schreibt eine Map in ein Format, liest sie zurück
// und verlangt: Genau die Merkmale, deren Fingerabdruck sich ändert, stehen in
// `MapFormat.losses`. Die Merkmale sind deshalb unabhängig voneinander
// geschnitten (Text, Notiz, Symbol … je Zweig; Zweige werden über ihre
// Lage im Baum zugeordnet, nicht über IDs – Formate dürfen IDs neu vergeben).

import 'dart:convert';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../notes_xhtml.dart';

/// Ein Merkmal mit deutscher Bezeichnung (Einzahl/Mehrzahl).
enum MapFeature {
  structure('Zweig', 'Zweige', FeatureScope.map),
  text('veränderter Zweigtext', 'veränderte Zweigtexte'),
  floatingTopics('freier Zweig', 'freie Zweige', FeatureScope.map),
  callouts('Anmerkung', 'Anmerkungen'),
  notes('Notiz', 'Notizen'),
  noteFormatting('Notiz-Formatierung', 'Notiz-Formatierungen'),
  textFormatting('Zeichenformat', 'Zeichenformate'),
  hyperlinks('Link', 'Links'),
  attachments('Anhang', 'Anhänge'),
  images('Bild', 'Bilder'),
  icons('Symbol', 'Symbole'),
  tags('Tag', 'Tags'),
  progress('Fortschrittsangabe', 'Fortschrittsangaben'),
  priority('Priorität', 'Prioritäten'),
  dates('Termin', 'Termine'),
  durations('Dauer-/Aufwandsangabe', 'Dauer-/Aufwandsangaben'),
  resources('Ressource', 'Ressourcen'),
  milestones('Meilenstein', 'Meilensteine'),
  properties('Eigenschaft', 'Eigenschaften'),
  formulas('Formel', 'Formeln'),
  colors('Zweigfarbe', 'Zweigfarben'),
  shapes('Zweigform', 'Zweigformen'),
  layouts('Anordnung', 'Anordnungen'),
  collapsed('eingeklappter Zweig', 'eingeklappte Zweige'),
  filter('Filterzustand', 'Filterzustände'),
  positions('Position', 'Positionen'),
  numbering('Nummerierung', 'Nummerierungen'),
  branchStyle('Linien-/Abstandswert', 'Linien-/Abstandswerte'),
  relationships('Verbindung', 'Verbindungen', FeatureScope.link),
  relationshipStyle('Verbindungsformat', 'Verbindungsformate', FeatureScope.link),
  dependencies('Abhängigkeit', 'Abhängigkeiten', FeatureScope.link),
  boundaries('Umrandung', 'Umrandungen', FeatureScope.link),
  boundaryStyle('Umrandungsformat', 'Umrandungsformate', FeatureScope.link),
  metadata('Dokumenteigenschaft', 'Dokumenteigenschaften', FeatureScope.map),
  mapStyle('Map-Design', 'Map-Designs', FeatureScope.map),
  markerList('Markierungsliste', 'Markierungslisten', FeatureScope.map),

  // Welle 3: Funktionen, die viele Formate nicht tragen – sie müssen im
  // Verlust-Dialog genannt werden.
  moreLinks('weiterer Link', 'weitere Links'),
  labels('Beschriftung', 'Beschriftungen'),
  reminders('Erinnerung', 'Erinnerungen'),
  comments('Kommentar', 'Kommentare'),
  smartFill('Smart-Fill-Regel', 'Smart-Fill-Regeln'),
  rollups('Aufrollen-Zweig', 'Aufrollen-Zweige'),
  resourceLoads('Ressourcenbelastung', 'Ressourcenbelastungen'),
  summaries('Zusammenfassung', 'Zusammenfassungen', FeatureScope.link),
  slides('Folie', 'Folien', FeatureScope.map),
  savedQueries('gespeicherte Abfrage', 'gespeicherte Abfragen', FeatureScope.map),
  analyses('Analyseansicht', 'Analyseansichten', FeatureScope.map),
  elementVisibility('Ein-/Ausblenden-Einstellung', 'Ein-/Ausblenden-Einstellungen', FeatureScope.map),
  customIcons('Bild eines eigenen Symbols', 'Bilder eigener Symbole', FeatureScope.map),
  backgroundImage('Hintergrundbild', 'Hintergrundbilder', FeatureScope.map),
  calendar('Map-Kalender', 'Map-Kalender', FeatureScope.map);

  const MapFeature(this.one, this.many, [this.scope = FeatureScope.topic]);

  /// Bezeichnung für 1 bzw. mehrere.
  final String one;
  final String many;

  /// Art des Merkmals für den Vergleich (Map, je Zweig, je Verbindung).
  final FeatureScope scope;

  /// „3 Termine", „1 Anmerkung".
  String counted(int n) => '$n ${n == 1 ? one : many}';

  /// Alle Merkmale (für Formate, die verlustfrei sind).
  static Set<MapFeature> get all => values.toSet();

  /// Was jedes Format mindestens trägt: Baum und Texte.
  static const basic = {structure, text};
}

/// Ein Verlust beim Speichern: Merkmal, Anzahl, optional Erklärung.
class FormatLoss {
  const FormatLoss(this.feature, this.count, {this.note});

  final MapFeature feature;
  final int count;

  /// Zusatz für den Dialog, z. B. „werden zu Hauptzweigen".
  final String? note;

  /// „3 Termine" bzw. „2 freie Zweige (werden zu Hauptzweigen)".
  String get text =>
      note == null ? feature.counted(count) : '${feature.counted(count)} ($note)';

  @override
  String toString() => text;
}

/// „3 Termine, 1 Anmerkung" (leer = nichts geht verloren).
String describeLosses(List<FormatLoss> losses) =>
    losses.map((l) => l.text).join(', ');

/// Verluste für alle genutzten Merkmale außerhalb von [kept].
List<FormatLoss> lossesOutside(MindMap map, Set<MapFeature> kept) => [
      for (final f in MapFeature.values)
        if (!kept.contains(f))
          if (countFeature(map, f) case final n when n > 0) FormatLoss(f, n),
    ];

// ---------------------------------------------------------------- Zählen

/// Wie oft [map] das Merkmal [f] nutzt (Zweige, Einträge …).
int countFeature(MindMap map, MapFeature f) {
  final topics = _allTopics(map).toList();
  int where(bool Function(Topic t) test) => topics.where(test).length;
  switch (f) {
    case MapFeature.structure:
      return map.root.descendants.length + 1;
    case MapFeature.text:
      return where((t) => t.text.isNotEmpty);
    case MapFeature.floatingTopics:
      return map.floatingTopics.length;
    case MapFeature.callouts:
      return topics.fold(0, (n, t) => n + t.callouts.length);
    case MapFeature.notes:
      return where((t) => _plainNote(t).isNotEmpty);
    case MapFeature.noteFormatting:
      return where((t) => noteHasFormatting(t.notesXhtml));
    case MapFeature.textFormatting:
      return where((t) => _fontValue(t).isNotEmpty);
    case MapFeature.hyperlinks:
      return where((t) => t.hyperlink != null);
    case MapFeature.moreLinks:
      return topics.fold(0, (n, t) => n + t.moreLinks.length);
    case MapFeature.labels:
      return where((t) => t.label?.isNotEmpty ?? false);
    case MapFeature.reminders:
      return where((t) => t.reminder != null);
    case MapFeature.comments:
      return topics.fold(0, (n, t) => n + t.comments.length);
    case MapFeature.smartFill:
      return topics.fold(0, (n, t) => n + t.smartFill.length);
    case MapFeature.rollups:
      return where((t) => t.task.rollup);
    case MapFeature.resourceLoads:
      return topics.fold(0, (n, t) => n + t.task.resourceLoads.length);
    case MapFeature.summaries:
      return map.boundaries.where((b) => b.summary != null).length;
    case MapFeature.slides:
      return map.views.slides.length;
    case MapFeature.savedQueries:
      return map.views.queries.length;
    case MapFeature.analyses:
      return map.views.analyses.length;
    case MapFeature.elementVisibility:
      return map.views.visibility.isCustomized ? 1 : 0;
    case MapFeature.customIcons:
      return map.customIcons.length;
    case MapFeature.backgroundImage:
      return map.backgroundImage == null ? 0 : 1;
    case MapFeature.calendar:
      return _calendarValue(map).isEmpty ? 0 : 1;
    case MapFeature.attachments:
      return topics.fold(0, (n, t) => n + t.attachments.length);
    case MapFeature.images:
      return where((t) => t.image != null);
    case MapFeature.icons:
      return topics.fold(0, (n, t) => n + t.icons.length);
    case MapFeature.tags:
      return topics.fold(0, (n, t) => n + t.tags.length);
    case MapFeature.progress:
      return where((t) => t.task.percentage != null);
    case MapFeature.priority:
      return where((t) => t.task.priority != null);
    case MapFeature.dates:
      return where((t) => t.task.startDate != null || t.task.dueDate != null);
    case MapFeature.durations:
      return where((t) =>
          t.task.durationMinutes != null || t.task.effortMinutes != null);
    case MapFeature.resources:
      return topics.fold(0, (n, t) => n + t.task.resources.length);
    case MapFeature.milestones:
      return where((t) => t.task.milestone);
    case MapFeature.properties:
      return topics.fold(0, (n, t) => n + t.properties.length);
    case MapFeature.formulas:
      return topics.fold(0, (n, t) => n + t.formulas.length);
    case MapFeature.colors:
      return where((t) => t.fillColor != null || t.lineColor != null);
    case MapFeature.shapes:
      return where((t) => t.shape != TopicShape.inherit);
    case MapFeature.layouts:
      return where((t) => t.layout != TopicLayout.inherit);
    case MapFeature.collapsed:
      return where((t) => t.collapsed);
    case MapFeature.filter:
      return where((t) => t.hidden || t.faded || t.ignoreFilters);
    case MapFeature.positions:
      return where((t) => t.offsetX != null || t.offsetY != null || t.offsetPinned);
    case MapFeature.numbering:
      return where((t) => t.numbering != null);
    case MapFeature.branchStyle:
      return where((t) => _branchValue(t).isNotEmpty);
    case MapFeature.relationships:
      return map.relationships.where((r) => r.dependency == null).length;
    case MapFeature.relationshipStyle:
      return map.relationships.where((r) => _relStyle(r).isNotEmpty).length;
    case MapFeature.dependencies:
      return map.relationships.where((r) => r.dependency != null).length;
    case MapFeature.boundaries:
      return map.boundaries.length;
    case MapFeature.boundaryStyle:
      return map.boundaries.where((b) => _boundaryStyle(b).isNotEmpty).length;
    case MapFeature.metadata:
      final m = map.metadata;
      return [m.title, m.author, m.company, m.keywords, m.description, m.created]
          .where((v) => v != null && '$v'.isNotEmpty)
          .length;
    case MapFeature.mapStyle:
      return _mapStyleValue(map).isEmpty ? 0 : 1;
    case MapFeature.markerList:
      return _markerListValue(map).isEmpty ? 0 : 1;
  }
}

// ---------------------------------------------------------------- Fingerabdruck

/// Art eines Merkmals für den Vergleich.
enum FeatureScope {
  /// Ganzer Wert der Map (Baumform, Design …).
  map,

  /// Ein Wert je Zweig (Schlüssel = Lage im Baum, z. B. `r/0/2`).
  topic,

  /// Ein Wert je Verbindung bzw. Umrandung (Schlüssel = Lage der Zweige).
  link,
}

/// Lage jedes Zweigs: `r` = Hauptthema, `r/0/2` = Kinder per Index,
/// `f1/0` = freie Zweige, `r/0~c0` = Anmerkung 0 am Zweig `r/0`.
Map<Topic, String> topicPaths(MindMap map) {
  final out = Map<Topic, String>.identity();
  void walk(Topic t, String path) {
    out[t] = path;
    for (var i = 0; i < t.callouts.length; i++) {
      walk(t.callouts[i], '$path~c$i');
    }
    for (var i = 0; i < t.children.length; i++) {
      walk(t.children[i], '$path/$i');
    }
  }

  walk(map.root, 'r');
  for (var i = 0; i < map.floatingTopics.length; i++) {
    walk(map.floatingTopics[i], 'f$i');
  }
  return out;
}

/// Fingerabdruck eines Merkmals: Schlüssel → Wert (leere Werte fehlen).
Map<String, String> featurePrints(MindMap map, MapFeature f,
    {Map<Topic, String>? paths}) {
  final p = paths ?? topicPaths(map);
  final media = map.media;
  final out = <String, String>{};
  void put(String key, String value) {
    if (value.isNotEmpty) out[key] = value;
  }

  switch (f.scope) {
    case FeatureScope.map:
      put('', switch (f) {
        MapFeature.structure => _shape(map.root),
        MapFeature.floatingTopics =>
          map.floatingTopics.map(_subtreeText).join(' | '),
        MapFeature.metadata => _metadataValue(map),
        MapFeature.mapStyle => _mapStyleValue(map),
        MapFeature.markerList => _markerListValue(map),
        MapFeature.slides => _slidesValue(map, p),
        MapFeature.savedQueries => _queriesValue(map),
        MapFeature.analyses => _analysesValue(map, p),
        MapFeature.elementVisibility => map.views.visibility.isCustomized
            ? (map.views.visibility.hidden.map((c) => c.name).toList()..sort())
                .join(',')
            : '',
        MapFeature.customIcons => (map.customIcons.entries
                .map((e) => '${e.key}=${_hash(e.value)}')
                .toList()
              ..sort())
            .join(','),
        MapFeature.backgroundImage => map.backgroundImage == null
            ? ''
            : '${_hash(media?.read(map.backgroundImage!.binId))}|'
                '${map.backgroundImage!.tile.name}|'
                '${map.backgroundImage!.transparency ?? 0}',
        MapFeature.calendar => _calendarValue(map),
        _ => '',
      });
    case FeatureScope.topic:
      for (final e in p.entries) {
        put(e.value, _topicValue(e.key, f, media));
      }
    case FeatureScope.link:
      final byId = <String, String>{
        for (final e in p.entries) e.key.id: e.value,
      };
      if (f == MapFeature.boundaries ||
          f == MapFeature.boundaryStyle ||
          f == MapFeature.summaries) {
        final groups = <String, List<String>>{};
        for (final b in map.boundaries) {
          final at = byId[b.topicId] ?? '?';
          final value = switch (f) {
            MapFeature.boundaries => 'Umrandung',
            MapFeature.summaries =>
              b.summary == null ? '' : _subtreeText(b.summary!),
            _ => _boundaryStyle(b),
          };
          if (value.isEmpty && f == MapFeature.summaries) continue;
          (groups[at] ??= []).add(value);
        }
        for (final g in groups.entries) {
          put(g.key, (g.value..sort()).join(';'));
        }
      } else {
        final groups = <String, List<String>>{};
        for (final r in map.relationships) {
          final isDep = r.dependency != null;
          final value = switch (f) {
            MapFeature.relationships => isDep ? null : 'Verbindung "${r.label}"',
            MapFeature.dependencies => isDep ? r.dependency!.name : null,
            _ => _relStyle(r),
          };
          if (value == null) continue;
          final key = '${byId[r.fromId] ?? '?'}->${byId[r.toId] ?? '?'}';
          (groups[key] ??= []).add(value);
        }
        for (final g in groups.entries) {
          put(g.key, (g.value..sort()).join(';'));
        }
      }
  }
  return out;
}

/// Merkmale, in denen sich [after] von [before] unterscheidet.
///
/// Zweigbezogene Merkmale werden nur an Stellen verglichen, die es in beiden
/// Maps gibt (fehlt ein Zweig, meldet das [MapFeature.structure] bzw.
/// [MapFeature.floatingTopics]). [shapeOf] ersetzt [before] beim Vergleich der
/// Baumform – für Formate mit bekannter Umformung (z. B. freie Zweige werden
/// zu Hauptzweigen).
Set<MapFeature> changedFeatures(MindMap before, MindMap after,
    {MindMap? shapeOf, Set<MapFeature>? only}) {
  final pb = topicPaths(before), pa = topicPaths(after);
  final shared = pb.values.toSet().intersection(pa.values.toSet());
  final changed = <MapFeature>{};
  for (final f in only ?? MapFeature.values.toSet()) {
    final source = f == MapFeature.structure && shapeOf != null ? shapeOf : before;
    final a = featurePrints(source, f, paths: source == before ? pb : null);
    final b = featurePrints(after, f, paths: pa);
    bool keep(String key) => switch (f.scope) {
          FeatureScope.map => true,
          FeatureScope.topic => shared.contains(key),
          FeatureScope.link => key
              .split('->')
              .every((part) => part != '?' && shared.contains(part)),
        };
    final ka = {for (final e in a.entries) if (keep(e.key)) e.key: e.value};
    final kb = {for (final e in b.entries) if (keep(e.key)) e.key: e.value};
    // Werte, die ein Format beim Lesen nur ergänzt (Standards seiner Vorlage:
    // Erstelldatum, Design, Markierungsliste), sind kein Verlust.
    final gainedOnly = f.scope == FeatureScope.map && (ka[''] ?? '').isEmpty;
    if (!gainedOnly && !_mapEquals(ka, kb)) changed.add(f);
  }
  return changed;
}

/// Wie viele Stellen von [before] sich im Merkmal [f] ändern (mindestens 1)
/// – Grundlage der Zahl in „3 veränderte Zweigtexte".
int changedCount(MindMap before, MindMap after, MapFeature f) {
  if (f == MapFeature.floatingTopics) return before.floatingTopics.length;
  if (f.scope == FeatureScope.map) {
    final n = countFeature(before, f);
    return n > 0 ? n : 1;
  }
  final a = featurePrints(before, f), b = featurePrints(after, f);
  final paths = topicPaths(after).values.toSet();
  var n = 0;
  for (final e in a.entries) {
    if (b[e.key] != e.value) n++;
  }
  for (final k in b.keys) {
    if (!a.containsKey(k) && paths.contains(k.split('->').first)) n++;
  }
  return n > 0 ? n : 1;
}

/// Lesbare Unterschiede je Merkmal (für Testmeldungen), höchstens [max].
List<String> describeFeatureChanges(MindMap before, MindMap after,
    MapFeature f, {int max = 5}) {
  final a = featurePrints(before, f), b = featurePrints(after, f);
  final keys = {...a.keys, ...b.keys}.toList()..sort();
  return [
    for (final k in keys)
      if (a[k] != b[k]) '${f.name} @$k: "${a[k] ?? ''}" → "${b[k] ?? ''}"',
  ].take(max).toList();
}

bool _mapEquals(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

// ---------------------------------------------------------------- Werte

Iterable<Topic> _allTopics(MindMap map) sync* {
  Iterable<Topic> walk(Topic t) sync* {
    yield t;
    for (final c in t.callouts) {
      yield* walk(c);
    }
    for (final c in t.children) {
      yield* walk(c);
    }
  }

  yield* walk(map.root);
  for (final f in map.floatingTopics) {
    yield* walk(f);
  }
}

String _shape(Topic t) =>
    t.children.isEmpty ? '()' : '(${t.children.map(_shape).join()})';

String _subtreeText(Topic t) => t.children.isEmpty
    ? t.text
    : '${t.text}{${t.children.map(_subtreeText).join(',')}}';

String _plainNote(Topic t) {
  final n = t.notesXhtml;
  return n == null ? '' : notesToPlainText(n);
}

String _d(double? v) => v == null ? '' : _num(v);
String _num(num v) => v == v.roundToDouble() ? v.toInt().toString() : '$v';
String _c(int? argb) =>
    argb == null ? '' : argb.toRadixString(16).padLeft(8, '0');

String _fontSpec(FontSpec f) {
  final parts = [
    if (f.family != null) 'family=${f.family}',
    if (f.size != null) 'size=${_d(f.size)}',
    if (f.bold != null) 'bold=${f.bold}',
    if (f.italic != null) 'italic=${f.italic}',
    if (f.underline != null) 'underline=${f.underline}',
    if (f.strikethrough != null) 'strike=${f.strikethrough}',
    if (f.color != null) 'color=${_c(f.color)}',
  ];
  return parts.join(',');
}

String _fontValue(Topic t) {
  final base = _fontSpec(t.font);
  final ranges = [
    for (final r in t.fontRanges) '${r.from}-${r.to}:${_fontSpec(r.font)}',
  ];
  if (base.isEmpty && ranges.isEmpty) return '';
  return '$base|${ranges.join(';')}';
}

String _branchValue(Topic t) {
  final parts = [
    if (t.branchLine != null) 'line=${t.branchLine!.name}',
    if (t.width != null) 'width=${_d(t.width)}',
    if (t.childSpacing != null) 'child=${_d(t.childSpacing)}',
    if (t.siblingSpacing != null) 'sibling=${_d(t.siblingSpacing)}',
  ];
  return parts.join(',');
}

String _hash(List<int>? bytes) {
  if (bytes == null) return 'fehlt';
  // FNV-1a (32 Bit) reicht zum Erkennen veränderter Medien.
  var h = 0x811c9dc5;
  for (final b in bytes) {
    h ^= b;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return '${bytes.length}:${h.toRadixString(16)}';
}

String _topicValue(Topic t, MapFeature f, MapMedia? media) {
  final task = t.task;
  return switch (f) {
    MapFeature.text => t.text,
    MapFeature.callouts => t.callouts.map(_subtreeText).join(' | '),
    MapFeature.notes => _plainNote(t),
    MapFeature.noteFormatting =>
      noteHasFormatting(t.notesXhtml) ? 'formatiert' : '',
    MapFeature.textFormatting => _fontValue(t),
    MapFeature.hyperlinks => t.hyperlink == null
        ? ''
        : '${t.hyperlink!.url}${t.hyperlink!.absolute ? '' : ' (relativ)'}',
    MapFeature.moreLinks => [
        for (final l in t.moreLinks) '${l.url}${l.absolute ? '' : ' (relativ)'}',
      ].join(' · '),
    MapFeature.labels => t.label ?? '',
    MapFeature.reminders => t.reminder == null
        ? ''
        : [
            t.reminder!.due.toIso8601String(),
            t.reminder!.subject,
            t.reminder!.leadMinutes,
            t.reminder!.recurrence.name,
            t.reminder!.snoozeUntil?.toIso8601String() ?? '',
            t.reminder!.dismissed,
          ].join('|'),
    MapFeature.comments => [
        for (final c in t.comments)
          '${c.author}<${c.email}>@${c.dateTime.toIso8601String()}:${c.text}',
      ].join(';'),
    MapFeature.smartFill => [
        for (final r in t.smartFill) '${r.formulaText}=${_c(r.color)}',
      ].join(';'),
    MapFeature.rollups => [
        if (task.rollup) 'aufgerollt',
        if (task.computed) 'berechnet',
      ].join(','),
    MapFeature.resourceLoads => (task.resourceLoads.entries
            .map((e) => '${e.key}=${e.value}')
            .toList()
          ..sort())
        .join(','),
    MapFeature.attachments => [
        for (final a in t.attachments) '${a.name}=${_hash(media?.read(a.binId))}',
      ].join(';'),
    MapFeature.images => t.image == null
        ? ''
        : '${_hash(media?.read(t.image!.binId))} '
            '${_d(t.image!.width)}x${_d(t.image!.height)} '
            '${t.imagePosition?.name ?? ''}',
    MapFeature.icons => t.icons.join(','),
    MapFeature.tags => t.tags.join(','),
    MapFeature.progress => task.percentage?.toString() ?? '',
    MapFeature.priority => task.priority?.toString() ?? '',
    MapFeature.dates => task.startDate == null && task.dueDate == null
        ? ''
        : '${task.startDate?.toIso8601String() ?? ''}|'
            '${task.dueDate?.toIso8601String() ?? ''}',
    MapFeature.durations =>
      task.durationMinutes == null && task.effortMinutes == null
          ? ''
          : '${task.durationMinutes ?? ''}|${task.effortMinutes ?? ''}',
    MapFeature.resources => task.resources.join(','),
    MapFeature.milestones => task.milestone ? 'Meilenstein' : '',
    MapFeature.properties => [
        for (final p in t.properties) '${p.name}=${_propertyValue(p)}:${p.type}',
      ].join(';'),
    MapFeature.formulas => t.formulas.join(';'),
    MapFeature.colors => t.fillColor == null && t.lineColor == null
        ? ''
        : '${_c(t.fillColor)}|${_c(t.lineColor)}',
    MapFeature.shapes => t.shape == TopicShape.inherit ? '' : t.shape.name,
    MapFeature.layouts => t.layout == TopicLayout.inherit ? '' : t.layout.name,
    MapFeature.collapsed => t.collapsed ? 'eingeklappt' : '',
    MapFeature.filter => [
        if (t.hidden) 'ausgeblendet',
        if (t.faded) 'abgeblendet',
        if (t.ignoreFilters) 'Filter ignorieren',
      ].join(','),
    MapFeature.positions =>
      t.offsetX == null && t.offsetY == null && !t.offsetPinned
          ? ''
          : '${_d(t.offsetX)}|${_d(t.offsetY)}${t.offsetPinned ? '|frei' : ''}',
    MapFeature.numbering => t.numbering == null
        ? ''
        : '${t.numbering!.depth}:${t.numbering!.styles.join('*')}:'
            '${t.numbering!.separators.join('*')}:'
            '${t.numbering!.levelTexts.join('*')}:${t.numbering!.repeat}',
    MapFeature.branchStyle => _branchValue(t),
    _ => '',
  };
}

/// Zahlen semantisch (`48`, `48.0`, `48.` sind gleich), sonst der Text.
String _propertyValue(CustomProperty p) {
  if (p.type != 'number' && p.type != 'currency') return p.value;
  var v = p.value.trim();
  if (v.endsWith('.')) v = v.substring(0, v.length - 1);
  final d = double.tryParse(v);
  return d == null ? p.value : _num(d);
}

String _relStyle(Relationship r) {
  final parts = [
    if (r.color != null) 'color=${_c(r.color)}',
    if (r.lineShape != null) 'shape=${r.lineShape!.name}',
    if (r.startArrow != null) 'start=${r.startArrow!.name}',
    if (r.endArrow != null) 'end=${r.endArrow!.name}',
    if (r.dash != null) 'dash=${r.dash!.name}',
    if (r.lineWidth != null) 'width=${_d(r.lineWidth)}',
    if (r.control1 != null) 'c1=${_d(r.control1!.x)},${_d(r.control1!.y)}',
    if (r.control2 != null) 'c2=${_d(r.control2!.x)},${_d(r.control2!.y)}',
    if (r.autoRoute == false) 'manuell',
  ];
  return parts.join(',');
}

String _boundaryStyle(Boundary b) {
  final parts = [
    if (b.fillColor != null) 'fill=${_c(b.fillColor)}',
    if (b.lineColor != null) 'line=${_c(b.lineColor)}',
    if (b.shape != null) 'shape=${b.shape!.name}',
    if (b.dash != null) 'dash=${b.dash!.name}',
    if (b.lineWidth != null) 'width=${_d(b.lineWidth)}',
  ];
  return parts.join(',');
}

String _metadataValue(MindMap map) {
  final m = map.metadata;
  final parts = [
    if (_nonEmpty(m.title)) 'title=${m.title}',
    if (_nonEmpty(m.author)) 'author=${m.author}',
    if (_nonEmpty(m.company)) 'company=${m.company}',
    if (_nonEmpty(m.keywords)) 'keywords=${m.keywords}',
    if (_nonEmpty(m.description)) 'description=${m.description}',
    if (m.created != null) 'created=${m.created!.toIso8601String()}',
  ];
  return parts.join('|');
}

bool _nonEmpty(String? s) => s != null && s.isNotEmpty;

String _styleDefaults(TopicStyleDefaults s) => [
      _c(s.fillColor),
      _c(s.lineColor),
      _c(s.fontColor),
      _d(s.fontSize),
      s.fontFamily ?? '',
      '${s.bold ?? ''}',
      s.shape?.name ?? '',
      s.branchLine?.name ?? '',
    ].join(',');

/// Signatur der Werte von [MapStyle], die Formate schreiben (wie
/// `MapStyle.sameAs`).
String mapStyleSignature(MapStyle s) => [
      for (final d in [s.central, s.main, s.sub, s.deep, s.callout, s.floating])
        _styleDefaults(d),
      _c(s.relationshipColor),
      s.relationshipDash?.name ?? '',
      _d(s.relationshipWidth),
      s.relationshipShape?.name ?? '',
      s.relationshipStart?.name ?? '',
      s.relationshipEnd?.name ?? '',
      s.boundaryShape?.name ?? '',
      s.boundaryDash?.name ?? '',
      _d(s.boundaryWidth),
    ].join(';');

String _mapStyleValue(MindMap map) {
  final parts = [
    if (map.designId != null) 'design=${map.designId}',
    if (map.backgroundColor != null) 'background=${_c(map.backgroundColor)}',
    if (map.style != null) 'style=${mapStyleSignature(map.style!)}',
  ];
  return parts.join('|');
}

String _markerListValue(MindMap map) {
  final l = map.markerList;
  final tagColors = (map.tagColors.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key)))
      .map((e) => '${e.key}=${_c(e.value)}')
      .join(',');
  if (l == null) return tagColors.isEmpty ? '' : 'tags:$tagColors';
  String icons(List<IconMarkerDef> m) => m.map((i) => '${i.urn}=${i.name}').join(',');
  String values(List<ValueMarkerDef> m) => m.map((v) => '${v.value}=${v.name}').join(',');
  String colors(List<ColorMarkerDef> m) => m.map((c) => '${_c(c.color)}=${c.name}').join(',');
  return [
    for (final g in l.groups) '${g.name}/${g.exclusive}:${icons(g.markers)}',
    '${l.singleIconsName}:${icons(l.singleIcons)}',
    '${l.fillColorsName}:${colors(l.fillColors)}',
    '${l.textColorsName}:${colors(l.textColors)}',
    '${l.progressName}:${values(l.progress)}',
    '${l.priorityName}:${values(l.priorities)}',
    '${l.resourcesName}:${l.resources.map((r) => r.availability == null ? r.name : '${r.name}@${r.availability}').join(',')}',
    'tags:$tagColors',
  ].join('|');
}

String _calendarValue(MindMap map) {
  final c = map.calendar;
  if (c == null || c.isStandard) return '';
  return '${c.encode()}|${c.workHours}';
}

String _slidesValue(MindMap map, Map<Topic, String> paths) {
  final byId = {for (final e in paths.entries) e.key.id: e.value};
  return [
    for (final s in map.views.slides)
      '${s.name}@${s.topicId == null ? 'r' : byId[s.topicId] ?? '?'}'
          '|${_d(s.offsetX ?? 0)}|${_d(s.offsetY ?? 0)}|${_d(s.scale)}',
  ].join(';');
}

String _queriesValue(MindMap map) => [
      for (final q in map.views.queries) '${q.name}=${_querySignature(q.query)}',
    ].join(';');

String _querySignature(TopicQuery q) {
  String set(Iterable<Object> v) => (v.map((e) => '$e').toList()..sort()).join(',');
  return [
    set(q.icons), set(q.tags), set(q.priorities), set(q.percentages), //
    set(q.resources), set(q.categories), q.markersMatchAll,
    q.start.name, q.startFrom, q.startTo, q.end.name, q.endFrom, q.endTo,
    q.duration, q.durationUnit.name, q.durationCompare?.name,
    q.effort, q.effortUnit.name, q.effortCompare?.name,
    q.milestone, q.pastDue, q.atRisk, q.critical,
    set(q.properties.map((p) => p.name)), q.propertiesMatchAll,
    q.expandMatches, q.text,
  ].join('/');
}

String _analysesValue(MindMap map, Map<Topic, String> paths) {
  final byId = {for (final e in paths.entries) e.key.id: e.value};
  String axis(AnalysisAxis a) => '${a.name}:${a.high}:${a.low}:${a.highIsGood}';
  return [
    for (final a in map.views.analyses)
      [
        a.name, a.type.name, a.settings, axis(a.x), axis(a.y), //
        a.areas.join(','), a.icons.join(','), a.level,
        (a.extra.entries.map((e) => '${e.key}=${e.value}').toList()..sort())
            .join(','),
        (a.placements.entries
                .map((e) => '${byId[e.key] ?? '?'}=${_d(e.value.x)},'
                    '${_d(e.value.y)},${e.value.status}')
                .toList()
              ..sort())
            .join(','),
      ].join('|'),
  ].join(';');
}

// ---------------------------------------------------------------- Notizen

const _formatElements = {
  'b', 'strong', 'i', 'em', 'u', 's', 'strike', 'del', 'ins', 'ul', 'ol', //
  'table', 'img', 'a', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'code', 'pre',
  'blockquote', 'sup', 'sub', 'font', 'mark', 'hr',
};

final _formatStyle = RegExp(
  r'font-weight\s*:\s*(bold|[6-9]00)|font-style\s*:\s*italic|'
  r'text-decoration\s*:\s*(underline|line-through)|(^|;)\s*color\s*:|'
  r'background(-color)?\s*:|font-size\s*:|font-family\s*:',
  caseSensitive: false,
);

/// Hat die Notiz Formatierung über reinen Text hinaus (fett, Listen,
/// Tabellen, Farben …)? Absätze und Zeilenumbrüche zählen nicht.
bool noteHasFormatting(String? xhtml) {
  if (xhtml == null || xhtml.isEmpty) return false;
  try {
    final frag = XmlDocumentFragment.parse(xhtml);
    for (final e in frag.descendantElements) {
      if (_formatElements.contains(e.name.local.toLowerCase())) return true;
      final style = e.getAttribute('style');
      if (style != null && _formatStyle.hasMatch(style)) return true;
    }
    return false;
  } on XmlException {
    return false;
  }
}

/// Kurzer, stabiler Text eines Werts für Fingerabdrücke anderer Pakete.
String stableJson(Object? value) => jsonEncode(value);
