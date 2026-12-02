import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/outline_text.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

MapDocument sampleDoc() {
  final d = MapDocument(map: SampleMaps.winterSweden());
  d.select(d.map.root.id);
  return d;
}

Topic byText(MapDocument d, String text) =>
    d.map.allTopics.firstWhere((t) => t.text == text);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Zwischenablage der Plattform im Test simulieren.
  String? clipboard;
  setUp(() {
    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
            return null;
          }
          if (call.method == 'Clipboard.getData') {
            return clipboard == null ? null : {'text': clipboard};
          }
          return null;
        });
  });

  group('Einfügen', () {
    test('Unterthema: am Fokus, ausgewählt, Bearbeitung startet', () {
      final d = sampleDoc();
      final before = d.map.root.children.length;
      final t = d.insertSubtopic();
      expect(d.map.root.children.length, before + 1);
      expect(d.map.root.children.last, same(t));
      expect(t.text, 'Hauptzweig');
      expect(d.primaryId, t.id);
      expect(d.editingId, t.id);
      expect(d.dirty, isTrue);
    });

    test('Geschwister nach und vor dem Fokus', () {
      final d = sampleDoc();
      final technik = byText(d, 'Technik');
      final ladekabel = byText(d, 'Ladekabel');
      d.select(ladekabel.id);
      final after = d.insertSibling(edit: false);
      expect(
        technik.children.indexOf(after),
        technik.children.indexOf(ladekabel) + 1,
      );
      d.select(ladekabel.id);
      final before = d.insertSibling(before: true, edit: false);
      expect(
        technik.children.indexOf(before),
        technik.children.indexOf(ladekabel) - 1,
      );
      expect(after.text, 'Unterzweig');
    });

    test('Enter am Zentralthema erzeugt ein Hauptthema', () {
      final d = sampleDoc();
      final t = d.insertSibling(edit: false);
      expect(d.parentOf(t), same(d.map.root));
    });

    test('Elternthema wird zwischen Thema und Eltern eingefügt', () {
      final d = sampleDoc();
      final hygiene = byText(d, 'Hygiene');
      final i = d.map.root.children.indexOf(hygiene);
      d.select(hygiene.id);
      final p = d.insertParent(edit: false)!;
      expect(d.map.root.children[i], same(p));
      expect(p.children.single, same(hygiene));
    });

    test('Callout und freies Thema', () {
      final d = sampleDoc();
      final t = byText(d, 'Duschgel');
      d.select(t.id);
      final c = d.insertCallout(edit: false)!;
      expect(t.callouts.last, same(c));
      final f = d.insertFloatingTopic(
        offsetMm: const Offset(10, 20),
        edit: false,
      );
      expect(d.map.floatingTopics.last, same(f));
      expect(f.offsetX, 10);
      expect(f.offsetY, 20);
    });

    test('Neue Themen bekommen .mmap-IDs und treiben aus', () {
      final d = sampleDoc();
      final t = d.insertSubtopic(edit: false);
      expect(t.id, matches(RegExp(r'^[A-Za-z0-9+/]{22}==$')));
      expect(d.takeFreshTopics(), {t.id});
      expect(d.takeFreshTopics(), isEmpty);
    });
  });

  group('Undo/Redo', () {
    test('jeder Befehl ist umkehrbar und wiederholbar', () {
      final d = sampleDoc();
      final count = d.topicCount;
      d.insertSubtopic(edit: false);
      d.select(byText(d, 'Hygiene').id);
      d.deleteSelection();
      expect(d.topicCount, count + 1 - 7);
      d.undo();
      expect(d.topicCount, count + 1);
      expect(d.findById(byText(d, 'Hygiene').id), isNotNull);
      d.undo();
      expect(d.topicCount, count);
      expect(d.canUndo, isFalse);
      d.redo();
      d.redo();
      expect(d.topicCount, count + 1 - 7);
      expect(d.canRedo, isFalse);
    });

    test('Neue Aktion leert den Redo-Stapel', () {
      final d = sampleDoc();
      d.insertSubtopic(edit: false);
      d.undo();
      expect(d.canRedo, isTrue);
      d.insertSubtopic(edit: false);
      expect(d.canRedo, isFalse);
    });

    test('Einfügen + Tippen ist ein einziger Undo-Schritt', () {
      final d = sampleDoc();
      final count = d.topicCount;
      final t = d.insertSubtopic();
      d.updateEditText('Zelt');
      d.commitEdit();
      expect(t.text, 'Zelt');
      d.undo();
      expect(d.topicCount, count);
    });

    test('Textbearbeitung: Abbrechen stellt den alten Text her', () {
      final d = sampleDoc();
      final t = byText(d, 'Duschgel');
      d.beginEdit(t.id);
      d.updateEditText('Shampoo');
      expect(t.text, 'Shampoo');
      d.cancelEdit();
      expect(t.text, 'Duschgel');
      expect(d.canUndo, isFalse);
      d.beginEdit(t.id, seed: 'S');
      d.updateEditText('Seife');
      d.commitEdit();
      expect(t.text, 'Seife');
      d.undo();
      expect(byText(d, 'Duschgel'), isNotNull);
    });

    test('Auswahl wird mit wiederhergestellt', () {
      final d = sampleDoc();
      final hygiene = byText(d, 'Hygiene');
      d.select(hygiene.id);
      d.deleteSelection();
      d.undo();
      expect(d.selection, [hygiene.id]);
    });
  });

  group('Löschen', () {
    test('Zentralthema ist nicht löschbar, Auswahl springt zum Nachbarn', () {
      final d = sampleDoc();
      d.deleteSelection();
      expect(d.map.root, isNotNull);
      final technik = byText(d, 'Technik');
      final ladekabel = byText(d, 'Ladekabel');
      final next = technik.children[technik.children.indexOf(ladekabel) + 1];
      d.select(ladekabel.id);
      d.deleteSelection();
      expect(d.primaryId, next.id);
    });

    test('Relationship und Boundary verschwinden mit ihren Themen', () {
      final d = sampleDoc();
      d.select(byText(d, 'Technik').id);
      d.deleteSelection();
      expect(d.map.relationships, isEmpty);
      d.select(byText(d, 'Dokumente').id);
      d.deleteSelection();
      expect(d.map.boundaries, isEmpty);
    });

    test('Thema entfernen, Unterthemen behalten', () {
      final d = sampleDoc();
      final kleidung = byText(d, 'Kleidung');
      final oben = byText(d, 'oben');
      final kids = List.of(oben.children);
      d.select(oben.id);
      d.deleteKeepChildren();
      expect(kleidung.children.take(kids.length), kids);
    });
  });

  group('Verschieben', () {
    test('Umhängen unter ein anderes Thema', () {
      final d = sampleDoc();
      final buch = byText(d, 'Buch');
      final technik = byText(d, 'Technik');
      d.moveTopics([buch.id], technik.id, index: 0);
      expect(technik.children.first, same(buch));
      expect(byText(d, 'Sonstiges').children.contains(buch), isFalse);
    });

    test('Nicht in eigene Nachkommen verschieben', () {
      final d = sampleDoc();
      final kleidung = byText(d, 'Kleidung');
      final oben = byText(d, 'oben');
      d.moveTopics([kleidung.id], oben.id);
      expect(d.map.root.children.contains(kleidung), isTrue);
      expect(d.canUndo, isFalse);
    });

    test('Umsortieren innerhalb der Geschwister (Index-Korrektur)', () {
      final d = sampleDoc();
      final technik = byText(d, 'Technik');
      final first = technik.children.first;
      d.moveTopics([first.id], technik.id, index: 3);
      expect(technik.children.indexOf(first), 2);
    });

    test('Strg+Alt+Hoch/Runter/Pos1/Ende', () {
      final d = sampleDoc();
      final technik = byText(d, 'Technik');
      final t = byText(d, 'Powerbank');
      d.select(t.id);
      final i = technik.children.indexOf(t);
      d.moveWithinSiblings(-1);
      expect(technik.children.indexOf(t), i - 1);
      d.moveWithinSiblings(1, toEnd: true);
      expect(technik.children.last, same(t));
      d.moveWithinSiblings(-1, toEnd: true);
      expect(technik.children.first, same(t));
    });

    test('Als freies Thema ablegen', () {
      final d = sampleDoc();
      final buch = byText(d, 'Buch');
      d.makeFloating([buch.id], const Offset(50, 60));
      expect(d.map.floatingTopics.last, same(buch));
      expect(buch.offsetX, 50);
    });
  });

  group('Ein-/Ausklappen', () {
    test('Umschalten und Auswahl wandert zum sichtbaren Vorfahren', () {
      final d = sampleDoc();
      final kleidung = byText(d, 'Kleidung');
      final pullover = byText(d, 'Pullover');
      d.select(pullover.id);
      d.setCollapsed(kleidung.id, true);
      expect(kleidung.collapsed, isTrue);
      expect(d.selection, [kleidung.id]);
      d.toggleCollapsed(kleidung.id);
      expect(kleidung.collapsed, isFalse);
    });

    test('Ebenen anzeigen (Alt+Umschalt+1/2) und alle Ebenen', () {
      final d = sampleDoc();
      d.showLevels(1);
      for (final m in d.map.root.children) {
        expect(m.collapsed, m.children.isNotEmpty);
      }
      d.showLevels(2);
      expect(byText(d, 'Kleidung').collapsed, isFalse);
      expect(byText(d, 'oben').collapsed, isTrue);
      d.showNextLevel();
      expect(byText(d, 'oben').collapsed, isFalse);
      d.showLevels(1);
      d.expandAll();
      expect(d.map.allTopics.any((t) => t.collapsed), isFalse);
    });
  });

  group('Marker', () {
    test('Icon umschalten über Mehrfachauswahl', () {
      final d = sampleDoc();
      final a = byText(d, 'Duschgel'), b = byText(d, 'Powerbank');
      d.setSelection([a.id, b.id]);
      d.toggleIcon(StockIcons.flagGreen);
      expect(a.icons, contains(StockIcons.flagGreen));
      expect(b.icons, contains(StockIcons.flagGreen));
      d.toggleIcon(StockIcons.flagGreen);
      expect(a.icons, isNot(contains(StockIcons.flagGreen)));
    });

    test('Fortschritt und Priorität setzen/entfernen', () {
      final d = sampleDoc();
      final t = byText(d, 'Duschgel');
      d.select(t.id);
      d.setProgress(75);
      expect(t.task.percentage, 75);
      d.setPriority(4);
      expect(t.task.priority, 4);
      d.setPriority(null);
      expect(t.task.priority, isNull);
      d.toggleDone(t.id);
      expect(t.task.percentage, 100);
      d.toggleDone(t.id);
      expect(t.task.percentage, 0);
    });

    test('Layout wechseln und Umrandung umschalten', () {
      final d = sampleDoc();
      d.setLayout(TopicLayout.timeline);
      expect(d.map.root.layout, TopicLayout.timeline);
      final t = byText(d, 'Essen');
      d.select(t.id);
      d.toggleBoundary();
      expect(d.map.boundaries.any((b) => b.topicId == t.id), isTrue);
      d.toggleBoundary();
      expect(d.map.boundaries.any((b) => b.topicId == t.id), isFalse);
    });
  });

  group('Zwischenablage', () {
    test(
      'Kopieren schreibt eingerückten Text; Einfügen kopiert mit neuen IDs',
      () async {
        final d = sampleDoc();
        final oben = byText(d, 'oben');
        d.select(oben.id);
        await d.copySelection();
        expect(clipboard, startsWith('oben\n\t2 Unterhemden'));
        final ziel = byText(d, 'Sonstiges');
        d.select(ziel.id);
        await d.paste();
        final copy = ziel.children.last;
        expect(copy.text, 'oben');
        expect(copy.id, isNot(oben.id));
        expect(copy.children.first.task.percentage, 100);
        expect(copy.children.first.fillColor, SampleMaps.packedFill);
      },
    );

    test('Fremder Text wird als Gliederung eingefügt', () async {
      final d = sampleDoc();
      clipboard = 'Zelt\n\tHeringe\n\t- Plane\nKocher';
      final ziel = byText(d, 'Sonstiges');
      d.select(ziel.id);
      await d.paste();
      final zelt = ziel.children[ziel.children.length - 2];
      expect(zelt.text, 'Zelt');
      expect(zelt.children.map((c) => c.text), ['Heringe', 'Plane']);
      expect(ziel.children.last.text, 'Kocher');
      expect(d.selection, hasLength(2));
    });

    test('Ausschneiden entfernt und legt in die Zwischenablage', () async {
      final d = sampleDoc();
      final buch = byText(d, 'Buch');
      d.select(buch.id);
      await d.cutSelection();
      expect(d.findById(buch.id), isNull);
      expect(clipboard, 'Buch');
    });
  });

  test('Outline-Roundtrip', () {
    final topics = outlineToTopics('A\n  B\n    C\n  D\nE');
    expect(topicsToOutline(topics), 'A\n\tB\n\t\tC\n\tD\nE');
  });

  test('Titel aus Pfad, sonst Zentralthema', () {
    final d = MapDocument(map: SampleMaps.winterSweden());
    expect(d.title, 'Winter Schweden 2025');
    d.path = r'D:\Allgemein\Packlisten\2025_Winter_Schweden.mmap';
    expect(d.title, '2025_Winter_Schweden');
  });
}
