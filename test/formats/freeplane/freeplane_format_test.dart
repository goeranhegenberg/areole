// FreeMind/Freeplane (.mm) über die Format-Schnittstelle: Bausatz-Prüfungen
// und Eigenheiten des Formats.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/codec/icon_mapping.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/freeplane/freeplane_extras.dart';
import 'package:areole/format/freeplane/freeplane_format.dart';
import 'package:areole/format/freeplane/freeplane_icons.dart';
import 'package:areole/format/freeplane/freeplane_xml.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/format/stock_icons.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../_shared/format_test_kit.dart';

/// Nachbardateien im Speicher (wie die App am Desktop).
class MemorySidecars implements SidecarFiles {
  final files = <String, Uint8List>{};

  @override
  Uint8List? read(String uri) => files[uri];

  @override
  String? write(String suggestedName, Uint8List bytes, {String? mimeType}) {
    files['bilder/$suggestedName'] = bytes;
    return 'bilder/$suggestedName';
  }
}

Uint8List _fixture(String name) =>
    File('test/fixtures/freeplane/$name').readAsBytesSync();

Topic _byText(MindMap map, String text) =>
    map.allTopicsDeep.firstWhere((t) => t.text == text);

String _xml(Uint8List bytes) => utf8.decode(bytes);

void main() {
  const fp = FreeplaneFormat();
  final kit = FormatTestKit(fp);

  kit.fixtureTests({
    'freeplane_1_13.mm': (map) {
      expect(map.root.text, 'Areole Testmap');
      final fmt = _byText(map, 'Formatiert');
      expect(fmt.fillColor, 0xffe2f4fd);
      expect(fmt.lineColor, 0xff009fe3);
      expect(fmt.font.family, 'Verdana');
      expect(fmt.font.bold, isTrue);
      expect(fmt.offsetX, greaterThan(0), reason: 'POSITION=bottom_or_right');
      expect(_byText(map, 'Links').offsetX, lessThan(0), reason: 'top_or_left');
      expect(_byText(map, 'Unterstrichen').font.underline, isTrue);
      expect(_byText(map, 'Form OVAL').shape, TopicShape.ellipse);
      expect(_byText(map, 'Blase').branchLine, BranchLineStyle.curve);
      // Rich-Text-Knoten
      final rich = _byText(map, 'Ein fettes Wort und kursiv');
      expect(rich.fontRanges.map((r) => (r.from, r.to, r.font.bold, r.font.italic)),
          [(4, 9, true, null), (20, 25, null, true)]);
      // Notizen und Details
      expect(notesToPlainText(_byText(map, 'Notizen').notesXhtml!),
          'Erste Zeile mit fett\nPunkt eins');
      expect(_byText(map, 'Mit Details').callouts.single.text, 'Details & mehr');
      expect(_byText(map, 'Details versteckt').callouts.single.text, 'Nur Text');
      // Links
      expect(_byText(map, 'Webseite').hyperlink!.url, 'https://example.org/areole?a=1&b=2');
      expect(_byText(map, 'Datei relativ').hyperlink!.absolute, isFalse);
      final ziel = _byText(map, 'Ziel der Verbindung');
      expect(_byText(map, 'Sprung zum Ziel').hyperlink!.url, contains("'${ziel.id}'"));
      // Symbole, Fortschritt, Priorität
      expect(_byText(map, 'flag').icons, [areoleIconUrn('FlagRed')]);
      expect(_byText(map, 'emoji-1F600').icons, [areoleIconUrn('SmileyHappy')]);
      expect(_byText(map, 'checked').icons, [areoleIconUrn('Check')]);
      expect(_byText(map, 'bee').icons, isEmpty, reason: 'bleibt in der Quelle');
      expect(_byText(map, '50%').task.percentage, 50);
      expect(_byText(map, 'full-2').task.priority, 2);
      final mehrere = _byText(map, 'mehrere');
      expect((mehrere.task.priority, mehrere.task.percentage), (1, 25));
      expect(mehrere.icons, [areoleIconUrn('FlagBlue')]);
      expect(_byText(map, 'Fortschritt erweitert').task.percentage, 30);
      final fertig = _byText(map, 'Fortschritt fertig');
      expect((fertig.task.percentage, fertig.task.priority), (100, 3));
      expect(fertig.icons, isEmpty);
      // Attribute → Eigenschaften
      final props = _byText(map, 'Attribute').properties;
      expect([for (final p in props) '${p.name}=${p.value}:${p.type}'], [
        'Gewicht=1.25:number',
        'Laden=Globetrotter:text',
        'Anzahl=3:number',
        'Kaufdatum=2026-11-02T00:00:00:date',
        'Link=https://example.org:text',
      ]);
      expect(_byText(map, 'Tags').tags, ['Packen', 'Göran', 'Kategorie::Unter']);
      // Wolke, eingeklappt, Verbindung, frei, Termin
      final wolke = _byText(map, 'Wolke');
      final b = map.boundaries.singleWhere((b) => b.topicId == wolke.id);
      expect((b.fillColor, b.shape), (0xffffe0b0, BoundaryShape.zigzag));
      expect(_byText(map, 'Eingeklappt').collapsed, isTrue);
      final rel = map.relationships.single;
      expect((rel.label, rel.color, rel.dash, rel.startArrow, rel.endArrow),
          ('hängt ab von', 0xffff7600, LineDash.roundDot, ArrowHead.arrow, ArrowHead.arrow));
      expect(rel.toId, ziel.id);
      expect(map.floatingTopics.single.text, 'Freier Knoten');
      expect(map.floatingTopics.single.offsetX, closeTo(200 * 25.4 / 96, 0.01));
      expect(_byText(map, 'Termin').task.dueDate,
          DateTime.fromMillisecondsSinceEpoch(1800030600000));
      expect(_byText(map, 'Layout').layout, TopicLayout.left);
      expect(map.metadata.created, isNotNull);
      expect(map.tagColors.keys, containsAll(['Packen', 'Göran']));
    },
    'freemind_1_0_1.mm': (map) {
      expect(map.root.text, 'Wurzel A');
      final rechts = _byText(map, 'Kind rechts');
      expect(rechts.task.percentage, 100);
      expect(rechts.icons, isEmpty, reason: 'Haken gehört zu 100 %');
      expect(rechts.properties.single.value, 'ja');
      final links = _byText(map, 'Kind links');
      expect(links.offsetX, lessThan(0));
      expect(links.shape, TopicShape.roundedRectangle);
      expect(links.font.size, 14);
      expect(links.task.dueDate, DateTime.fromMillisecondsSinceEpoch(1800000000000));
      expect(map.relationships.single.toId, rechts.id);
      expect(_byText(map, 'Enkel').hyperlink!.url, contains("'ID_2'"));
      expect(_byText(map, 'Frei').offsetPinned, isTrue);
      expect(map.boundaries.single.fillColor, 0xffffe0b0);
    },
  }, canonical: canonicalXml);

  kit.standardTests();

  group('freeplane: Eigenheiten', () {
    test('Areole-Extras stehen nicht als sichtbare Attribute in der Datei', () {
      final map = fullFeatureMap();
      final xml = XmlDocument.parse(_xml(fp.write(map)));
      final names = xml.findAllElements('attribute').map((a) => a.getAttribute('NAME')).toSet();
      expect(names, {'Gewicht', 'Preis', 'Kaufdatum', 'Gepackt', 'Laden'},
          reason: 'nur die Eigenschaften der Map');
      expect(xml.findAllElements('node').where((n) => n.getAttribute(extrasAttribute) != null),
          isNotEmpty);
      // Keine unbekannten Kind-Elemente (FreeMind stürzt daran ab).
      const known = {
        'map', 'node', 'richcontent', 'html', 'head', 'body', 'p', 'b', 'i', 'u', 'ul', 'li', //
        'span', 'strike', 'font', 'edge', 'icon', 'attribute', 'arrowlink', 'cloud', 'hook',
        'Parameters',
      };
      expect(xml.descendantElements.map((e) => e.name.local).toSet().difference(known), isEmpty);
    });

    test('neue Map: Freeplane-Kennung, FreeMind-Seiten, ASCII', () {
      final map = fullFeatureMap();
      final bytes = fp.write(map);
      final text = _xml(bytes);
      expect(text, startsWith('<map version="$freeplaneWriteVersion"'));
      expect(text, contains('POSITION="right"'));
      expect(text, isNot(contains('_or_')));
      expect(bytes.every((b) => b < 0x80), isTrue, reason: 'Zeichenreferenzen statt UTF-8');
    });

    test('Freeplane-Datei behält ihre Seitenangaben (bottom_or_right)', () {
      final map = fp.read(_fixture('freeplane_1_13.mm'));
      map.root.children.add(Topic(id: newMmapId(), text: 'Neu')..offsetX = -10..offsetY = 0);
      final text = _xml(fp.write(map));
      expect(RegExp(r'TEXT="Neu"[^>]*POSITION="top_or_left"').hasMatch(text), isTrue);
    });

    test('Text mit „=" wird keine Freeplane-Formel, Formeln bleiben', () {
      final map = MindMap(root: Topic(id: 'r', text: 'R'))
        ..root.children.add(Topic(id: 'a', text: '= nur für die Fahrt'));
      expect(_xml(fp.write(map)), contains('FORMAT="NO_FORMAT"'));
      final fixture = fp.read(_fixture('freeplane_1_13.mm'));
      _byText(fixture, '=2+3').text = '=2+4';
      final text = _xml(fp.write(fixture));
      expect(RegExp(r'TEXT="=2\+4"[^>]*FORMAT').hasMatch(text), isFalse);
    });

    test('FreeMind-taugliche Werte in neuen Maps, Freeplane-Werte in Freeplane-Dateien', () {
      Topic styled(String id) => Topic(id: id, text: id)
        ..shape = TopicShape.ellipse
        ..branchLine = BranchLineStyle.elbow;
      final neu = MindMap(root: Topic(id: 'r', text: 'R'))..root.children.add(styled('a'));
      final text = _xml(fp.write(neu));
      expect(text, contains('STYLE="bubble"'));
      expect(text, isNot(contains('horizontal')));
      expect(fp.read(fp.write(neu)).root.children.single.shape, TopicShape.ellipse,
          reason: 'genauer Wert in den Extras');
      final fixture = fp.read(_fixture('freeplane_1_13.mm'))..root.children.add(styled('b'));
      final t2 = _xml(fp.write(fixture));
      expect(RegExp(r'TEXT="b"[^>]*STYLE="oval"').hasMatch(t2), isTrue);
      expect(t2, contains('STYLE="horizontal"'));
    });

    test('Fortschritt: Viertel als Symbol, Zehntel erweitert, sonst Extras', () {
      Topic t(int p) => Topic(id: 'p$p', text: '$p')..task.percentage = p;
      final map = MindMap(root: Topic(id: 'r', text: 'R'))
        ..root.children.addAll([t(0), t(25), t(30), t(33), t(100)]);
      final text = _xml(fp.write(map));
      expect(text, contains('Progress_tenth_03.svg'));
      expect(text, contains('<icon BUILTIN="100%"/>\n<icon BUILTIN="button_ok"/>'));
      final back = fp.read(fp.write(map));
      expect([for (final c in back.root.children) c.task.percentage], [0, 25, 30, 33, 100]);
      expect([for (final c in back.root.children) c.icons], everyElement(isEmpty));
    });

    test('Haken-Symbol und 100 % zugleich bleiben beide', () {
      final map = MindMap(root: Topic(id: 'r', text: 'R'))
        ..root.children.add(Topic(id: 'a', text: 'a')
          ..task.percentage = 100
          ..icons = [areoleIconUrn('Check')]);
      final back = fp.read(fp.write(map));
      expect(back.root.children.single.icons, [areoleIconUrn('Check')]);
      expect(back.root.children.single.task.percentage, 100);
    });

    test('jedes Areole-Symbol hat ein Freeplane-Symbol', () {
      for (final urn in mmapStockIconEmoji.keys) {
        final f = freeplaneIcons.toForeign(urn);
        expect(f, isNotNull, reason: urn);
        expect(freeplaneIcons.toAreole(f!), urn, reason: '$urn ↔ $f');
      }
    });

    test('In Freeplane geänderte Werte schlagen veraltete Extras', () {
      final map = MindMap(root: Topic(id: 'r', text: 'R'))
        ..root.children.add(Topic(id: 'a', text: 'a')
          ..shape = TopicShape.capsule
          ..offsetX = 30
          ..offsetY = -12);
      var text = _xml(fp.write(map));
      expect(fp.read(Uint8List.fromList(utf8.encode(text))).root.children.single.shape,
          TopicShape.capsule);
      // „In Freeplane": Form auf Oval und Seite nach links geändert.
      text = text.replaceFirst('STYLE="bubble"', 'STYLE="oval"').replaceFirst('POSITION="right"', 'POSITION="left"');
      final back = fp.read(Uint8List.fromList(utf8.encode(text))).root.children.single;
      expect(back.shape, TopicShape.ellipse);
      expect(back.offsetX, lessThan(0));
    });

    test('Anmerkungen: schlichte als Details, andere als Unterknoten', () {
      final map = MindMap(root: Topic(id: 'r', text: 'R'))
        ..root.children.add(Topic(id: 'a', text: 'a')
          ..callouts = [
            Topic(id: 'c1', text: 'Nur Text'),
            Topic(id: 'c2', text: 'Mit Symbol')..icons = [areoleIconUrn('FlagRed')],
          ]);
      final text = _xml(fp.write(map));
      expect(text, contains('TYPE="DETAILS"'));
      final back = fp.read(fp.write(map)).root.children.single;
      expect(back.children, isEmpty);
      expect(back.callouts.map((c) => c.text), ['Nur Text', 'Mit Symbol']);
    });

    test('Bilder: als Nachbardatei geschrieben und wieder geladen', () {
      final map = fullFeatureMap();
      final files = MemorySidecars();
      final bytes = fp.write(map, options: MapWriteOptions(sidecars: files));
      expect(files.files, hasLength(1));
      expect(_xml(bytes), contains('URI="${files.files.keys.single}"'));
      final back = fp.read(bytes, sidecars: files);
      final img = back.allTopicsDeep.firstWhere((t) => t.image != null).image!;
      expect(back.media!.read(img.binId), files.files.values.single);
      final lost = {
        for (final l in fp.losses(map, options: MapWriteOptions(sidecars: files)))
          l.feature,
      };
      expect(lost, contains(MapFeature.attachments));
      expect(lost, isNot(contains(MapFeature.images)),
          reason: 'mit Nachbardateien gehen Bilder nicht verloren');
      expect(changedFeatures(map, back), lost);
    });

    test('Bilder ohne Nachbardateien: Verweis bleibt beim Zurückschreiben', () {
      final bytes = _fixture('freeplane_1_13.mm');
      final map = fp.read(bytes);
      expect(map.allTopicsDeep.where((t) => t.image != null), isEmpty);
      _byText(map, 'Bild').text = 'Bild (geändert)';
      expect(_xml(fp.write(map, original: bytes)), contains('URI="kaktus.png"'));
      // Mit Nachbardateien wird das Bild geladen.
      final files = MemorySidecars()..files['kaktus.png'] = _fixture('kaktus.png');
      final withImg = fp.read(bytes, sidecars: files);
      expect(_byText(withImg, 'Bild').image, isNotNull);
      expect(_xml(fp.write(withImg, options: MapWriteOptions(sidecars: files))), contains('URI="kaktus.png"'));
    });

    test('adopt: zweites Speichern ändert nichts mehr', () {
      final map = fullFeatureMap();
      final files = MemorySidecars();
      final first = fp.write(map, options: MapWriteOptions(sidecars: files));
      fp.adopt(map, first);
      final second = fp.write(map, options: MapWriteOptions(sidecars: files));
      expect(canonicalXml(second), canonicalXml(first));
      expect(files.files, hasLength(1), reason: 'Bild nicht erneut abgelegt');
    });

    test('Erkennung: Freeplane, FreeMind, WiseMapping', () {
      double s(String x) => fp.sniff(Uint8List.fromList(utf8.encode(x)));
      expect(s('<map version="freeplane 1.12.15"><node TEXT="a"/></map>'), 1.0);
      expect(s('<map version="1.0.1"><node TEXT="a"/></map>'), 1.0);
      expect(s('<map version="tango" xmlns="x"><node/></map>'), lessThan(0.5));
      expect(MapFormats.instance.detect(_fixture('freemind_1_0_1.mm'))?.id, 'freeplane');
    });

    test('kaputte Datei: verständliche Meldung', () {
      expect(() => fp.read(Uint8List.fromList(utf8.encode('<map version="1.0.1"><node'))),
          throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('Freeplane'))));
      expect(() => fp.read(Uint8List.fromList(utf8.encode('<map version="1.0.1"></map>'))),
          throwsA(isA<FormatException>()));
    });
  });
}
