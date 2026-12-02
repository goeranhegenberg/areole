// Markdown-Varianten (Markmap, Obsidian, Logseq) über den Markdown-Import.

import 'dart:io';

import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/markdown/markdown_codec.dart';
import 'package:areole/format/markdown/markdown_export.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/format/textformats/markdown_dialects.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../_shared/format_test_kit.dart';
import 'text_test_utils.dart';

MindMap _fixture(String name) => const MarkdownCodec().read(
    File('test/fixtures/textformats/markdown/$name').readAsBytesSync(),
    title: 'Datei');

String _note(Topic t) => t.notesXhtml == null ? '' : notesToPlainText(t.notesXhtml!);

void main() {
  test('Markmap: YAML-Kopf wird Titel, fold klappt ein', () {
    final map = _fixture('markmap_beispiel.md');
    expect(map.root.text, 'markmap');
    expect(map.metadata.title, 'markmap');
    expect(_note(map.root), isEmpty);
    expect(map.root.children.map((t) => t.text), ['Links', 'Features']);
    final lists = map.root.children[1].children.single;
    final katex = lists.children[3];
    expect(katex.text, startsWith('Katex:'));
    expect(katex.text, isNot(contains('markmap')));
    expect(katex.collapsed, isTrue);
    expect(lists.children.where((t) => t.collapsed), hasLength(1));
    expect(lists.children[2].task.percentage, 100);
  });

  test('Obsidian Enhancing Mindmap: Kopf übergangen, # = Hauptthema', () {
    final map = _fixture('obsidian_mindmap.md');
    expect(map.root.text, 'Garten');
    expect(_note(map.root), isEmpty);
    expect(map.root.children.map((t) => t.text), ['Beete', 'Werkzeug']);
    expect(map.root.children[0].children[1].children.single.text, 'Stangenbohnen');
  });

  test('Obsidian-Gliederung: tags im Kopf, Haken, Tags', () {
    final map = _fixture('obsidian_gliederung.md');
    expect(map.root.tags, ['garten']);
    expect(_note(map.root), isEmpty);
    final garten = map.root.children.single;
    expect(garten.children[0].children.map((t) => t.task.percentage), [0, 100]);
    expect(garten.children[1].tags, ['einkauf']);
  });

  test('Logseq: Blöcke, Eigenschaften, Aufgaben, Termine', () {
    final map = _fixture('logseq_seite.md');
    expect(map.root.text, 'Garten');
    expect(map.root.tags, ['projekt', 'draussen']);
    final beete = map.root.children[0];
    expect(beete.collapsed, isTrue);
    expect(beete.properties, isEmpty);
    expect(beete.children.map((t) => t.text),
        ['Tomaten pflanzen', 'Kompost umsetzen', 'Bohnen [[Saatgut]]']);
    expect(beete.children.map((t) => t.task.percentage), [0, 100, 0]);
    expect(beete.children[1].task.startDate, DateTime(2027, 4, 1));
    expect(beete.children[2].tags, ['gemuese']);
    final werkzeug = map.root.children[1];
    expect(werkzeug.properties, isEmpty, reason: 'id:: entfällt');
    expect(_note(werkzeug.children[0]), 'Notiz in der zweiten Zeile');
    expect(werkzeug.children[1].properties.single.name, 'menge');
    expect(werkzeug.children[1].properties.single.value, '2');
  });

  test('Logseq: Priorität, DEADLINE mit Uhrzeit, Leerzeichen-Einrückung', () {
    final map = MarkdownDialects.import(
        '- [#A] Wichtig\n  DEADLINE: <2027-05-02 Sun 14:30>\n  - LATER Kind\n',
        fallbackTitle: 'Seite',
        base: (t, title) => throw StateError('nicht gebraucht'));
    final t = map.root.children.single;
    expect(t.task.priority, 1);
    expect(t.task.dueDate, DateTime(2027, 5, 2, 14, 30));
    expect(t.children.single.text, 'Kind');
  });

  test('Areole-Markdown bleibt beim gewöhnlichen Import', () {
    final map = fullFeatureMap();
    final md = MarkdownExport.export(map);
    expect(MarkdownDialects.looksLike(md), isFalse);
    expect(MarkdownDialects.looksLike('# Titel\n- TODO Einkaufen\n'), isFalse);
  });

  test('Varianten werden als Markdown erkannt', () {
    for (final f in Directory('test/fixtures/textformats/markdown')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.md'))) {
      expect(MapFormats.instance.detect(f.readAsBytesSync(), fileName: f.path)?.id,
          'markdown', reason: f.path);
    }
    expect(MapFormats.instance.detect(utf8Bytes('- a\n\t- b:: c\n'), fileName: 'x.md')?.id,
        'markdown');
  });
}
