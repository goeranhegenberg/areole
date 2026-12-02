// Suchen & Ersetzen: Treffer in Text/Notizen/Tags, Ersetzen ohne Markup-
// Schaden, Navigation, Undo – und die Ersetzung übersteht die .mmap-Runde.

import 'package:areole/document/map_document.dart';
import 'package:areole/features/search/search_controller.dart';
import 'package:areole/features/search/search_engine.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';

void main() {
  group('Suchmaschine', () {
    final t = Topic(id: 'a', text: 'Zelt und Zeltheringe')
      ..tags = ['Zelt-Zubehör', 'Camping']
      ..notesXhtml =
          '<html xmlns="http://www.w3.org/1999/xhtml"><p class="zelt">Zelt &amp; Plane</p></html>';

    test('Treffer je Feld, Groß/Klein, ganze Wörter', () {
      final hits = findHits([t], const SearchQuery('zelt'));
      expect(hits.where((h) => h.field == SearchField.text).length, 2);
      expect(
        hits.where((h) => h.field == SearchField.notes).length,
        1,
        reason: 'class="zelt" im Markup zählt nicht',
      );
      expect(hits.where((h) => h.field == SearchField.tags).length, 1);
      expect(
        findHits([t], const SearchQuery('zelt', matchCase: true)),
        isEmpty,
      );
      final whole = findHits(
        [t],
        const SearchQuery('Zelt', wholeWord: true, fields: {SearchField.text}),
      );
      expect(whole.length, 1);
    });

    test('Ersetzen ändert nur Text, nie Markup', () {
      final c = Topic(id: 'b', text: t.text)
        ..tags = List.of(t.tags)
        ..notesXhtml = t.notesXhtml;
      final n = replaceInTopic(c, const SearchQuery('Zelt'), 'Tarp');
      expect(n, 4);
      expect(c.text, 'Tarp und Tarpheringe');
      expect(c.tags, ['Tarp-Zubehör', 'Camping']);
      expect(c.notesXhtml, contains('class="zelt"'));
      expect(c.notesXhtml, contains('Tarp &amp; Plane'));
    });
  });

  group('Such-Controller', () {
    late OpenMap tab;
    late MapDocument doc;
    setUp(() {
      final root = Topic(id: 'r', text: 'Packliste')
        ..children = [
          Topic(id: 'k', text: 'Kleidung')
            ..collapsed = true
            ..children = [
              Topic(id: 's1', text: 'Socken'),
              Topic(id: 's2', text: 'Wollsocken'),
            ],
          Topic(id: 'h', text: 'Hygiene')
            ..children = [Topic(id: 'z', text: 'Zahnbürste')],
        ];
      doc = MapDocument(
        map: MindMap(root: root),
        title: 'T',
      );
      doc.select('r');
      tab = OpenMap(doc);
    });
    tearDown(() => tab.dispose());

    test('Navigation klappt auf, Ersetzen alle mit einem Undo', () {
      final s = MapSearchController.of(tab)..openBar();
      s.setQuery('socken');
      expect(s.hitTopics, ['s1', 's2']);
      s.next();
      expect(doc.primaryId, 's1');
      expect(doc.findById('k')!.collapsed, isFalse);
      s.next();
      expect(doc.primaryId, 's2');
      s.next();
      expect(doc.primaryId, 's1', reason: 'läuft im Kreis');
      s.previous();
      expect(doc.primaryId, 's2');

      s.replacement = 'Strümpfe';
      final n = s.replaceAll();
      expect(n, 2);
      expect(doc.findById('s1')!.text, 'Strümpfe');
      expect(doc.findById('s2')!.text, 'WollStrümpfe');
      expect(s.hitTopics, isEmpty);
      doc.undo();
      expect(doc.findById('s1')!.text, 'Socken');
      expect(doc.findById('s2')!.text, 'Wollsocken');
    });

    test('Einzeln ersetzen springt weiter', () {
      final s = MapSearchController.of(tab)
        ..openBar(replace: true)
        ..setQuery('socken')
        ..replacement = 'X';
      s.replaceCurrent(); // springt zuerst hin und ersetzt
      expect(doc.findById('s1')!.text, 'X');
      expect(doc.findById('s2')!.text, 'Wollsocken');
      expect(s.currentId, 's2');
    });

    test('Ausgeblendete Zweige werden nicht gefunden', () {
      doc.findById('h')!.hidden = true;
      final s = MapSearchController.of(tab)
        ..openBar()
        ..setQuery('Zahn');
      expect(s.hitTopics, isEmpty);
    });
  });

  test('Ersetzen übersteht die .mmap-Runde (echte Packliste)', () {
    final bytes = fixtureBytes('2024_Schweden.mmap');
    final doc = MapDocument(map: MmapReader.read(bytes), title: 'Schweden');
    final tab = OpenMap(doc);
    final s = MapSearchController.of(tab)..openBar();
    final word = doc.map.root.children.first.text;
    s.setQuery(word);
    expect(s.hitTopics, isNotEmpty);
    s.replacement = '$word (geprüft)';
    s.replaceAll();
    final m = MmapReader.read(MmapWriter.write(doc.map));
    expect(m.root.children.first.text, startsWith('$word (geprüft)'));
    tab.dispose();
  }, skip: packlistenSkip);
}
