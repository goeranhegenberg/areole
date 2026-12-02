// Ansichtsdaten, die die Referenz 17 mit der Map speichert (reines Dart):
// Ein-/Ausblenden von Elementklassen, gespeicherte Abfragen (Power-Filter/
// Power-Auswahl), Folien und Analyseansichten. Gelesen und geschrieben vom
// format-Layer (`lib/format/mmap/mmap_views.dart`), angezeigt von
// `lib/features/views`, `filter` und `present`.

/// Elementklassen aus „Ansicht → Detail → Ein-/Ausblenden" der Referenz 17
/// (gleiche Reihenfolge und Begriffe wie dort).
enum MapElementClass {
  icons('Symbole'),
  tags('Tags'),
  images('Bilder'),
  taskInfo('Aufgabeninfo'),
  notesIcons('Notizen-Symbole'),
  linkIcons('Link-Symbole'),
  slideIcons('Folien-Symbole'),
  formulaIcons('Formel-Symbole'),
  reminders('Erinnerungen'),
  attachments('Angehängte Dateien'),
  labels('Beschriftungen'),
  comments('Kommentare'),
  tagGroupNames('Gruppennamen für Tags'),
  revision('Revisionsnummer und Änderungsdatum'),
  topicPins('Hauptzweig-Anschlusspunkte'),
  callouts('Anmerkungen'),
  relationships('Verbindungen'),
  floatingTopics('Freie Anmerkungen');

  const MapElementClass(this.label);
  final String label;

  /// Gehört zu „Map-Objekte" (sonst „Zweigelemente").
  bool get isMapObject => index >= callouts.index;

  /// Vorgabe der Referenz: nur Revisionsnummer/Änderungsdatum sind aus.
  bool get hiddenByDefault => this == revision;
}

/// Sichtbarkeit der Elementklassen (`ap:DocumentGroup/ap:VisibilityStyle`).
class ElementVisibility {
  ElementVisibility({Set<MapElementClass>? hidden})
    : hidden = hidden ?? defaults();

  /// Ausgeblendete Klassen.
  final Set<MapElementClass> hidden;

  static Set<MapElementClass> defaults() => {
    for (final c in MapElementClass.values)
      if (c.hiddenByDefault) c,
  };

  bool isHidden(MapElementClass c) => hidden.contains(c);
  bool isVisible(MapElementClass c) => !hidden.contains(c);

  /// Weicht von der Vorgabe der Referenz ab („Ein-/Ausblenden ist aktiv").
  bool get isCustomized {
    for (final c in MapElementClass.values) {
      if (hidden.contains(c) != c.hiddenByDefault) return true;
    }
    return false;
  }

  ElementVisibility copy() => ElementVisibility(hidden: {...hidden});

  bool sameAs(ElementVisibility o) =>
      o.hidden.length == hidden.length && o.hidden.containsAll(hidden);
}

// ------------------------------------------------------------------------
// Gespeicherte Abfragen
// ------------------------------------------------------------------------

/// Datumsfilter der Referenz (`pri:DateCriteria`).
enum QueryDate {
  notUsed('<Kein>'),
  custom('Datum auswählen …'),
  yesterday('Gestern'),
  today('Heute'),
  tomorrow('Morgen'),
  lastWeek('Letzte Woche'),
  thisWeek('Diese Woche'),
  nextWeek('Nächste Woche'),
  lastTwoWeeks('Die letzten beiden Wochen'),
  nextTwoWeeks('Nächste zwei Wochen'),
  lastMonth('Letzten Monat'),
  thisMonth('Diesen Monat'),
  throughEndOfMonth('Bis Monatsende'),
  nextMonth('Nächsten Monat');

  const QueryDate(this.label);
  final String label;

  /// Auswahl für Start/Ende im Power-Filter der Referenz 17.
  static const taskChoices = [
    notUsed,
    custom,
    today,
    tomorrow,
    thisWeek,
    nextWeek,
    nextTwoWeeks,
    thisMonth,
    throughEndOfMonth,
    nextMonth,
  ];
}

/// Vergleich für Dauer/Aufwand (`pri:ComparisonCriteria`).
enum QueryCompare {
  greaterThan('Größer als'),
  lessThan('Kleiner als'),
  equalTo('Gleich');

  const QueryCompare(this.label);
  final String label;
}

/// Einheit von Dauer/Aufwand (`pri:DurationUnit`).
enum QueryDurationUnit {
  minute('Minuten', 1),
  hour('Stunden', 60),
  day('Tage', 8 * 60),
  week('Wochen', 5 * 8 * 60),
  month('Monate', 20 * 8 * 60);

  const QueryDurationUnit(this.label, this.minutes);
  final String label;

  /// Länge in Arbeitsminuten (Werktag = 8 h, wie die Planung der Referenz).
  final int minutes;
}

/// Weitere Eigenschaften im Power-Filter (`pri:TopicPropertyCriteria`,
/// Bitmaske in `MatchCriteria TopicPropertyCriteria` = 1 << index).
enum QueryProperty {
  hyperlink('Links'),
  notes('Notizen'),
  attachments('Angehängte Dateien'),
  bookmarks('Lesezeichen'),
  labels('Beschriftungen'),
  alert('Erinnerungen');

  const QueryProperty(this.label);
  final String label;
  int get bit => 1 << index;
}

/// Übereinstimmungskriterien einer gespeicherten Abfrage – genau das, was
/// die Referenz in `ap:NamedTopicFilterGroup` schreibt.
class TopicQuery {
  TopicQuery({
    Set<String>? icons,
    Set<String>? tags,
    Set<int>? priorities,
    Set<int>? percentages,
    Set<String>? resources,
    Set<String>? categories,
    this.markersMatchAll = false,
    this.start = QueryDate.notUsed,
    this.startFrom,
    this.startTo,
    this.end = QueryDate.notUsed,
    this.endFrom,
    this.endTo,
    this.duration,
    this.durationUnit = QueryDurationUnit.hour,
    this.durationCompare,
    this.effort,
    this.effortUnit = QueryDurationUnit.hour,
    this.effortCompare,
    this.milestone = false,
    this.pastDue = false,
    this.atRisk = false,
    this.critical = false,
    Set<QueryProperty>? properties,
    this.propertiesMatchAll = false,
    this.expandMatches = true,
    this.text = '',
  }) : icons = icons ?? {},
       tags = tags ?? {},
       priorities = priorities ?? {},
       percentages = percentages ?? {},
       resources = resources ?? {},
       categories = categories ?? {},
       properties = properties ?? {};

  /// Symbol-URNs (`IconMarkerCriteria StockIconType`).
  final Set<String> icons;
  final Set<String> tags;

  /// 1…9 (`TaskPriority`).
  final Set<int> priorities;

  /// 0…100 (`TaskPercentage`).
  final Set<int> percentages;
  final Set<String> resources;
  final Set<String> categories;

  /// „Alle Markierungen" statt „Eine Markierung".
  bool markersMatchAll;

  QueryDate start;
  DateTime? startFrom;
  DateTime? startTo;
  QueryDate end;
  DateTime? endFrom;
  DateTime? endTo;

  /// Dauer in [durationUnit] (null = nicht verwendet).
  int? duration;
  QueryDurationUnit durationUnit;
  QueryCompare? durationCompare;
  int? effort;
  QueryDurationUnit effortUnit;
  QueryCompare? effortCompare;
  bool milestone;
  bool pastDue;

  /// „Gefährdet" und „Aufgaben kritischer Pfade" – kennt Areole nicht,
  /// bleiben beim Speichern aber erhalten.
  bool atRisk;
  bool critical;

  final Set<QueryProperty> properties;

  /// „Aller Eigenschaften" statt „Einer Eigenschaft".
  bool propertiesMatchAll;

  /// „Zweige erweitern, um alle Treffer anzuzeigen".
  bool expandMatches;

  /// „Zweigtext enthält".
  String text;

  TopicQuery copy() => TopicQuery(
    icons: {...icons},
    tags: {...tags},
    priorities: {...priorities},
    percentages: {...percentages},
    resources: {...resources},
    categories: {...categories},
    markersMatchAll: markersMatchAll,
    start: start,
    startFrom: startFrom,
    startTo: startTo,
    end: end,
    endFrom: endFrom,
    endTo: endTo,
    duration: duration,
    durationUnit: durationUnit,
    durationCompare: durationCompare,
    effort: effort,
    effortUnit: effortUnit,
    effortCompare: effortCompare,
    milestone: milestone,
    pastDue: pastDue,
    atRisk: atRisk,
    critical: critical,
    properties: {...properties},
    propertiesMatchAll: propertiesMatchAll,
    expandMatches: expandMatches,
    text: text,
  );

  bool sameAs(TopicQuery o) =>
      _setEq(o.icons, icons) &&
      _setEq(o.tags, tags) &&
      _setEq(o.priorities, priorities) &&
      _setEq(o.percentages, percentages) &&
      _setEq(o.resources, resources) &&
      _setEq(o.categories, categories) &&
      o.markersMatchAll == markersMatchAll &&
      o.start == start &&
      o.startFrom == startFrom &&
      o.startTo == startTo &&
      o.end == end &&
      o.endFrom == endFrom &&
      o.endTo == endTo &&
      o.duration == duration &&
      o.durationUnit == durationUnit &&
      o.durationCompare == durationCompare &&
      o.effort == effort &&
      o.effortUnit == effortUnit &&
      o.effortCompare == effortCompare &&
      o.milestone == milestone &&
      o.pastDue == pastDue &&
      o.atRisk == atRisk &&
      o.critical == critical &&
      _setEq(o.properties, properties) &&
      o.propertiesMatchAll == propertiesMatchAll &&
      o.expandMatches == expandMatches &&
      o.text == text;
}

bool _setEq<T>(Set<T> a, Set<T> b) => a.length == b.length && a.containsAll(b);

/// Benannte, mit der Map gespeicherte Abfrage.
class SavedQuery {
  SavedQuery({
    required this.id,
    required this.name,
    TopicQuery? query,
    this.source,
  }) : query = query ?? TopicQuery();

  /// GUID der Abfrage (`ap:Id Id`, Base64 wie die OIds).
  String id;
  String name;
  TopicQuery query;

  /// Opakes Original-Element (`ap:NamedTopicFilterGroup`).
  Object? source;

  SavedQuery copy() =>
      SavedQuery(id: id, name: name, query: query.copy(), source: source);

  bool sameAs(SavedQuery o) =>
      o.id == id && o.name == name && o.query.sameAs(query);
}

// ------------------------------------------------------------------------
// Folien
// ------------------------------------------------------------------------

/// Eine Folie der Folienansicht: zeigt einen Zweig (samt Unterzweigen).
class MapSlide {
  MapSlide({
    required this.id,
    required this.name,
    this.topicId,
    this.viewIndex = 0,
    this.offsetX,
    this.offsetY,
    this.scale,
    this.source,
  });

  /// GUID der Folie (`ap:NamedView Id`).
  String id;

  /// Titel (`ViewName`; die Referenz nimmt beim Anlegen den Zweigtext).
  String name;

  /// Zweig, den die Folie zeigt (`ap:MapViewGroup/ap:VisibleRoot`),
  /// null = Hauptthema.
  String? topicId;

  /// Ansichts-Index in der Datei (`ViewIndex`, verbindet `ap:NamedView`,
  /// `ap:MapViewGroup` und die Zweigzustände je Folie).
  int viewIndex;

  /// Seitenumrandung: Verschiebung (mm) und Maßstab, null = Vorgabe.
  double? offsetX;
  double? offsetY;
  double? scale;

  /// Opakes Original-Element (`ap:NamedView`).
  Object? source;

  MapSlide copy() => MapSlide(
    id: id,
    name: name,
    topicId: topicId,
    viewIndex: viewIndex,
    offsetX: offsetX,
    offsetY: offsetY,
    scale: scale,
    source: source,
  );

  bool sameAs(MapSlide o) =>
      o.id == id &&
      o.name == name &&
      o.topicId == topicId &&
      o.viewIndex == viewIndex &&
      o.offsetX == offsetX &&
      o.offsetY == offsetY &&
      o.scale == scale;
}

// ------------------------------------------------------------------------
// Analyseansichten
// ------------------------------------------------------------------------

/// Art einer Analyseansicht (`analyticstype` des Add-ins der Referenz 17).
enum AnalysisType {
  /// Zwei Achsen, drei Bänder diagonal (`2axis`).
  twoAxis('2axis', '2 Achsen'),

  /// Segmentiert: Bänder oder Quadranten (`segmented`).
  segmented('segmented', 'Segmentiert'),

  /// Quadranten (`quadrant`, ältere Dateien).
  quadrant('quadrant', 'Quadranten');

  const AnalysisType(this.key, this.label);
  final String key;
  final String label;

  static AnalysisType parse(String? s) =>
      values.firstWhere((v) => v.key == s, orElse: () => segmented);
}

/// Achse einer Analyseansicht (`analyticsx`/`analyticsy`).
class AnalysisAxis {
  AnalysisAxis({
    this.name = '',
    this.high = 'Hoch',
    this.low = 'Niedrig',
    this.highIsGood = true,
  });

  String name;
  String high;
  String low;

  /// „Hoch ist gut" (Pfeilrichtung).
  bool highIsGood;

  AnalysisAxis copy() =>
      AnalysisAxis(name: name, high: high, low: low, highIsGood: highIsGood);

  bool sameAs(AnalysisAxis o) =>
      o.name == name &&
      o.high == high &&
      o.low == low &&
      o.highIsGood == highIsGood;
}

/// Lage eines Zweigs in einer Analyseansicht (`analyticscoord`,
/// `analyticsstatus` am Zweig).
class AnalysisPlacement {
  const AnalysisPlacement({this.x = 50, this.y = 50, this.status = inUse});

  /// 0…100, y = 100 oben.
  final double x;
  final double y;

  /// `inuse` = im Diagramm, `used` = unsortiert, `notused` = entfernt.
  final String status;

  static const inUse = 'inuse';
  static const used = 'used';
  static const notUsed = 'notused';

  bool get placed => status == inUse;

  AnalysisPlacement copyWith({double? x, double? y, String? status}) =>
      AnalysisPlacement(
        x: x ?? this.x,
        y: y ?? this.y,
        status: status ?? this.status,
      );

  @override
  bool operator ==(Object other) =>
      other is AnalysisPlacement &&
      other.x == x &&
      other.y == y &&
      other.status == status;

  @override
  int get hashCode => Object.hash(x, y, status);
}

/// Analyseansicht (2×2-Diagramm) wie das Add-in der Referenz 17.
class AnalysisView {
  AnalysisView({
    required this.name,
    this.type = AnalysisType.segmented,
    this.settings = 'markertype=quadrants',
    AnalysisAxis? x,
    AnalysisAxis? y,
    List<String>? areas,
    List<String>? icons,
    this.level = ':::::::',
    Map<String, String>? extra,
    Map<String, AnalysisPlacement>? placements,
  }) : x = x ?? AnalysisAxis(),
       y = y ?? AnalysisAxis(),
       areas = areas ?? ['', '', '', ''],
       icons = icons ?? List.filled(4, 'noicon.jpg'),
       extra = extra ?? {},
       placements = placements ?? {};

  String name;
  AnalysisType type;

  /// `analyticssettings`, z. B. `markertype=bands` oder `default=false`.
  String settings;
  AnalysisAxis x;
  AnalysisAxis y;

  /// Beschriftungen der vier Bereiche: oben links, oben rechts, unten
  /// links, unten rechts.
  List<String> areas;

  /// Markierung je Bereich 1…4 als Dateiname des Add-ins:
  /// `StockIcon-<n>.jpg`, `TaskPriorityIcon-<n>.jpg`,
  /// `TaskCompleteIcon-<n>.jpg` oder `noicon.jpg`.
  List<String> icons;

  /// Lage der Bandgrenzen (`analyticslevel`, unverändert übernommen).
  String level;

  /// Weitere Attribute des Add-ins (`analyticscustom`, `analyticsglg`,
  /// `analyticsfocus`) – unverändert übernommen.
  Map<String, String> extra;

  /// Zweig-ID → Lage.
  Map<String, AnalysisPlacement> placements;

  /// Bänder statt Quadranten (2 Achsen oder `markertype=bands`).
  bool get usesBands =>
      type == AnalysisType.twoAxis ||
      (type == AnalysisType.segmented && settings.contains('markertype=bands'));

  AnalysisView copy() => AnalysisView(
    name: name,
    type: type,
    settings: settings,
    x: x.copy(),
    y: y.copy(),
    areas: List.of(areas),
    icons: List.of(icons),
    level: level,
    extra: Map.of(extra),
    placements: Map.of(placements),
  );

  bool sameDefinition(AnalysisView o) =>
      o.name == name &&
      o.type == type &&
      o.settings == settings &&
      o.x.sameAs(x) &&
      o.y.sameAs(y) &&
      _listEq(o.areas, areas) &&
      _listEq(o.icons, icons) &&
      o.level == level &&
      _mapEq(o.extra, extra);

  bool samePlacements(AnalysisView o) => _mapEq(o.placements, placements);
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEq<K, V>(Map<K, V> a, Map<K, V> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (!b.containsKey(e.key) || b[e.key] != e.value) return false;
  }
  return true;
}

// ------------------------------------------------------------------------
// Alles zusammen
// ------------------------------------------------------------------------

/// Ansichtsdaten einer Map (Teil von `MindMap.views`).
class MapViews {
  MapViews({
    ElementVisibility? visibility,
    List<SavedQuery>? queries,
    List<MapSlide>? slides,
    List<AnalysisView>? analyses,
  }) : visibility = visibility ?? ElementVisibility(),
       queries = queries ?? [],
       slides = slides ?? [],
       analyses = analyses ?? [];

  ElementVisibility visibility;
  List<SavedQuery> queries;
  List<MapSlide> slides;

  /// Analyseansichten in Reihenfolge der Register (Index = Nummer in der
  /// Datei).
  List<AnalysisView> analyses;

  /// Ansichts-Indizes, die die Datei schon belegt (Grundansicht, Fenster) –
  /// neue Folien nehmen einen freien Index ([nextViewIndex]).
  final Set<int> usedViewIndices = {};

  int get nextViewIndex {
    var max = 1;
    for (final i in [...usedViewIndices, ...slides.map((s) => s.viewIndex)]) {
      if (i > max) max = i;
    }
    return max + 1;
  }

  MapViews copy() => MapViews(
    visibility: visibility.copy(),
    queries: [for (final q in queries) q.copy()],
    slides: [for (final s in slides) s.copy()],
    analyses: [for (final a in analyses) a.copy()],
  )..usedViewIndices.addAll(usedViewIndices);
}
