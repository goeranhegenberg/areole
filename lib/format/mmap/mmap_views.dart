// Ansichtsdaten der .mmap lesen und patchen (wie Referenz 17, per COM und
// aus Vorlagen der Referenz gewonnen):
//
// - Ein-/Ausblenden: `ap:DocumentGroup/ap:VisibilityStyle` – weicht ein Wert
//   von der Vorgabe ab, schreibt die Referenz alle 24 Attribute, sonst gar
//   kein Element.
// - Gespeicherte Abfragen: `ap:Map/ap:FiltersGroup/ap:NamedTopicFilterGroup`
//   (GroupName, Id, MarkerCriteriaGroup, TaskCriteriaGroup, MatchCriteria).
// - „Filter ignorieren": `ap:Topic/ap:FilterSettings IgnoreFilters`.
// - Folien: `ap:NamedViewGroup/ap:NamedView` (der erste Eintrag ist die
//   unsichtbare Grundansicht, danach die Folien in ihrer Reihenfolge) und je
//   Folie `ap:MapViewGroup ViewIndex=n` mit `ap:VisibleRoot` (Zweig der
//   Folie, fehlt beim Hauptthema).
// - Analyseansichten (Add-in der Referenz): `cor:Custom` am Hauptthema
//   (`…/viewdata/<i>`, Ende = `@@notfound@@`), am Zweig (`…/topicdata/<i>`
//   mit `analyticscoord="x;y"`, `analyticsstatus`) und an `ap:Map`
//   (`…/analytic`, `tabindex`).
//
// Wie überall: Modell mit dem aus der Ausgabe gelesenen Stand vergleichen,
// nur bei Änderungen patchen – unveränderte Dateien bleiben byte-nah gleich.

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_ids.dart';
import 'mmap_xml.dart';

// ---------------------------------------------------------------------------
// Ein-/Ausblenden
// ---------------------------------------------------------------------------

/// Attribut je Elementklasse (Zuordnung per COM/Vorschau geprüft).
const visibilityAttributes = {
  MapElementClass.icons: 'HideIcons',
  MapElementClass.tags: 'HideTextLabelMarkers',
  MapElementClass.images: 'HideImages',
  MapElementClass.taskInfo: 'HideTaskInformation',
  MapElementClass.notesIcons: 'HideNotesIcons',
  MapElementClass.linkIcons: 'HideHyperlinkIcons',
  MapElementClass.slideIcons: 'HideSheetIcons',
  MapElementClass.formulaIcons: 'HideFormulaIcons',
  MapElementClass.reminders: 'HideMapMinderIcons',
  MapElementClass.attachments: 'HideAttachmentIcons',
  MapElementClass.labels: 'HideBookmarkIcons',
  MapElementClass.comments: 'HideTopicComments',
  MapElementClass.tagGroupNames: 'HideTextLabelGroupName',
  MapElementClass.revision: 'HideMapVersionNumber',
  MapElementClass.topicPins: 'HideTopicPins',
  MapElementClass.callouts: 'HideCalloutFloatingTopics',
  MapElementClass.relationships: 'HideRelationships',
  MapElementClass.floatingTopics: 'HideLabelFloatingTopics',
};

/// Alle Attribute von `ap:VisibilityStyle` mit XSD-Vorgabe, in der
/// Reihenfolge der Referenz.
const _visibilityDefaults = <(String, bool)>[
  ('HideRelationships', false),
  ('HideCodeIcons', false),
  ('HideCalloutFloatingTopics', false),
  ('HideLabelFloatingTopics', false),
  ('HideControlStrip', false),
  ('HideTaskInformation', false),
  ('HideTaskInformationYear', true),
  ('HideMapVersionNumber', true),
  ('HideImages', false),
  ('HideTopicPins', false),
  ('HideBookmarkIcons', false),
  ('HideCommentsIcons', false),
  ('HideNotesIcons', false),
  ('HideHyperlinkIcons', false),
  ('HideIcons', false),
  ('HideMapMinderIcons', false),
  ('HideTopicTags', false),
  ('HideAttachmentIcons', false),
  ('HideTextLabelMarkers', false),
  ('HideTextLabelGroupName', false),
  ('HideTopicComments', false),
  ('ShowMiniView', true),
  ('HideSheetIcons', false),
  ('HideFormulaIcons', false),
];

ElementVisibility readVisibility(XmlElement mapEl) {
  final v = apPath(mapEl, ['DocumentGroup', 'VisibilityStyle']);
  final hidden = <MapElementClass>{};
  for (final c in MapElementClass.values) {
    final attr = visibilityAttributes[c]!;
    final def = _visibilityDefaults.firstWhere((d) => d.$1 == attr).$2;
    if (parseMmBool(v?.getAttribute(attr)) ?? def) hidden.add(c);
  }
  return ElementVisibility(hidden: hidden);
}

void _patchVisibility(XmlElement out, ElementVisibility model) {
  if (model.sameAs(readVisibility(out))) return;
  final dg = ensureApChild(
    out,
    'DocumentGroup',
    mapChildOrder,
    create: () => newAp('DocumentGroup'),
  );
  var v = apChild(dg, 'VisibilityStyle');
  final fresh = v == null;
  v ??= newAp('VisibilityStyle', {'Dirty': dirtyTrue});
  final mine = {
    for (final e in visibilityAttributes.entries)
      e.value: model.isHidden(e.key),
  };
  // Wie die Referenz: alle Attribute ausschreiben (in ihrer Reihenfolge).
  final values = <String, String>{};
  for (final (name, def) in _visibilityDefaults) {
    final own = mine[name];
    final value = own != null
        ? formatMmBool(own)
        : v.getAttribute(name) ??
              (fresh && name == 'ShowMiniView' ? 'false' : formatMmBool(def));
    values[name] = value;
  }
  for (final name in values.keys) {
    v.removeAttribute(name);
  }
  v.setAttribute('Dirty', dirtyTrue);
  for (final e in values.entries) {
    v.setAttribute(e.key, e.value);
  }
  // Alles auf Vorgabe (die Mini-Ansicht zählt nicht): kein Element.
  final allDefault = _visibilityDefaults.every(
    (d) => d.$1 == 'ShowMiniView' || values[d.$1] == formatMmBool(d.$2),
  );
  if (allDefault) {
    dg.children.remove(v);
  } else if (fresh) {
    insertOrdered(dg, v, documentGroupChildOrder);
  }
}

// ---------------------------------------------------------------------------
// Gespeicherte Abfragen
// ---------------------------------------------------------------------------

String _cap(String s) => s[0].toUpperCase() + s.substring(1);
String _decap(String s) => s[0].toLowerCase() + s.substring(1);

String _dateUrn(QueryDate d) => '$kUrn${_cap(d.name)}';
QueryDate _date(String? urn) {
  if (urn == null || !urn.startsWith(kUrn)) return QueryDate.notUsed;
  final n = _decap(urn.substring(kUrn.length));
  return QueryDate.values.firstWhere(
    (d) => d.name == n,
    orElse: () => QueryDate.notUsed,
  );
}

String _unitUrn(QueryDurationUnit u) => '$kUrn${_cap(u.name)}';
QueryDurationUnit _unit(String? urn) {
  final n = urn == null || !urn.startsWith(kUrn)
      ? 'hour'
      : _decap(urn.substring(kUrn.length));
  return QueryDurationUnit.values.firstWhere(
    (u) => u.name == n,
    orElse: () => QueryDurationUnit.hour,
  );
}

String _compareUrn(QueryCompare c) => '$kUrn${_cap(c.name)}';
QueryCompare? _compare(String? urn) {
  if (urn == null || !urn.startsWith(kUrn)) return null;
  final n = _decap(urn.substring(kUrn.length));
  for (final c in QueryCompare.values) {
    if (c.name == n) return c;
  }
  return null;
}

SavedQuery _readQuery(XmlElement g) {
  final id =
      apChild(g, 'Id')?.getAttribute('Guid') ??
      g.getAttribute('UniqueIndex') ??
      '';
  final q = TopicQuery();
  final markers = apChild(g, 'MarkerCriteriaGroup');
  for (final i in apChildren(markers, 'IconMarkerCriteria')) {
    final type = i.getAttribute('StockIconType');
    if (parseMmBool(i.getAttribute('UseStockIcon')) != false && type != null) {
      q.icons.add(type);
    }
  }
  for (final l in apChildren(apChild(markers, 'TextLabels'), 'TextLabel')) {
    final n = l.getAttribute('TextLabelName');
    if (n != null) q.tags.add(n);
  }
  final task = apChild(g, 'TaskCriteriaGroup');
  for (final p in apChildren(task, 'TaskPriority')) {
    final v = p.getAttribute('TaskPriority') ?? '';
    final n = int.tryParse(v.replaceAll(RegExp(r'\D'), ''));
    if (n != null) q.priorities.add(n);
  }
  for (final p in apChildren(task, 'TaskPercentage')) {
    final n = parseMmInt(p.getAttribute('TaskPercentage'));
    if (n != null) q.percentages.add(n);
  }
  for (final r in apChildren(task, 'TaskResourceName')) {
    final n = r.getAttribute('Name');
    if (n != null) q.resources.add(n);
  }
  for (final r in apChildren(task, 'TaskCategoryName')) {
    final n = r.getAttribute('Name');
    if (n != null) q.categories.add(n);
  }
  final time = apChild(task, 'TaskTimeCriteria');
  if (time != null) {
    q
      ..start = _date(time.getAttribute('StartDateCriteria'))
      ..startFrom = parseMmDate(time.getAttribute('StartFromDate'))
      ..startTo = parseMmDate(time.getAttribute('StartToDate'))
      ..end = _date(time.getAttribute('EndDateCriteria'))
      ..endFrom = parseMmDate(time.getAttribute('EndFromDate'))
      ..endTo = parseMmDate(time.getAttribute('EndToDate'))
      ..duration = parseMmInt(time.getAttribute('Duration'))
      ..durationUnit = _unit(time.getAttribute('DurationUnit'))
      ..durationCompare = _compare(
        time.getAttribute('DurationComparisonCriteria'),
      )
      ..effort = parseMmInt(time.getAttribute('Effort'))
      ..effortUnit = _unit(time.getAttribute('EffortUnit'))
      ..effortCompare = _compare(time.getAttribute('EffortComparisonCriteria'))
      ..milestone = parseMmBool(time.getAttribute('MilestoneCriteria')) ?? false
      ..pastDue = parseMmBool(time.getAttribute('PastDueCriteria')) ?? false
      ..atRisk = parseMmBool(time.getAttribute('AtRiskCriteria')) ?? false
      ..critical = parseMmBool(time.getAttribute('IsCriticalCriteria')) ?? false;
  }
  final match = apChild(g, 'MatchCriteria');
  if (match != null) {
    final bits = parseMmInt(match.getAttribute('TopicPropertyCriteria')) ?? 0;
    for (final p in QueryProperty.values) {
      if (bits & p.bit != 0) q.properties.add(p);
    }
    q
      ..propertiesMatchAll =
          match.getAttribute('TopicPropertyMatchOption') == '${kUrn}MatchAll'
      ..markersMatchAll =
          match.getAttribute('MapMarkerMatchOption') == '${kUrn}MatchAll'
      ..expandMatches = parseMmBool(match.getAttribute('ExpandMatches')) ?? true
      ..text = match.getAttribute('TopicText') ?? '';
  }
  return SavedQuery(
    id: id,
    name: apChild(g, 'GroupName')?.getAttribute('Name') ?? '',
    query: q,
    source: g,
  );
}

List<SavedQuery> readQueries(XmlElement mapEl) => [
  for (final g in apChildren(
    apChild(mapEl, 'FiltersGroup'),
    'NamedTopicFilterGroup',
  ))
    _readQuery(g),
];

XmlElement _buildQuery(SavedQuery s) {
  final src = s.source is XmlElement ? s.source as XmlElement : null;
  final q = s.query;
  final g = newAp('NamedTopicFilterGroup', {'UniqueIndex': s.id});
  g.children
    ..add(newAp('GroupName', {'Dirty': bitsetZero, 'Name': s.name}))
    ..add(newAp('Id', {'Dirty': bitsetZero, 'Guid': s.id}));

  // Markierungen (Farb-Markierungen und eigene Symbole der Quelle bleiben).
  final srcMarkers = apChild(src, 'MarkerCriteriaGroup');
  final markers = newAp('MarkerCriteriaGroup');
  for (final local in ['FillColor', 'TextColor']) {
    for (final e in apChildren(srcMarkers, local)) {
      markers.children.add(e.copy());
    }
  }
  if (q.tags.isNotEmpty) {
    markers.children.add(
      newAp('TextLabels', {'Dirty': bitsetZero})..children.addAll([
        for (final t in q.tags) newAp('TextLabel', {'TextLabelName': t}),
      ]),
    );
  }
  for (final e in apChildren(srcMarkers, 'IconMarkerCriteria')) {
    if (parseMmBool(e.getAttribute('UseStockIcon')) == false) {
      markers.children.add(e.copy());
    }
  }
  for (final i in q.icons) {
    markers.children.add(
      newAp('IconMarkerCriteria', {
        'Dirty': bitsetZero,
        'UseStockIcon': 'true',
        'StockIconType': i,
      }),
    );
  }
  if (markers.children.isNotEmpty) g.children.add(markers);

  // Aufgabeninfo.
  final task = newAp('TaskCriteriaGroup');
  for (final p in q.priorities.toList()..sort()) {
    task.children.add(
      newAp('TaskPriority', {
        'TaskPriority': '${kUrn}Prio$p',
        'Dirty': bitsetZero,
      }),
    );
  }
  for (final p in q.percentages.toList()..sort()) {
    task.children.add(
      newAp('TaskPercentage', {'TaskPercentage': '$p', 'Dirty': bitsetZero}),
    );
  }
  for (final r in q.resources) {
    task.children.add(
      newAp('TaskResourceName', {'Dirty': bitsetZero, 'Name': r}),
    );
  }
  for (final c in q.categories) {
    task.children.add(
      newAp('TaskCategoryName', {'Dirty': bitsetZero, 'Name': c}),
    );
  }
  final usesTime =
      q.start != QueryDate.notUsed ||
      q.end != QueryDate.notUsed ||
      q.duration != null ||
      q.effort != null ||
      q.milestone ||
      q.pastDue ||
      q.atRisk ||
      q.critical;
  if (usesTime) {
    final a = <String, String>{
      'DurationUnit': _unitUrn(q.durationUnit),
      'Dirty': bitsetZero,
      'EffortUnit': _unitUrn(q.effortUnit),
      'StartDateCriteria': _dateUrn(q.start),
      'EndDateCriteria': _dateUrn(q.end),
      if (q.start == QueryDate.custom && q.startFrom != null)
        'StartFromDate': formatMmDate(q.startFrom!),
      if (q.start == QueryDate.custom && q.startTo != null)
        'StartToDate': formatMmDate(q.startTo!),
      if (q.end == QueryDate.custom && q.endFrom != null)
        'EndFromDate': formatMmDate(q.endFrom!),
      if (q.end == QueryDate.custom && q.endTo != null)
        'EndToDate': formatMmDate(q.endTo!),
      if (q.duration != null && q.durationCompare != null) ...{
        'Duration': '${q.duration}',
        'DurationComparisonCriteria': _compareUrn(q.durationCompare!),
      },
      if (q.effort != null && q.effortCompare != null) ...{
        'Effort': '${q.effort}',
        'EffortComparisonCriteria': _compareUrn(q.effortCompare!),
      },
      if (q.milestone) 'MilestoneCriteria': 'true',
      if (q.pastDue) 'PastDueCriteria': 'true',
      if (q.atRisk) 'AtRiskCriteria': 'true',
      if (q.critical) 'IsCriticalCriteria': 'true',
    };
    task.children.add(newAp('TaskTimeCriteria', a));
  }
  if (task.children.isNotEmpty) g.children.add(task);

  final review = apChild(src, 'ReviewCriteriaGroup');
  if (review != null) g.children.add(review.copy());

  var bits = 0;
  for (final p in q.properties) {
    bits |= p.bit;
  }
  g.children.add(
    newAp('MatchCriteria', {
      'TopicPropertyCriteria': '$bits',
      'Dirty': bitsetZero,
      'TopicPropertyMatchOption':
          '$kUrn${q.propertiesMatchAll ? 'MatchAll' : 'MatchAny'}',
      'MapMarkerMatchOption':
          '$kUrn${q.markersMatchAll ? 'MatchAll' : 'MatchAny'}',
      'ExpandMatches': formatMmBool(q.expandMatches),
      'TopicText': q.text,
    }),
  );
  final style = apChild(src, 'NamedStyleCriteriaGroup');
  if (style != null) g.children.add(style.copy());
  return g;
}

void _patchQueries(XmlElement out, List<SavedQuery> model) {
  final read = readQueries(out);
  var same = read.length == model.length;
  for (var i = 0; same && i < model.length; i++) {
    same = model[i].sameAs(read[i]);
  }
  if (same) return;
  final old = apChild(out, 'FiltersGroup');
  if (model.isEmpty) {
    if (old != null) out.children.remove(old);
    return;
  }
  final readById = {for (final r in read) r.id: r};
  final group = XmlElement(
    old?.name ?? XmlName.parts('FiltersGroup', prefix: 'ap', namespaceUri: apNs),
    old?.attributes.map((a) => a.copy()) ?? const [],
    const [],
    false,
  );
  for (final s in model) {
    final r = readById[s.id];
    final unchanged = r != null && r.sameAs(s) && r.source is XmlElement;
    group.children.add(
      unchanged ? (r.source as XmlElement).copy() : _buildQuery(s),
    );
  }
  if (old != null) {
    old.replace(group);
  } else {
    insertOrdered(out, group, mapChildOrder);
  }
}

// ---------------------------------------------------------------------------
// Folien
// ---------------------------------------------------------------------------

const _mapViewGroupChildOrder = [
  'ZoomFactor',
  'Selection',
  'ScrollPosition',
  'VisibleRoot',
  'GanttView',
];

XmlElement? _mapViewGroup(XmlElement mapEl, int index) {
  for (final g in apChildren(mapEl, 'MapViewGroup')) {
    if (parseMmInt(g.getAttribute('ViewIndex')) == index) return g;
  }
  return null;
}

List<MapSlide> readSlides(XmlElement mapEl) {
  final views = apChildren(
    apChild(mapEl, 'NamedViewGroup'),
    'NamedView',
  ).toList();
  // Der erste Eintrag ist die Grundansicht, keine Folie.
  return [
    for (final v in views.skip(1))
      () {
        final index = parseMmInt(v.getAttribute('ViewIndex')) ?? 0;
        final root = apPath(_mapViewGroup(mapEl, index), [
          'VisibleRoot',
          'ObjectReference',
        ])?.getAttribute('OIdRef');
        return MapSlide(
          id: v.getAttribute('Id') ?? '',
          name: v.getAttribute('ViewName') ?? '',
          topicId: root,
          viewIndex: index,
          offsetX: parseMmFloat(v.getAttribute('PrintBoxOffsetX')),
          offsetY: parseMmFloat(v.getAttribute('PrintBoxOffsetY')),
          scale: parseMmFloat(v.getAttribute('PrintBoxScale')),
          source: v,
        );
      }(),
  ];
}

/// Ansichts-Indizes, die die Datei schon belegt (Grundansicht, Fenster …) –
/// neue Folien bekommen einen freien Index.
Set<int> readUsedViewIndices(XmlElement mapEl) => {
  for (final g in apChildren(mapEl, 'MapViewGroup'))
    parseMmInt(g.getAttribute('ViewIndex')) ?? 0,
  for (final v in apChildren(apChild(mapEl, 'NamedViewGroup'), 'NamedView'))
    parseMmInt(v.getAttribute('ViewIndex')) ?? 0,
};

void _patchSlides(XmlElement out, List<MapSlide> model, String rootId) {
  final read = readSlides(out);
  var same = read.length == model.length;
  for (var i = 0; same && i < model.length; i++) {
    same = model[i].sameAs(read[i]);
  }
  if (same) return;

  var group = apChild(out, 'NamedViewGroup');
  final existing = apChildren(group, 'NamedView').toList();
  final used = readUsedViewIndices(out);
  XmlElement base;
  if (existing.isNotEmpty) {
    base = existing.first;
  } else {
    // Unsichtbare Grundansicht wie die Referenz (Name = GUID).
    final index = (used.isEmpty ? 0 : used.reduce((a, b) => a > b ? a : b)) + 1;
    base = newAp('NamedView', {
      'Dirty': dirtyTrue,
      'Id': newMmapId(),
      'ViewIndex': '$index',
      'ViewName': newMmapId(),
      'PrintBoxOffsetX': '0.',
      'PrintBoxOffsetY': '0.',
    });
    used.add(index);
  }
  final baseIndex = parseMmInt(base.getAttribute('ViewIndex')) ?? 0;

  // Indizes: vorhandene behalten, Kollisionen (z. B. mit der Grundansicht)
  // neu vergeben.
  final taken = <int>{baseIndex};
  var next = ([...used, ...model.map((s) => s.viewIndex)]).fold<int>(
    0,
    (a, b) => a > b ? a : b,
  );
  final indexOf = <MapSlide, int>{};
  for (final s in model) {
    var i = s.viewIndex;
    if (i <= 0 || taken.contains(i)) i = ++next;
    taken.add(i);
    indexOf[s] = i;
  }

  final views = <XmlElement>[base.copy()];
  for (final s in model) {
    final src = s.source is XmlElement ? s.source as XmlElement : null;
    final v =
        src?.copy() ??
        newAp('NamedView', {
          'Dirty': dirtyTrue,
          'Id': s.id,
          'ViewIndex': '0',
          'ViewName': '',
          'PrintBoxOffsetX': '0.',
          'PrintBoxOffsetY': '0.',
        });
    v
      ..setAttribute('Id', s.id)
      ..setAttribute('ViewIndex', '${indexOf[s]}')
      ..setAttribute('ViewName', s.name);
    if (s.offsetX != null) {
      v.setAttribute('PrintBoxOffsetX', formatMmFloat(s.offsetX!));
    }
    if (s.offsetY != null) {
      v.setAttribute('PrintBoxOffsetY', formatMmFloat(s.offsetY!));
    }
    v.setAttribute(
      'PrintBoxScale',
      s.scale == null ? null : formatMmFloat(s.scale!),
    );
    views.add(v);
  }
  final newGroup = XmlElement(
    group?.name ??
        XmlName.parts('NamedViewGroup', prefix: 'ap', namespaceUri: apNs),
    group?.attributes.map((a) => a.copy()) ?? const [],
    [
      ...views,
      // Weitere Kinder (DefaultNamedView) bleiben hinter den Ansichten.
      for (final c in group?.children ?? const <XmlNode>[])
        if (c is XmlElement && !isAp(c, 'NamedView')) c.copy(),
    ],
    false,
  );
  if (group != null) {
    group.replace(newGroup);
  } else {
    insertOrdered(out, newGroup, mapChildOrder);
  }
  group = newGroup;

  // Entfernte Folien: Fensterdaten und Zweigzustände dieser Ansicht weg.
  final keep = {baseIndex, ...indexOf.values};
  final removed = {
    for (final r in read)
      if (!keep.contains(r.viewIndex)) r.viewIndex,
  };
  for (final i in removed) {
    final g = _mapViewGroup(out, i);
    if (g != null) out.children.remove(g);
  }
  if (removed.isNotEmpty) {
    for (final t in out.descendantElements.where((e) => isAp(e, 'Topic'))) {
      t.children.removeWhere(
        (c) =>
            isAp(c, 'TopicViewGroup') &&
            removed.contains(
              parseMmInt((c as XmlElement).getAttribute('ViewIndex')),
            ),
      );
    }
  }

  // Zweig je Folie (`ap:VisibleRoot`, beim Hauptthema keiner).
  for (final s in model) {
    final i = indexOf[s]!;
    var g = _mapViewGroup(out, i);
    if (g == null) {
      g = newAp('MapViewGroup', {
        'ViewIndex': '$i',
        'RowIndex': '0',
        'ColumnIndex': '0',
      })..children.add(
          newAp('ZoomFactor', {'ZoomFactor': '1.', 'Dirty': bitsetZero}),
        );
      insertOrdered(out, g, mapChildOrder);
    }
    final want = s.topicId == null || s.topicId == rootId ? null : s.topicId;
    final have = apPath(g, [
      'VisibleRoot',
      'ObjectReference',
    ])?.getAttribute('OIdRef');
    if (want == have) continue;
    removeApChildren(g, 'VisibleRoot');
    if (want != null) {
      insertOrdered(
        g,
        newAp('VisibleRoot', {'Dirty': dirtyTrue})
          ..children.add(newAp('ObjectReference', {'OIdRef': want})),
        _mapViewGroupChildOrder,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// Analyseansichten
// ---------------------------------------------------------------------------

String _space2underline(String s) => s.replaceAll(' ', '_');
String _underline2space(String s) => s.replaceAll('_', ' ');

/// `(Index der Ansicht, Element)` aller Customs mit Uri `prefix<n>`.
Iterable<(int, XmlElement)> _numberedCustoms(
  XmlElement parent,
  String prefix,
) sync* {
  for (final c in parent.children.where(isCorCustom)) {
    final uri = (c as XmlElement).getAttribute('Uri') ?? '';
    if (!uri.startsWith(prefix)) continue;
    final i = int.tryParse(uri.substring(prefix.length));
    if (i != null) yield (i, c);
  }
}

AnalysisAxis _axis(String? s) {
  final p = _underline2space(s ?? '').split(',');
  String at(int i) => i < p.length ? p[i] : '';
  return AnalysisAxis(
    name: at(0),
    high: at(1),
    low: at(2),
    highIsGood: at(3).toLowerCase() != 'false',
  );
}

String _axisValue(AnalysisAxis a) => [
  _space2underline(a.name),
  _space2underline(a.high),
  _space2underline(a.low),
  a.highIsGood ? 'True' : 'False',
].join(',');

const _analysisExtra = ['analyticscustom', 'analyticsglg', 'analyticsfocus'];

/// Ansichten (ohne Zweiglagen) vom Hauptthema.
List<AnalysisView> _readAnalysisDefinitions(XmlElement? root) {
  if (root == null) return [];
  final byIndex = <int, AnalysisView>{};
  for (final (i, c) in _numberedCustoms(root, analyticViewDataUri)) {
    final name = _underline2space(customAttr(c, 'analyticsname') ?? '');
    if (name == '@@notfound@@') continue;
    byIndex[i] = AnalysisView(
      name: name,
      type: AnalysisType.parse(customAttr(c, 'analyticstype')),
      settings: _underline2space(customAttr(c, 'analyticssettings') ?? ''),
      x: _axis(customAttr(c, 'analyticsx')),
      y: _axis(customAttr(c, 'analyticsy')),
      areas: _fill4(
        _underline2space(customAttr(c, 'analyticsarea') ?? ',,,').split(','),
        '',
      ),
      icons: _fill4(
        (customAttr(c, 'analyticsicon') ?? '').split(','),
        'noicon.jpg',
      ),
      level: customAttr(c, 'analyticslevel') ?? ':::::::',
      extra: {
        for (final k in _analysisExtra)
          k: ?customAttr(c, k),
      },
    );
  }
  final keys = byIndex.keys.toList()..sort();
  return [for (final k in keys) byIndex[k]!];
}

List<String> _fill4(List<String> l, String fallback) => [
  for (var i = 0; i < 4; i++)
    i < l.length && l[i].isNotEmpty ? l[i] : fallback,
];

Iterable<XmlElement> _allTopics(XmlElement mapEl) =>
    mapEl.descendantElements.where((e) => isAp(e, 'Topic'));

List<AnalysisView> readAnalyses(XmlElement mapEl) {
  final root = apPath(mapEl, ['OneTopic', 'Topic']);
  final views = _readAnalysisDefinitions(root);
  if (views.isEmpty) return views;
  for (final t in _allTopics(mapEl)) {
    final id = t.getAttribute('OId');
    if (id == null) continue;
    for (final (i, c) in _numberedCustoms(t, analyticTopicDataUri)) {
      if (i >= views.length) continue;
      final xy = (customAttr(c, 'analyticscoord') ?? '50;50').split(';');
      double num(int k) =>
          k < xy.length
              ? double.tryParse(xy[k].replaceAll(',', '.')) ?? 50
              : 50;
      views[i].placements[id] = AnalysisPlacement(
        x: num(0),
        y: num(1),
        status: customAttr(c, 'analyticsstatus') ?? AnalysisPlacement.used,
      );
    }
  }
  return views;
}

String _coord(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

void _patchAnalyses(XmlElement out, List<AnalysisView> model) {
  final root = apPath(out, ['OneTopic', 'Topic']);
  if (root == null) return;
  final read = readAnalyses(out);
  var sameDefs = read.length == model.length;
  var samePlaces = sameDefs;
  for (var i = 0; i < model.length && sameDefs; i++) {
    sameDefs = model[i].sameDefinition(read[i]);
    samePlaces = samePlaces && model[i].samePlacements(read[i]);
  }
  if (!sameDefs) {
    root.children.removeWhere(
      (c) =>
          isCorCustom(c) &&
          ((c as XmlElement).getAttribute('Uri') ?? '').startsWith(
            analyticViewDataUri,
          ),
    );
    if (model.isNotEmpty) {
      for (var i = 0; i <= model.length; i++) {
        final Map<String, String> attrs;
        if (i == model.length) {
          attrs = {'analyticsname': '@@notfound@@'};
        } else {
          final v = model[i];
          attrs = {
            'analyticsname': v.name,
            'analyticsid': '$i',
            'analyticstype': v.type.key,
            if (v.settings.isNotEmpty)
              'analyticssettings': _space2underline(v.settings),
            'analyticsx': _axisValue(v.x),
            'analyticsy': _axisValue(v.y),
            if (v.areas.any((a) => a.isNotEmpty))
              'analyticsarea': v.areas.map(_space2underline).join(','),
            'analyticscustom': ?v.extra['analyticscustom'],
            'analyticsglg': ?v.extra['analyticsglg'],
            'analyticsicon': v.icons.join(','),
            'analyticsfocus': ?v.extra['analyticsfocus'],
            'analyticslevel': v.level,
          };
        }
        insertOrdered(
          root,
          newCorCustom(
            '$analyticViewDataUri$i',
            attrs,
            index: nextCustomIndex(root),
          ),
          topicChildOrder,
        );
      }
    }
    // Kennung an der Map (Register der zuletzt gezeigten Ansicht).
    final mapCustom = out.children.where(
      (c) => isCorCustom(c) && (c as XmlElement).getAttribute('Uri') == analyticUri,
    );
    if (model.isEmpty) {
      out.children.removeWhere(mapCustom.contains);
    } else if (mapCustom.isEmpty) {
      insertOrdered(
        out,
        newCorCustom(analyticUri, {'tabindex': '0'},
            index: nextCustomIndex(out)),
        mapChildOrder,
      );
    }
  }
  if (sameDefs && samePlaces) return;

  // Zweiglagen neu schreiben.
  for (final t in _allTopics(out)) {
    final id = t.getAttribute('OId');
    final want = <int, AnalysisPlacement>{
      for (var i = 0; i < model.length; i++)
        i: ?model[i].placements[id],
    };
    final have = {for (final (i, c) in _numberedCustoms(t, analyticTopicDataUri)) i: c};
    var unchanged = want.length == have.length;
    if (unchanged) {
      for (final e in want.entries) {
        final c = have[e.key];
        if (c == null ||
            customAttr(c, 'analyticscoord') !=
                '${_coord(e.value.x)};${_coord(e.value.y)}' ||
            customAttr(c, 'analyticsstatus') != e.value.status) {
          unchanged = false;
          break;
        }
      }
    }
    if (unchanged) continue;
    for (final c in have.values) {
      t.children.remove(c);
    }
    for (final e in (want.entries.toList()..sort((a, b) => a.key - b.key))) {
      insertOrdered(
        t,
        newCorCustom(
          '$analyticTopicDataUri${e.key}',
          {
            'analyticscoord': '${_coord(e.value.x)};${_coord(e.value.y)}',
            'analyticsstatus': e.value.status,
          },
          index: nextCustomIndex(t),
        ),
        topicChildOrder,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// Einstieg für Reader und Writer
// ---------------------------------------------------------------------------

/// Liest alle Ansichtsdaten von `ap:Map`.
MapViews readMapViews(XmlElement mapEl) => MapViews(
  visibility: readVisibility(mapEl),
  queries: readQueries(mapEl),
  slides: readSlides(mapEl),
  analyses: readAnalyses(mapEl),
)..usedViewIndices.addAll(readUsedViewIndices(mapEl));

/// „Filter ignorieren" am Zweig lesen.
void readTopicViews(XmlElement topic, Topic t) {
  t.ignoreFilters =
      parseMmBool(apChild(topic, 'FilterSettings')?.getAttribute('IgnoreFilters')) ??
      false;
}

/// „Filter ignorieren" am Zweig patchen ([o] = aus der Quelle gelesen).
void patchTopicViews(XmlElement e, Topic t, Topic o) {
  if (t.ignoreFilters == o.ignoreFilters) return;
  final f = apChild(e, 'FilterSettings');
  if (f != null) {
    f.setAttribute('IgnoreFilters', formatMmBool(t.ignoreFilters));
  } else if (t.ignoreFilters) {
    insertOrdered(
      e,
      newAp('FilterSettings', {'Dirty': dirtyTrue, 'IgnoreFilters': 'true'}),
      topicChildOrder,
    );
  }
}

/// Patcht alle Ansichtsdaten der Map in [out] (fertig gebautes `ap:Map`).
void patchMapViews(XmlElement out, MindMap map) {
  final v = map.views;
  _patchVisibility(out, v.visibility);
  _patchQueries(out, v.queries);
  _patchSlides(out, v.slides, map.root.id);
  _patchAnalyses(out, v.analyses);
}
