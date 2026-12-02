// Gezoomter Linien-Vergleich mit dem Referenzprogramm (alles zwischen den Zweigen:
// Verbindungslinien, Umrandungen, Beziehungen, Abhängigkeiten, Anmerkungs-
// zeiger, Einklapp-Kreis/Kapsel).
//
// 1. Test-Map erzeugen (nur in einen Temp-Ordner, nie ins Repo):
//      flutter test test/shots/zoom_linien_test.dart --dart-define=SHOTS=true
//        --dart-define=ZL_MAKE=<temp-ordner>
//    → <temp-ordner>/Linien_Test.mmap (Umrandungen, Verbindungen, Abhängigkeit,
//      Anmerkung, freie Anmerkung, eingeklappte Zweige, Linienformen).
// 2. Areole rendern (gleicher Maler wie die Fläche, echte Schriften):
//      flutter test test/shots/zoom_linien_test.dart --dart-define=SHOTS=true
//        --dart-define=ZL_SRC=<ordner mit .mmap-KOPIEN> [--dart-define=ZL_TAG=nachher]
//    → build/shots/zoom_linien/areole_<tag>_<zoom>/<name>.png (200 % und 400 %).
// Gegenstück der Referenz: Render-Skript in tool/ mit -Zoom 2|4, Ausschnitte:
// `python tool/zoom_vergleich_linien.py`.

import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/plan_actions.dart';
import 'package:areole/features/structure/structure_ops.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/map_image.dart';
import 'package:areole/render/vector/scene_builder.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');
const _make = String.fromEnvironment('ZL_MAKE');
const _src = String.fromEnvironment('ZL_SRC');
const _tag = String.fromEnvironment('ZL_TAG', defaultValue: 'vorher');
const _geo = String.fromEnvironment('ZL_GEO');

Topic _t(String text, [List<Topic> children = const []]) =>
    Topic(id: newMmapId(), text: text, children: List.of(children));

/// Test-Map mit allen Elementen zwischen den Zweigen.
MindMap buildLinienTest() {
  final map = MmapTemplate.newMap(rootText: 'Linien-Test');
  final doc = MapDocument(map: map);
  final rahmen = _t('Umrandung', [_t('Erstes Kind'), _t('Zweites Kind')]);
  final sammel = _t('Sammelstrich', [
    _t('Oben', [_t('Enkel 1'), _t('Enkel 2')]),
    _t('Mitte'),
    _t('Unten mit längerem Text'),
  ]);
  final zu = _t('Eingeklappt', [_t('a'), _t('b'), _t('c')])..collapsed = true;
  final callout = _t('Mit Anmerkung')..callouts.add(_t('Anmerkung'));
  final box = _t('Gefüllt', [_t('Kind A'), _t('Kind B')])
    ..fillColor = 0xffe2f4fd
    ..shape = TopicShape.roundedRectangle;
  final gerade = _t('Gerade Linien', [_t('g1'), _t('g2'), _t('g3')])
    ..branchLine = BranchLineStyle.straight;
  final kurve = _t('Kurven', [_t('k1'), _t('k2'), _t('k3')])
    ..branchLine = BranchLineStyle.curve;
  final winkel = _t('Winkel eckig', [_t('w1'), _t('w2'), _t('w3')])
    ..branchLine = BranchLineStyle.elbow;
  final start = _t('Vorgänger')
    ..task = TaskInfo(
      startDate: DateTime(2026, 11, 2, 8),
      dueDate: DateTime(2026, 11, 4, 17),
      durationMinutes: 3 * 480,
    );
  final ziel = _t('Nachfolger')
    ..task = TaskInfo(
      startDate: DateTime(2026, 11, 5, 8),
      dueDate: DateTime(2026, 11, 6, 17),
      durationMinutes: 2 * 480,
    );
  // Seitenmarke wie in den Packlisten (CX = ±30 mm): die Referenz legt Zweige
  // ohne Offset alle nach rechts.
  for (final t in [rahmen, sammel, zu, callout, box]) {
    t.offsetX = 30;
    t.offsetY = 0;
  }
  for (final t in [gerade, kurve, winkel, start, ziel]) {
    t.offsetX = -30;
    t.offsetY = 0;
  }
  doc.mutate('Test-Map', () {
    map.root.children.addAll([
      rahmen,
      sammel,
      zu,
      callout,
      box,
      gerade,
      kurve,
      winkel,
      start,
      ziel,
    ]);
    map.floatingTopics.add(_t('Freie Anmerkung')
      ..offsetX = -40
      ..offsetY = 75);
  });
  doc.select(rahmen.id);
  toggleBoundaries(doc);
  doc.select(box.id);
  toggleBoundaries(doc, shape: BoundaryShape.rectangle);
  doc.select(kurve.id);
  toggleBoundaries(doc);
  doc.select(sammel.id);
  toggleBoundaries(doc);
  doc.select(winkel.children[1].id);
  toggleBoundaries(doc);
  connectTopics(doc, sammel.children.first.id, gerade.children.last.id);
  final manual = connectTopics(doc, zu.id, kurve.children.first.id)!;
  updateRelationship(doc, manual.id, 'Verbindung formen', (r) {
    r
      ..label = 'Beschriftung'
      ..dash = LineDash.dash;
  });
  addDependency(doc, start.id, ziel.id);
  return map;
}

/// Anmerkungen ohne Offset an verschiedenen Zweigen (Lage in der Referenz messen)
/// und Verbindungen in verschiedenen Lagen (automatische Linienführung).
MindMap buildAnmerkungTest() {
  final map = MmapTemplate.newMap(rootText: 'Anmerkungen');
  final doc = MapDocument(map: map);
  final kurz = _t('Kurz')..callouts.add(_t('A1'));
  final lang = _t('Ein viel längerer Hauptzweig')
    ..callouts.add(_t('Anmerkung mit Text'));
  final zwei = _t('Zwei Anmerkungen')
    ..callouts.addAll([_t('Erste'), _t('Zweite')]);
  final unter = _t('Mit Unterzweig', [
    _t('Unterzweig')..callouts.add(_t('Unten')),
    _t('Zweiter Unterzweig'),
  ]);
  final links = _t('Links')..callouts.add(_t('Anmerkung links'));
  final linksUnter = _t('Links mit Kind', [
    _t('Kind links')..callouts.add(_t('L2')),
  ]);
  for (final t in [kurz, lang, zwei, unter]) {
    t.offsetX = 30;
    t.offsetY = 0;
  }
  for (final t in [links, linksUnter]) {
    t.offsetX = -30;
    t.offsetY = 0;
  }
  final r1 = _t('Ziel rechts oben');
  final r2 = _t('Ziel rechts unten');
  final l1 = _t('Ziel links');
  for (final t in [r1, r2]) {
    t.offsetX = 30;
    t.offsetY = 0;
  }
  l1
    ..offsetX = -30
    ..offsetY = 0;
  doc.mutate('Test-Map', () {
    map.root.children.addAll([kurz, lang, zwei, unter, r1, r2, links, linksUnter, l1]);
  });
  connectTopics(doc, kurz.id, r2.id);
  connectTopics(doc, r1.id, l1.id);
  connectTopics(doc, links.id, linksUnter.children.first.id);
  connectTopics(doc, unter.children.last.id, lang.id);
  return map;
}

/// Verbindungen in vielen Lagen (gleiche Seite nah/fern, gegenüber, zum
/// Kind, zwischen Unterzweigen) – automatische Linienführung messen.
MindMap buildVerbindungTest() {
  final map = MmapTemplate.newMap(rootText: 'Verbindungen');
  final doc = MapDocument(map: map);
  final r = [
    for (var i = 1; i <= 6; i++)
      _t(i == 3 ? 'Rechts $i breiter Zweig' : 'Rechts $i',
          [_t('R$i a'), _t('R$i b')])
        ..offsetX = 30
        ..offsetY = 0,
  ];
  final l = [
    for (var i = 1; i <= 6; i++)
      _t(i == 2 ? 'Links $i mit mehr Text' : 'Links $i', [_t('L$i a')])
        ..offsetX = -30
        ..offsetY = 0,
  ];
  doc.mutate('Test-Map', () => map.root.children.addAll([...r, ...l]));
  for (final (a, b) in [
    (r[0], r[1]),
    (r[0], r[3]),
    (r[0], l[5]),
    (r[1], l[4]),
    (r[2], r[2].children.first),
    (r[1].children.last, r[4].children.first),
    (l[1], l[2]),
    (l[0], l[4]),
    (r[5], l[0]),
    (r[3].children.first, l[3].children.first),
    (map.root, r[5]),
  ]) {
    connectTopics(doc, a.id, b.id);
  }
  return map;
}

/// Von Hand geformte Verbindungen (Kontrollpunkte aus der Datei).
MindMap buildManuellTest() {
  final map = MmapTemplate.newMap(rootText: 'Manuell');
  final doc = MapDocument(map: map);
  final a = _t('Start oben')
    ..offsetX = 30
    ..offsetY = 0;
  final b = _t('Ziel unten')
    ..offsetX = 30
    ..offsetY = 0;
  final c = _t('Links')
    ..offsetX = -30
    ..offsetY = 0;
  doc.mutate('Test-Map', () => map.root.children.addAll([a, b, c]));
  for (final (x, y, cp1, cp2) in [
    (a, b, const MmPoint(25, -18), const MmPoint(-22, 16)),
    (b, c, const MmPoint(0, 30), const MmPoint(10, 30)),
  ]) {
    final r = connectTopics(doc, x.id, y.id)!;
    updateRelationship(doc, r.id, 'Verbindung formen', (r) {
      r
        ..autoRoute = false
        ..control1 = cp1
        ..control2 = cp2;
    });
  }
  return map;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Test-Map erzeugen', (tester) async {
    for (final (name, map) in [
      ('Linien_Test', buildLinienTest()),
      ('Anmerkung_Test', buildAnmerkungTest()),
      ('Verbindung_Test', buildVerbindungTest()),
      ('Manuell_Test', buildManuellTest()),
    ]) {
      File('$_make/$name.mmap')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(MmapWriter.write(map));
    }
    // Freie Anmerkung neben einem frei positionierten Hauptzweig (weicht
    // die Anmerkung aus?): aus einer Packlisten-KOPIE im selben Ordner.
    final src = File('$_make/2015_Schweden_drei Wochen.mmap');
    if (src.existsSync()) {
      final map = MmapReader.read(src.readAsBytesSync());
      map.root.children.firstWhere((t) => t.text.startsWith('Bade-'))
        ..offsetX = 5
        ..offsetY = -105
        ..offsetPinned = true;
      File('$_make/Frei_Test.mmap').writeAsBytesSync(MmapWriter.write(map));
    }
  }, skip: !_shots || _make.isEmpty);

  // Lage der Zweige in mm ab Mitte Hauptthema (links, oben, Breite, Höhe) –
  // gleiches Format wie das Geometrie-Skript der Referenz.
  testWidgets('Geometrie ausgeben', (tester) async {
    final map = MmapReader.read(File(_geo).readAsBytesSync());
    final layout = layoutMap(map);
    final root = layout[map.root.id]!.rect.center;
    const mm = 96 / 25.4;
    String f(double v) => v.toStringAsFixed(2).padLeft(8);
    for (final b in layout.paintOrder) {
      final r = b.rect.shift(-root);
      // ignore: avoid_print
      print('${'  ' * b.level}${b.topic.text.padRight(28)} '
          '${f(r.left / mm)} ${f(r.top / mm)} ${f(r.width / mm)} ${f(r.height / mm)}');
    }
    for (final g in layout.relationships) {
      Offset m(Offset p) => (p - root) / mm;
      // ignore: avoid_print
      print('[Verbindung] ${map.findById(g.relationship.fromId)?.text} -> '
          '${map.findById(g.relationship.toId)?.text}: p0 ${m(g.p0)} '
          'p3 ${m(g.p3)} Mitte ${m(g.mid)}');
    }
  }, skip: _geo.isEmpty);

  testWidgets('Maps bei 200 % und 400 % rendern', (tester) async {
    await tester.runAsync(() async {
      for (final f in Directory(_src).listSync().whereType<File>()) {
        if (!f.path.endsWith('.mmap')) continue;
        final name =
            Uri.decodeComponent(f.uri.pathSegments.last).replaceAll('.mmap', '');
        for (final zoom in [2, 4]) {
          final map = MmapReader.read(await f.readAsBytes());
          final png = await renderMapPng(
            map,
            maxSize: const Size(5000, 5000),
            padding: 8,
            pixelRatio: zoom.toDouble(),
          );
          final out =
              File('build/shots/zoom_linien/areole_${_tag}_$zoom/$name.png');
          await out.parent.create(recursive: true);
          await out.writeAsBytes(png);
        }
      }
    });
  }, skip: !_shots || _src.isEmpty, timeout: const Timeout(Duration(minutes: 10)));
}
