// Reines Dart-Modell einer Mindmap. Keine Flutter-Imports.
//
// Jedes Objekt mit `source` hält die Original-Daten der Datei (opak, nur vom
// format-Layer gelesen): bei .mmap das XML-Element, bei anderen Formaten eine
// `ForeignSource` (foreign_source.dart). Der Writer klont die Quelle und
// patcht nur bekannte Felder - so bleiben unbekannte Daten erhalten.
// Bilder und Anhänge liegen im Medienspeicher der Map (map_media.dart).

import '../format/mmap/format_ids.dart';
import 'map_calendar.dart';
import 'map_views.dart';
import 'marker_list.dart';
import 'smart_fill.dart';
import 'task_highlight.dart';
import 'topic_extras.dart';

export 'foreign_source.dart';
export 'map_calendar.dart';
export 'map_media.dart';
export 'map_views.dart';
export 'marker_list.dart';
export 'smart_fill.dart';
export 'task_highlight.dart' show TaskHighlightColors, TaskHighlightKind;
export 'topic_extras.dart';

/// ARGB-Farbe wie in der Referenz (`ffedf6f0` = 0xffedf6f0).
typedef Argb = int;

/// Layout, mit dem die Unterthemen eines Themas angeordnet werden.
enum TopicLayout {
  /// Radial links und rechts (Standard-Mindmap am Zentralthema).
  map,
  right,
  left,
  treeRight,
  treeLeft,
  orgChartDown,
  orgChartUp,
  timeline,

  /// Vom Elternthema erben.
  inherit,
}

/// Form eines Themas.
enum TopicShape {
  rectangle,
  roundedRectangle,
  line,
  ellipse,
  capsule,
  hexagon,
  none,
  inherit,

  // Formen der Referenz für Konzept-Maps und Flussdiagramme
  // (`SubTopicShape`/`LabelFloatingTopicShape`): Achteck, Kreis, Raute
  // (Entscheidung), Daten (Parallelogramm), Datenbank (Zylinder),
  // vordefinierter Vorgang, Dokument (gewellte Unterkante).
  octagon,
  circle,
  diamond,
  data,
  database,
  predefinedProcess,
  document;

  /// Flussdiagramm-/Konzept-Formen (eigene Umrisse in
  /// `layout/flow_shapes.dart`).
  bool get isFlowShape => switch (this) {
        octagon ||
        circle ||
        diamond ||
        data ||
        database ||
        predefinedProcess ||
        document =>
          true,
        rectangle ||
        roundedRectangle ||
        line ||
        ellipse ||
        capsule ||
        hexagon ||
        none ||
        inherit =>
          false,
      };
}

/// Lage des Bildes zum Text (`ap:TopicLayout TopicTextAndImagePosition`).
/// Referenz-Standard ist [left] (`TextRightImageLeft`).
enum ImagePosition { left, right, above, below }
/// Linienform einer Verbindung (`ap:RelationshipLineShape LineShape`).
enum RelationshipLineShape { bezier, straight, angled, curved, rightAngle }

/// Pfeilende einer Verbindung (`ap:ConnectionStyle ConnectionShape`).
enum ArrowHead { none, arrow, openArrow, stealth, diamond, oval }

/// Strichart (`ap:LineStyle LineDashStyle`).
enum LineDash {
  solid,
  roundDot,
  squareDot,
  dash,
  dashDot,
  longDash,
  longDashDot,
  longDashDotDot,
}

/// Form einer Umrandung (`ap:BoundaryShape`); `summary*` = Klammer.
enum BoundaryShape {
  lines,
  zigzag,
  scallops,
  waves,
  curvedLine,
  rectangle,
  curvedRectangle,
  summaryShearedElbow,
  summaryElbow,
  summaryArc,
  summaryCurve;

  /// Zusammenfassende Umrandung (Klammer rechts am Teilbaum).
  bool get isSummary => index >= summaryShearedElbow.index;
}

/// Linienart der Verbindungslinien zu den Unterzweigen
/// (`SubTopicsConnectionStyle`).
enum BranchLineStyle {
  none,
  straight,
  arc,
  curve,
  elbow,
  roundedElbow,
  shearedElbow,
  angle,
}

/// Nummerierung ab einem Zweig (`cor:Custom` Mm5Numbering).
///
/// [styles] je Ebene: `1` (1, 2, 3), `A`/`a` (Buchstaben), `I`/`i` (römisch),
/// leer = keine Zahl. [repeat] wie die Referenz: `3` = vollständige Nummer
/// (1.2.3), `0` = nur die eigene Ebene.
class TopicNumbering {
  TopicNumbering({
    this.depth = 1,
    List<String>? styles,
    List<String>? separators,
    List<String>? levelTexts,
    this.repeat = 3,
    this.source,
  })  : styles = styles ?? ['1', '1', '1', '1', '1'],
        separators = separators ?? ['.', '.', '.', '.', ''],
        levelTexts = levelTexts ?? ['', '', '', '', ''];

  /// Anzahl nummerierter Ebenen unterhalb des Zweigs (1..5).
  int depth;
  List<String> styles;

  /// Zeichen nach der Zahl je Ebene (`Separators=".*.*.*.*"`).
  List<String> separators;

  /// Text vor der Nummer je Ebene (z. B. „Ziel" → „Ziel 1").
  List<String> levelTexts;
  int repeat;

  /// Opakes Original-Element (`cor:Custom`).
  Object? source;

  TopicNumbering copy() => TopicNumbering(
        depth: depth,
        styles: List.of(styles),
        separators: List.of(separators),
        levelTexts: List.of(levelTexts),
        repeat: repeat,
        source: source,
      );

  bool sameAs(TopicNumbering? o) =>
      o != null &&
      o.depth == depth &&
      o.repeat == repeat &&
      _listEq(o.styles, styles) &&
      _listEq(o.separators, separators) &&
      _listEq(o.levelTexts, levelTexts);
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class FontSpec {
  FontSpec({
    this.family,
    this.size,
    this.bold,
    this.italic,
    this.underline,
    this.strikethrough,
    this.color,
  });

  String? family;
  double? size;
  bool? bold;
  bool? italic;
  bool? underline;
  bool? strikethrough;
  Argb? color;

  FontSpec copy() => FontSpec(
        family: family,
        size: size,
        bold: bold,
        italic: italic,
        underline: underline,
        strikethrough: strikethrough,
        color: color,
      );
}

/// Formatierter Abschnitt im Thementext (`ap:FontRange From/To`).
class FontRange {
  FontRange({required this.from, required this.to, required this.font});
  int from;
  int to;
  FontSpec font;

  FontRange copy() => FontRange(from: from, to: to, font: font.copy());
}

/// Aufgabendaten (`ap:Task`).
class TaskInfo {
  TaskInfo({
    this.percentage,
    this.priority,
    this.startDate,
    this.dueDate,
    this.durationMinutes,
    this.effortMinutes,
    this.resources = const [],
    this.milestone = false,
    this.rollup = false,
    this.computed = false,
    this.resourceLoads = const {},
  });

  /// 0..100, null = kein Fortschrittsmarker.
  int? percentage;

  /// 1..9, null = keine Priorität.
  int? priority;
  DateTime? startDate;
  DateTime? dueDate;
  int? durationMinutes;
  int? effortMinutes;
  List<String> resources;
  bool milestone;

  /// Aufrollen-Zweig der Referenz („Aufgabeninfo bis hierhin aufrollen"):
  /// Termine, Dauer, Aufwand und Fortschritt kommen aus den Unterzweigen.
  bool rollup;

  /// Werte sind aus den Unterzweigen berechnet (Aufrollen) und
  /// schreibgeschützt (`…ReadOnly="true"` in der Datei).
  bool computed;

  /// Ressourcenbelastung in Prozent je Ressource, nur Abweichungen von 100 %
  /// (Referenz: `ap:Task ResourcesLoad="100,50"` parallel zu `Resources`).
  Map<String, int> resourceLoads;

  /// Belastung von [resource] in Prozent (Standard 100).
  int loadOf(String resource) => resourceLoads[resource] ?? 100;

  /// Setzt die Ressourcen; Belastungen gelten nur für weiterhin zugewiesene
  /// Ressourcen. [renamed] (alt → neu): die Belastung wandert mit.
  void assignResources(
    List<String> list, {
    Map<String, String> renamed = const {},
  }) {
    final loads = <String, int>{};
    for (final e in resourceLoads.entries) {
      final name = renamed[e.key] ?? e.key;
      if (list.contains(name)) loads[name] = e.value;
    }
    resources = list;
    resourceLoads = loads;
  }

  bool get isEmpty =>
      percentage == null &&
      priority == null &&
      startDate == null &&
      dueDate == null &&
      durationMinutes == null &&
      effortMinutes == null &&
      resources.isEmpty &&
      !milestone;

  TaskInfo copy() => TaskInfo(
        percentage: percentage,
        priority: priority,
        startDate: startDate,
        dueDate: dueDate,
        durationMinutes: durationMinutes,
        effortMinutes: effortMinutes,
        resources: List.of(resources),
        milestone: milestone,
        rollup: rollup,
        computed: computed,
        resourceLoads: Map.of(resourceLoads),
      );
}

class Hyperlink {
  Hyperlink({required this.url, this.absolute = true, this.id});
  String url;
  bool absolute;

  /// Kennung weiterer Links (`ap:IndexedHyperlink HyperlinkId`), sonst null.
  String? id;

  Hyperlink copy() => Hyperlink(url: url, absolute: absolute, id: id);
}

/// Bild am Thema; Daten liegen im ZIP unter `bin/<id>.bin`.
class TopicImage {
  TopicImage({required this.binId, this.width, this.height, this.source});
  String binId;
  double? width;
  double? height;
  Object? source;
}

class Attachment {
  Attachment({required this.name, required this.binId, this.source});
  String name;
  String binId;
  Object? source;
}

/// Kommentar am Zweig (Register „Überprüfen" der Referenz, `ap:Comments/
/// ap:Comment`). Die Referenz kennt keine Fäden: eine Antwort ist ein weiterer
/// Kommentar in derselben Liste (Reihenfolge = Datei).
class TopicComment {
  TopicComment({
    required this.text,
    required this.author,
    required this.dateTime,
    this.email = '',
  });
  String text;
  String author;
  String email;
  DateTime dateTime;

  TopicComment copy() =>
      TopicComment(text: text, author: author, dateTime: dateTime, email: email);

  bool sameAs(TopicComment o) =>
      o.text == text &&
      o.author == author &&
      o.email == email &&
      o.dateTime == dateTime;
}

/// Kennung eines eigenen Symbols (`ap:CustomIcon IconSignature`) in
/// [Topic.icons] bzw. [IconMarkerDef.urn]: `custom:<Signatur>`. Die Bilddaten
/// liegen in [MindMap.customIcons].
const customIconPrefix = 'custom:';

bool isCustomIcon(String icon) => icon.startsWith(customIconPrefix);

String customIconKey(String signature) => '$customIconPrefix$signature';

String customIconSignature(String icon) =>
    icon.substring(customIconPrefix.length);

class CustomProperty {
  CustomProperty({required this.name, required this.value, this.type = 'text'});
  String name;
  String value;

  /// text | number | date | currency | boolean
  String type;
}

class Topic {
  Topic({
    required this.id,
    this.text = '',
    List<Topic>? children,
    this.source,
  }) : children = children ?? [];

  /// `OId` (Base64-GUID). Eindeutig in der Map.
  String id;
  String text;

  /// Die Datei hat für diesen Zweig gar keinen Text (`ap:Text` fehlt). Das
  /// Referenzprogramm zeigt das Hauptthema dann grau als „Hauptthema“.
  bool textMissing = false;
  FontSpec font = FontSpec();
  List<FontRange> fontRanges = [];

  /// Notiz als XHTML-Fragment (`ap:NotesXhtmlData`), null = keine.
  String? notesXhtml;
  Hyperlink? hyperlink;

  /// Weitere Links (Referenz 17: mehrere Links je Zweig; der erste steht in
  /// [hyperlink], alle weiteren in `ap:HyperlinkGroup/ap:IndexedHyperlink`).
  List<Hyperlink> moreLinks = [];

  /// Beschriftung (Referenz: Label, `ap:Bookmark Name`), null = keine.
  String? label;

  /// Zweig-Erinnerung, null = keine.
  TopicReminder? reminder;
  List<Attachment> attachments = [];
  TopicImage? image;

  /// Lage von Bild und Text, null = Map-Design (Referenz: Bild links).
  ImagePosition? imagePosition;

  /// Stock-Icons als URN, z. B. `${kUrn}FlagRed`; eigene Symbole als
  /// `custom:<Signatur>` ([customIconKey]).
  List<String> icons = [];

  /// Kommentare (Register „Überprüfen"), älteste zuerst.
  List<TopicComment> comments = [];

  /// Textmarker / Tags (`ap:TextLabels`).
  List<String> tags = [];
  TaskInfo task = TaskInfo();
  List<CustomProperty> properties = [];

  /// Formeln wie in der Referenz (`ap:TopicFormulas/ap:Formula FormulaText`),
  /// z. B. `[Gewicht]=SUM(Children[Gewicht])`. Die linke Seite ist eine
  /// berechnete Eigenschaft in [properties] (Wert = zuletzt berechnet).
  List<String> formulas = [];

  Argb? fillColor;
  Argb? lineColor;

  /// Smart Fill (Referenz: bedingte Füllfarbe, `ap:ConditionalRules`).
  List<SmartFillRule> smartFill = [];
  TopicShape shape = TopicShape.inherit;
  TopicLayout layout = TopicLayout.inherit;
  bool collapsed = false;

  /// Filterzustand wie in der Referenz (`ap:TopicViewGroup/ap:Visibility`):
  /// [hidden] = durch Filter ausgeblendet (samt Unterzweigen),
  /// [faded] = abgeblendet. Wird mit der Map gespeichert.
  bool hidden = false;
  bool faded = false;

  /// „Filter ignorieren" (`ap:FilterSettings IgnoreFilters`): Filter blenden
  /// diesen Zweig nie aus oder ab.
  bool ignoreFilters = false;

  /// Manuelle Position relativ zum Elternthema (`ap:Offset CX/CY`), null = auto.
  double? offsetX;
  double? offsetY;

  /// Hauptzweig frei positioniert (`ap:Offset OffsetPriority`, Referenz:
  /// Ziehpunkt schwarz). Ohne Pin ist der Offset nur ein Hinweis auf die Seite.
  bool offsetPinned = false;

  /// Nummerierung der Unterzweige ab diesem Zweig, null = keine.
  TopicNumbering? numbering;

  /// Linienform zu den Unterzweigen (`SubTopicsConnectionStyle`), null = Design.
  BranchLineStyle? branchLine;

  /// Bevorzugte Breite in mm (`ap:TopicLayout Width`), null = Design.
  double? width;

  /// Abstand zu den Unterzweigen bzw. zwischen ihnen in mm
  /// (`DistanceFromParent`/`DistanceBetweenSiblings`), null = Design.
  double? childSpacing;
  double? siblingSpacing;

  /// Callout-Themen hängen an diesem Thema, ohne Teil des Baums zu sein.
  List<Topic> callouts = [];
  List<Topic> children;

  /// Opakes Original-XML (vom format-Layer gesetzt und gelesen).
  Object? source;

  /// Alle Links: [hyperlink] und [moreLinks].
  List<Hyperlink> get allLinks => [?hyperlink, ...moreLinks];

  Iterable<Topic> get descendants sync* {
    for (final c in children) {
      yield c;
      yield* c.descendants;
    }
  }

  /// Flache Kopie: alle Felder (auch Listen, [children] und [callouts])
  /// werden per Referenz geteilt; [id] ersetzt die ID. Grundlage von
  /// [deepCopy] und der Ansichts-Projektion – neue Felder hier eintragen.
  Topic shallowCopy({String? id}) =>
      Topic(id: id ?? this.id, text: text, children: children, source: source)
        ..textMissing = textMissing
        ..font = font
        ..fontRanges = fontRanges
        ..notesXhtml = notesXhtml
        ..hyperlink = hyperlink
        ..moreLinks = moreLinks
        ..label = label
        ..reminder = reminder
        ..attachments = attachments
        ..image = image
        ..imagePosition = imagePosition
        ..icons = icons
        ..comments = comments
        ..tags = tags
        ..task = task
        ..properties = properties
        ..formulas = formulas
        ..fillColor = fillColor
        ..lineColor = lineColor
        ..smartFill = smartFill
        ..shape = shape
        ..layout = layout
        ..collapsed = collapsed
        ..hidden = hidden
        ..faded = faded
        ..ignoreFilters = ignoreFilters
        ..offsetX = offsetX
        ..offsetY = offsetY
        ..offsetPinned = offsetPinned
        ..numbering = numbering
        ..branchLine = branchLine
        ..width = width
        ..childSpacing = childSpacing
        ..siblingSpacing = siblingSpacing
        ..callouts = callouts;

  /// Tiefe Kopie. [newIds] vergibt neue IDs (für Kopieren/Einfügen).
  Topic deepCopy({String Function()? newIds}) =>
      shallowCopy(id: newIds?.call() ?? id)
        ..font = font.copy()
        ..fontRanges = fontRanges.map((r) => r.copy()).toList()
        ..hyperlink = hyperlink?.copy()
        ..moreLinks = moreLinks.map((l) => l.copy()).toList()
        ..reminder = reminder?.copy()
        ..attachments = attachments
            .map((a) =>
                Attachment(name: a.name, binId: a.binId, source: a.source))
            .toList()
        ..image = image == null
            ? null
            : TopicImage(
                binId: image!.binId,
                width: image!.width,
                height: image!.height,
                source: image!.source,
              )
        ..icons = List.of(icons)
        ..comments = comments.map((c) => c.copy()).toList()
        ..tags = List.of(tags)
        ..task = task.copy()
        ..properties = properties
            .map((p) =>
                CustomProperty(name: p.name, value: p.value, type: p.type))
            .toList()
        ..formulas = List.of(formulas)
        ..smartFill = smartFill.map((r) => r.copy()).toList()
        ..numbering = numbering?.copy()
        ..callouts = callouts.map((c) => c.deepCopy(newIds: newIds)).toList()
        ..children = children.map((c) => c.deepCopy(newIds: newIds)).toList();
}

/// Aufgaben-Abhängigkeit einer Verbindung (Referenz: `cor:Custom`
/// `Uri="http://schemas.iaresearch.com/PTMAddin"` mit `DependencyType`).
/// [fromId] der Verbindung ist der Vorgänger, [toId] der Nachfolger.
enum TaskDependency {
  /// Ende → Anfang (Standard): Nachfolger beginnt nach dem Vorgänger.
  finishToStart,

  /// Anfang → Anfang.
  startToStart,

  /// Ende → Ende.
  finishToFinish,

  /// Anfang → Ende.
  startToFinish,
}

/// Verbindungspfeil zwischen zwei Themen (`ap:Relationship`).
class Relationship {
  Relationship({
    required this.id,
    required this.fromId,
    required this.toId,
    this.label = '',
    this.color,
    this.lineShape,
    this.startArrow,
    this.endArrow,
    this.dash,
    this.lineWidth,
    this.control1,
    this.control2,
    this.autoRoute,
    this.dependency,
    this.labelId,
    this.source,
  });
  String id;
  String fromId;
  String toId;
  String label;
  Argb? color;

  /// null = Map-Design (Referenz-Standard: Bézier).
  RelationshipLineShape? lineShape;

  /// Pfeil am Anfang/Ende, null = Map-Design (Standard: ohne / Pfeil).
  ArrowHead? startArrow;
  ArrowHead? endArrow;
  LineDash? dash;

  /// Linienbreite in pt wie in der Referenz, null = Map-Design.
  double? lineWidth;

  /// Bézier-Kontrollpunkte in mm relativ zur Mitte des jeweiligen Themas
  /// (`ap:Connection CX/CY`); null = automatisch.
  MmPoint? control1;
  MmPoint? control2;

  /// „Automatisch anpassen" (`ap:AutoRoute`), null = Standard (an).
  bool? autoRoute;

  /// Aufgaben-Abhängigkeit (Gantt), null = gewöhnliche Verbindung.
  TaskDependency? dependency;

  /// OId des Beschriftungs-Zweigs (`ap:FloatingTopics/ap:Topic`), null = keine
  /// bzw. noch nicht gespeichert. Verbindungen können an der Beschriftung
  /// beginnen oder enden.
  String? labelId;
  Object? source;

  /// Manuell geformt: Kontrollpunkte gelten statt der automatischen Kurve.
  bool get manualRoute =>
      autoRoute == false && control1 != null && control2 != null;

  Relationship copy() => Relationship(
        id: id,
        fromId: fromId,
        toId: toId,
        label: label,
        color: color,
        lineShape: lineShape,
        startArrow: startArrow,
        endArrow: endArrow,
        dash: dash,
        lineWidth: lineWidth,
        control1: control1,
        control2: control2,
        autoRoute: autoRoute,
        dependency: dependency,
        labelId: labelId,
        source: source,
      );
}

/// Punkt in Millimetern der Datei (Modell ohne dart:ui).
class MmPoint {
  const MmPoint(this.x, this.y);
  final double x;
  final double y;

  @override
  bool operator ==(Object other) =>
      other is MmPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

/// Umrandung um ein Thema und seine Unterthemen (`ap:Boundary`).
class Boundary {
  Boundary({
    required this.topicId,
    this.id,
    this.summary,
    this.fillColor,
    this.lineColor,
    this.shape,
    this.dash,
    this.lineWidth,
    this.source,
  });
  String topicId;

  /// `OId` der Umrandung (Ziel von Verbindungen), null = neu.
  String? id;

  /// Zusammenfassung (`ap:OneSummaryTopic`): Zweig an der Klammer, der wie ein
  /// Hauptzweig Unterzweige haben kann. Nur bei Klammer-Formen sichtbar.
  Topic? summary;
  Argb? fillColor;
  Argb? lineColor;

  /// null = Map-Design (Referenz-Standard: gekrümmte Linien).
  BoundaryShape? shape;
  LineDash? dash;
  double? lineWidth;
  Object? source;

  Boundary copy() => Boundary(
        topicId: topicId,
        id: id,
        summary: summary?.deepCopy(),
        fillColor: fillColor,
        lineColor: lineColor,
        shape: shape,
        dash: dash,
        lineWidth: lineWidth,
        source: source,
      );
}

/// Anordnung des Hintergrundbilds (`pri:ImageTileOption`): einmal mittig am
/// Hauptthema, auf die Map gestreckt, gekachelt (auch gespiegelt) oder als
/// Wasserzeichen (fest in der rechten unteren Ecke der Ansicht).
enum BackgroundTile { center, stretchFit, noFlip, flipX, flipY, flipXY, watermark }

/// Hintergrundbild der Map (`ap:StyleGroup/ap:BackgroundImageData`,
/// Daten im Medienspeicher wie Zweigbilder).
class MapBackgroundImage {
  MapBackgroundImage({
    required this.binId,
    this.tile = BackgroundTile.center,
    this.transparency,
    this.source,
  });

  String binId;
  BackgroundTile tile;

  /// Durchsichtigkeit in Prozent (0 = deckend, wie die Referenz), null = 0.
  int? transparency;
  Object? source;

  MapBackgroundImage copy() => MapBackgroundImage(
        binId: binId,
        tile: tile,
        transparency: transparency,
        source: source,
      );

  bool sameAs(MapBackgroundImage? o) =>
      o != null &&
      o.binId == binId &&
      o.tile == tile &&
      (o.transparency ?? 0) == (transparency ?? 0);
}

class MapMetadata {
  String? title;
  String? author;

  /// Autor zum Anzeigen (Fußzeile, PDF, Vergleich): Herstellernamen, die
  /// Vorlagen anderer Programme als Autor eintragen, zählen nicht.
  /// [author] selbst bleibt unverändert (verlustfreies Speichern).
  String? get displayAuthor {
    final a = author?.trim();
    if (a == null || a.isEmpty) return null;
    if (vendorAuthorPattern.hasMatch(a)) {
      return null;
    }
    return a;
  }

  String? company;
  String? keywords;
  String? description;
  DateTime? created;
  DateTime? modified;

  MapMetadata copy() => MapMetadata()
    ..title = title
    ..author = author
    ..company = company
    ..keywords = keywords
    ..description = description
    ..created = created
    ..modified = modified;
}

/// Wo ein Thema hängt (siehe [MindMap.visitTopics]).
enum TopicPlace {
  /// Hauptthema.
  root,

  /// Freies Thema.
  floating,

  /// Zusammenfassung einer Umrandung.
  summary,

  /// Unterzweig.
  child,

  /// Anmerkung (Callout) an einem Thema.
  callout,
}

class MindMap {
  MindMap({required this.root, this.source});

  Topic root;
  List<Topic> floatingTopics = [];
  List<Relationship> relationships = [];
  List<Boundary> boundaries = [];
  MapMetadata metadata = MapMetadata();

  /// Hintergrundfarbe der Map, null = Theme.
  Argb? backgroundColor;

  /// Hintergrundbild bzw. Wasserzeichen, null = keins.
  MapBackgroundImage? backgroundImage;

  /// Markierungsliste (Legende, `ap:MarkersSetGroup`), null = nicht in der
  /// Datei bzw. noch nicht bearbeitet (UI zeigt dann den Referenz-Standard).
  MarkerList? markerList;

  /// Hintergrundfarbe je Tag aus der Markierungsliste
  /// (`ap:TextLabelMarker/ap:TextLabelColor`), nur für die Darstellung.
  Map<String, Argb> tagColors = {};

  /// Bilddaten der eigenen Symbole je Signatur (PNG/ICO-Bytes,
  /// `ico/<…>.ico` im .mmap-Paket).
  Map<String, List<int>> customIcons = {};

  /// Standardformate der Datei (`ap:StyleGroup`), null = keine gelesen.
  MapStyle? style;

  /// Areole-Map-Design (`cor:Custom` an `ap:Map`), null = automatisch.
  String? designId;

  /// Vollständige `ap:StyleGroup` eines zugewiesenen Map-Designs (.mmas,
  /// opak, vom format-Layer gesetzt): der Writer ersetzt damit die
  /// StyleGroup der Datei wie die Referenz beim Zuweisen, [style] und der
  /// Hintergrund werden danach wie üblich darüber gepatcht. null = keine.
  Object? styleOverride;

  /// Aufgaben-Hervorhebung für alle Zweige (Referenz: „Nur aufgerollte
  /// Zweige hervorheben" aus, `HighlightRollupOnly="0"`); false = nur
  /// aufgerollte Zweige und ihre Unterzweige (`task_highlight.dart`).
  bool taskHighlights = false;

  /// Farben der Aufgaben-Hervorhebung (überfällig, gefährdet,
  /// abgeschlossen; null = Zustand nicht hervorheben).
  TaskHighlightColors taskHighlightColors = TaskHighlightColors.standard;

  /// Ansichtsdaten der Datei: Elementklassen, gespeicherte Abfragen, Folien.
  MapViews views = MapViews();
  /// Map-Kalender (Werktage, Arbeitsstunden, Feiertage), null = nicht in
  /// der Datei (Standard Mo–Fr, 8 h; siehe `map_calendar.dart`).
  MapCalendar? calendar;

  /// Opakes Original-`ap:Map`-Element.
  Object? source;

  /// Opake Zusatzdaten des format-Layers (ZIP-Einträge, Bin-Daten …).
  Object? package;

  /// Wurzeln aller Themenbäume: Hauptthema, freie Themen, Zusammenfassungen
  /// der Umrandungen (in dieser Reihenfolge).
  Iterable<Topic> get trees sync* {
    yield root;
    yield* floatingTopics;
    for (final b in boundaries) {
      if (b.summary case final s?) yield s;
    }
  }

  /// Alle Themen der [trees] samt Unterzweigen, ohne Anmerkungen (Callouts);
  /// alle einschließlich Anmerkungen liefert [visitTopics].
  Iterable<Topic> get allTopics sync* {
    for (final t in trees) {
      yield t;
      yield* t.descendants;
    }
  }

  /// Besucht jedes Thema einschließlich der Anmerkungen genau einmal: je
  /// Baum ([trees]) das Thema, dann rekursiv seine Unterzweige, dann seine
  /// Anmerkungen (samt deren Unterzweigen). [parent] ist das Thema, an dem
  /// [t] hängt (bei Anmerkungen der Besitzer), null bei Wurzeln.
  void visitTopics(
    void Function(Topic t, Topic? parent, TopicPlace place) visit,
  ) {
    void walk(Topic t, Topic? parent, TopicPlace place) {
      visit(t, parent, place);
      for (final c in t.children) {
        walk(c, t, TopicPlace.child);
      }
      for (final c in t.callouts) {
        walk(c, t, TopicPlace.callout);
      }
    }

    walk(root, null, TopicPlace.root);
    for (final f in floatingTopics) {
      walk(f, null, TopicPlace.floating);
    }
    for (final b in boundaries) {
      if (b.summary case final s?) walk(s, null, TopicPlace.summary);
    }
  }

  /// Umrandung, deren Zusammenfassung [t] ist (null = keine).
  Boundary? summaryOwner(Topic t) {
    for (final b in boundaries) {
      if (identical(b.summary, t)) return b;
    }
    return null;
  }

  Topic? findById(String id) {
    for (final t in allTopics) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Elternthema von [child], null für Root/Floating.
  Topic? parentOf(Topic child) {
    for (final t in allTopics) {
      if (t.children.contains(child)) return t;
    }
    return null;
  }

  /// Flache Kopie: alle Felder werden per Referenz geteilt. Grundlage von
  /// [deepCopy] und der Ansichts-Projektion – neue Felder hier eintragen.
  MindMap shallowCopy() => MindMap(root: root, source: source)
    ..floatingTopics = floatingTopics
    ..relationships = relationships
    ..boundaries = boundaries
    ..metadata = metadata
    ..backgroundColor = backgroundColor
    ..backgroundImage = backgroundImage
    ..markerList = markerList
    ..tagColors = tagColors
    ..customIcons = customIcons
    ..style = style
    ..designId = designId
    ..styleOverride = styleOverride
    ..taskHighlights = taskHighlights
    ..taskHighlightColors = taskHighlightColors
    ..views = views
    ..calendar = calendar
    ..package = package;

  MindMap deepCopy() => shallowCopy()
    ..root = root.deepCopy()
    ..floatingTopics = floatingTopics.map((t) => t.deepCopy()).toList()
    ..relationships = relationships.map((r) => r.copy()).toList()
    ..boundaries = boundaries.map((b) => b.copy()).toList()
    ..metadata = metadata.copy()
    ..backgroundImage = backgroundImage?.copy()
    ..markerList = markerList?.copy()
    ..tagColors = Map.of(tagColors)
    ..customIcons = Map.of(customIcons)
    ..style = style?.copy()
    ..views = views.copy();
}

/// Standardformat einer Objektart aus `ap:StyleGroup`
/// (`DefaultColor`, `DefaultText/Font`, `DefaultSubTopicShape`,
/// `DefaultTopicLayout`, `DefaultSubTopicsShape`).
///
/// Längen in mm wie in der Datei. Die Felder unterhalb von [branchLine] liest
/// Areole nur (Darstellung), geschrieben werden sie nicht.
class TopicStyleDefaults {
  TopicStyleDefaults({
    this.fillColor,
    this.lineColor,
    this.fontColor,
    this.fontSize,
    this.fontFamily,
    this.bold,
    this.shape,
    this.branchLine,
    this.italic,
    this.marginLeft,
    this.marginRight,
    this.marginTop,
    this.marginBottom,
    this.padding,
    this.width,
    this.siblingDistance,
    this.centerText,
  });

  Argb? fillColor;
  Argb? lineColor;
  Argb? fontColor;
  double? fontSize;
  String? fontFamily;
  bool? bold;

  /// Form; `inherit` steht für Formen, die Areole nicht kennt.
  TopicShape? shape;

  /// Linienart zu den Unterzweigen.
  BranchLineStyle? branchLine;

  bool? italic;

  /// Innenränder der Form (`DefaultSubTopicShape LeftMargin` …, mm).
  double? marginLeft;
  double? marginRight;
  double? marginTop;
  double? marginBottom;

  /// Zusätzlicher Innenabstand (`DefaultTopicLayout Padding`, mm).
  double? padding;

  /// Breite, ab der umbrochen wird (`DefaultTopicLayout Width`, mm).
  double? width;

  /// Abstand zwischen Geschwistern (`DistanceBetweenSiblings`, mm).
  double? siblingDistance;

  /// Text zentriert (`DefaultText TextAlignment=Center`).
  bool? centerText;

  TopicStyleDefaults copy() => TopicStyleDefaults(
        fillColor: fillColor,
        lineColor: lineColor,
        fontColor: fontColor,
        fontSize: fontSize,
        fontFamily: fontFamily,
        bold: bold,
        shape: shape,
        branchLine: branchLine,
        italic: italic,
        marginLeft: marginLeft,
        marginRight: marginRight,
        marginTop: marginTop,
        marginBottom: marginBottom,
        padding: padding,
        width: width,
        siblingDistance: siblingDistance,
        centerText: centerText,
      );

  /// Werte dieses Formats, fehlende aus [base] (Referenz: die Datei
  /// überschreibt das Standard-Design nur, wo sie etwas angibt).
  TopicStyleDefaults over(TopicStyleDefaults base) => TopicStyleDefaults(
        fillColor: fillColor ?? base.fillColor,
        lineColor: lineColor ?? base.lineColor,
        fontColor: fontColor ?? base.fontColor,
        fontSize: fontSize ?? base.fontSize,
        fontFamily: fontFamily ?? base.fontFamily,
        bold: bold ?? base.bold,
        shape: shape ?? base.shape,
        branchLine: branchLine ?? base.branchLine,
        italic: italic ?? base.italic,
        marginLeft: marginLeft ?? base.marginLeft,
        marginRight: marginRight ?? base.marginRight,
        marginTop: marginTop ?? base.marginTop,
        marginBottom: marginBottom ?? base.marginBottom,
        padding: padding ?? base.padding,
        width: width ?? base.width,
        siblingDistance: siblingDistance ?? base.siblingDistance,
        centerText: centerText ?? base.centerText,
      );

  /// Vergleicht die Werte, die Areole in die Datei schreibt.
  bool sameAs(TopicStyleDefaults o) =>
      o.fillColor == fillColor &&
      o.lineColor == lineColor &&
      o.fontColor == fontColor &&
      o.fontSize == fontSize &&
      o.fontFamily == fontFamily &&
      o.bold == bold &&
      o.shape == shape &&
      o.branchLine == branchLine;
}

/// Map-Design der Datei (Ausschnitt aus `ap:StyleGroup`, den Areole nutzt).
/// Ebenen wie die Referenz: [central] = Hauptthema, [main] = Hauptzweige
/// (Level 0), [sub] = Unterzweige (Level 1), [deep] = ab Level 2.
class MapStyle {
  MapStyle({
    TopicStyleDefaults? central,
    TopicStyleDefaults? main,
    TopicStyleDefaults? sub,
    TopicStyleDefaults? deep,
    TopicStyleDefaults? callout,
    TopicStyleDefaults? floating,
    TopicStyleDefaults? calloutSub,
    TopicStyleDefaults? floatingSub,
    TopicStyleDefaults? floatingDeep,
    this.orgChart = const [],
    this.timeline = const [],
    this.hideCollapseSign,
    this.relationshipColor,
    this.relationshipDash,
    this.relationshipWidth,
    this.relationshipShape,
    this.relationshipStart,
    this.relationshipEnd,
    this.boundaryShape,
    this.boundaryDash,
    this.boundaryWidth,
    this.flowchart,
  })  : central = central ?? TopicStyleDefaults(),
        main = main ?? TopicStyleDefaults(),
        sub = sub ?? TopicStyleDefaults(),
        deep = deep ?? TopicStyleDefaults(),
        callout = callout ?? TopicStyleDefaults(),
        floating = floating ?? TopicStyleDefaults(),
        calloutSub = calloutSub ?? TopicStyleDefaults(),
        floatingSub = floatingSub ?? TopicStyleDefaults(),
        floatingDeep = floatingDeep ?? TopicStyleDefaults();

  TopicStyleDefaults central;
  TopicStyleDefaults main;
  TopicStyleDefaults sub;
  TopicStyleDefaults deep;
  TopicStyleDefaults callout;
  TopicStyleDefaults floating;

  // Nur gelesen (Darstellung), nicht geschrieben:

  /// Unterzweige von Anmerkungen (`CalloutSubTopicDefaultsGroup`).
  TopicStyleDefaults calloutSub;

  /// Unterzweige freier Anmerkungen (`LabelSubTopicDefaultsGroup` Level 0/1).
  TopicStyleDefaults floatingSub;
  TopicStyleDefaults floatingDeep;

  /// Organigramm-Ebenen: [0] = `OrgChartTopicDefaultsGroup`, danach
  /// `OrgChartSubTopicDefaultsGroup` Level 0, 1 … (die letzte gilt weiter).
  List<TopicStyleDefaults> orgChart;

  /// Zeitachsen-Ebenen (`TimelineSubTopicDefaultsGroup` Level 0, 1 …).
  List<TopicStyleDefaults> timeline;

  /// Ein-/Ausklapp-Knöpfe ausgeblendet (`ap:Structure HideCollapseSign`).
  bool? hideCollapseSign;

  Argb? relationshipColor;
  LineDash? relationshipDash;
  double? relationshipWidth;
  RelationshipLineShape? relationshipShape;
  ArrowHead? relationshipStart;
  ArrowHead? relationshipEnd;

  BoundaryShape? boundaryShape;
  LineDash? boundaryDash;
  double? boundaryWidth;

  /// Flussdiagramm/Konzept-Map der Referenz (Hauptthema mit
  /// `SubTopicsAlignment=Flow`): freies Layout aus frei platzierten Formen
  /// und Verbindungen, das leere Hauptthema ist unsichtbar. Nur gelesen.
  bool? flowchart;

  /// Format für ein Thema der Ebene [level] (0 = Hauptthema) bzw. Art.
  TopicStyleDefaults forLevel(int level) => switch (level) {
        0 => central,
        1 => main,
        2 => sub,
        _ => deep,
      };

  MapStyle copy() => MapStyle(
        central: central.copy(),
        main: main.copy(),
        sub: sub.copy(),
        deep: deep.copy(),
        callout: callout.copy(),
        floating: floating.copy(),
        calloutSub: calloutSub.copy(),
        floatingSub: floatingSub.copy(),
        floatingDeep: floatingDeep.copy(),
        orgChart: [for (final o in orgChart) o.copy()],
        timeline: [for (final o in timeline) o.copy()],
        hideCollapseSign: hideCollapseSign,
        relationshipColor: relationshipColor,
        relationshipDash: relationshipDash,
        relationshipWidth: relationshipWidth,
        relationshipShape: relationshipShape,
        relationshipStart: relationshipStart,
        relationshipEnd: relationshipEnd,
        boundaryShape: boundaryShape,
        boundaryDash: boundaryDash,
        boundaryWidth: boundaryWidth,
        flowchart: flowchart,
      );

  bool sameAs(MapStyle? o) =>
      o != null &&
      o.central.sameAs(central) &&
      o.main.sameAs(main) &&
      o.sub.sameAs(sub) &&
      o.deep.sameAs(deep) &&
      o.callout.sameAs(callout) &&
      o.floating.sameAs(floating) &&
      o.relationshipColor == relationshipColor &&
      o.relationshipDash == relationshipDash &&
      o.relationshipWidth == relationshipWidth &&
      o.relationshipShape == relationshipShape &&
      o.relationshipStart == relationshipStart &&
      o.relationshipEnd == relationshipEnd &&
      o.boundaryShape == boundaryShape &&
      o.boundaryDash == boundaryDash &&
      o.boundaryWidth == boundaryWidth &&
      o.flowchart == flowchart;
}
