// Index-Ansicht (alphabetisch, Umlaute, Markierungen, Sprung mit Aufklappen),
// verknüpfte Maps (Ebenen, fehlende Dateien, Öffnen in Areole mit
// Rücksprung), lange Texte kürzen samt Hover-Karte und Zweig-Vorschläge aus
// früheren Packlisten (nur Kopien der Fixtures).

import 'dart:io';

import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/content/content_actions.dart';
import 'package:areole/features/index/index_view.dart';
import 'package:areole/features/index/linked_maps.dart';
import 'package:areole/features/index/map_index.dart';
import 'package:areole/features/index/map_navigation.dart';
import 'package:areole/features/library/branch_suggestions.dart';
import 'package:areole/features/library/suggestions_view.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/views/view_registry.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';
import '../support/app_harness.dart';
import '../support/test_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  group('Index', () {
    test('alphabetisch nach DIN, Markierungen und Elemente', () {
      expect(indexSortKey('Äpfel'), 'apfel');
      expect(indexSortKey('3 T-Shirts'), 't-shirts');
      final map = MmapReader.read(fixtureBytes('2020_Island.mmap'));
      final idx = MapIndex.build(map);
      final topics = idx.where((e) => e.kind == IndexKind.topic).toList();
      final keys = topics.map((e) => e.sortKey).toList();
      expect(keys, [...keys]..sort());
      // „Feuerzeug" kommt zweimal vor → ein Eintrag mit zwei Fundstellen.
      final feuer = topics.firstWhere((e) => e.label == 'Feuerzeug');
      expect(feuer.topicIds.length, 2);
      final marker = idx.where((e) => e.kind == IndexKind.marker).toList();
      expect(marker.any((e) => e.label == 'Nicht fertig'), isTrue);
      final path = MapIndex.pathOf(map, feuer.topicIds.first);
      expect(path, isNotEmpty);
      expect(path, isNot(contains(map.root.text)));
    }, skip: packlistenSkip);

    testWidgets('Klick springt zum Zweig und klappt auf', (tester) async {
      final ws = await pumpAreole(tester);
      final tab = ws.current!;
      final doc = tab.document;
      final lampe = topicByText(ws, 'Stirnlampe');
      final parent = doc.parentOf(lampe)!;
      doc.setCollapsed(parent.id, true);
      ws.views.activate(tab, kIndexViewId);
      await tester.pump();
      expect(find.byKey(const Key('index-view')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('index-search')), 'stirn');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('index-topic-Stirnlampe')));
      await tester.pump();
      await tester.pump();
      expect(ws.views.activeId(tab), ViewRegistry.mapId);
      expect(doc.primaryId, lampe.id);
      expect(doc.findById(parent.id)!.collapsed, isFalse);
    });
  });

  group('Verknüpfte Maps', () {
    late Directory dir;
    late String a, b, c;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('areole_links');
      String copy(String name, String as) {
        final f = File(p.join(dir.path, as));
        f.writeAsBytesSync(fixtureBytes(name));
        return f.path;
      }

      a = copy('2020_Island.mmap', 'A.mmap');
      b = copy('2021_Hohe Tatra.mmap', 'B.mmap');
      c = copy('2022_Ostseetour_Band.mmap', 'C.mmap');
      // A → B (relativ, auf einen Zweig), B → C, A → fehlt.mmap
      final mapA = MmapReader.read(File(a).readAsBytesSync());
      final mapB = MmapReader.read(File(b).readAsBytesSync());
      final targetInB = mapB.root.children.first.id;
      mapA.root.children[0].hyperlink = Hyperlink(
        url: "B.mmap#xpointer(/descendant-or-self::ap:Topic[@OId='$targetInB'])",
        absolute: false,
      );
      mapA.root.children[1].hyperlink = Hyperlink(url: 'fehlt.mmap');
      mapB.root.children[1].hyperlink = Hyperlink(url: c);
      File(a).writeAsBytesSync(MmapWriter.write(mapA));
      File(b).writeAsBytesSync(MmapWriter.write(mapB));
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('Ebenen, Zweig-Ziel, fehlende Datei', () {
      final mapA = MmapReader.read(File(a).readAsBytesSync());
      final one = LinkedMaps.collect(mapA, a);
      expect(one.map((l) => l.name), ['B', 'fehlt']);
      expect(one.first.targetTopicId, isNotNull);
      expect(one.first.exists, isTrue);
      expect(one.last.exists, isFalse);
      final two = LinkedMaps.collect(mapA, a, depth: 2);
      expect(two.map((l) => l.name), ['B', 'fehlt', 'C']);
      expect(two.last.level, 2);
      expect(isMapUrl('https://x.de/a.mmap'), isFalse);
      expect(splitMapUrl("x.mmap#oid={abc}").$2, 'abc');
    });

    testWidgets('Link-Klick öffnet Map in Areole, Zurück springt', (
      tester,
    ) async {
      MapFileHooks.onOpenRequested = (path) async =>
          MmapReader.read(File(path).readAsBytesSync());
      addTearDown(() => MapFileHooks.onOpenRequested = null);
      final ws = await pumpAreole(tester, openSample: false);
      await tester.runAsync(() => ws.openPath(a));
      await tester.pump();
      final tabA = ws.current!;
      final linkTopic = tabA.document.map.root.children.first;
      final ctx = CommandContext(ws, tester.element(find.byType(Scaffold).first));
      await tester.runAsync(() => ContentActions.openLink(ctx, linkTopic));
      await tester.pump();
      await tester.pump();
      expect(ws.tabs.length, 2);
      final tabB = ws.current!;
      expect(tabB.document.path, p.normalize(b));
      // Zweig aus dem Link ist gewählt.
      final mapB = MmapReader.read(File(b).readAsBytesSync());
      expect(tabB.document.primaryId, mapB.root.children.first.id);
      expect(find.byKey(const Key('link-back')), findsOneWidget);
      await tester.tap(find.byKey(const Key('link-back')));
      await tester.pump();
      await tester.pump();
      expect(identical(ws.current, tabA), isTrue);
      expect(tabA.document.primaryId, linkTopic.id);
      // Fehlende Map: Meldung statt Absturz.
      final missing = tabA.document.map.root.children[1];
      await tester.runAsync(() => ContentActions.openLink(ctx, missing));
      await tester.pump();
      expect(ws.tabs.length, 2);
      expect(MapNavigation.backOf(tabA), isNull);
    });
  }, skip: packlistenSkip);

  test('lange Texte: Kürzen mit „…", voller Text beim Bearbeiten', () {
    final long = Topic(
      id: 'l',
      text: List.filled(40, 'Wort').join(' '),
    );
    final map = MindMap(root: Topic(id: 'r', text: 'Root', children: [long]));
    final engine = LayoutEngine(measurer: PainterTextMeasurer());
    final full = engine.layout(map)['l']!;
    expect(full.content.displayText, isNull);
    engine.maxTextLines = 2;
    final cut = engine.layout(map)['l']!;
    expect(cut.content.displayText, endsWith('…'));
    expect(cut.rect.height, lessThan(full.rect.height));
    engine.fullTextId = 'l';
    expect(engine.layout(map)['l']!.content.displayText, isNull);
  });

  testWidgets('Hover-Karte zeigt den vollen Text', (tester) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final t = topicByText(ws, 'Stirnlampe');
    tab.document.setText(t.id, List.filled(30, 'sehr langer Text').join(' '));
    await tester.pump();
    final box = tab.canvas.layout[t.id]!;
    expect(box.content.displayText, endsWith('…'));
    tab.canvas.setHover(t.id, null);
    await tester.pump();
    expect(find.byKey(const Key('long-text-card')), findsOneWidget);
    tab.canvas.setHover(null, null);
    await tester.pump();
    expect(find.byKey(const Key('long-text-card')), findsNothing);
  });

  group('Zweig-Vorschläge', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('areole_sugg');
      for (final f in packlistFixtures()) {
        f.copySync(p.join(dir.path, p.basename(f.path)));
      }
      SuggestionStore.instance.clear();
      SuggestionStore.useIsolate = false;
    });
    tearDown(() {
      dir.deleteSync(recursive: true);
      SuggestionStore.useIsolate = true;
    });

    test('Unterzweige gleichnamiger Zweige, häufigste zuerst', () {
      final self = p.join(dir.path, '2023_Dienstreise Hamburg.mmap');
      final idx = SuggestionIndex.build(SuggestionStore.siblingMaps(self));
      expect(idx.maps, packlistFixtures().length - 1);
      final waschsachen = Topic(id: 'w', text: 'Waschsachen')
        ..children = [Topic(id: 'x', text: 'sonnencreme')];
      final s = idx.suggestionsFor(waschsachen);
      expect(s.first.text, 'Waschbeutel');
      expect(s.first.count, greaterThanOrEqualTo(15));
      // Schon vorhanden (Groß/Klein egal) → kein Vorschlag.
      expect(s.any((x) => suggestionKey(x.text) == 'sonnencreme'), isFalse);
      expect(idx.suggestionsFor(Topic(id: 'n', text: 'Gibt es nicht')), isEmpty);
    });

    testWidgets('Leiste unter der Map: Klick legt Unterzweig an (Undo)', (
      tester,
    ) async {
      final path = p.join(dir.path, '2023_Dienstreise Hamburg.mmap');
      MapFileHooks.onOpenRequested = (path) async =>
          MmapReader.read(File(path).readAsBytesSync());
      addTearDown(() => MapFileHooks.onOpenRequested = null);
      final ws = await pumpAreole(tester, openSample: false);
      await tester.runAsync(() => SuggestionStore.instance.load(path));
      expect(SuggestionStore.instance.peek(path), isNotNull);
      await tester.runAsync(() => ws.openPath(path));
      await tester.pump();
      final doc = ws.current!.document;
      final parent = doc.map.allTopics.firstWhere(
        (t) => t.text.trim().toLowerCase() == 'kleinigkeiten',
        orElse: () => doc.map.allTopics.firstWhere(
          (t) => t.text.trim().toLowerCase() == 'sachen',
        ),
      );
      doc.select(parent.id);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('suggestions-bar')), findsOneWidget);
      final chip = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('suggestion-'),
      );
      final key = tester.widget(chip.first).key! as ValueKey<String>;
      final text = key.value.substring('suggestion-'.length);
      final before = parent.children.length;
      await tester.tap(chip.first);
      await tester.pump();
      final now = doc.findById(parent.id)!;
      expect(now.children.length, before + 1);
      expect(now.children.last.text, text);
      doc.undo();
      expect(doc.findById(parent.id)!.children.length, before);
      suggestionsEnabled.value = false;
      await tester.pump();
      expect(find.byKey(const Key('suggestions-bar')), findsNothing);
      suggestionsEnabled.value = true;
    });
  }, skip: packlistenSkip);
}
