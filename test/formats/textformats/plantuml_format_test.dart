// PlantUML-Mindmap über die Format-Schnittstelle (Bausatz-Prüfungen) und
// Einzelfälle der Syntax.

import 'dart:convert';

import 'package:areole/format/codec/icon_mapping.dart';
import 'package:areole/format/textformats/plantuml_codec.dart';
import 'package:areole/format/textformats/plantuml_format.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../_shared/format_test_kit.dart';
import 'text_test_utils.dart';

void main() {
  const plantuml = PlantumlFormat();
  final kit = FormatTestKit(plantuml,
      fixtureDir: 'test/fixtures/textformats/plantuml');
  kit.fixtureTests({
    'garten_orgmode.puml': (map) {
      expect(map.metadata.title, 'Gartenprojekt 2027');
      expect(map.root.text, 'Garten 2027');
      expect(map.root.icons, [areoleIconUrn('House')]);
      final beete = map.root.children[0];
      expect(beete.children.map((t) => t.text),
          ['[#Orange] Gemüse', 'Tomaten', 'Blumen', 'ohne Kasten']);
      expect(beete.children[1].fillColor, 0xffffa500);
      expect(beete.children[2].fillColor, 0xffffbbcc);
      expect(beete.children[3].shape, TopicShape.line);
      final fmt = map.root.children[1];
      expect(fmt.text, 'Fett und kursiv und unterstrichen');
      expect(fmt.fontRanges, hasLength(3));
      expect(map.root.children[2].text, 'Mehrzeilig\nzweite Zeile');
      final link = map.root.children[3];
      expect(link.text, 'Gartenseite');
      expect(link.hyperlink?.url, 'https://example.org/garten');
      final done = map.root.children[4];
      expect(done.icons, [areoleIconUrn('Check'), areoleIconUrn('FlagRed')]);
      expect(done.text, 'Erledigt **kein Fett**');
      final werkzeug = map.root.children[5];
      expect(werkzeug.offsetX, plantumlLeftOffset);
      expect(map.root.children[4].offsetX, isNull);
      expect(map.floatingTopics.single.text, 'Freie Idee');
      expect(map.floatingTopics.single.children.single.text, 'Teich');
    },
    'garten_arithmetik.puml': (map) {
      expect(map.root.children.map((t) => t.text),
          ['Beete', 'Werkzeug', 'Kompost']);
      expect(map.root.children.map((t) => t.offsetX),
          [null, plantumlLeftOffset, null]);
      expect(map.root.children[1].children.single.text, 'Spaten');
    },
    'garten_markdown.puml': (map) {
      expect(map.root.children.map((t) => t.text), ['Beete', 'Werkzeug']);
      expect(map.root.children.first.children.single.text, 'Gemüse');
    },
  }, canonical: canonicalLines);
  kit.standardTests();

  group('ohne Areole-Kommentare', () {
    FormatTestKit(const PlantumlFormat(areoleComments: false))
        .standardTests(packlisten: false);

    test('schreibt keine Kommentare', () {
      const plain = PlantumlFormat(areoleComments: false);
      expect(utf8.decode(plain.write(fullFeatureMap())),
          isNot(contains('areole')));
    });
  });

  group('Syntax', () {
    MindMap read(String s) => plantuml.read(utf8Bytes(s));

    test('Sonderzeichen werden maskiert und zurückgelesen', () {
      for (final text in [
        '**fett?** //x// __u__ --s-- ""m""', '~ ~~ ~*', '<b>tag</b> <&flag>',
        '[[kein Link]]', r'a \n b \\ c', '* Stern', '# Raute', '= Titel',
        '| Tabelle |', '&#65; <U+0041>', '  Rand  ', 'Ende;', "'kein Kommentar",
        'Zeile 1\nZeile 2;\n@endmindmap\n  eingerückt', '',
        'https://example.org/a//b', 'Größe <XL> & "Zitat"',
      ]) {
        final map = MindMap(
            root: Topic(id: 'r', text: 'R', children: [
          Topic(id: 'a', text: text),
        ]));
        final out = utf8.decode(plantuml.write(map));
        final back = read(out);
        expect(back.root.children.single.text, text, reason: '"$text"\n$out');
      }
    });

    test('Seiten wechseln mit left side / right side, Reihenfolge bleibt', () {
      final map = MindMap(
          root: Topic(id: 'r', text: 'R', children: [
        Topic(id: 'a', text: 'A'),
        Topic(id: 'b', text: 'B')
          ..offsetX = -30
          ..offsetY = 0,
        Topic(id: 'c', text: 'C'),
      ]));
      final out = utf8.decode(plantuml.write(map));
      expect(out,
          '@startmindmap\n* R\n** A\nleft side\n** B\nright side\n** C\n@endmindmap\n');
      expect(read(out).root.children.map((t) => t.offsetX), [null, -30, null]);
    });

    test('+/- Schreibweise bleibt beim Zurückschreiben', () {
      final map = read('@startmindmap\n+ R\n++ A\n-- B\n--- C\n@endmindmap\n');
      expect(utf8.decode(plantuml.write(map)),
          '@startmindmap\n+ R\n++ A\n-- B\n--- C\n@endmindmap\n');
    });

    test('andere PlantUML-Diagramme: verständliche Meldung', () {
      expect(
          () => read('@startuml\nA -> B\n@enduml\n'),
          throwsA(isA<FormatException>()
              .having((e) => e.message, 'message', contains('@startmindmap'))));
    });

    test('Farben: Namen, Hex, unbekannt bleibt erhalten', () {
      expect(plantumlColor('Orange'), 0xffffa500);
      expect(plantumlColor('#abc'), 0xffaabbcc);
      expect(plantumlColor('#11223344'), 0x44112233);
      final map = read('@startmindmap\n*[#red-blue] Verlauf\n@endmindmap\n');
      expect(map.root.fillColor, isNull);
      expect(utf8.decode(plantuml.write(map)), contains('*[#red-blue] Verlauf'));
    });

    test('Stile, Legende und Kommentare bleiben erhalten', () {
      const src = '@startmindmap\n'
          'skinparam backgroundColor #EEEEEE\n'
          'legend right\n  * kein Zweig\nendlegend\n'
          "' Kommentar\n"
          '* R\n'
          "/' Block\n   Kommentar '/\n"
          '** A\n'
          '@endmindmap\n';
      final map = read(src);
      expect(map.root.children.single.text, 'A');
      expect(canonicalLines(plantuml.write(map)), canonicalLines(utf8Bytes(src)));
    });

    test('Notizen und Aufgaben über Kommentare', () {
      final map = MindMap(
          root: Topic(id: 'r', text: 'R', children: [
        Topic(id: 'a', text: 'A')
          ..notesXhtml = noteXhtml('Notiz')
          ..task.percentage = 50,
      ]));
      final out = utf8.decode(plantuml.write(map));
      expect(out, contains("' areole: {"));
      final back = read(out).root.children.single;
      expect(back.task.percentage, 50);
      expect(back.notesXhtml, contains('Notiz'));
    });
  });
}
