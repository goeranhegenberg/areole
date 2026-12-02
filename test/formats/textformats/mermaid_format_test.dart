// Mermaid-Mindmap über die Format-Schnittstelle (Bausatz-Prüfungen) und
// Einzelfälle der Syntax.

import 'dart:convert';

import 'package:areole/format/codec/icon_mapping.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/textformats/mermaid_codec.dart';
import 'package:areole/format/textformats/mermaid_format.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../_shared/format_test_kit.dart';
import 'text_test_utils.dart';

void main() {
  const mermaid = MermaidFormat();
  final kit =
      FormatTestKit(mermaid, fixtureDir: 'test/fixtures/textformats/mermaid');
  kit.fixtureTests({
    'doku_beispiel.mmd': (map) {
      expect(map.root.text, 'mindmap');
      expect(map.root.shape, TopicShape.ellipse);
      expect(map.root.children.map((t) => t.text),
          ['Origins', 'Research', 'Tools']);
      final origins = map.root.children[0];
      expect(origins.children[0].icons, [areoleIconUrn('Book')]);
      final research = map.root.children[1];
      expect(research.children[0].text, 'On effectiveness\nand features');
      expect(research.children[1].children.single.children, hasLength(3));
    },
    'garten_alle_formen.mmd': (map) {
      expect(map.metadata.title, 'Gartenprojekt 2027');
      expect(map.root.text, 'Garten 2027');
      final beete = map.root.children[0];
      expect(beete.icons, [areoleIconUrn('Book')]);
      expect(beete.children.map((t) => t.shape), [
        TopicShape.rectangle,
        TopicShape.roundedRectangle,
        TopicShape.hexagon,
      ]);
      final werkzeug = map.root.children[1];
      expect(werkzeug.children.map((t) => t.text), ['Spaten', 'Rechen']);
      expect(werkzeug.children[1].icons, [areoleIconUrn('FlagRed')]);
      final md = map.root.children[2];
      expect(md.text, 'Fett und kursiv\nzweite Zeile');
      expect(
          md.fontRanges.map(
              (r) => '${r.from}-${r.to}:${r.font.bold}/${r.font.italic}'),
          ['0-3:true/null', '9-14:null/true']);
      expect(map.root.children[3].text, 'Sonderzeichen (Klammern) und &amp;');
      expect(map.root.children[4].text, 'Zitat mit (Klammern) und [eckig]');
      expect(map.root.children[5].text, 'Termine\nFrühjahr');
    },
  }, canonical: canonicalLines);
  kit.standardTests();

  group('ohne Areole-Kommentare', () {
    FormatTestKit(const MermaidFormat(areoleComments: false),
            shape: floatingAsMainBranches)
        .standardTests(packlisten: false);

    test('schreibt keine Kommentare und meldet die Verluste', () {
      const plain = MermaidFormat(areoleComments: false);
      final map = fullFeatureMap();
      expect(utf8.decode(plain.write(map)), isNot(contains('areole')));
      final lost = {for (final l in plain.losses(map)) l.feature};
      expect(
          lost,
          containsAll({
            MapFeature.notes,
            MapFeature.floatingTopics,
            MapFeature.relationships,
            MapFeature.progress,
          }));
    });
  });

  group('Syntax', () {
    MindMap read(String s) => mermaid.read(utf8Bytes(s));

    test('Wolke, Knall und Klassen bleiben beim Zurückschreiben', () {
      final map =
          read('mindmap\n  a\n    w)Wolke(\n      :::rot\n    k))Knall((\n');
      final out = utf8.decode(mermaid.write(map));
      expect(out, contains('w)Wolke('));
      expect(out, contains(':::rot'));
      expect(out, contains('k))Knall(('));
    });

    test('neue Datei ohne Kommentare, wenn nichts zu ergänzen ist', () {
      final map = MindMap(
          root: Topic(id: 'r', text: 'Reise', children: [
        Topic(id: 'a', text: 'Zelt (groß)')..shape = TopicShape.rectangle,
        Topic(id: 'b', text: 'Kocher & Gas'),
      ]));
      expect(utf8.decode(mermaid.write(map)),
          'mindmap\n  Reise\n    ["Zelt (groß)"]\n    Kocher & Gas\n');
    });

    test('Sonderzeichen werden maskiert und zurückgelesen', () {
      for (final text in [
        '(a) [b] {c}', '#tag', '# Titel', '- Liste', '1. Punkt', '> Zitat', //
        '*Stern* _unter_ `code`', '&amp; &#38; #40;', '50%% voll', ':::k',
        '::icon(x)', '  Rand  ', 'Zeile 1\nZeile 2', 'a<br>b', '"Zitat"',
        r'\back', '', '%% kein Kommentar',
      ]) {
        for (final shape in [TopicShape.inherit, TopicShape.rectangle]) {
          final map = MindMap(
              root: Topic(id: 'r', text: 'R', children: [
            Topic(id: 'a', text: text)..shape = shape,
          ]));
          final back = read(utf8.decode(mermaid.write(map)));
          expect(back.root.children.single.text, text,
              reason: '"$text" $shape');
        }
      }
    });

    test('mehrere Wurzeln werden freie Zweige', () {
      final map = read('mindmap\n  a\n    b\n  c\n');
      expect(map.root.text, 'a');
      expect(map.floatingTopics.single.text, 'c');
    });

    test('andere Mermaid-Diagramme: verständliche Meldung', () {
      expect(
          () => read('flowchart TD\n  A --> B\n'),
          throwsA(isA<FormatException>()
              .having((e) => e.message, 'message', contains('flowchart'))));
    });

    test('Kommentar passt nicht mehr zum Sichtbaren: das Sichtbare gewinnt',
        () {
      final map = MindMap(
          root: Topic(id: 'r', text: 'R', children: [
        Topic(id: 'a', text: 'Kapsel')
          ..shape = TopicShape.capsule
          ..notesXhtml = noteXhtml('Notiz'),
      ]));
      final text = utf8.decode(mermaid.write(map));
      expect(text, contains('(Kapsel)'));
      expect(read(text).root.children.single.shape, TopicShape.capsule);
      // In einem anderen Programm zur eckigen Form geändert:
      final edited = read(text.replaceFirst('(Kapsel)', '[Kapsel]'));
      expect(edited.root.children.single.shape, TopicShape.rectangle);
      expect(edited.root.children.single.notesXhtml, isNotNull);
    });

    test('freie Zweige, Verbindungen und Umrandungen über Kommentare', () {
      final map = fullFeatureMap();
      final back = mermaid.read(mermaid.write(map));
      expect(back.floatingTopics.map((t) => t.text), ['Freies Thema']);
      expect(back.relationships, hasLength(map.relationships.length));
      expect(back.boundaries, hasLength(map.boundaries.length));
    });

    test('Quellen nach dem Speichern übernommen (adopt)', () {
      final map = read('mindmap\n  a\n    k))Knall((\n      :::rot\n');
      final out = mermaid.write(map);
      final copy = map.deepCopy();
      for (final t in copy.allTopicsDeep) {
        t.source = null;
      }
      mermaid.adopt(copy, out);
      expect(utf8.decode(mermaid.write(copy)), utf8.decode(out));
    });

    test('Erkennung mit YAML-Kopf und Direktive, Entities', () {
      final bytes =
          utf8Bytes('---\ntitle: x\n---\n%%{init: {}}%%\nmindmap\n  a\n');
      expect(MapFormats.instance.detect(bytes)?.id, 'mermaid');
      expect(decodeMermaidText('#40;x#41; &lt;b&gt; a<br/>b'), '(x) <b> a\nb');
    });
  });
}
