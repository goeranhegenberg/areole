// Änderungstests: Jede Bearbeitung darf nur die betroffenen Stellen im
// Document.xml verändern - alles andere bleibt exakt erhalten.

import 'dart:typed_data';

import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'format_test_utils.dart';

const _fixture = '2026_Winter_Silvester_Tschechien.mmap';

typedef EditResult = ({
  List<String> removed,
  List<String> added,
  MindMap edited,
  MindMap reread,
});

EditResult edit(Uint8List bytes, void Function(MindMap m) change) {
  final m = MmapReader.read(bytes);
  change(m);
  final out = MmapWriter.write(m);
  final d = stableDiff(documentXmlOf(bytes), documentXmlOf(out));
  return (
    removed: d.removed,
    added: d.added,
    edited: m,
    reread: MmapReader.read(out),
  );
}

/// Erstes Blatt (Thema ohne Kinder) unter [t].
Topic firstLeaf(Topic t) =>
    t.children.isEmpty ? t : firstLeaf(t.children.first);

/// Erstes Thema unterhalb des Zentralthemas, das ein Blatt als Kind hat.
Topic parentWithLeaf(MindMap m) => m.root.descendants
    .firstWhere((p) => p.children.any((c) => c.children.isEmpty));

bool isStatistics(String line) => line.contains('/Statistics[');

void main() {
  late final bytes = fixtureBytes(_fixture);

  test('Text ändern ändert nur PlainText', () {
    late Topic t;
    final r = edit(bytes, (m) {
      t = firstLeaf(m.root);
      t.text = 'Stirnlampe mit Ersatzakku';
    });
    // Außer dem Text ändert sich nur die Wortzahl der Statistik (wie in der
    // Referenz).
    final removed = r.removed.where((l) => !isStatistics(l)).toList();
    final added = r.added.where((l) => !isStatistics(l)).toList();
    expect(removed, hasLength(1));
    expect(added, hasLength(1));
    expect(added.single, contains('Topic#${t.id}/Text[0]'));
    expect(added.single, contains('PlainText=Stirnlampe mit Ersatzakku'));
    expect(diffMaps(r.edited, r.reread), isEmpty);
  }, skip: packlistenSkip);

  test('Zentralthema umbenennen erhält unbekannte Add-in-Daten (cor:Custom)', () {
    final r = edit(bytes, (m) => m.root.text = 'Winter 2026');
    expect(r.removed, hasLength(1));
    expect(r.added.single, contains('PlainText=Winter 2026'));
    final xml = MmapWriter.writeDocumentXml(r.reread);
    expect(xml, contains('http://schemas.iaresearch.com/PTMAddin'));
  }, skip: packlistenSkip);

  test('Thema einfügen: nur das neue Thema und die Statistik', () {
    late String id;
    final r = edit(bytes, (m) {
      id = newMmapId();
      m.root.children.first.children.insert(1, Topic(id: id, text: 'Neu'));
    });
    expect(r.removed.where((l) => !isStatistics(l)), isEmpty);
    expect(r.added.where((l) => !isStatistics(l)),
        everyElement(contains('Topic#$id')));
    expect(r.added, contains(contains('Topic#$id [Dirty=0000000000000001 '
        'Gen=0000000000000000 OId=$id]')));
    expect(r.added, contains(endsWith('Topic#$id/TopicViewGroup[0] [ViewIndex=0]')));
    expect(r.added, contains(contains('NumberOfTopics=58')));
    expect(r.reread.root.children.first.children[1].text, 'Neu');
    expect(diffMaps(r.edited, r.reread), isEmpty);
  }, skip: packlistenSkip);

  test('Thema löschen: nur das Thema verschwindet', () {
    late Topic removed;
    final r = edit(bytes, (m) {
      final parent = parentWithLeaf(m);
      removed = parent.children.lastWhere((c) => c.children.isEmpty);
      parent.children.remove(removed);
    });
    expect(r.added.where((l) => !isStatistics(l)), isEmpty);
    expect(r.removed.where((l) => !isStatistics(l)),
        everyElement(contains('Topic#${removed.id}')));
    expect(r.reread.findById(removed.id), isNull);
    expect(diffMaps(r.edited, r.reread), isEmpty);
  }, skip: packlistenSkip);

  test('Thema verschieben: nur das Thema wechselt den Ort', () {
    late Topic moved;
    late Topic target;
    final r = edit(bytes, (m) {
      final from = parentWithLeaf(m);
      target = m.root.children.lastWhere((c) => c != from);
      moved = from.children.firstWhere((c) => c.children.isEmpty);
      from.children.remove(moved);
      target.children.add(moved);
    });
    expect([...r.removed, ...r.added],
        everyElement(contains('Topic#${moved.id}')));
    expect(r.reread.parentOf(r.reread.findById(moved.id)!)!.id, target.id);
    expect(r.reread.findById(target.id)!.children.last.id, moved.id);
  }, skip: packlistenSkip);

  test('Reihenfolge der Unterthemen folgt dem Modell', () {
    late List<String> order;
    final r = edit(bytes, (m) {
      final parent = m.root.children.first;
      parent.children = parent.children.reversed.toList();
      order = parent.children.map((c) => c.id).toList();
    });
    expect(r.removed, isEmpty);
    expect(r.added, isEmpty);
    expect(r.reread.root.children.first.children.map((c) => c.id), order);
  }, skip: packlistenSkip);

  test('Icon setzen: nur IconsGroup kommt dazu', () {
    late Topic t;
    final r = edit(bytes, (m) {
      t = m.root.descendants.firstWhere((x) => x.icons.isEmpty);
      t.icons.add('${kUrn}FlagGreen');
    });
    expect(r.removed, isEmpty);
    expect(r.added, hasLength(3));
    expect(r.added, everyElement(contains('Topic#${t.id}/IconsGroup[0]')));
    expect(r.added.last,
        contains('IconType=${kUrn}FlagGreen type=ap:StockIcon'));
    expect(r.reread.findById(t.id)!.icons, ['${kUrn}FlagGreen']);
  }, skip: packlistenSkip);

  test('Task-Prozent setzen: nur TaskPercentage ändert sich', () {
    late Topic t;
    final r = edit(bytes, (m) {
      t = m.root.descendants.firstWhere((x) => x.task.percentage == 0);
      t.task.percentage = 100;
    });
    expect(r.removed, hasLength(1));
    expect(r.added, hasLength(1));
    expect(r.removed.single, contains('TaskPercentage=0'));
    expect(r.added.single, contains('TaskPercentage=100'));
    expect(r.added.single.replaceAll('TaskPercentage=100', ''),
        r.removed.single.replaceAll('TaskPercentage=0', ''));
    expect(r.reread.findById(t.id)!.task.percentage, 100);
  }, skip: packlistenSkip);

  test('Tag setzen: nur TextLabels kommt dazu', () {
    late Topic t;
    final r = edit(bytes, (m) {
      t = firstLeaf(m.root);
      t.tags.add('Göran');
    });
    expect(r.removed, isEmpty);
    expect(r.added, hasLength(2));
    expect(r.added.last, contains('TextLabelName=Göran'));
    expect(r.reread.findById(t.id)!.tags, ['Göran']);
  }, skip: packlistenSkip);

  test('Notiz anlegen: NotesGroup als XHTML, Statistik zählt mit', () {
    late Topic t;
    final r = edit(bytes, (m) {
      t = firstLeaf(m.root);
      t.notesXhtml = notesFromPlainText('Ersatzbatterien\nim Deckelfach');
    });
    expect(r.removed.where((l) => !isStatistics(l)), isEmpty);
    expect(r.added.where((l) => !isStatistics(l)),
        everyElement(contains('Topic#${t.id}/NotesGroup[0]')));
    expect(r.added, contains(contains('NumberOfNotes=1')));
    expect(r.added,
        contains(contains('PreviewPlainText=Ersatzbatterien<br>im Deckelfach')));
    final back = r.reread.findById(t.id)!;
    expect(notesToPlainText(back.notesXhtml!), 'Ersatzbatterien\nim Deckelfach');
    expect(diffMaps(r.edited, r.reread), isEmpty);
  }, skip: packlistenSkip);

  test('Beziehung anlegen: nur Relationships und Statistik', () {
    late Topic a, b;
    final r = edit(bytes, (m) {
      a = m.root.children[0];
      b = m.root.children[1];
      m.relationships.add(Relationship(
        id: newMmapId(),
        fromId: a.id,
        toId: b.id,
        label: 'gehört zu',
        color: 0xff2b579a,
      ));
    });
    expect(r.removed.where((l) => !isStatistics(l)), isEmpty);
    expect(
        r.added.where((l) => !isStatistics(l) && !l.contains('/Relationships')),
        isEmpty);
    expect(r.added, contains(contains('NumberOfRelationships=1')));
    expect(r.added, contains(contains('OIdRef=${a.id}')));
    expect(r.added, contains(contains('OIdRef=${b.id}')));
    final rel = r.reread.relationships.single;
    expect((rel.fromId, rel.toId, rel.label, rel.color),
        (a.id, b.id, 'gehört zu', 0xff2b579a));
    expect(diffMaps(r.edited, r.reread), isEmpty);
  }, skip: packlistenSkip);

  test('Beziehung zu gelöschtem Thema wird nicht geschrieben', () {
    final r = edit(bytes, (m) {
      final a = m.root.children[0];
      final b = m.root.children[1];
      m.relationships
          .add(Relationship(id: newMmapId(), fromId: a.id, toId: b.id));
      m.root.children.remove(b);
    });
    expect(r.reread.relationships, isEmpty);
  }, skip: packlistenSkip);

  test('Felder zurücksetzen entfernt die Elemente wieder', () {
    final m = MmapReader.read(bytes);
    final t = firstLeaf(m.root);
    final before = MmapWriter.writeDocumentXml(m);
    final (ox, oy, fill) = (t.offsetX, t.offsetY, t.fillColor);
    t
      ..icons.add('${kUrn}Check')
      ..tags.add('x')
      ..notesXhtml = notesFromPlainText('n')
      ..hyperlink = Hyperlink(url: 'https://intsode.com')
      ..fillColor = 0xffe2f4fd
      ..shape = TopicShape.capsule
      ..layout = TopicLayout.treeRight
      ..offsetX = 12
      ..offsetY = -4;
    final changed = MmapReader.read(MmapWriter.write(m));
    final t2 = changed.findById(t.id)!
      ..icons.clear()
      ..tags.clear()
      ..notesXhtml = null
      ..hyperlink = null
      ..fillColor = fill
      ..shape = TopicShape.inherit
      ..layout = TopicLayout.inherit
      ..offsetX = ox
      ..offsetY = oy;
    expect(t2.id, t.id);
    final after = MmapWriter.writeDocumentXml(changed);
    final d = stableDiff(before, after);
    expect(d.removed, isEmpty, reason: d.added.join('\n'));
    expect(d.added, isEmpty, reason: d.added.join('\n'));
  }, skip: packlistenSkip);
}
