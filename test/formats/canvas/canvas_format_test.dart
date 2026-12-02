// JSON Canvas über die Format-Schnittstelle (Bausatz-Prüfungen) und
// Eigenheiten: Baum aus dem Graphen, Zusatzfelder, Änderungen aus Obsidian.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/canvas/canvas_format.dart';
import 'package:areole/format/codec/icon_mapping.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../_shared/format_test_kit.dart';

const canvas = CanvasFormat();

Uint8List _bytes(Object json) => Uint8List.fromList(utf8.encode(jsonEncode(json)));

Map<String, Object?> _json(Uint8List bytes) =>
    jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;

List<Map<String, Object?>> _nodes(Map<String, Object?> doc) =>
    [for (final n in doc['nodes']! as List) n as Map<String, Object?>];

List<Map<String, Object?>> _edges(Map<String, Object?> doc) =>
    [for (final e in doc['edges']! as List) e as Map<String, Object?>];

Map<String, Object?> _node(Map<String, Object?> doc, String id) =>
    _nodes(doc).firstWhere((n) => n['id'] == id);

void main() {
  final kit = FormatTestKit(canvas);
  kit.fixtureTests({
    'obsidian_mindmap.canvas': (map) {
      expect(map.root.text, 'Urlaub 2027');
      expect(map.root.children.map((t) => t.text),
          ['Packen', 'Anreise', 'Unterkunft', 'Ideen']);
      expect(map.floatingTopics.map((t) => t.text), ['Lose Notiz']);
      expect(map.relationships, hasLength(1));
      expect(map.relationships.single.label, 'vorher buchen');
      expect(map.boundaries, hasLength(1));
    },
    'obsidian_board.canvas': (map) {
      expect(map.root.text, isNotEmpty);
    },
  }, canonical: canonicalJson);
  kit.standardTests();

  group('Lesen', () {
    test('erste Zeile = Zweigtext, Rest = Notiz (Markdown)', () {
      final map = canvas.read(_bytes({
        'nodes': [
          {'id': 'a', 'type': 'text', 'text': '# Titel\n\nEine **fette** Zeile\n- Punkt',
           'x': 0, 'y': 0, 'width': 200, 'height': 100},
        ],
        'edges': [],
      }));
      expect(map.root.text, 'Titel');
      expect(map.root.notesXhtml, contains('<b>fette</b>'));
      expect(map.root.notesXhtml, contains('<li>Punkt</li>'));
    });

    test('Wurzel ohne eingehende Kante, Kinder nach Lage, Querkanten → Verbindungen', () {
      final map = canvas.read(_bytes({
        'nodes': [
          {'id': 'k2', 'type': 'text', 'text': 'unten', 'x': 300, 'y': 200, 'width': 100, 'height': 50},
          {'id': 'k1', 'type': 'text', 'text': 'oben', 'x': 300, 'y': -200, 'width': 100, 'height': 50},
          {'id': 'k3', 'type': 'text', 'text': 'links', 'x': -400, 'y': 0, 'width': 100, 'height': 50},
          {'id': 'r', 'type': 'text', 'text': 'Mitte', 'x': 0, 'y': 0, 'width': 200, 'height': 80},
        ],
        'edges': [
          {'id': 'e1', 'fromNode': 'r', 'toNode': 'k2'},
          {'id': 'e2', 'fromNode': 'r', 'toNode': 'k1'},
          {'id': 'e3', 'fromNode': 'r', 'toNode': 'k3'},
          {'id': 'e4', 'fromNode': 'k1', 'toNode': 'k2', 'label': 'quer'},
        ],
      }));
      expect(map.root.text, 'Mitte');
      // Uhrzeigersinn ab 12 Uhr: rechts oben, rechts unten, links.
      expect(map.root.children.map((t) => t.text), ['oben', 'unten', 'links']);
      expect(map.root.children.last.offsetX, lessThan(0));
      expect(map.relationships.single.label, 'quer');
    });

    test('Pfeil nur am Anfang dreht die Richtung', () {
      final map = canvas.read(_bytes({
        'nodes': [
          {'id': 'a', 'type': 'text', 'text': 'Kind', 'x': 300, 'y': 0, 'width': 100, 'height': 50},
          {'id': 'b', 'type': 'text', 'text': 'Eltern', 'x': 0, 'y': 0, 'width': 100, 'height': 50},
        ],
        'edges': [
          {'id': 'e', 'fromNode': 'a', 'toNode': 'b', 'fromEnd': 'arrow', 'toEnd': 'none'},
        ],
      }));
      expect(map.root.text, 'Eltern');
      expect(map.root.children.single.text, 'Kind');
    });

    test('ohne Kanten: größter Knoten wird Hauptthema, Rest freie Zweige', () {
      final map = canvas.read(_bytes({
        'nodes': [
          {'id': 'a', 'type': 'text', 'text': 'klein', 'x': 0, 'y': 0, 'width': 100, 'height': 50},
          {'id': 'b', 'type': 'text', 'text': 'groß', 'x': 300, 'y': 0, 'width': 300, 'height': 200},
        ],
      }));
      expect(map.root.text, 'groß');
      expect(map.floatingTopics.single.text, 'klein');
      expect(map.floatingTopics.single.offsetX, isNotNull);
    });

    test('Link- und Datei-Knoten: Links, Bilder und Anhänge über den Auflöser', () {
      final png = base64.decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC');
      final doc = _bytes({
        'nodes': [
          {'id': 'r', 'type': 'text', 'text': 'Start', 'x': 0, 'y': 0, 'width': 300, 'height': 100},
          {'id': 'l', 'type': 'link', 'url': 'https://jsoncanvas.org', 'x': 400, 'y': 0, 'width': 200, 'height': 100},
          {'id': 'f', 'type': 'file', 'file': 'Bilder/foto.png', 'x': 400, 'y': 200, 'width': 200, 'height': 100},
          {'id': 'p', 'type': 'file', 'file': 'Unterlagen/plan.pdf', 'x': 400, 'y': 400, 'width': 200, 'height': 100},
          {'id': 'n', 'type': 'file', 'file': 'Notizen/Idee.md', 'subpath': '#Teil', 'x': 400, 'y': 600, 'width': 200, 'height': 100},
        ],
        'edges': [
          for (final k in ['l', 'f', 'p', 'n']) {'id': 'e$k', 'fromNode': 'r', 'toNode': k},
        ],
      });
      final plain = canvas.read(doc);
      final kids = {for (final t in plain.root.children) t.text: t};
      expect(kids['https://jsoncanvas.org']!.hyperlink!.url, 'https://jsoncanvas.org');
      expect(kids['foto.png']!.hyperlink!.url, 'Bilder/foto.png');
      expect(kids['foto.png']!.hyperlink!.absolute, isFalse);
      expect(kids['Idee']!.hyperlink!.url, 'Notizen/Idee.md#Teil');

      final files = {'Bilder/foto.png': Uint8List.fromList(png), 'Unterlagen/plan.pdf': Uint8List.fromList(utf8.encode('%PDF-1.4'))};
      final resolved = withCanvasFiles((p) => files[p], () => canvas.read(doc));
      final rk = {for (final t in resolved.root.children) t.text: t};
      expect(rk['foto']!.image, isNotNull);
      expect(resolved.media!.read(rk['foto']!.image!.binId), files['Bilder/foto.png']);
      expect(rk['plan.pdf']!.attachments.single.name, 'plan.pdf');
      // Unverändert zurück: die Knoten bleiben file-Knoten.
      final back = _json(canvas.write(resolved, original: doc));
      expect(_node(back, 'f')['type'], 'file');
      expect(_node(back, 'f')['file'], 'Bilder/foto.png');
      expect(_node(back, 'l')['type'], 'link');
    });

    test('Gruppe um genau einen Teilbaum wird Umrandung, sonst bleibt sie roh', () {
      final doc = _bytes({
        'nodes': [
          {'id': 'g1', 'type': 'group', 'label': 'Teil', 'x': 250, 'y': -50, 'width': 500, 'height': 300, 'color': '4'},
          {'id': 'g2', 'type': 'group', 'x': -1000, 'y': -1000, 'width': 100, 'height': 100},
          {'id': 'r', 'type': 'text', 'text': 'Start', 'x': 0, 'y': 0, 'width': 100, 'height': 50},
          {'id': 'a', 'type': 'text', 'text': 'A', 'x': 300, 'y': 0, 'width': 100, 'height': 50},
          {'id': 'b', 'type': 'text', 'text': 'B', 'x': 550, 'y': 100, 'width': 100, 'height': 50},
        ],
        'edges': [
          {'id': 'e1', 'fromNode': 'r', 'toNode': 'a'},
          {'id': 'e2', 'fromNode': 'a', 'toNode': 'b'},
        ],
      });
      final map = canvas.read(doc);
      expect(map.boundaries.single.topicId, 'a');
      expect(map.boundaries.single.lineColor, isNotNull);
      final back = _json(canvas.write(map, original: doc));
      expect(_node(back, 'g1')['label'], 'Teil');
      expect(_node(back, 'g2')['x'], -1000);
    });
  });

  group('Schreiben', () {
    test('Areole-Layout, Kanten ohne Pfeil, Verbindungen beschriftet, Gruppen', () {
      final map = fullFeatureMap();
      final doc = _json(canvas.write(map));
      final nodes = _nodes(doc);
      final root = nodes.firstWhere((n) => n['id'] == map.root.id);
      expect(root['text'], startsWith('# Areole Feldtest'));
      expect((root['x']! as num) + (root['width']! as num) / 2, closeTo(0, 1));
      final first = nodes.firstWhere((n) => n['id'] == map.root.children.first.id);
      expect(first['x'] as num, greaterThan(0), reason: 'erster Hauptzweig rechts');
      final edges = _edges(doc);
      final tree = edges.firstWhere((e) => e['toNode'] == map.root.children.first.id);
      expect(tree['toEnd'], 'none');
      final rel = edges.firstWhere((e) => e['label'] == 'hängt ab von');
      expect(rel['color'], '#ff7600');
      expect(nodes.first['type'], 'group', reason: 'Gruppen liegen unten');
      expect((doc['areole']! as Map)['version'], '1.0');
      // Symbole als Emoji vor dem Text, Notiz als Markdown.
      final rich = nodes.firstWhere((n) => n['id'] == map.root.children[2].id);
      expect(rich['text'], contains('🚩'));
      expect(rich['text'], contains('**Fett**'));
    });

    test('Knoten überlappen nicht (Beispiel-Maps, lokale Packlisten)', () {
      for (final f in [...beispielMapFiles(), ...packlistFiles()]) {
        final doc = _json(canvas.write(MmapReader.read(f.readAsBytesSync())));
        final rects = [
          for (final n in _nodes(doc))
            if (n['type'] != 'group')
              (n['x']! as num, n['y']! as num, n['width']! as num, n['height']! as num),
        ];
        for (var i = 0; i < rects.length; i++) {
          for (var j = i + 1; j < rects.length; j++) {
            final a = rects[i], b = rects[j];
            final overlap = a.$1 < b.$1 + b.$3 &&
                b.$1 < a.$1 + a.$3 &&
                a.$2 < b.$2 + b.$4 &&
                b.$2 < a.$2 + a.$4;
            expect(overlap, isFalse, reason: '${f.path}: $a / $b');
          }
        }
      }
    });
  });

  test('in Obsidian 1.15 bearbeitete Areole-Datei (echte Datei)', () {
    // sommerfest_2027 von Areole geschrieben, in Obsidian: „Werbung“
    // umbenannt + Notiz, „Budget“ rot, „Programm“ verschoben, neuer Knoten
    // mit Kante an „Helfer“, „Kasse“ gelöscht, gespeichert.
    final bytes =
        File('test/fixtures/canvas/aus_obsidian/sommerfest_in_obsidian_bearbeitet.canvas')
            .readAsBytesSync();
    final map = canvas.read(bytes);
    Topic main(String text) =>
        map.root.children.firstWhere((t) => t.text.startsWith(text));
    expect(map.root.text, 'Sommerfest 2027');
    final werbung = main('Werbung');
    expect(werbung.text, 'Werbung & Presse');
    expect(werbung.notesXhtml, contains('Notiz aus Obsidian'));
    expect(werbung.icons.map(areoleIconName), ['Megaphone'], reason: 'Zusatzfeld behalten');
    expect(main('Budget').lineColor, 0xffe93147);
    expect(main('Programm').offsetX, greaterThan(100));
    expect(main('Helfer').children.map((t) => t.text),
        ['Aufbau Freitag', 'Abbau Sonntag', 'Fest', 'Neu aus Obsidian']);
    expect(map.allTopicsDeep.where((t) => t.text == 'Kasse'), isEmpty);
    expect(map.relationships.single.label, 'Zelt mit aufbauen');
    // Areole schreibt es wieder, ohne etwas zu verlieren.
    final back = canvas.read(canvas.write(map, original: bytes));
    expect(changedFeatures(map, back), isEmpty);
  });

  group('Änderungen aus Obsidian', () {
    late Map<String, Object?> doc;
    late MindMap map;
    setUp(() {
      map = fullFeatureMap();
      doc = _json(canvas.write(map));
    });

    MindMap reread() => canvas.read(_bytes(doc));

    test('Zusatzfelder bleiben, solange der Text gleich ist', () {
      final back = reread();
      expect(back.root.children[2].icons, map.root.children[2].icons);
      expect(back.root.children[0].task.percentage, 50);
    });

    test('geänderter Text gewinnt, Symbole und Aufgaben bleiben', () {
      final id = map.root.children[2].id;
      final n = _node(doc, id);
      n['text'] = '🚩✔️ Neu benannt\n\nNeue Notiz';
      final back = reread();
      final t = back.findById(id)!;
      expect(t.text, 'Neu benannt');
      expect(t.icons.map(areoleIconName), ['FlagRed', 'Check']);
      expect(t.notesXhtml, contains('Neue Notiz'));
      expect(t.properties, isNotEmpty);
    });

    test('neuer Knoten mit Kante wird Kind, verschobener freier Zweig bekommt Offset', () {
      final parent = map.root.children[1].id;
      (doc['nodes']! as List).add({'id': 'neu1', 'type': 'text', 'text': 'Aus Obsidian',
          'x': 2000, 'y': 2000, 'width': 200, 'height': 60});
      (doc['edges']! as List).add({'id': 'neue', 'fromNode': parent, 'toNode': 'neu1'});
      final floating = _node(doc, map.floatingTopics.single.id);
      floating['x'] = (floating['x']! as num) + 100 * 96 / 25.4 * 1.6; // 100 mm
      final back = reread();
      expect(back.findById(parent)!.children.last.text, 'Aus Obsidian');
      expect(back.floatingTopics.single.offsetX, closeTo(map.floatingTopics.single.offsetX! + 100, 0.5));
    });

    test('Umfärben in Obsidian ändert die Zweigfarbe', () {
      final id = map.root.children[1].id;
      _node(doc, id)['color'] = '1';
      final t = reread().findById(id)!;
      expect(t.lineColor, 0xffe93147);
    });

    test('in Obsidian verschobene Knoten bleiben beim nächsten Speichern stehen', () {
      final id = map.root.children[3].children.first.id;
      final n = _node(doc, id);
      n['x'] = 5000;
      n['y'] = 5000;
      final back = reread();
      back.root.children.first.text = 'umbenannt';
      final again = _json(canvas.write(back));
      expect(_node(again, id)['x'], 5000);
      expect(_node(again, id)['y'], 5000);
    });
  });

  test('Erkennung: Canvas-JSON auch ohne Endung, anderes JSON nicht', () {
    final bytes = _bytes({'nodes': [
      {'id': 'a', 'type': 'text', 'text': 'x', 'x': 0, 'y': 0, 'width': 1, 'height': 1},
    ], 'edges': []});
    kit.expectSniffed(bytes);
    expect(canvas.sniff(_bytes({'nodes': 3})), lessThan(SniffScore.likely));
    expect(canvas.sniff(_bytes({'name': 'x'})), SniffScore.none);
  });

  test('leere Datei: Hauptthema aus dem Titel', () {
    final map = canvas.read(_bytes({'nodes': [], 'edges': []}), title: 'Leer');
    expect(map.root.text, 'Leer');
    expect(() => canvas.read(Uint8List.fromList(utf8.encode('{kaputt'))),
        throwsA(isA<FormatException>()));
  });
}
