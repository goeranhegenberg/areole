// Erzeugte Beispiel-Maps mit erfundenen Inhalten für `test/fixtures/beispiele/`.
//
// Die echten Packlisten sind privat und nicht im Repo. Damit ein frischer
// Klon trotzdem sinnvolle Round-Trip-Tests hat, decken diese Maps die
// wichtigsten Fälle des .mmap-Formats ab: alle Modellfelder (Feldtest),
// Packliste mit Haken, Projekt mit Terminen/Ressourcen/Abhängigkeiten und
// eine Map mit Sonderfällen (Anmerkungen, freie Anmerkungen, Verbindungen,
// Umrandungen, Nummerierung, Filterzustand, Formeln, frei positionierter
// Hauptzweig, Organigramm, Zeitleiste, eigenes Design).
//
// Neu schreiben (OIds sind zufällig, die Dateien ändern sich dann):
//   flutter test test/format/beispiel_maps_test.dart --dart-define=BEISPIELE_SCHREIBEN=true

import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/model/mind_map.dart';
import 'package:xml/xml.dart';

import '../planning/planning_sample.dart';
import '../shots/website_shots_test.dart' show bikeTripMap, gardenPartyMap;
import 'full_map_builder.dart';

/// Dateiname → Erzeuger.
final Map<String, MindMap Function()> beispielMaps = {
  'feldtest.mmap': () => _erfunden(buildFullMap()),
  'sommerfest_2027.mmap': gardenPartyMap,
  'radtour_ostsee.mmap': bikeTripMap,
  'projektplan.mmap': () => _erfunden(planningSampleMap()),
  'sonderfaelle.mmap': sonderfaelleMap,
};

/// Ersetzt Vornamen aus den Test-Erzeugern durch erfundene.
MindMap _erfunden(MindMap map) {
  const namen = {'Göran': 'Alex', 'Elke': 'Kim', 'Anna': 'Robin'};
  String n(String s) => namen[s] ?? s;
  for (final t in map.allTopics) {
    t.tags = [for (final s in t.tags) n(s)];
    t.task.resources = [for (final s in t.task.resources) n(s)];
  }
  map.metadata.author = 'Areole';
  // Ersteller im Paket (Vorlage mit Benutzername) neutral setzen.
  final pkg = map.package;
  if (pkg is MmapPackage) {
    for (final e in pkg.document.descendantElements) {
      if (e.getAttribute('UserName') != null) {
        e.setAttribute('UserName', 'areole');
      }
    }
  }
  return map;
}

Topic _t(String text, [List<Topic> children = const []]) =>
    Topic(id: newMmapId(), text: text, children: List.of(children));

/// Werkstatt-Umzug (erfunden) mit den Sonderfällen des Formats.
MindMap sonderfaelleMap() {
  final map = MmapTemplate.newMap(rootText: 'Werkstatt-Umzug');

  final kisten = _t('Kisten', [
    _t('Werkzeug', [_t('Schraubendreher'), _t('Zangen')]),
    _t('Material', [_t('Schrauben'), _t('Dübel')]),
    _t('Kleinteile'),
  ])
    ..numbering = TopicNumbering(depth: 2)
    ..icons = ['${kUrn}FlagGreen', '${kUrn}Check'];
  kisten.children[2]
    ..hidden = true
    ..task.percentage = 100;
  kisten.children[1].faded = true;
  kisten.children[0].callouts.add(_t('Akku vorher laden'));

  final budget = _t('Budget', [
    _t('Transporter')
      ..properties = [CustomProperty(name: 'Kosten', value: '120', type: 'number')],
    _t('Helferessen')
      ..properties = [CustomProperty(name: 'Kosten', value: '45.5', type: 'number')],
  ])
    ..properties = [CustomProperty(name: 'Kosten', value: '165.5', type: 'number')]
    ..formulas = ['[Kosten]=SUM(Children[Kosten])'];

  final team = _t('Team', [
    _t('Fahren', [_t('Robin'), _t('Kim')]),
    _t('Tragen', [_t('Alex'), _t('Sam')]),
  ])
    ..layout = TopicLayout.orgChartDown;

  final ablauf = _t('Ablauf', [_t('Packen'), _t('Fahren'), _t('Aufbauen')])
    ..layout = TopicLayout.timeline;

  final alt = _t('Alte Werkstatt', [_t('Schlüssel abgeben')])
    ..collapsed = true
    ..offsetX = -60
    ..offsetY = 40
    ..offsetPinned = true
    ..fillColor = 0xfffff2cc
    ..lineColor = 0xffc4a224
    ..shape = TopicShape.hexagon;

  map.root.children.addAll([kisten, budget, team, ablauf, alt]);
  map.floatingTopics.add(_t('Parkplatz reservieren')
    ..offsetX = 10
    ..offsetY = -70);
  map.relationships.addAll([
    Relationship(
      id: newMmapId(),
      fromId: kisten.children.first.id,
      toId: team.children.first.id,
      label: 'zuerst',
      autoRoute: true,
    ),
    Relationship(
      id: newMmapId(),
      fromId: ablauf.children.first.id,
      toId: ablauf.children.last.id,
      endArrow: ArrowHead.openArrow,
      dash: LineDash.dash,
    ),
  ]);
  map.boundaries.addAll([
    Boundary(topicId: budget.id, shape: BoundaryShape.scallops),
    Boundary(topicId: team.id),
  ]);
  map.designId = 'kaktus';
  map.metadata
    ..title = 'Werkstatt-Umzug'
    ..author = 'Areole';
  return map;
}
