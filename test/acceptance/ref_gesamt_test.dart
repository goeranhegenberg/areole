// Referenz-Gesamtabnahme: eine Map, die ALLE Areole-Funktionen nutzt
// (Verbindungen mit Kontrollpunkten, alle Umrandungsformen, Anmerkungen,
// Nummerierung, Map-Design, Notizen, Links, Anhänge, Bild, Tags,
// Eigenschaften, Symbole inkl. umbenannter Markierungsliste, Aufgaben,
// Filterzustand, Zeichenformat pro Wort) – einmal als neue Map, einmal in
// einer Packlisten-Kopie.
//
// Läuft immer als Round-Trip-Test (schreiben → lesen → Werte da). Ist
// AREOLE_REF_GESAMT_DIR gesetzt, landen die Dateien und `expected.json`
// (XPath-Prüfungen) dort für `tool/ref_check_gesamt.ps1`.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/canvas/map_design.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/content/link_target.dart';
import 'package:areole/features/filter/filter_engine.dart';
import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/features/format/format_ops.dart';
import 'package:areole/features/markers/marker_actions.dart';
import 'package:areole/features/structure/structure_ops.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_structure.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';

final _dir = Platform.environment['AREOLE_REF_GESAMT_DIR'];

Topic _t(String text, [List<Topic> children = const []]) =>
    Topic(id: newMmapId(), text: text, children: List.of(children));

/// Alle Umrandungsformen (gruppierend und Klammern).
const _shapes = BoundaryShape.values;

/// Hängt den Zweig „Abnahme" mit allen Funktionen an [doc] an.
void applyEverything(MapDocument doc) {
  final map = doc.map;
  final pkg = map.package! as MmapPackage;
  final png = File('assets/icon/areole_icon_256.png').readAsBytesSync();
  final imageId = pkg.addBin(Uint8List.fromList(png));
  final attachmentId = pkg.addBin(
    Uint8List.fromList(utf8.encode('Anhang aus der Gesamtabnahme')),
  );

  final verbA = _t('Verbindung A');
  final verbB = _t('Verbindung B');
  final verbC = _t('Verbindung C');
  final bounded = [
    for (final s in _shapes)
      _t('Umrandung ${s.name}', [_t('Inhalt ${s.name}')]),
  ];
  final callout = _t('Anmerkung-Träger')
    ..callouts.add(_t('Anmerkung am Zweig'));
  final numbered = _t('Nummeriert', [
    _t('Erstens', [_t('Unterpunkt')]),
    _t('Zweitens'),
    _t('Drittens'),
  ]);
  final note = _t('Mit Notiz')
    ..notesXhtml = notesFromPlainText('Erste Zeile\nZweite Zeile & mehr');
  final web = _t('Weblink')
    ..hyperlink = Hyperlink(url: 'https://intsode.com/areole', absolute: true);
  final jump = _t(
    'Zweiglink',
  )..hyperlink = Hyperlink(url: LinkTarget.topicUrl(verbA.id), absolute: false);
  final attach = _t('Mit Anhang')
    ..attachments = [Attachment(name: 'notiz.txt', binId: attachmentId)];
  final image = _t('Mit Bild')
    ..image = TopicImage(binId: imageId, width: 18, height: 18)
    ..imagePosition = ImagePosition.above;
  final tags = _t('Mit Tags')..tags = ['Abnahme', 'Wichtig'];
  final props = _t('Mit Eigenschaften')
    ..properties = [
      CustomProperty(name: 'Gewicht', value: '1.25', type: 'number'),
      CustomProperty(name: 'Preis', value: '19.9', type: 'currency'),
      CustomProperty(
        name: 'Kaufdatum',
        value: '2026-11-02T00:00:00',
        type: 'date',
      ),
      CustomProperty(name: 'Gepackt', value: 'true', type: 'boolean'),
      CustomProperty(name: 'Laden', value: 'Globetrotter', type: 'text'),
    ];
  final icons = _t('Mit Symbolen')
    ..icons = ['${kUrn}FlagRed', '${kUrn}ThumbsUp'];
  final task = _t('Aufgabe')
    ..task = TaskInfo(
      percentage: 50,
      priority: 2,
      startDate: DateTime(2026, 11, 2, 8),
      dueDate: DateTime(2026, 11, 20, 17, 30),
      durationMinutes: 480,
      effortMinutes: 240,
      resources: ['Göran', 'Elke'],
    );
  // Meilenstein = Zeitpunkt: Die Referenz setzt sonst Fällig = Start.
  final milestone = _t('Meilenstein')
    ..task = TaskInfo(
      startDate: DateTime(2026, 11, 27),
      dueDate: DateTime(2026, 11, 27),
      milestone: true,
    );
  final done = _t('Erledigt')..task = TaskInfo(percentage: 100);
  final styled = _t('Fett und blau')
    ..font = FontSpec(family: 'Segoe UI', size: 12, color: 0xff101820)
    ..fontRanges = [
      FontRange(from: 0, to: 3, font: FontSpec(bold: true)),
      FontRange(
        from: 9,
        to: 12,
        font: FontSpec(color: 0xff009fe3, italic: true),
      ),
    ]
    ..fillColor = 0xffe2f4fd
    ..shape = TopicShape.capsule
    ..branchLine = BranchLineStyle.elbow
    ..width = 60;

  final abnahme =
      _t('Abnahme', [
          verbA,
          verbB,
          verbC,
          ...bounded,
          callout,
          numbered,
          note,
          web,
          jump,
          attach,
          image,
          tags,
          props,
          icons,
          task,
          milestone,
          done,
          styled,
        ])
        ..offsetX = 140
        ..offsetY = -60
        ..offsetPinned = true;

  doc.mutate('Abnahme anlegen', () {
    map.root.children.add(abnahme);
    map.floatingTopics.add(
      _t('Freie Anmerkung')
        ..offsetX = -120
        ..offsetY = 90,
    );
  });
  // Verbindungen: von Hand geformt (Kontrollpunkte) und automatisch.
  final manual = connectTopics(doc, verbA.id, verbC.id)!;
  updateRelationship(doc, manual.id, 'Verbindung formen', (r) {
    r
      ..label = 'Kontrollpunkte'
      ..autoRoute = false
      ..control1 = const MmPoint(25, -18)
      ..control2 = const MmPoint(-22, 16)
      ..lineShape = RelationshipLineShape.bezier
      ..startArrow = ArrowHead.oval
      ..endArrow = ArrowHead.openArrow
      ..dash = LineDash.dash
      ..lineWidth = 2
      ..color = 0xffff7600;
  });
  final auto = connectTopics(doc, verbB.id, task.id)!;
  updateRelationship(
    doc,
    auto.id,
    'Verbindungsform',
    (r) => r.lineShape = RelationshipLineShape.angled,
  );
  // Alle Umrandungsformen.
  for (var i = 0; i < _shapes.length; i++) {
    doc.select(bounded[i].id);
    toggleBoundaries(doc, shape: _shapes[i]);
  }
  updateBoundary(doc, bounded.first.id, 'Umrandung formatieren', (b) {
    b
      ..fillColor = 0x33009fe3
      ..lineColor = 0xff009fe3
      ..dash = LineDash.roundDot
      ..lineWidth = 1.5;
  });
  setNumbering(
    doc,
    NumberingScheme.alphaDecimal,
    depth: 2,
    topicId: numbered.id,
  );
  applyDesign(doc, MapDesigns.kaktus);
  // Markierungsliste: Gruppe und Symbol umbenannt, Status „Fertig" umbenannt.
  renameGroup(doc, 0, 'Ampel');
  renameIconMarker(doc, 0, 0, 'Sofort kaufen');
  renameProgressMarker(doc, 100, 'Gepackt');
  // Filterzustand: Erledigtes ausgeblendet (wie nach dem Packen).
  applyFilter(doc, TopicFilter(progress: {100}), FilterMode.hide);
}

/// XPath-Prüfungen für das Document.Xml der Referenz mit erwartetem Wert.
List<Map<String, String>> checksFor(MindMap map) {
  String topic(String text) => "//ap:Topic[ap:Text/@PlainText='$text']";
  const manual = "//ap:Relationship[ap:AutoRoute/@AutoRouting='false']";
  final markerList = map.markerList!;
  return [
    {
      'name': 'Themen gesamt',
      'xpath': 'count(//ap:Topic)',
      'expect': '${_countTopics(map)}',
    },
    {
      'name': 'Verbindungen',
      'xpath': 'count(//ap:Relationship)',
      'expect': '${map.relationships.length}',
    },
    {
      'name': 'Kontrollpunkt 1 X',
      'xpath':
          "number($manual/ap:ConnectionGroup[@Index='0']/ap:Connection/@CX)",
      'expect': '25',
    },
    {
      'name': 'Kontrollpunkt 1 Y',
      'xpath':
          "number($manual/ap:ConnectionGroup[@Index='0']/ap:Connection/@CY)",
      'expect': '-18',
    },
    {
      'name': 'Kontrollpunkt 2 X',
      'xpath':
          "number($manual/ap:ConnectionGroup[@Index='1']/ap:Connection/@CX)",
      'expect': '-22',
    },
    {
      'name': 'Kontrollpunkt 2 Y',
      'xpath':
          "number($manual/ap:ConnectionGroup[@Index='1']/ap:Connection/@CY)",
      'expect': '16',
    },
    {
      'name': 'Pfeil Anfang',
      'xpath':
          "string($manual/ap:ConnectionGroup[@Index='0']/ap:ConnectionStyle/@ConnectionShape)",
      'expect': urnForArrow(ArrowHead.oval),
    },
    {
      'name': 'Pfeil Ende',
      'xpath':
          "string($manual/ap:ConnectionGroup[@Index='1']/ap:ConnectionStyle/@ConnectionShape)",
      'expect': urnForArrow(ArrowHead.openArrow),
    },
    {
      'name': 'Linienart',
      'xpath': "string($manual/ap:LineStyle/@LineDashStyle)",
      'expect': urnForDash(LineDash.dash),
    },
    {
      'name': 'Beschriftung',
      'xpath': "string($manual/ap:FloatingTopics/ap:Topic/ap:Text/@PlainText)",
      'expect': 'Kontrollpunkte',
    },
    {
      'name': 'Winkel-Verbindung',
      'xpath':
          "count(//ap:Relationship[ap:RelationshipLineShape/@LineShape='${urnForLineShape(RelationshipLineShape.angled)}'])",
      'expect': '1',
    },
    {
      'name': 'Umrandungen',
      'xpath': 'count(//ap:Boundary)',
      'expect': '${map.boundaries.length}',
    },
    for (final s in _shapes)
      {
        'name': 'Umrandung ${s.name}',
        'xpath':
            "count(//ap:Boundary[ap:BoundaryShape/@BoundaryShape='${urnForBoundaryShape(s)}'])",
        'expect': '1',
      },
    {
      'name': 'Anmerkung',
      'xpath': "count(${topic('Anmerkung-Träger')}/ap:FloatingTopics/ap:Topic)",
      'expect': '1',
    },
    {
      'name': 'Freie Anmerkung',
      'xpath': "count(/ap:Map/ap:OneTopic/ap:Topic/ap:FloatingTopics/ap:Topic[ap:Text/@PlainText='Freie Anmerkung'])",
      'expect': '1',
    },
    {
      'name': 'Nummerierung',
      'xpath': "count(${topic('Nummeriert')}/cor:Custom[@Uri='$numberingUri'])",
      'expect': '1',
    },
    {
      'name': 'Nummerierung Tiefe',
      'xpath':
          "string(${topic('Nummeriert')}/cor:Custom[@Uri='$numberingUri']/@*[local-name()='Depth'])",
      'expect': '2',
    },
    {
      'name': 'Map-Design',
      'xpath':
          "string(/ap:Map/cor:Custom[@Uri='$areoleDesignUri']/@*[local-name()='Design'])",
      'expect': MapDesigns.kaktus.id,
    },
    {
      'name': 'Notiz',
      'xpath':
          "contains(string(${topic('Mit Notiz')}/ap:NotesGroup/ap:NotesXhtmlData), 'Zweite Zeile')",
      'expect': 'True',
    },
    {
      'name': 'Weblink',
      'xpath': "string(${topic('Weblink')}/ap:Hyperlink/@Url)",
      'expect': 'https://intsode.com/areole',
    },
    {
      'name': 'Zweiglink',
      'xpath':
          "contains(string(${topic('Zweiglink')}/ap:Hyperlink/@Url), 'xpointer')",
      'expect': 'True',
    },
    {
      'name': 'Anhang',
      'xpath':
          "count(${topic('Mit Anhang')}/ap:AttachmentGroup/ap:AttachmentData)",
      'expect': '1',
    },
    {
      'name': 'Bild',
      'xpath': "count(${topic('Mit Bild')}/ap:OneImage/ap:Image)",
      'expect': '1',
    },
    {
      'name': 'Tags',
      'xpath': "count(${topic('Mit Tags')}/ap:TextLabels/ap:TextLabel)",
      'expect': '2',
    },
    {
      'name': 'Eigenschaften',
      'xpath': "count(${topic('Mit Eigenschaften')}//ap:CustomProperty)",
      'expect': '5',
    },
    {
      'name': 'Symbole',
      'xpath': "count(${topic('Mit Symbolen')}/ap:IconsGroup/ap:Icons/ap:Icon)",
      'expect': '2',
    },
    {
      'name': 'Priorität',
      'xpath': "string(${topic('Aufgabe')}/ap:Task/@TaskPriority)",
      'expect': '${kUrn}Prio2',
    },
    {
      'name': 'Fortschritt',
      'xpath': "number(${topic('Aufgabe')}/ap:Task/@TaskPercentage)",
      'expect': '50',
    },
    {
      'name': 'Ressourcen',
      'xpath': "string(${topic('Aufgabe')}/ap:Task/@Resources)",
      'expect': 'Göran; Elke',
    },
    {
      'name': 'Meilenstein',
      'xpath': "string(${topic('Meilenstein')}/ap:Task/@Milestone)",
      'expect': 'true',
    },
    {
      'name': 'Start',
      'xpath': "substring(${topic('Aufgabe')}/ap:Task/@StartDate, 1, 10)",
      'expect': '2026-11-02',
    },
    {
      'name': 'Fällig',
      'xpath': "substring(${topic('Aufgabe')}/ap:Task/@DeadlineDate, 1, 10)",
      'expect': '2026-11-20',
    },
    {
      'name': 'Ausgeblendet (Filter)',
      'xpath':
          'count(//ap:Topic[ap:TopicViewGroup/ap:Visibility/@Hidden=\'true\'])',
      'expect': '${map.allTopics.where((t) => t.hidden).length}',
    },
    {
      'name': 'Erledigt ausgeblendet',
      'xpath':
          "string(${topic('Erledigt')}/ap:TopicViewGroup/ap:Visibility/@Hidden)",
      'expect': 'true',
    },
    {
      'name': 'Zeichenformat pro Wort',
      'xpath': "count(${topic('Fett und blau')}/ap:Text/ap:FontRange)",
      'expect': '2',
    },
    {
      'name': 'Schriftart',
      'xpath': "string(${topic('Fett und blau')}/ap:Text/ap:Font/@Name)",
      'expect': 'Segoe UI',
    },
    {
      'name': 'Gruppe umbenannt',
      'xpath': 'string(/ap:Map/ap:MarkersSetGroup/ap:IconMarkersSets/ap:IconMarkersSet[1]/ap:Name/@Name)',
      'expect': markerList.groups.first.name,
    },
    {
      'name': 'Symbol umbenannt',
      'xpath': 'string(/ap:Map/ap:MarkersSetGroup/ap:IconMarkersSets/ap:IconMarkersSet[1]/ap:IconMarkers/ap:IconMarker[1]/ap:Name/@Name)',
      'expect': 'Sofort kaufen',
    },
    {
      'name': 'Hauptzweig frei positioniert',
      'xpath': "count(${topic('Abnahme')}/ap:Offset[@OffsetPriority])",
      'expect': '1',
    },
  ];
}

int _countTopics(MindMap map) {
  var n = 0;
  void walk(Topic t) {
    n++;
    t.children.forEach(walk);
    t.callouts.forEach(walk);
  }

  walk(map.root);
  map.floatingTopics.forEach(walk);
  // Beschriftungen der Verbindungen sind in der Referenz eigene Themen.
  n += map.relationships.where((r) => r.label.isNotEmpty).length;
  return n;
}

/// Werte der Gesamt-Map nach dem Lesen (Areole- oder Referenz-Datei).
void verifyGesamt(MindMap back) {
  Topic t(String text) => back.allTopics.firstWhere((x) => x.text == text);

  expect(back.relationships.length, 2);
  final manual = back.relationships.firstWhere(
    (r) => r.label == 'Kontrollpunkte',
  );
  expect(manual.manualRoute, isTrue);
  expect(manual.control1, const MmPoint(25, -18));
  expect(manual.control2, const MmPoint(-22, 16));
  expect(manual.startArrow, ArrowHead.oval);
  expect(manual.endArrow, ArrowHead.openArrow);
  expect(manual.dash, LineDash.dash);
  expect(back.boundaries.map((b) => b.shape).toSet(), _shapes.toSet());
  expect(t('Anmerkung-Träger').callouts.single.text, 'Anmerkung am Zweig');
  expect(t('Nummeriert').numbering!.styles.first, 'A');
  expect(back.designId, MapDesigns.kaktus.id);
  expect(t('Mit Anhang').attachments.single.name, 'notiz.txt');
  expect(t('Mit Bild').image, isNotNull);
  expect(t('Mit Tags').tags, ['Abnahme', 'Wichtig']);
  expect(t('Mit Eigenschaften').properties.length, 5);
  expect(t('Aufgabe').task.resources, ['Göran', 'Elke']);
  expect(t('Erledigt').hidden, isTrue);
  expect(t('Fett und blau').fontRanges.length, 2);
  expect(t('Fett und blau').font.family, 'Segoe UI');
  expect(back.markerList!.groups.first.name, 'Ampel');
  expect(back.markerList!.groups.first.markers.first.name, 'Sofort kaufen');
  expect(t('Abnahme').offsetPinned, isTrue);
}

void main() {
  (MapDocument, String) newMap() {
    final doc = MapDocument(
      map: MmapTemplate.newMap(
        rootText: 'Areole Gesamtabnahme',
        userName: 'goeran',
      ),
      title: 'gesamt_neu',
    );
    applyEverything(doc);
    return (doc, 'gesamt_neu.mmap');
  }

  (MapDocument, String) packliste() {
    final doc = MapDocument(
      map: MmapReader.read(
        fixtureBytes('2026_Winter_Silvester_Tschechien.mmap'),
      ),
      title: 'gesamt_packliste',
    );
    applyEverything(doc);
    return (doc, 'gesamt_packliste.mmap');
  }

  for (final (file, make, skip) in [
    ('gesamt_neu.mmap', newMap, null),
    ('gesamt_packliste.mmap', packliste, packlistenSkip),
  ]) {
    test('Gesamt-Map übersteht die .mmap-Runde: $file', () {
      final (doc, name) = make();
      final bytes = MmapWriter.write(doc.map);
      verifyGesamt(MmapReader.read(bytes));

      final dir = _dir;
      if (dir == null) return;
      final out = Directory(dir)..createSync(recursive: true);
      File(p.join(out.path, name)).writeAsBytesSync(bytes);
      final list = File(p.join(out.path, 'expected.json'));
      final all = list.existsSync()
          ? (jsonDecode(list.readAsStringSync()) as List)
                .cast<Map<String, dynamic>>()
          : <Map<String, dynamic>>[];
      all.removeWhere((e) => e['file'] == name);
      all.add({'file': name, 'checks': checksFor(doc.map)});
      list.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(all));
    }, skip: skip);
  }

  // Gegenrichtung: von der Referenz gespeicherte Kopien (ref_*.mmap, erzeugt von
  // tool/ref_check_gesamt.ps1) liest Areole mit denselben Werten.
  final dir = _dir;
  final refCopies = dir != null && Directory(dir).existsSync()
      ? Directory(dir)
            .listSync()
            .whereType<File>()
            .where((f) => p.basename(f.path).startsWith('ref_'))
            .toList()
      : const <File>[];
  for (final f in refCopies) {
    test(
      'Von der Referenz gespeichert, in Areole gelesen: ${p.basename(f.path)}',
      () {
        verifyGesamt(MmapReader.read(f.readAsBytesSync()));
      },
    );
  }
}
