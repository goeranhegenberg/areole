// Beispiel-Map für Struktur-Tests und -Screenshots: Verbindungen (eine
// automatisch, eine von Hand geformt mit Beschriftung), Umrandungen in
// mehreren Formen (inkl. Klammer), Anmerkungen, freie Anmerkung,
// Nummerierung, Organigramm-Ast und ein frei positionierter Hauptzweig.

import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/model/mind_map.dart';

Topic _t(String text, [List<Topic> children = const []]) =>
    Topic(id: newMmapId(), text: text, children: List.of(children));

/// Map „Radreise Ostsee" mit allen Struktur-Elementen.
MindMap structureSample() {
  final route = _t('Route', [
    _t('Tag 1: Lübeck – Kühlungsborn'),
    _t('Tag 2: bis Warnemünde'),
    _t('Tag 3: Fischland-Darß'),
  ])
    ..numbering = TopicNumbering(depth: 1);
  final rad = _t('Fahrrad', [
    _t('Flickzeug'),
    _t('Kettenöl'),
    _t('Ersatzschlauch'),
  ]);
  final schlafen = _t('Übernachtung', [
    _t('Zelt', [_t('Heringe'), _t('Plane')]),
    _t('Schlafsack'),
    _t('Isomatte'),
  ]);
  final team = _t('Team', [
    _t('Organisation', [_t('Göran'), _t('Janne')]),
    _t('Küche', [_t('Sebastian'), _t('Elke')]),
  ])
    ..layout = TopicLayout.orgChartDown;
  final kosten = _t('Kosten', [
    _t('Fähre'),
    _t('Campingplätze'),
    _t('Essen'),
  ]);
  final kettenoel = rad.children[1];
  final zelt = schlafen.children.first;
  kettenoel.callouts.add(_t('Vorher nachkaufen!'));
  final root = _t('Radreise Ostsee', [route, rad, schlafen, team, kosten]);
  final floating = _t('Wetter prüfen')
    ..offsetX = 6
    ..offsetY = -62;
  final map = MindMap(root: root)
    ..floatingTopics.add(floating)
    ..relationships.addAll([
      Relationship(
        id: newMmapId(),
        fromId: kosten.children.first.id,
        toId: route.children.first.id,
        label: 'Abfahrt',
        autoRoute: true,
      ),
      Relationship(
        id: newMmapId(),
        fromId: zelt.id,
        toId: kettenoel.id,
        autoRoute: true,
        endArrow: ArrowHead.openArrow,
      ),
    ])
    ..boundaries.addAll([
      Boundary(topicId: rad.id),
      Boundary(topicId: schlafen.id, shape: BoundaryShape.scallops),
      Boundary(topicId: kosten.id, shape: BoundaryShape.summaryCurve),
    ]);
  return map;
}
