// Bedienung „Ansichten 2" in der echten Shell: Power-Filter mit weiteren
// Eigenschaften und gespeicherten Abfragen, Filter ignorieren, Umschalt+F3,
// Alles suchen, Power-Auswahl, Ein-/Ausblenden, Map-Statistik, Fenster
// teilen, Mini-Ansicht, Folienansicht, Analyseansicht.

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/features/analysis/analysis_view.dart';
import 'package:areole/features/filter/filter_bar.dart';
import 'package:areole/features/filter/filter_controller.dart';
import 'package:areole/features/present/slides_view.dart';
import 'package:areole/features/search/search_controller.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/views/mini_view.dart';
import 'package:areole/features/views/split_view.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Filter-Register ganz nach oben scrollen (die Liste baut nur Sichtbares).
Future<void> _toTop(WidgetTester tester) async {
  await tester.drag(find.byKey(const Key('filter-panel')), const Offset(0, 3000));
  await _settle(tester);
}

BuildContext _ctx(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

Future<void> _run(WidgetTester tester, Workspace ws, String id) async {
  await ws.commands[id]!.run(CommandContext(ws, _ctx(tester)));
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
  });

  testWidgets('Power-Filter: Eigenschaft, Abfrage speichern und anwenden', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final doc = tab.document;
    ws.sidebarPanel = kFilterPanelId;
    await _settle(tester);
    final section = find.byKey(
      const Key('filter-section-Weitere Eigenschaften'),
    );
    await tester.ensureVisible(section);
    await tester.tap(section);
    await _settle(tester);
    await tester.ensureVisible(find.byKey(const Key('filter-prop-notes')));
    await tester.tap(find.byKey(const Key('filter-prop-notes')));
    await _settle(tester);
    final f = FilterController.of(tab);
    expect(f.criteria.properties, {QueryProperty.notes});
    expect(topicByText(ws, 'Medikamente').hidden, isFalse);
    expect(topicByText(ws, 'Skihose').hidden, isTrue);
    expect(find.text('Hat Notizen'), findsOneWidget, reason: 'Chip');

    // Abfrage speichern.
    await _toTop(tester);
    await tester.tap(find.byKey(const Key('saved-queries')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('saved-query-save')));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Mit Notiz');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    final saved = doc.map.views.queries;
    if (saved.isEmpty) {
      // Manche Prompts übernehmen erst per Knopf.
      await tester.tap(find.text('Speichern'));
      await _settle(tester);
    }
    expect(doc.map.views.queries.single.name, 'Mit Notiz');
    expect(
      doc.map.views.queries.single.query.properties,
      {QueryProperty.notes},
    );

    // Filter entfernen, dann gespeicherte Abfrage anwenden.
    f.clear();
    await _settle(tester);
    expect(f.isFiltered, isFalse);
    await _toTop(tester);
    await tester.tap(find.byKey(const Key('saved-queries')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('saved-query-Mit Notiz')));
    await _settle(tester);
    expect(f.criteria.properties, {QueryProperty.notes});
    expect(topicByText(ws, 'Skihose').hidden, isTrue);
  });

  testWidgets('Filter ignorieren, Umschalt+F3, Alles suchen, Power-Auswahl', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final doc = tab.document;
    final laptop = topicByText(ws, 'Laptop');
    doc.select(laptop.id);
    await _run(tester, ws, 'filter.ignore');
    expect(doc.findById(laptop.id)!.ignoreFilters, isTrue);
    expect(ws.commands['filter.ignore']!.isChecked!(CommandContext(ws, _ctx(tester))), isTrue);
    await _run(tester, ws, 'filter.quick.priority1');
    await _settle(tester);
    expect(doc.findById(laptop.id)!.hidden, isFalse);
    expect(topicByText(ws, 'Powerbank').hidden, isTrue);
    FilterController.of(tab).clear();
    await _settle(tester);

    // Umschalt+F3 = Unterzweige auswählen (Fokus auf der Map).
    doc.select(topicByText(ws, 'Hygiene').id);
    tab.canvas.requestFocus();
    await tester.pump();
    await pressKeys(tester, LogicalKeyboardKey.f3, shift: true);
    expect(doc.selection.length, 7);

    // Alles suchen.
    final s = MapSearchController.of(tab)..openBar();
    ws.views.refresh();
    await _settle(tester);
    await tester.enterText(find.byKey(const Key('search-field')), 'socken');
    await _settle(tester);
    await tester.tap(find.byKey(const Key('search-select-all')));
    await _settle(tester);
    expect(doc.selectedTopics.map((t) => t.text).toSet(), {
      '2 dicke Socken',
      'extra dicke Socken',
    });
    s.close();
    await _settle(tester);

    // Power-Auswahl über den Befehl.
    unawaitedRun(ws, tester, 'edit.powerSelect');
    await _settle(tester);
    expect(find.byKey(const Key('power-select')), findsOneWidget);
    await tester.tap(find.byKey(const Key('power-prio-1')));
    await _settle(tester);
    expect(find.byKey(const Key('power-count')), findsOneWidget);
    await tester.tap(find.byKey(const Key('power-select-matching')));
    await _settle(tester);
    expect(doc.selectedTopics.map((t) => t.text).toSet(), {
      'Reisepass',
      'Medikamente',
    });
  });

  testWidgets('Ein-/Ausblenden, Statistik, Fenster teilen, Mini-Ansicht', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final doc = tab.document;
    unawaitedRun(ws, tester, 'view.elements');
    await _settle(tester);
    await tester.tap(find.byKey(const Key('element-icons')));
    await _settle(tester);
    expect(doc.map.views.visibility.isHidden(MapElementClass.icons), isTrue);
    final pass = topicByText(ws, 'Reisepass');
    expect(tab.canvas.layout[pass.id]!.topic.icons, isEmpty);
    await tester.tap(find.byKey(const Key('elements-reset')));
    await _settle(tester);
    expect(doc.map.views.visibility.isCustomized, isFalse);
    await tester.tap(find.text('Schließen'));
    await _settle(tester);

    unawaitedRun(ws, tester, 'view.statistics');
    await _settle(tester);
    expect(find.byKey(const Key('map-statistics')), findsOneWidget);
    final topics = tester.widget<Text>(find.byKey(const Key('stat-topics')));
    expect(int.parse(topics.data!), greaterThan(60));
    await tester.tap(find.text('Schließen'));
    await _settle(tester);

    await _run(tester, ws, 'view.split.vertical');
    await _settle(tester);
    expect(SplitViewState.isSplit(tab), isTrue);
    expect(find.byType(MapCanvas), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('split-view-outline')));
    await _settle(tester);
    expect(find.byKey(const Key('outline-view')), findsOneWidget);
    await tester.tap(find.byKey(const Key('split-close')));
    await _settle(tester);
    expect(SplitViewState.isSplit(tab), isFalse);
    expect(find.byType(MapCanvas), findsOneWidget);

    await _run(tester, ws, 'view.miniView');
    await _settle(tester);
    expect(MiniViewState.of(tab).visible, isTrue);
    tab.canvas.viewport.setScale(2);
    await _settle(tester);
    final offset = tab.canvas.viewport.offset;
    final mini = find.byKey(const Key('mini-view-map'));
    await tester.tapAt(tester.getTopLeft(mini) + const Offset(20, 20));
    await _settle(tester);
    expect(tab.canvas.viewport.offset, isNot(offset));
  });

  testWidgets('Folien: anlegen, Ansicht, umbenennen, löschen', (tester) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final doc = tab.document;
    doc.select(topicByText(ws, 'Kleidung').id);
    await _run(tester, ws, 'slides.fromTopic');
    doc.select(topicByText(ws, 'Technik').id);
    await _run(tester, ws, 'slides.fromTopic');
    expect(doc.map.views.slides.map((s) => s.name), ['Kleidung', 'Technik']);
    await _run(tester, ws, 'view.mode.slides');
    await _settle(tester);
    expect(find.byKey(const Key('slides-view')), findsOneWidget);
    expect(find.text('Folie 2 - Technik'), findsOneWidget);
    await tester.tap(find.byKey(const Key('slide-card-0')));
    await _settle(tester);
    expect(find.text('Folie 1 - Kleidung'), findsOneWidget);
    final slideCanvas = SlidesViewState.of(tab).canvas;
    expect(slideCanvas.layout[topicByText(ws, 'Technik').id], isNull);
    expect(slideCanvas.layout[topicByText(ws, 'Pullover').id], isNotNull);
    await tester.tap(find.byKey(const Key('slide-delete')));
    await _settle(tester);
    expect(doc.map.views.slides.map((s) => s.name), ['Technik']);
    doc.undo();
    await _settle(tester);
    expect(doc.map.views.slides, hasLength(2));
  });

  testWidgets('Analyse: Vorlage, einsortieren, ziehen, Markierungen', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final doc = tab.document;
    doc.select(doc.map.root.id);
    await _run(tester, ws, 'view.mode.analysis');
    await _settle(tester);
    expect(find.byKey(const Key('analysis-view')), findsOneWidget);
    await tester.tap(find.byKey(const Key('analysis-empty-Zeitmanagement')));
    await _settle(tester);
    final view = doc.map.views.analyses.single;
    expect(view.placements, hasLength(7));
    final row = find.byKey(const Key('analysis-unsorted-Technik'));
    await tester.tap(
      find.descendant(of: row, matching: find.byIcon(Icons.east_rounded)),
    );
    await _settle(tester);
    final technik = topicByText(ws, 'Technik');
    expect(doc.map.views.analyses.single.placements[technik.id]!.placed, isTrue);
    // Kärtchen nach unten links ziehen → Bereich 3 (Priorität 4).
    await tester.drag(
      find.byKey(const Key('analysis-chip-Technik')),
      const Offset(-500, 400),
    );
    await _settle(tester);
    final p = doc.map.views.analyses.single.placements[technik.id]!;
    expect(p.x, lessThan(50));
    expect(p.y, lessThan(50));
    await tester.tap(find.byKey(const Key('analysis-apply')));
    await _settle(tester);
    expect(doc.findById(technik.id)!.task.priority, 4);
    expect(AnalysisState.of(tab).indexIn(doc.map), 0);
  });
}

/// Startet einen Befehl, ohne auf Dialoge zu warten.
void unawaitedRun(Workspace ws, WidgetTester tester, String id) {
  ws.commands[id]!.run(CommandContext(ws, _ctx(tester)));
}
