// OPML anderer Outliner (Workflowy, Dynalist, OmniOutliner): Notizen, Haken,
// Tags, eingeklappte Zweige, Kopfdaten und unbekannte Attribute.

import 'dart:convert';
import 'dart:io';

import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/format/opml/opml_codec.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

MindMap _fixture(String name) => const OpmlCodec().read(
    File('test/fixtures/textformats/opml/$name').readAsBytesSync(),
    title: 'Datei');

String _note(Topic t) =>
    t.notesXhtml == null ? '' : notesToPlainText(t.notesXhtml!);

void main() {
  tagsAndExpansion();
  headAndUnknown();
  const opml = OpmlCodec();

  test('Workflowy: _note, _complete', () {
    final map = _fixture('workflowy.opml');
    final beete = map.root.children[0];
    expect(_note(beete), 'Im Frühjahr anlegen\nzweite Zeile');
    expect(beete.children.map((t) => t.task.percentage), [100, null]);
  });

  test('Dynalist: note, complete, checkbox', () {
    final map = _fixture('dynalist.opml');
    final beete = map.root.children[0];
    expect(_note(beete), 'Alte Notiz-Schreibweise');
    expect(beete.children.map((t) => t.task.percentage), [100, 0]);
  });

  test('OmniOutliner: _status', () {
    final map = _fixture('omnioutliner.opml');
    expect(map.root.task.percentage, 50);
    expect(map.root.children.take(2).map((t) => t.task.percentage), [100, 0]);
  });

  test('Haken und Zwischenstände bleiben im Rundlauf', () {
    final map = MindMap(root: Topic(id: 'r', text: 'R', children: [
      for (final p in [0, 25, 100, null]) Topic(id: 'p$p', text: '$p')..task.percentage = p,
    ]));
    final text = utf8.decode(opml.write(map));
    expect(text, contains('_complete="true"'));
    expect(text, contains('_status="unchecked"'));
    final back = opml.read(opml.write(map));
    expect(back.root.children.map((t) => t.task.percentage), [0, 25, 100, null]);
  });
}

void tagsAndExpansion() {
  const opml = OpmlCodec();

  test('category wird zu Tags', () {
    final map = _fixture('omnioutliner.opml');
    expect(map.root.children[0].tags, ['Gemüse', 'Sommer']);
  });

  test('expansionState: eingeklappte Zweige (Dynalist)', () {
    final map = _fixture('dynalist.opml');
    expect(map.root.children.map((t) => t.collapsed), [false, false, true]);
  });

  test('eingeklappt und Tags bleiben im Rundlauf', () {
    final map = MindMap(root: Topic(id: 'r', text: 'R', children: [
      Topic(id: 'a', text: 'A', children: [Topic(id: 'a1', text: 'a1')])..collapsed = true,
      Topic(id: 'b', text: 'B', children: [
        Topic(id: 'b1', text: 'b1', children: [Topic(id: 'x', text: 'x')])..collapsed = true,
      ])..tags = ['Tag 1', 'Tag 2'],
    ]));
    final text = utf8.decode(opml.write(map));
    expect(text, contains('<expansionState>0,2</expansionState>'));
    final back = opml.read(opml.write(map));
    expect(back.root.children.map((t) => t.collapsed), [true, false]);
    expect(back.root.children[1].children.single.collapsed, isTrue);
    expect(back.root.children[1].tags, ['Tag 1', 'Tag 2']);
  });
}

void headAndUnknown() {
  const opml = OpmlCodec();

  test('Kopf: Autor, Erstelldatum, unbekannte Elemente bleiben', () {
    final map = _fixture('omnioutliner.opml');
    expect(map.metadata.author, 'Gärtnerin');
    expect(map.metadata.created, DateTime.utc(2026, 11, 2, 7, 30).toLocal());
    final wf = _fixture('workflowy.opml');
    expect(utf8.decode(opml.write(wf)), contains('garten@example.org'));
  });

  test('relative Links bleiben relativ', () {
    final link = _fixture('omnioutliner.opml').root.children[2].hyperlink!;
    expect(link.url, 'anleitung/beete.html');
    expect(link.absolute, isFalse);
  });

  test('unbekannte Attribute bleiben erhalten, auch nach dem Speichern', () {
    final map = _fixture('dynalist.opml');
    final out = opml.write(map);
    final text = utf8.decode(out);
    expect(text, contains('colorLabel="2"'));
    expect(text, contains('note="Alte Notiz-Schreibweise"'));
    expect(text, contains('checkbox="true"'));
    // Nach dem Speichern (adopt) bleibt es beim nächsten Speichern gleich.
    final copy = map.deepCopy();
    for (final t in copy.allTopics) {
      t.source = null;
    }
    opml.adopt(copy, out);
    expect(utf8.decode(opml.write(copy)), text);
    final wf = utf8.decode(opml.write(_fixture('workflowy.opml')));
    expect(wf, contains('_mirrorRoot="abc"'));
  });
}
