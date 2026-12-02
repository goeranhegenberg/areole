// SimpleMind (.smmx): Bausatz-Prüfungen plus Eigenheiten des Formats.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:areole/format/codec/icon_mapping.dart';
import 'package:areole/format/simplemind/simplemind_format.dart';
import 'package:areole/format/simplemind/smmx_text.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/format/simplemind/smmx_util.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../_shared/format_test_kit.dart';

const format = SimplemindFormat();

String xmlOf(Uint8List smmx) => utf8.decode(
  ZipDecoder().decodeBytes(smmx).find('document/mindmap.xml')!.readBytes()!,
);

/// Semantisch vergleichbare Form: Datei-IDs (SimpleMind nummeriert beim
/// Speichern neu, Areole ebenso) werden durch die GUIDs der Themen ersetzt
/// und die Themenliste danach sortiert; übrige Einträge wie [canonicalZip].
String canonicalSmmx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final doc = XmlDocument.parse(
    utf8.decode(archive.find('document/mindmap.xml')!.readBytes()!),
  );
  final guid = <String, String>{
    for (final t in doc.findAllElements('topic'))
      if (t.getAttribute('guid') != null)
        t.getAttribute('id')!: t.getAttribute('guid')!,
  };
  void remap(XmlElement e, String name) {
    final v = e.getAttribute(name);
    if (v != null) e.setAttribute(name, guid[v] ?? v);
  }

  for (final e in doc.descendantElements.toList()) {
    switch (e.name.local) {
      case 'topic':
        remap(e, 'id');
        remap(e, 'parent');
      case 'relation':
        remap(e, 'source');
        remap(e, 'target');
      case 'selection' || 'main-centraltheme':
        remap(e, 'id');
        remap(e, 'source');
    }
  }
  final topics = doc.findAllElements('topics').firstOrNull;
  if (topics != null) {
    final sorted = topics.childElements.toList()
      ..sort((a, b) => a.getAttribute('id')!.compareTo(b.getAttribute('id')!));
    topics.children
      ..clear()
      ..addAll([for (final t in sorted) t.copy()]);
  }
  final rest = canonicalZip(bytes, ignore: {'document/mindmap.xml'});
  return '${canonicalXml(Uint8List.fromList(utf8.encode(doc.toXmlString())))}\n---\n$rest';
}

Uint8List _fixture(String name) =>
    File('test/fixtures/simplemind/$name').readAsBytesSync();

void main() {
  final kit = FormatTestKit(format);
  kit.fixtureTests({
    'gartenfest.smmx': (map) {
      expect(map.root.text, 'Gartenfest 2027');
      expect(map.root.layout, TopicLayout.map);
      // Wie SimpleMind sie zeigt: rechts von oben nach unten, links von unten
      // nach oben.
      expect(map.root.children.map((t) => t.text), [
        'Einladungen',
        'Essen & Trinken',
        'Musik',
        'Spiele',
        'Aufbau',
        'Wetter', //
      ]);
      Topic byText(String text) =>
          map.allTopicsDeep.firstWhere((t) => t.text == text);
      final einl = byText('Einladungen');
      expect(einl.icons, [areoleIconUrn('Email')]);
      expect(einl.task.percentage, 100);
      expect(
        notesToPlainText(einl.notesXhtml!),
        'Bis 1. Mai verschicken\nAntwort per Mail & Telefon',
      );
      expect(einl.callouts.single.text, 'Frist beachten');
      expect(einl.offsetX! > 0 && einl.offsetY! < 0, isTrue);
      expect(byText('Tante Ärmel & Söhne').task.percentage, 0);
      expect(byText('Essen & Trinken').task.percentage, 50);
      expect(byText('Grillgut').task.dueDate, DateTime(2027, 5, 15));
      final salat = byText('Salate selbst machen');
      expect(salat.fontRanges.single.from, 7);
      expect(salat.fontRanges.single.to, 12);
      expect(salat.fontRanges.single.font.bold, true);
      final getr = byText('Getränke\nund Eis');
      expect(
        getr.hyperlink!.url,
        'https://example.org/getraenke?liste=1&neu=2',
      );
      final aufbau = byText('Aufbau');
      expect(aufbau.shape, TopicShape.rectangle);
      expect(aufbau.fillColor, 0xffe2f4fd);
      expect(aufbau.lineColor, 0xff009fe3);
      expect(aufbau.font.bold, true);
      expect(aufbau.font.size, 12);
      expect(aufbau.font.color, 0xff101820);
      expect(byText('Notfallplan').hidden, isTrue);
      expect(byText('Bänke').icons, [areoleIconUrn('FlagRed')]);
      expect(byText('Spiele').layout, TopicLayout.treeLeft);
      expect(byText('Eierlauf').icons, [areoleIconUrn('ThumbsUp')]);
      expect(byText('Musik').collapsed, isTrue);
      final wetter = byText('Wetter');
      expect(wetter.shape, TopicShape.ellipse);
      expect(
        wetter.icons,
        isEmpty,
        reason: 'partly_cloudy hat kein Areole-Gegenstück',
      );
      expect(map.media!.read(wetter.image!.binId), isNotNull);
      expect(
        wetter.image!.width,
        isNull,
        reason: 'scale 1.88 = natürliche Größe',
      );
      expect(map.floatingTopics.single.text, 'Ideen-Parkplatz');
      expect(map.floatingTopics.single.children.single.text, 'Lampions');
      expect(map.boundaries.single.topicId, aufbau.id);
      expect(map.boundaries.single.fillColor, 0xfff1f4f6);
      expect(map.relationships, hasLength(2));
      final rel = map.relationships.first;
      expect(rel.label, 'braucht Platz');
      expect(rel.color, 0xffff7600);
      expect(rel.endArrow, ArrowHead.arrow);
      expect(map.findById(rel.fromId)!.text, 'Grillgut');
      expect(map.findById(rel.toId)!.text, 'Zelt');
      // Unverändert zurück: Gruppenrand, Symbol ohne Gegenstück, Bild bleiben.
      final xml = xmlOf(
        format.write(map, original: _fixture('gartenfest.smmx')),
      );
      expect(xml, contains('icon="ic8_96_partly_cloudy"'));
      final zelt = RegExp(r'<topic id="(\d+)"[^>]*text="Zelt"')
          .firstMatch(xml)!
          .group(1);
      expect(xml, contains('<node-group guid="qy3vG-Hb-EyjvYp3t85-Wg">'));
      expect(xml, contains('<topic id="$zelt"/>'));
    },
    'feldtest_rundlauf.smmx': (map) {
      // Areole → SimpleMind (gespeichert in SimpleMind 2.10.1) → Areole.
      expect(map.root.text, 'Areole Feldtest');
      Topic byText(String text) =>
          map.allTopicsDeep.firstWhere((t) => t.text == text);
      final aufgabe = byText('Aufgabe');
      expect(aufgabe.task.percentage, 50);
      expect(aufgabe.task.dueDate, DateTime(2026, 11, 20));
      expect(aufgabe.children.single.text, 'Neu aus SimpleMind  größer');
      expect(byText('Mit allem').callouts.single.text, 'Callout-Hinweis');
      expect(byText('Mit allem').icons, [areoleIconUrn('FlagRed')]);
      expect(byText('Layout treeLeft').layout, TopicLayout.treeLeft);
      expect(byText('Layout orgChartDown').layout, TopicLayout.orgChartDown);
      expect(byText('Layout timeline').layout, TopicLayout.timeline);
      expect(map.relationships.map((r) => r.label), contains('hängt ab von'));
      expect(map.floatingTopics.single.text, 'Freies Thema');
      // SimpleMind hat die Areole-Merker entfernt: jetzt zählen seine Positionen.
      expect(map.root.children.every((t) => t.offsetX != null), isTrue);
    },
  }, canonical: canonicalSmmx);
  kit.standardTests();

  group('simplemind: Text', () {
    test('Escapes wie SimpleMind', () {
      expect(smmxUnescape(r'B\NZeile 2'), 'B\nZeile 2');
      expect(smmxUnescape(r'Neu mit \\ Backslash'), r'Neu mit \ Backslash');
      expect(smmxUnescape(r'C mit \ und \x'), 'C mit  und x');
      expect(smmxEscape('a\\b\nc'), r'a\\b\Nc');
    });

    test('rtf1-Markup ↔ Zeichenformate', () {
      final t = smmxReadText(r'x \\*fett\\*\\/ kursiv\\/ ende * _ ~ /', 'rtf1');
      expect(t.text, 'x fett kursiv ende * _ ~ /');
      expect(t.ranges, hasLength(2));
      expect(t.ranges[0].from, 2);
      expect(t.ranges[0].to, 5);
      expect(t.ranges[0].font.bold, true);
      expect(t.ranges[1].font.italic, true);
      final (raw, fmt) = smmxWriteText(t.text, t.ranges);
      expect(fmt, 'rtf1');
      final back = smmxReadText(raw, fmt);
      expect(back.text, t.text);
      expect(back.ranges.map((r) => '${r.from}-${r.to}'), ['2-5', '6-12']);
    });

    test('Backslash in formatiertem Text', () {
      final ranges = [FontRange(from: 0, to: 1, font: FontSpec(bold: true))];
      final (raw, fmt) = smmxWriteText(r'a\b', ranges);
      final back = smmxReadText(raw, fmt);
      expect(back.text, r'a\b');
    });
  });

  group('simplemind: Schreiben', () {
    test('neue Map: Positionen, Paletten, Doctype', () {
      final map = MindMap(
        root: Topic(id: 'r', text: 'Mitte'),
      );
      for (var i = 0; i < 6; i++) {
        map.root.children.add(
          Topic(id: 'm$i', text: 'Hauptzweig $i')
            ..children = [Topic(id: 'k$i', text: 'Kind $i')],
        );
      }
      final raw = ZipDecoder()
          .decodeBytes(format.write(map))
          .find('document/mindmap.xml')!
          .readBytes()!;
      expect(raw.take(3), [0xEF, 0xBB, 0xBF], reason: 'UTF-8 mit BOM');
      final xml = xmlOf(format.write(map));
      expect(
        xml,
        startsWith(
          '<?xml version="1.0" encoding="UTF-8"?>\r\n<!DOCTYPE simplemind-mindmaps>',
        ),
      );
      final doc = XmlDocument.parse(xml);
      final topics = doc
          .findAllElements('topic')
          .where((e) => e.getAttribute('x') != null)
          .toList();
      expect(topics, hasLength(13));
      final xs = {
        for (final t in topics)
          t.getAttribute('guid'): double.parse(t.getAttribute('x')!),
      };
      // Hauptzweige auf beiden Seiten, Kinder weiter außen.
      expect(xs.values.where((x) => x > 500).length, greaterThan(2));
      expect(xs.values.where((x) => x < 500).length, greaterThan(2));
      for (var i = 0; i < 6; i++) {
        final m = xs['m$i']!, k = xs['k$i']!;
        expect((k - 500).abs(), greaterThan((m - 500).abs()));
      }
      // Keine zwei Themen am gleichen Ort.
      final points = {
        for (final t in topics) '${t.getAttribute('x')}/${t.getAttribute('y')}',
      };
      expect(points, hasLength(13));
      final back = format.read(format.write(map));
      expect(
        back.root.children.map((t) => t.text),
        map.root.children.map((t) => t.text),
      );
      expect(
        back.root.children.every((t) => t.offsetX == null),
        isTrue,
        reason: 'berechnete Positionen werden keine Offsets',
      );
    });

    test('Reihenfolge der Hauptzweige folgt der Lage in SimpleMind', () {
      final xml = '''<?xml version="1.0" encoding="UTF-8"?>
<simplemind-mindmaps generator="SimpleMindWin32" gen-version="2.10.1" doc-version="3"><mindmap><meta><main-centraltheme id="0"/></meta><topics>
<topic id="0" parent="-1" guid="r" x="500.00" y="400.00" text="W"/>
<topic id="1" parent="0" guid="a" x="700.00" y="500.00" text="rechts unten"/>
<topic id="2" parent="0" guid="b" x="700.00" y="300.00" text="rechts oben"/>
<topic id="3" parent="0" guid="c" x="300.00" y="300.00" text="links oben"/>
<topic id="4" parent="0" guid="d" x="300.00" y="500.00" text="links unten"/>
</topics><relations/></mindmap></simplemind-mindmaps>''';
      final map = format.read(Uint8List.fromList(utf8.encode(xml)));
      expect(map.root.children.map((t) => t.text), [
        'rechts oben',
        'rechts unten',
        'links unten',
        'links oben',
      ]);
      expect(map.root.children.first.offsetX, closeTo(52.92, 0.01));
      // Umsortieren in Areole bleibt erhalten.
      map.root.children.insert(0, map.root.children.removeAt(1));
      final back = format.read(format.write(map));
      expect(back.root.children.map((t) => t.text).take(2), [
        'rechts unten',
        'rechts oben',
      ]);
    });

    test('Symbole, Haken, Datum, Umrandung, Anmerkung', () {
      final a = Topic(id: 'a', text: 'A')
        ..icons = [areoleIconUrn('FlagRed'), areoleIconUrn('Check')]
        ..task = TaskInfo(percentage: 100, dueDate: DateTime(2026, 12, 24))
        ..callouts = [Topic(id: 'c', text: 'Label')];
      final map = MindMap(
        root: Topic(id: 'r', text: 'R', children: [a]),
      )..boundaries = [Boundary(topicId: 'a', fillColor: 0xffc8ffc8)];
      final xml = xmlOf(format.write(map));
      expect(xml, contains('icon="ic8_96_red_flag"'));
      expect(
        xml,
        contains(
          'checkbox-mode="checkbox" progress="100" checkbox="True" checked="True"',
        ),
      );
      expect(xml, contains('date="24-12-2026"'));
      expect(xml, contains('<hull visible="True">'));
      final back = format.read(format.write(map));
      final ba = back.root.children.single;
      expect(ba.icons, [areoleIconUrn('FlagRed')]);
      expect(ba.task.percentage, 100);
      expect(ba.callouts.single.text, 'Label');
      expect(back.boundaries.single.fillColor, 0xffc8ffc8);
      expect(format.losses(map).map((l) => l.feature), [MapFeature.icons]);
    });

    test('Nur PNG-Bilder: JPEG wird als Verlust gemeldet', () {
      final map = MindMap(
        root: Topic(id: 'r', text: 'R'),
      );
      final media = map.ensureMedia();
      final jpeg = Uint8List.fromList([
        0xFF,
        0xD8,
        0xFF,
        0xE0,
        0,
        16,
        0,
        0,
        0,
        0,
      ]);
      map.root.image = TopicImage(binId: media.add(jpeg));
      expect(format.losses(map).map((l) => l.feature), [MapFeature.images]);
      expect(format.read(format.write(map)).root.image, isNull);
    });

    test('SHA-1 wie SimpleMind', () {
      expect(
        sha1Hex(utf8.encode('abc')),
        'a9993e364706816aba3e25717850c26c9cd0d89d',
      );
      expect(sha1Hex(Uint8List(0)), 'da39a3ee5e6b4b0d3255bfef95601890afd80709');
    });
  });

  test('Fixture-Ordner hat eine Herkunftsangabe', () {
    expect(File('test/fixtures/simplemind/README.md').existsSync(), isTrue);
  }, skip: !Directory('test/fixtures/simplemind').existsSync());
}
