// Markierungsliste (ap:MarkersSetGroup): lesen, unverändert lassen,
// Bedeutungen umbenennen, Gruppen/Farben ergänzen - jeweils mit .mmap-Runde.

import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';

const _fixture = '2025_Winter_Schweden.mmap';

bool _inMarkers(String line) => line.contains('/MarkersSetGroup');

void main() {
  late final bytes = fixtureBytes(_fixture);

  test('liest die Markierungsliste der Packliste', () {
    final m = MmapReader.read(bytes);
    final l = m.markerList!;
    expect(l.groups.map((g) => g.name), ['Flaggen', 'Pfeile', 'Smileys']);
    expect(l.groups.first.markers, hasLength(7));
    expect(l.groups.first.markers.first.urn, '${kUrn}FlagGreen');
    expect(l.groups.first.markers.first.name, 'Ja');
    expect(l.groups.every((g) => g.exclusive), isTrue);
    expect(l.singleIcons.map((i) => i.name), contains('Entscheidung'));
    expect(l.progress.map((p) => p.value), [0, 25, 50, 75, 100]);
    expect(l.priorities, hasLength(5));
    expect(l.progressName, 'Status');
    // Kaputte Umlaute aus alten Referenz-Versionen: Anzeige repariert.
    final blue = l.groups.first.markers.firstWhere(
      (i) => i.urn == '${kUrn}FlagBlue',
    );
    expect(markerDisplayName(blue.name), 'Rückstellen');
    expect(l.nextInGroup('${kUrn}FlagGreen'), '${kUrn}FlagYellow');
    expect(l.nextInGroup('${kUrn}FlagBlack'), '${kUrn}FlagGreen');
    expect(l.nextInGroup('${kUrn}ThumbsUp'), isNull);
  }, skip: packlistenSkip);

  test('alle Packlisten: Liste gelesen, unverändert geschrieben', () {
    for (final f in packlistFixtures()) {
      final b = f.readAsBytesSync();
      final m = MmapReader.read(b);
      expect(m.markerList, isNotNull, reason: f.path);
      final out = MmapWriter.write(m);
      final d = stableDiff(documentXmlOf(b), documentXmlOf(out));
      expect(d.added.where(_inMarkers), isEmpty, reason: f.path);
      expect(d.removed.where(_inMarkers), isEmpty, reason: f.path);
    }
  }, skip: packlistenSkip);

  test('Bedeutung umbenennen ändert nur diesen Namen', () {
    final m = MmapReader.read(bytes);
    m.markerList!.groups.first.markers.first.name = 'Gepackt';
    final out = MmapWriter.write(m);
    final d = stableDiff(documentXmlOf(bytes), documentXmlOf(out));
    final added = d.added.where(_inMarkers).toList();
    final removed = d.removed.where(_inMarkers).toList();
    expect(added, hasLength(1));
    expect(removed, hasLength(1));
    expect(added.single, contains('Name=Gepackt'));
    final again = MmapReader.read(out);
    expect(again.markerList!.groups.first.markers.first.name, 'Gepackt');
    // Zweites Speichern ohne Änderung: identische Markierungsliste.
    final out2 = MmapWriter.write(again);
    final d2 = stableDiff(documentXmlOf(out), documentXmlOf(out2));
    expect(d2.added.where(_inMarkers), isEmpty);
  }, skip: packlistenSkip);

  test('neue Gruppe, Symbol, Farbe und Ressource überstehen die Runde', () {
    final m = MmapReader.read(bytes);
    final l = m.markerList!;
    l.groups.add(
      IconMarkerGroup(
        name: 'Ampel',
        exclusive: false,
        markers: [
          IconMarkerDef(urn: '${kUrn}Stop', name: 'Halt'),
          IconMarkerDef(urn: '${kUrn}Check', name: 'Los'),
        ],
      ),
    );
    l.groups[1].markers.add(
      IconMarkerDef(urn: '${kUrn}TwoEndArrow', name: 'Beides'),
    );
    l.fillColors.add(ColorMarkerDef(color: 0xffffe0b2, name: 'Einkaufen'));
    l.textColors.add(ColorMarkerDef(color: 0xffd32f2f, name: 'Dringend'));
    l.resources.add(NamedMarkerDef(name: 'Robin'));
    l.priorities.add(ValueMarkerDef(value: 6, name: 'Irgendwann'));
    final out = MmapWriter.write(m);
    final r = MmapReader.read(out).markerList!;
    expect(r.groups.map((g) => g.name), [
      'Flaggen',
      'Pfeile',
      'Smileys',
      'Ampel',
    ]);
    expect(r.groups.last.exclusive, isFalse);
    expect(r.groups.last.markers.map((i) => i.name), ['Halt', 'Los']);
    expect(r.groups[1].markers.last.urn, '${kUrn}TwoEndArrow');
    expect(r.fillColors.single.name, 'Einkaufen');
    expect(r.fillColors.single.color, 0xffffe0b2);
    expect(r.textColors.single.name, 'Dringend');
    expect(r.resources.single.name, 'Robin');
    expect(r.priorities.last.value, 6);
    expect(r.sameAs(l), isTrue, reason: 'IDs wurden ins Modell übernommen');
    // Die übrigen Abschnitte bleiben erhalten.
    final xml = documentXmlOf(out);
    expect(xml, contains('TaskPriorityMarkersName'));
    expect(xml, contains('<ap:TaskResourceMarkers'));
  }, skip: packlistenSkip);

  test('neue Map: Standardliste wird geschrieben', () {
    final m = MmapTemplate.newMap(rootText: 'Packliste');
    m.markerList = MarkerList.standard()
      ..groups.first.markers.first.name = 'Eingepackt';
    final out = MmapWriter.write(m);
    final r = MmapReader.read(out).markerList!;
    expect(r.groups.first.markers.first.name, 'Eingepackt');
    expect(r.progress, hasLength(5));
  });
}
