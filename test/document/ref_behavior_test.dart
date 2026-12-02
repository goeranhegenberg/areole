// Referenz-Verhalten des Dokument-Controllers (siehe
// docs/referenz/referenzprogramm.md): Marker-Klick schaltet weiter,
// Zweig fokussieren, Einfügen ohne Auswahl, Kopieren per Ziehen, Schrift.

import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

MapDocument sampleDoc() => MapDocument(map: SampleMaps.winterSweden());

Topic byText(MapDocument d, String text) =>
    d.map.allTopics.firstWhere((t) => t.text == text);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Neue Map: Hauptthema; neue Zweige mit Platzhaltern der Referenz', () {
    final d = MapDocument.blank();
    expect(d.map.root.text, 'Hauptthema');
    d.select(d.map.root.id);
    final main = d.insertSubtopic(edit: false);
    expect(main.text, 'Hauptzweig');
    final sub = d.insertSubtopic(edit: false);
    expect(sub.text, 'Unterzweig');
    expect(d.parentOf(sub), same(main));
  });

  test('Keine Anmerkung am Hauptthema', () {
    final d = sampleDoc();
    d.select(d.map.root.id);
    expect(d.insertCallout(edit: false), isNull);
  });

  group('Klick auf Marker schaltet in der Gruppe weiter', () {
    test('Fortschritt 0 → 25 → … → 100 → 0', () {
      final d = sampleDoc();
      final t = byText(d, 'Duschgel');
      final seen = <int?>[];
      for (var i = 0; i < 5; i++) {
        d.cycleMarker(t.id, MarkerKind.progress);
        seen.add(t.task.percentage);
      }
      expect(seen, [25, 50, 75, 100, 0]);
    });

    test('Priorität 1 → 2 … 9 → 1', () {
      final d = sampleDoc();
      final t = byText(d, 'Reisepass');
      expect(t.task.priority, 1);
      d.cycleMarker(t.id, MarkerKind.priority);
      expect(t.task.priority, 2);
      t.task.priority = 9;
      d.cycleMarker(t.id, MarkerKind.priority);
      expect(t.task.priority, 1);
    });

    test('Flagge rot → lila, Einzelsymbole bleiben', () {
      final d = sampleDoc();
      final t = byText(d, 'Reisepass');
      expect(
        d.cycleMarker(t.id, MarkerKind.icon, urn: StockIcons.flagRed),
        isTrue,
      );
      expect(t.icons, [StockIcons.flagPurple]);
      final q = byText(d, 'Laptop');
      expect(
        d.cycleMarker(q.id, MarkerKind.icon, urn: StockIcons.questionMark),
        isFalse,
      );
      expect(q.icons, [StockIcons.questionMark]);
    });

    test('Weiterschalten ist rückgängig machbar', () {
      final d = sampleDoc();
      final t = byText(d, 'Duschgel');
      d.cycleMarker(t.id, MarkerKind.progress);
      d.undo();
      expect(byText(d, 'Duschgel').task.percentage, 0);
    });
  });

  test('Strg+Alt+P schaltet Fortschritt vor und zurück', () {
    final d = sampleDoc();
    final t = byText(d, 'Pullover');
    d.select(t.id);
    d.cycleProgress();
    expect(t.task.percentage, 75);
    d.cycleProgress(forward: false);
    d.cycleProgress(forward: false);
    expect(t.task.percentage, 25);
  });

  test('F3 Zweig fokussieren: Weg aufgeklappt, Nachbarn eingeklappt', () {
    final d = sampleDoc();
    final unten = byText(d, 'unten');
    d.focusTopic(unten.id);
    expect(unten.collapsed, isFalse);
    expect(byText(d, 'oben').collapsed, isTrue);
    expect(byText(d, 'Füße').collapsed, isTrue);
    expect(byText(d, 'Kleidung').collapsed, isFalse);
    expect(byText(d, 'Hygiene').collapsed, isTrue);
  });

  test('Einfügen ohne Auswahl → freie Anmerkung', () async {
    String? clip = 'Zelt\n\tHeringe';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.getData') return {'text': clip};
          return null;
        });
    final d = sampleDoc()..clearSelection();
    final before = d.map.floatingTopics.length;
    await d.paste();
    expect(d.map.floatingTopics.length, before + 1);
    expect(d.map.floatingTopics.last.text, 'Zelt');
    expect(d.map.floatingTopics.last.children.single.text, 'Heringe');
    clip = null;
  });

  test('Kopieren per Ziehen (Strg) legt Kopien mit neuen IDs an', () {
    final d = sampleDoc();
    final buch = byText(d, 'Buch');
    final technik = byText(d, 'Technik');
    d.duplicateTopics([buch.id], technik.id, index: 0);
    expect(technik.children.first.text, 'Buch');
    expect(technik.children.first.id, isNot(buch.id));
    expect(byText(d, 'Sonstiges').children, contains(buch));
  });

  test('Schrift: Fett umschalten, Formatierung löschen', () {
    final d = sampleDoc();
    final t = byText(d, 'Duschgel');
    d.select(t.id);
    d.toggleFont(FontToggle.bold);
    expect(t.font.bold, isTrue);
    d.toggleFont(FontToggle.bold);
    expect(t.font.bold, isFalse);
    t.fillColor = 0xffff0000;
    d.toggleFont(FontToggle.italic);
    d.clearFormatting();
    expect(t.font.italic, isNull);
    expect(t.fillColor, isNull);
  });

  test('Map ausgleichen verwirft manuelle Hauptzweig-Positionen', () {
    final d = sampleDoc();
    for (final c in d.map.root.children) {
      c.offsetX = 30;
    }
    d.balanceMap();
    expect(d.map.root.children.every((c) => c.offsetX == null), isTrue);
  });

  test('Umschalt+Klick-Logik: ganzer Zweigbaum ein/aus', () {
    final d = sampleDoc();
    final kleidung = byText(d, 'Kleidung');
    d.setCollapsedDeep(kleidung.id, true);
    expect(kleidung.collapsed, isTrue);
    expect(byText(d, 'oben').collapsed, isTrue);
    d.setCollapsedDeep(kleidung.id, false);
    expect(byText(d, 'oben').collapsed, isFalse);
  });

  test('Strg+Rücktaste wählt den übergeordneten Zweig', () {
    final d = sampleDoc();
    d.select(byText(d, 'Pullover').id);
    d.selectParent();
    expect(d.primary!.text, 'oben');
  });
}
