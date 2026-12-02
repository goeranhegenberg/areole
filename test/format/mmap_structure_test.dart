// Round-Trip der Struktur-Felder: Verbindungen (Kontrollpunkte, Pfeile,
// Linienform, Strichart), Umrandungs-Form, Nummerierung (Referenz:
// Mm5Numbering), frei positionierte Hauptzweige, Map-Design (StyleGroup) und
// Areole-Design-Kennung. Jede Änderung: bearbeiten → MmapWriter → lesen → da.

import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'format_test_utils.dart';

const _fixture = '2026_Winter_Silvester_Tschechien.mmap';

void main() {
  late final bytes = fixtureBytes(_fixture);

  test('Packliste liest das Standard-Design aus der StyleGroup', () {
    final m = MmapReader.read(bytes);
    final s = m.style!;
    expect(s.central.fillColor, 0xfff4f4f4);
    expect(s.main.fillColor, 0xffeef4fa);
    expect(s.main.lineColor, 0xff3170af);
    expect(s.sub.fillColor, 0xffedf6f0);
    expect(s.deep.shape, TopicShape.line);
    expect(s.relationshipColor, 0xffc04b00);
    expect(s.relationshipDash, LineDash.roundDot);
    expect(s.boundaryShape, BoundaryShape.curvedLine);
    expect(m.designId, isNull);
  }, skip: packlistenSkip);

  test('Verbindung mit allen Feldern übersteht die Runde', () {
    final m = MmapReader.read(bytes);
    final a = m.root.children[0], b = m.root.children[1];
    m.relationships.add(Relationship(
      id: newMmapId(),
      fromId: a.id,
      toId: b.id,
      label: 'gehört zu',
      color: 0xff2b579a,
      lineShape: RelationshipLineShape.straight,
      startArrow: ArrowHead.oval,
      endArrow: ArrowHead.openArrow,
      dash: LineDash.dash,
      lineWidth: 2.5,
      control1: const MmPoint(12, -8),
      control2: const MmPoint(-20.5, 14),
      autoRoute: false,
    ));
    final xml = MmapWriter.writeDocumentXml(m);
    expect(xml, contains('CX="12." CY="-8."'));
    expect(xml, contains('AutoRouting="false"'));
    expect(xml, contains('ConnectionShape="${kUrn}OvalArrow"'));
    expect(xml, contains('LineShape="${kUrn}Straight"'));
    final back = MmapReader.read(MmapWriter.write(m));
    final r = back.relationships.single;
    expect(r.manualRoute, isTrue);
    expect(r.control2, const MmPoint(-20.5, 14));
    expect(r.endArrow, ArrowHead.openArrow);
    expect(r.dash, LineDash.dash);
    expect(r.lineWidth, 2.5);
    expect(diffMaps(m, back), isEmpty);

    // Zweite Runde: Kontrollpunkte zurück auf automatisch.
    back.relationships.single
      ..autoRoute = true
      ..startArrow = null;
    final again = MmapReader.read(MmapWriter.write(back));
    expect(again.relationships.single.manualRoute, isFalse);
    expect(again.relationships.single.startArrow, isNull);
    expect(diffMaps(back, again), isEmpty);
  }, skip: packlistenSkip);

  test('Umrandung: Form, Strichart, Breite', () {
    final m = MmapReader.read(bytes);
    final t = m.root.children[2];
    m.boundaries.add(Boundary(
      topicId: t.id,
      lineColor: 0xffff7600,
      shape: BoundaryShape.scallops,
      dash: LineDash.longDash,
      lineWidth: 1.5,
    ));
    final xml = MmapWriter.writeDocumentXml(m);
    expect(xml, contains('BoundaryShape="${kUrn}Scallops"'));
    final back = MmapReader.read(MmapWriter.write(m));
    final b = back.boundaries.single;
    expect((b.shape, b.dash, b.lineWidth),
        (BoundaryShape.scallops, LineDash.longDash, 1.5));
    expect(diffMaps(m, back), isEmpty);
  }, skip: packlistenSkip);

  test('Nummerierung im .mmap-Format (cor:Custom Mm5Numbering)', () {
    final m = MmapReader.read(bytes);
    m.root.numbering = TopicNumbering(
      depth: 2,
      styles: ['I', 'a', '1', '1', '1'],
      levelTexts: ['Teil', '', '', '', ''],
    );
    final xml = MmapWriter.writeDocumentXml(m);
    expect(xml, contains('Uri="$numberingUri"'));
    expect(xml, contains('cst0:Numbering="I*a*1*1*1"'));
    expect(xml, contains('cst0:Level1Text="Teil"'));
    final back = MmapReader.read(MmapWriter.write(m));
    expect(back.root.numbering!.styles, ['I', 'a', '1', '1', '1']);
    expect(back.root.numbering!.depth, 2);
    expect(diffMaps(m, back), isEmpty);

    // Ändern patcht dasselbe Element, Entfernen löscht es.
    back.root.numbering!.depth = 3;
    final again = MmapReader.read(MmapWriter.write(back));
    expect(again.root.numbering!.depth, 3);
    again.root.numbering = null;
    final gone = MmapWriter.writeDocumentXml(again);
    expect(gone, isNot(contains('Mm5Numbering')));
  }, skip: packlistenSkip);

  test('Nummerierung aus einer Referenz-Vorlage wird gelesen', () {
    final m = MmapReader.read(bytes);
    final xml = MmapWriter.writeDocumentXml(m).replaceFirstMapped(
      RegExp(r'(<ap:OneTopic><ap:Topic[^>]*>)'),
      (match) => '${match[1]}<cor:Custom Index="0" Uri="$numberingUri" '
      'Dirty="0000000000000000" cst0:Depth="2" cst0:Level1Text="Ziel" '
      'cst0:Level2Text="Aufgabe" cst0:Level3Text="" cst0:Level4Text="" '
      'cst0:Level5Text="" cst0:Numbering="1*1*1*1*1" cst0:Separators=".*.*.*.*" '
      'cst0:Repeat="3" xmlns:cst0="$numberingUri"/>',
    );
    final topic = XmlDocument.parse(xml)
        .descendantElements
        .firstWhere((e) => e.name.local == 'Topic');
    final n = MmapReader.readTopicFields(topic).numbering!;
    expect(n.depth, 2);
    expect(n.levelTexts.take(2), ['Ziel', 'Aufgabe']);
    expect(n.separators, ['.', '.', '.', '.', '']);
  }, skip: packlistenSkip);

  test('Frei positionierter Hauptzweig: OffsetPriority wie die Referenz', () {
    final m = MmapReader.read(bytes);
    final t = m.root.children.first
      ..offsetX = 55
      ..offsetY = -32
      ..offsetPinned = true;
    final xml = MmapWriter.writeDocumentXml(m);
    expect(xml, contains('OffsetPriority="0"'));
    final back = MmapReader.read(MmapWriter.write(m));
    final bt = back.root.children.first;
    expect((bt.id, bt.offsetX, bt.offsetY, bt.offsetPinned),
        (t.id, 55.0, -32.0, true));
    // Position zurücksetzen.
    bt
      ..offsetX = null
      ..offsetY = null
      ..offsetPinned = false;
    final again = MmapReader.read(MmapWriter.write(back));
    expect(again.root.children.first.offsetPinned, isFalse);
    expect(again.root.children.first.offsetX, isNull);
  }, skip: packlistenSkip);

  test('Map-Design: StyleGroup-Änderungen und Design-Kennung', () {
    final m = MmapReader.read(bytes);
    m.designId = 'kaktus';
    m.style!
      ..main.fillColor = 0xffe6f2e8
      ..main.lineColor = 0xff2e7d4f
      ..deep.shape = TopicShape.roundedRectangle
      ..central.branchLine = BranchLineStyle.curve
      ..relationshipColor = 0xff2e7d4f
      ..relationshipEnd = ArrowHead.stealth
      ..boundaryShape = BoundaryShape.waves;
    final out = MmapWriter.write(m);
    final d = stableDiff(documentXmlOf(bytes), documentXmlOf(out));
    // Nur StyleGroup, Design-Kennung und Zeitstempel/Statistik ändern sich.
    expect(
      d.added.where((l) =>
          !l.contains('/StyleGroup') &&
          !l.contains('Custom') &&
          !l.contains('DateTimeStamps')),
      isEmpty,
    );
    final back = MmapReader.read(out);
    expect(back.designId, 'kaktus');
    expect(back.style!.main.fillColor, 0xffe6f2e8);
    expect(back.style!.deep.shape, TopicShape.roundedRectangle);
    expect(back.style!.relationshipEnd, ArrowHead.stealth);
    expect(back.style!.boundaryShape, BoundaryShape.waves);
    expect(diffMaps(m, back), isEmpty);
  }, skip: packlistenSkip);

  test('Neue Map aus der Vorlage: Struktur-Felder überleben', () {
    final m = MmapTemplate.newMap();
    final a = Topic(id: newMmapId(), text: 'A');
    final b = Topic(id: newMmapId(), text: 'B')
      ..callouts.add(Topic(id: newMmapId(), text: 'Hinweis')
        ..offsetX = 10
        ..offsetY = -12);
    m.root.children.addAll([a, b]);
    m.root.numbering = TopicNumbering();
    m.relationships.add(Relationship(
      id: newMmapId(),
      fromId: a.id,
      toId: b.id,
      autoRoute: true,
      endArrow: ArrowHead.arrow,
    ));
    m.boundaries.add(Boundary(topicId: b.id, shape: BoundaryShape.summaryArc));
    m.designId = 'tinte';
    final back = MmapReader.read(MmapWriter.write(m));
    expect(back.root.numbering, isNotNull);
    expect(back.relationships.single.endArrow, ArrowHead.arrow);
    expect(back.boundaries.single.shape, BoundaryShape.summaryArc);
    expect(back.root.children[1].callouts.single.offsetX, 10);
    expect(back.designId, 'tinte');
  });
}
