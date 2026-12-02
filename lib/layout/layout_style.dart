// Gestaltungs-Vorgaben des Map-Designs, die das Layout beeinflussen
// (Formen je Ebene, Standardform von Verbindungen und Umrandungen).
//
// Die Layout-Engine bleibt frei von Farben und Flutter-Widgets: das Map-Design
// (lib/canvas/map_design.dart) liefert nur diese Werte.

import '../model/mind_map.dart';
import 'map_layout.dart';

class LayoutStyle {
  const LayoutStyle({
    this.central,
    this.main,
    this.sub,
    this.deep,
    this.callout,
    this.floating,
    this.relationshipShape = RelationshipLineShape.bezier,
    this.boundaryShape = BoundaryShape.curvedLine,
    this.fontFamily,
    this.topicStyles,
  });

  /// Vollständige Standardformate je Ebene (klassische Darstellung, siehe
  /// `topic_style.dart`). Gesetzt ⇒ Formen, Schrift, Ränder, Breiten und
  /// Abstände kommen je Ebene aus diesem Stil wie in der Referenz; null ⇒
  /// Areole-Maße ([LayoutConfig]).
  final MapStyle? topicStyles;

  /// Schriftart des Designs (z. B. „Segoe UI" bei klassischen Designs),
  /// null = Inter.
  final String? fontFamily;

  /// Formen je Objektart, null = Areole-Heuristik (Hauptzweige als Box,
  /// Unterzweige als Linie, im Organigramm/Zeitleiste als Box).
  final TopicShape? central;
  final TopicShape? main;
  final TopicShape? sub;
  final TopicShape? deep;
  final TopicShape? callout;
  final TopicShape? floating;

  final RelationshipLineShape relationshipShape;
  final BoundaryShape boundaryShape;

  /// Areole-Standard (INTSODE-Design).
  static const standard = LayoutStyle();

  /// Form für ein Thema der Art [kind] auf Ebene [level] (0 = Hauptthema).
  TopicShape? shapeFor(TopicKind kind, int level) => switch (kind) {
        TopicKind.central => central,
        TopicKind.main => main,
        TopicKind.sub => level <= 2 ? sub : deep,
        TopicKind.callout => callout,
        TopicKind.floating => floating,
      };

  @override
  bool operator ==(Object other) =>
      other is LayoutStyle &&
      other.central == central &&
      other.main == main &&
      other.sub == sub &&
      other.deep == deep &&
      other.callout == callout &&
      other.floating == floating &&
      other.relationshipShape == relationshipShape &&
      other.boundaryShape == boundaryShape &&
      other.fontFamily == fontFamily &&
      identical(other.topicStyles, topicStyles);

  @override
  int get hashCode => Object.hash(central, main, sub, deep, callout, floating,
      relationshipShape, boundaryShape, fontFamily,
      identityHashCode(topicStyles));
}
