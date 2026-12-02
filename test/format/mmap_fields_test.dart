// Alle Modellfelder, die in den Packlisten nicht vorkommen (Notizen,
// Hyperlinks, Beziehungen, Umrandungen, Bilder, Anhänge, Eigenschaften …):
// selbst erzeugte Maps nach XSD schreiben und wieder lesen.

import 'dart:convert';
import 'dart:typed_data';

import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_template_data.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/mmap/mmap_xml.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'format_test_utils.dart';
import 'full_map_builder.dart';

void main() {
  test('jedes Modellfeld übersteht Schreiben und Lesen', () {
    final map = buildFullMap();
    final bytes = MmapWriter.write(map, const MmapWriteOptions(userName: 'goeran'));
    final back = MmapReader.read(bytes);
    expect(diffMaps(map, back), isEmpty);
    // Nochmal schreiben ändert nichts mehr.
    final again = MmapWriter.write(back);
    final d = stableDiff(documentXmlOf(bytes), documentXmlOf(again));
    expect(d.removed, isEmpty, reason: d.added.join('\n'));
    expect(d.added, isEmpty);
  });

  test('Bilder und Anhänge landen als bin/<GUID>.bin im ZIP', () {
    final map = buildFullMap();
    final rich = map.root.children[2];
    final bytes = MmapWriter.write(map);
    final pkg = MmapPackage.decode(bytes);
    final image = pkg.entry('bin/${rich.image!.binId}.bin')!;
    expect(image.comment, 'mmarch://bin/${rich.image!.binId}.bin');
    expect(utf8.decode(pkg.binBytes(rich.attachments.single.binId)!),
        'Hallo Anhang');
    final xml = pkg.document.toXmlString();
    expect(xml, contains('<cor:Uri xsi:nil="false">mmarch://bin/${rich.image!.binId}.bin</cor:Uri>'));

    // Bild entfernen → Bin-Eintrag verschwindet beim nächsten Speichern.
    final back = MmapReader.read(bytes);
    back.findById(rich.id)!.image = null;
    final pkg2 = MmapPackage.decode(MmapWriter.write(back));
    expect(pkg2.entry('bin/${rich.image!.binId}.bin'), isNull);
    expect(pkg2.binBytes(rich.attachments.single.binId), isNotNull);
  });

  test('neue Elemente stehen in XSD-Reihenfolge', () {
    final xml = MmapWriter.writeDocumentXml(buildFullMap());
    final doc = MmapPackage.decode(MmapWriter.write(buildFullMap())).document;
    expect(xml, isNotEmpty);
    for (final topic in doc.descendantElements.where((e) => isAp(e, 'Topic'))) {
      final ranks = [
        for (final c in topic.childElements) topicChildOrder.indexOf(c.name.local),
      ];
      expect(ranks, everyElement(greaterThanOrEqualTo(0)));
      final sorted = [...ranks]..sort();
      expect(ranks, sorted, reason: topic.getAttribute('OId'));
    }
    final mapRanks = [
      for (final c in doc.rootElement.childElements)
        mapChildOrder.indexOf(c.name.local),
    ];
    expect(mapRanks, [...mapRanks]..sort());
  });

  test('Map ohne Paket ergibt vollständige .mmap-Datei', () {
    final map = MindMap(
      root: Topic(id: 'r', text: 'Neue Map', children: [
        Topic(id: 'a', text: 'Erster Ast'),
        Topic(id: 'a', text: 'Doppelte ID'),
      ]),
    );
    map.relationships.add(Relationship(id: 'x', fromId: 'a', toId: 'r'));
    final bytes = MmapWriter.write(map, const MmapWriteOptions(userName: 'goeran'));
    final pkg = MmapPackage.decode(bytes);
    expect(pkg.entries.map((e) => e.name), [
      'Document.xml',
      'xsd/$xsdDeltaFile',
      'xsd/$xsdApplicationFile',
      'xsd/',
      'xsd/$xsdCoreFile',
      'bin/',
      'xsd/$xsdPrimitiveFile',
      'Preview.png',
    ]);
    expect(pkg.archiveComment, mmapTemplateVersion);
    expect(pkg.entry('xsd/$xsdApplicationFile')!.comment, apNs);
    expect(utf8.decode(pkg.entry('xsd/$xsdApplicationFile')!.bytes!),
        contains('targetNamespace="$apNs"'));
    final back = MmapReader.read(bytes);
    expect(back.root.text, 'Neue Map');
    expect(back.root.children.map((c) => c.text), ['Erster Ast', 'Doppelte ID']);
    final ids = back.allTopics.map((t) => t.id).toList();
    expect(ids.every(isValidOId), isTrue);
    expect(ids.toSet(), hasLength(3));
    // Die Beziehung zeigt auf die erste Fundstelle der alten ID.
    expect(back.relationships.single.fromId, back.root.children.first.id);
    expect(back.relationships.single.toId, back.root.id);
    final stats = apPath(pkg.document.rootElement, ['DocumentGroup', 'Statistics'])!;
    expect(stats.getAttribute('NumberOfTopics'), '3');
    final creator = apPath(pkg.document.rootElement, ['DocumentGroup', 'Creator'])!;
    expect(creator.getAttribute('UserName'), 'goeran');
  });

  test('neue Map aus Vorlage hat frische OIds', () {
    final a = MmapTemplate.newMap();
    final b = MmapTemplate.newMap();
    expect(a.root.id, isNot(b.root.id));
    expect(isValidOId(a.root.id), isTrue);
    expect(a.root.text, 'Hauptthema');
  });

  test('Vorschau wird ersetzt oder bleibt erhalten', () {
    final bytes = fixtureBytes('2022_Teneriffa mit Elke.mmap');
    final original = MmapPackage.decode(bytes).entry('Preview.png')!.bytes!;
    final map = MmapReader.read(bytes);
    final kept = MmapPackage.decode(MmapWriter.write(map));
    expect(kept.entry('Preview.png')!.bytes, original);
    final png = base64.decode(mmapBlankPreviewPng);
    final replaced =
        MmapPackage.decode(MmapWriter.write(map, MmapWriteOptions(previewPng: png)));
    expect(replaced.entry('Preview.png')!.bytes, png);
    // Winzige oder kaputte Vorschauen lassen Referenz 17 hängen.
    final onePixel = base64.decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4//8/AAX+Av4N70a4AAAAAElFTkSuQmCC');
    expect(MmapWriter.isUsablePreview(png), isTrue);
    expect(() => MmapWriter.write(map, MmapWriteOptions(previewPng: onePixel)),
        throwsArgumentError);
    expect(
        () => MmapWriter.write(
            map, MmapWriteOptions(previewPng: Uint8List.fromList([1, 2, 3]))),
        throwsArgumentError);
    // Bild der Fixture bleibt erhalten.
    expect(replaced.binIds, contains('13B0432C-70F2-458F-B552-BEB4E6C557C3'));
  }, skip: packlistenSkip);

  test('LastModified wird aktualisiert, der eingetragene Bearbeiter bleibt',
      () {
    final map = MmapReader.read(fixtureBytes('2015_Camporee_eine Woche.mmap'));
    final now = DateTime(2026, 11, 2, 15, 4, 5);
    final pkg = MmapPackage.decode(MmapWriter.write(
        map, MmapWriteOptions(userName: 'goeran', now: now)));
    final group = apChild(pkg.document.rootElement, 'DocumentGroup')!;
    expect(apChild(group, 'DateTimeStamps')!.getAttribute('LastModified'),
        '2026-11-02T15:04:05');
    expect(apChild(group, 'DateTimeStamps')!.getAttribute('Created'),
        '2015-06-27T16:38:57');
    // Anmeldename ersetzt nicht den Anzeigenamen aus der Referenz.
    final before = apChild(
            apChild(MmapPackage.decode(fixtureBytes('2015_Camporee_eine Woche.mmap'))
                .document
                .rootElement, 'DocumentGroup'),
            'LastModificator')!
        .getAttribute('UserName');
    expect(apChild(group, 'LastModificator')!.getAttribute('UserName'), before);
    expect(apChild(group, 'Creator')!.getAttribute('UserName'), 'Göran Hegenberg');
  }, skip: packlistenSkip);

  test('Neue Map: Bearbeiter = Autor, sonst Anmeldename',
      () {
    String? who(MindMap m, MmapWriteOptions o) => apChild(
            apChild(MmapPackage.decode(MmapWriter.write(m, o)).document.rootElement,
                'DocumentGroup'),
            'LastModificator')
        ?.getAttribute('UserName');
    final fresh = MindMap(root: Topic(id: newMmapId(), text: 'Neu'));
    expect(who(fresh, const MmapWriteOptions(userName: 'login')), 'login');
    fresh.metadata.author = 'Autorin';
    expect(who(fresh, const MmapWriteOptions(userName: 'login')), 'Autorin');
  });

  test('Formen und Layouts werden lesbar zurückgegeben', () {
    for (final shape in TopicShape.values) {
      final m = MmapTemplate.newMap();
      final t = Topic(id: newMmapId(), text: 's')..shape = shape;
      m.root.children.add(t);
      final back = MmapReader.read(MmapWriter.write(m));
      expect(back.root.children.single.shape, shape);
    }
  });
}
