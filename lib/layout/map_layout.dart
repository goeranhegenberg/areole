// Ergebnis der Layout-Engine: Rechtecke, Verbindungslinien, Relationen,
// Umrandungen. Reine Geometrie in Map-Koordinaten (Pixel bei Zoom 1).

import 'dart:ui';

import '../design/icons/task_markers.dart';
import '../model/mind_map.dart';
import '../model/task_highlight.dart';
import 'structure_geometry.dart';
import 'task_card.dart' show TaskAlert, TaskCardLine;
import 'text_measurer.dart';
import 'topic_style.dart';

/// Rolle eines Themas für Stil und Layout.
enum TopicKind {
  central,
  main,
  sub,
  floating,
  callout;

  bool get isFree => this == floating || this == callout;
}

/// Richtung, in die der Ast vom Elternthema wegwächst.
enum BranchSide { none, right, left, down, up }

/// Art einer Verbindungslinie.
enum ConnectorStyle {
  /// Organisch geschwungen (Map/rechts/links).
  curve,

  /// Rechtwinklig mit runden Ecken (Baum, Organigramm).
  elbow,

  /// Kurzer Stiel von der Zeitachse zum Thema.
  stem,
}

/// Inhaltselemente eines Themas, relativ zur linken oberen Ecke des Themas.
class TopicContent {
  TopicContent({
    this.shapeSize,
    required this.size,
    required this.textRect,
    required this.textStyle,
    required this.maxTextWidth,
    required this.firstLineHeight,
    this.progressRect,
    this.priorityRect,
    this.overdueRect,
    this.rollupRect,
    this.alert = TaskAlert.none,
    this.highlight,
    this.iconRects = const [],
    this.indicatorRects = const [],
    this.tagRects = const [],
    this.tagFontSize = 10.5,
    this.imageRect,
    this.taskCardRect,
    this.taskCardLines,
    this.propertyCardRect,
    this.propertyNameWidth = 0,
    this.displayText,
    this.numberText,
    this.numberRect,
  });

  final Size size;

  /// Größe der Form, wenn darunter Kästen hängen (Referenz: Tags,
  /// Aufgabeninfo, Eigenschaften), sonst null (= [size]).
  final Size? shapeSize;
  final Rect textRect;
  final TopicTextStyle textStyle;
  final double maxTextWidth;
  final double firstLineHeight;
  final Rect? progressRect;
  final Rect? priorityRect;

  /// Klassisch: Überfällig-Symbol (Kalender mit Warndreieck), sonst null.
  final Rect? overdueRect;

  /// Aufgerollter Zweig (Referenz: „Aufgabeninfo bis hierhin aufrollen"):
  /// Aufroll-Symbol vor dem Fortschritt, sonst null.
  final Rect? rollupRect;

  /// Klassisch: Warnsymbol der Aufgaben-Hervorhebung (gefährdet/überfällig).
  final TaskAlert alert;

  /// Aufgaben-Hervorhebung (Füllung statt der eigenen), null = keine.
  final TaskHighlight? highlight;
  final List<(String, Rect)> iconRects;
  final List<(TopicIndicator, Rect)> indicatorRects;

  /// Tags (`ap:TextLabels`) als Etiketten unter dem Text.
  final List<(String, Rect)> tagRects;
  final double tagFontSize;
  final Rect? imageRect;

  /// Aufgabeninfo-Karte unter dem Text (Termine, Ressourcen …), null = keine.
  final Rect? taskCardRect;

  /// Zeilen der Aufgabeninfo-Karte (nach dem Map-Kalender berechnet).
  final List<TaskCardLine>? taskCardLines;

  /// Eigenschaften-Tabelle unter Text/Aufgabeninfo (`property_card.dart`),
  /// null = keine; [propertyNameWidth] = Breite der Namensspalte.
  final Rect? propertyCardRect;
  final double propertyNameWidth;

  /// Gekürzter Anzeigetext (lange Texte mit „…"), null = voller Text.
  final String? displayText;
  /// Nummerierung vor dem Text (Referenz: nicht editierbar), sonst null.
  final String? numberText;
  final Rect? numberRect;
}

/// Platzierung eines Themas.
class TopicBox {
  TopicBox({
    required this.topic,
    required this.kind,
    required this.level,
    required this.side,
    required this.branchIndex,
    required this.shape,
    required this.content,
    required this.origin,
    this.parentId,
    this.lineArgb,
    this.hiddenCount = 0,
    this.hidden = false,
    this.childArrangement = BranchSide.right,
    this.siblingsHorizontal = false,
    this.style,
    this.family = TopicFamily.map,
  });

  final Topic topic;
  final TopicKind kind;

  /// 0 = Zentralthema, 1 = Hauptthema …; freie Themen zählen ab 0.
  final int level;
  final BranchSide side;

  /// Index des Hauptasts (für die Astfarbe), -1 beim Zentralthema.
  final int branchIndex;
  final TopicShape shape;
  final TopicContent content;

  /// Linke obere Ecke in Map-Koordinaten.
  Offset origin;
  final String? parentId;

  /// Linienfarbe aus der Datei (geerbt), null = Areole-Astfarbe.
  final Argb? lineArgb;

  /// Anzahl verborgener direkter Unterzweige (eingeklappt), sonst 0.
  final int hiddenCount;

  /// Nicht gezeichnet (leeres Hauptthema eines Flussdiagramms/einer
  /// Konzept-Map wie in der Referenz), bleibt aber wählbar.
  final bool hidden;

  /// Richtung, in die die Unterthemen wachsen (für Einklapp-Knopf/Vorschau).
  final BranchSide childArrangement;

  /// Geschwister liegen nebeneinander (Organigramm, Zeitleiste) statt untereinander.
  final bool siblingsHorizontal;

  /// Wirksamer Stil (Ebene + Werte des Zweigs) in der klassischen
  /// Darstellung, null in den Areole-Designs.
  final ResolvedTopicStyle? style;

  /// Baum, zu dem das Thema gehört (Map, freie Anmerkung, Anmerkung).
  final TopicFamily family;

  String get id => topic.id;
  Size get size => content.size;
  Rect get rect => origin & content.size;

  /// Umriss der Form (ohne darunter hängende Kästen).
  Rect get shapeRect => origin & (content.shapeSize ?? content.size);

  /// Form samt der Symbole daneben (klassisches Design: Link/Notiz/Anhang
  /// rechts neben der Form) – dort setzen Linien und Einklapp-Knopf an.
  Rect get lineRect {
    final r = shapeRect;
    final ind = content.indicatorRects;
    if (style == null || ind.isEmpty) return r;
    final right = origin.dx + ind.last.$2.right;
    return right <= r.right ? r : Rect.fromLTRB(r.left, r.top, right, r.bottom);
  }
  bool get hasChildren => topic.children.isNotEmpty;
  bool get collapsed => hiddenCount > 0;

  /// Einklapp-Knopf vorhanden (nicht am Hauptthema, wie die Referenz).
  bool get hasToggle => hasChildren && kind != TopicKind.central;

  Rect abs(Rect local) => local.shift(origin);

  /// Ankerpunkt für die Linie zu den Unterthemen bzw. vom Elternthema.
  /// Bei Linien-Form sitzt der Anker auf der Unterstreichung.
  double get anchorY => shape == TopicShape.line || shape == TopicShape.none
      ? shapeRect.bottom
      : shapeRect.center.dy;

  /// Kapsel „n" eingeklappter Zweige im Referenz-Design: Abstand hinter der
  /// Form, Mindestbreite, Höhe (bei 400 % gemessen).
  static const refPillGap = 21.25;
  static const refPillMinWidth = 20.75;
  static const refPillHeight = 11.0;

  /// Position des Einklapp-Knopfs (Mittelpunkt).
  Offset get toggleCenter {
    final r = lineRect;
    if (style != null && collapsed) {
      // Mitte der Kapsel (Breite für eine Ziffer, reicht zum Treffen).
      const d = refPillGap + refPillMinWidth / 2;
      return switch (childArrangement) {
        BranchSide.left => Offset(r.left - d, anchorY),
        BranchSide.down => Offset(r.center.dx, r.bottom + refPillGap + refPillHeight / 2),
        BranchSide.up => Offset(r.center.dx, r.top - refPillGap - refPillHeight / 2),
        BranchSide.right || BranchSide.none => Offset(r.right + d, anchorY),
      };
    }
    switch (childArrangement) {
      case BranchSide.left:
        return Offset(r.left - 9, anchorY);
      case BranchSide.down:
        return Offset(r.center.dx, r.bottom + 9);
      case BranchSide.up:
        return Offset(r.center.dx, r.top - 9);
      case BranchSide.right:
      case BranchSide.none:
        return Offset(r.right + 9, anchorY);
    }
  }

  Rect get toggleRect => Rect.fromCircle(center: toggleCenter, radius: 8);
}

class Connector {
  Connector({
    required this.parentId,
    required this.childId,
    required this.from,
    required this.to,
    required this.style,
    required this.side,
    required this.depth,
    required this.branchIndex,
    this.lineArgb,
    this.elbowX,
    this.elbowY,
    this.lineStyle,
    this.stubArgb,
  });

  final String parentId;
  final String childId;
  final Offset from;
  final Offset to;
  final ConnectorStyle style;
  final BranchSide side;

  /// Ebene des Kindes (1 = Hauptast).
  final int depth;
  final int branchIndex;
  final Argb? lineArgb;

  /// Knickpunkt für Ellbogen-Linien (Baum: x des Stiels, Organigramm: y).
  final double? elbowX;
  final double? elbowY;

  /// Linienform aus dem Zweig-Format (geerbt), null = Map-Design.
  final BranchLineStyle? lineStyle;

  /// Referenz: Farbe des Stücks vom Elternzweig bis zum Sammelstrich
  /// (Linienfarbe des Elternzweigs), null = wie [lineArgb].
  final Argb? stubArgb;
}

class RelationshipGeometry {
  RelationshipGeometry({
    required this.relationship,
    required this.p0,
    required this.c1,
    required this.c2,
    required this.p3,
    this.shape = RelationshipLineShape.bezier,
    this.fromCenter = Offset.zero,
    this.toCenter = Offset.zero,
    this.partial = false,
    Offset? handle1,
    Offset? handle2,
    this.endRelative = false,
  })  : h1 = handle1 ?? c1,
        h2 = handle2 ?? c2 {
    final r = relationshipPath(shape, p0, c1, c2, p3);
    path = r.path;
    startDir = r.startDir;
    endDir = r.endDir;
    mid = shape == RelationshipLineShape.bezier ? at(0.5) : pathMidpoint(path);
  }

  /// Referenz-Design: Anfasser [handle1]/[handle2] = Endpunkt + Kontrollpunkt
  /// der Datei; die Kurve erreicht sie mit ihrem Scheitel, die Bézier-Punkte
  /// liegen 4/3 so weit vom Endpunkt entfernt.
  factory RelationshipGeometry.ref({
    required Relationship relationship,
    required Offset p0,
    required Offset handle1,
    required Offset handle2,
    required Offset p3,
    RelationshipLineShape shape = RelationshipLineShape.bezier,
    Offset fromCenter = Offset.zero,
    Offset toCenter = Offset.zero,
  }) =>
      RelationshipGeometry(
        relationship: relationship,
        p0: p0,
        c1: bezierFromHandle(p0, handle1),
        c2: bezierFromHandle(p3, handle2),
        p3: p3,
        shape: shape,
        fromCenter: fromCenter,
        toCenter: toCenter,
        handle1: handle1,
        handle2: handle2,
        endRelative: true,
      );

  /// Bézier-Punkt zum Anfasser [handle] am Endpunkt [end] (Referenz).
  static Offset bezierFromHandle(Offset end, Offset handle) =>
      end + (handle - end) * (4 / 3);

  final Relationship relationship;
  final Offset p0;
  final Offset c1;
  final Offset c2;
  final Offset p3;
  final RelationshipLineShape shape;

  /// Anfasser der Kontrollpunkte (in den Areole-Designs = [c1]/[c2]).
  final Offset h1;
  final Offset h2;

  /// Kontrollpunkte der Datei gelten ab den Endpunkten (Referenz-Design),
  /// sonst ab den Themenmitten.
  final bool endRelative;

  /// Mitten der verbundenen Themen (Bezug der Kontrollpunkte in der Datei).
  final Offset fromCenter;
  final Offset toCenter;

  /// Teilverbindung: ein Ende ist eingeklappt – nur ein Stummel am sichtbaren
  /// Thema (wie die Referenz).
  final bool partial;

  late final Path path;

  /// Richtung am Anfang (vom Thema weg) und am Ende (zum Thema hin).
  late final Offset startDir;
  late final Offset endDir;

  /// Mitte der Linie (Beschriftung).
  late final Offset mid;

  Rect get bounds => path.getBounds().inflate(12);

  /// Punkt auf der Kurve bei [t] (0..1).
  Offset at(double t) {
    final u = 1 - t;
    return p0 * (u * u * u) +
        c1 * (3 * u * u * t) +
        c2 * (3 * u * t * t) +
        p3 * (t * t * t);
  }

}

class BoundaryGeometry {
  BoundaryGeometry({
    required this.boundary,
    required this.path,
    required this.bounds,
    this.shape = BoundaryShape.curvedLine,
    this.area = Rect.zero,
    this.topicLineArgb,
  });
  final Boundary boundary;

  /// Linienfarbe des umrandeten Zweigs (Referenz-Design: Standardfarbe der
  /// Umrandung, wenn die Datei keine setzt).
  final Argb? topicLineArgb;
  final Path path;
  final Rect bounds;
  final BoundaryShape shape;

  /// Umschlossene Fläche (Hülle des Teilbaums ohne Rand).
  final Rect area;

  /// Klammer statt Umriss (zusammenfassende Umrandung).
  bool get summary => shape.isSummary;
}

/// Zeitachse des Zeitleisten-Layouts.
class TimelineAxis {
  TimelineAxis({
    required this.topicId,
    required this.start,
    required this.end,
    required this.ticks,
  });
  final String topicId;
  final Offset start;
  final Offset end;
  final List<double> ticks;
}

/// Callout-Zeiger vom Callout zum Besitzer-Thema.
class CalloutPointer {
  CalloutPointer({
    required this.calloutId,
    required this.ownerId,
    required this.tip,
  });
  final String calloutId;
  final String ownerId;
  final Offset tip;
}

class MapLayout {
  MapLayout({
    required this.boxes,
    required this.paintOrder,
    required this.connectors,
    required this.relationships,
    required this.boundaries,
    required this.axes,
    required this.callouts,
    required this.bounds,
  });

  final Map<String, TopicBox> boxes;
  final List<TopicBox> paintOrder;
  final List<Connector> connectors;
  final List<RelationshipGeometry> relationships;
  final List<BoundaryGeometry> boundaries;
  final List<TimelineAxis> axes;
  final List<CalloutPointer> callouts;

  /// Umschließendes Rechteck aller Elemente.
  final Rect bounds;

  static final empty = MapLayout(
    boxes: const {},
    paintOrder: const [],
    connectors: const [],
    relationships: const [],
    boundaries: const [],
    axes: const [],
    callouts: const [],
    bounds: Rect.zero,
  );

  TopicBox? operator [](String id) => boxes[id];

  /// Oberstes Thema unter [p] (inkl. kleiner Toleranz [slop]).
  TopicBox? hitTest(Offset p, {double slop = 0}) {
    for (var i = paintOrder.length - 1; i >= 0; i--) {
      final b = paintOrder[i];
      if (b.rect.inflate(slop).contains(p)) return b;
    }
    return null;
  }

  /// Einklapp-Knopf unter [p].
  TopicBox? hitToggle(Offset p, {double slop = 2}) {
    for (var i = paintOrder.length - 1; i >= 0; i--) {
      final b = paintOrder[i];
      if (!b.hasToggle) continue;
      if ((b.toggleCenter - p).distance <= 8 + slop) return b;
    }
    return null;
  }

  /// Verbindung nahe [p] (Abstand ≤ [tolerance]), die oberste zuerst.
  RelationshipGeometry? hitRelationship(Offset p, {double tolerance = 6}) {
    // Abhängigkeits-Symbole zuerst (sie liegen oft auf anderen Linien).
    for (var i = relationships.length - 1; i >= 0; i--) {
      final g = relationships[i];
      if (g.relationship.dependency != null &&
          !g.partial &&
          dependencyIconRect(g.mid, g.p0, g.p3).inflate(3).contains(p)) {
        return g;
      }
    }
    for (var i = relationships.length - 1; i >= 0; i--) {
      final g = relationships[i];
      if (!g.bounds.inflate(tolerance).contains(p)) continue;
      if (distanceToPath(g.path, p) <= tolerance) return g;
      if ((g.mid - p).distance <= 14 && g.relationship.label.isNotEmpty) {
        return g;
      }

    }
    return null;
  }

  /// Umrandung unter [p]: auf dem Umriss/der Klammer oder in der Fläche
  /// (nicht auf einem Thema); bei Verschachtelung die innerste.
  BoundaryGeometry? hitBoundary(Offset p, {double tolerance = 6}) {
    BoundaryGeometry? best;
    var bestArea = double.infinity;
    for (final b in boundaries) {
      if (!b.bounds.inflate(tolerance).contains(p)) continue;
      final onLine = distanceToPath(b.path, p) <= tolerance;
      final inside = !b.summary && b.path.contains(p);
      if (!onLine && !inside) continue;
      final a = b.bounds.width * b.bounds.height;
      if (a < bestArea) {
        bestArea = a;
        best = b;
      }
    }
    return best;
  }

  BoundaryGeometry? boundaryOf(String topicId) {
    for (final b in boundaries) {
      if (b.boundary.topicId == topicId) return b;
    }
    return null;
  }

  RelationshipGeometry? relationshipById(String id) {
    for (final r in relationships) {
      if (r.relationship.id == id) return r;
    }
    return null;
  }

  /// Alle Themen, deren Rechteck [r] schneidet.
  Iterable<TopicBox> intersecting(Rect r) =>
      paintOrder.where((b) => b.rect.overlaps(r));
}
