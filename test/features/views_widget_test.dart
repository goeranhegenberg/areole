// Bedienung des Bereichs „Ansichten" in der echten Shell: Gliederung
// (Kürzel, Inline-Bearbeiten, Ein-/Ausklappen, Ziehen), Filterleiste,
// Suchleiste, Zweig allein einblenden (F4), Präsentation.

import 'package:areole/features/filter/filter_controller.dart';
import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/features/outline/outline_view.dart';
import 'package:areole/features/present/presentation_view.dart';
import 'package:areole/features/search/search_controller.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/views/map_view_state.dart';
import 'package:areole/features/views/register_views.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

Finder inOutline(String text) => find.descendant(
  of: find.byKey(const Key('outline-view')),
  matching: find.text(text),
);

OutlineViewState outlineState(WidgetTester tester) =>
    tester.state<OutlineViewState>(find.byType(OutlineView));

void main() {
  setUpAll(() async {
    await loadAppFonts();
    // Deterministisch ohne System-Rechtschreibung (eigener Test).
    AreoleSpelling.enabled.value = false;
  });

  testWidgets('Gliederung: umschalten, Zeilen, Pfeile, Einfg, Tippen, Undo', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    await pressKeys(tester, LogicalKeyboardKey.keyO, ctrl: true, shift: true);
    await tester.pump(const Duration(milliseconds: 50));
    expect(ws.views.activeId(ws.current!), kOutlineViewId);
    expect(find.byKey(const Key('outline-view')), findsOneWidget);
    final rows = outlineState(tester).rows;
    expect(rows.first.id, doc.map.root.id);
    expect(rows.length, greaterThan(20));
    expect(find.text('Kleidung'), findsOneWidget);

    // Klick wählt, Pfeil runter = nächste Zeile.
    await tester.tap(inOutline('Kleidung'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(doc.primary!.text, 'Kleidung');
    await pressKeys(tester, LogicalKeyboardKey.arrowDown);
    final next = rows[rows.indexWhere((r) => r.topic.text == 'Kleidung') + 1];
    expect(doc.primaryId, next.id);
    // ← klappt einen offenen Zweig erst ein, dann geht es zum Eltern.
    await pressKeys(tester, LogicalKeyboardKey.arrowLeft);
    expect(doc.primary!.collapsed, isTrue);
    await pressKeys(tester, LogicalKeyboardKey.arrowLeft);
    expect(doc.primary!.text, 'Kleidung');

    // ← klappt ein, → wieder auf (wie die Referenz).
    await pressKeys(tester, LogicalKeyboardKey.arrowLeft);
    expect(doc.primary!.collapsed, isTrue);
    final fewer = outlineState(tester).rows.length;
    expect(fewer, lessThan(rows.length));
    await pressKeys(tester, LogicalKeyboardKey.arrowRight);
    expect(doc.primary!.collapsed, isFalse);

    // Einfg = Unterzweig, Tippen, Enter übernimmt.
    final count = doc.topicCount;
    await pressKeys(tester, LogicalKeyboardKey.insert);
    await tester.pump();
    expect(doc.topicCount, count + 1);
    expect(find.byKey(const Key('outline-editor')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('outline-editor')), 'Mütze');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(doc.primary!.text, 'Mütze');
    expect(
      find.descendant(
        of: find.byKey(const Key('outline-view')),
        matching: find.text('Mütze'),
      ),
      findsOneWidget,
    );

    // Tippen auf einer Zeile ersetzt den Text (Kürzel wie Map).
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH, character: 'H');
    await tester.pump();
    expect(find.byKey(const Key('outline-editor')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(doc.primary!.text, 'Mütze');

    // Strg+Z nimmt das Einfügen zurück.
    await pressKeys(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await pressKeys(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    expect(doc.topicCount, count);

    // Fortschritt per Klick weiterschalten.
    final lampe = topicByText(ws, 'Stirnlampe');
    // Auswahl von außen (z. B. Suche) scrollt die Gliederung mit.
    doc.select(lampe.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(Key('outline-progress-${lampe.id}')));
    await tester.pump();
    expect(lampe.task.percentage, 25);

    // Doppelklick bearbeitet.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(inOutline('Stirnlampe'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(inOutline('Stirnlampe'));
    await tester.pump();
    expect(doc.editingId, lampe.id);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    // Zurück zur Map über den Statusleisten-Umschalter.
    await tester.tap(find.byKey(const Key('view-switch-map')));
    await tester.pump();
    expect(find.byKey(const Key('outline-view')), findsNothing);
    await settle(tester);
  });

  testWidgets('Gliederung: Ziehen auf rechte Hälfte = Unterzweig', (
    tester,
  ) async {
    // Desktop-Verhalten (sofort ziehen); Handy zieht nach langem Drücken.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    ws.views.activate(ws.current!, kOutlineViewId);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final laptop = topicByText(ws, 'Anorak');
    final target = topicByText(ws, '2 T-Shirts');
    final from = tester.getCenter(find.text('Anorak'));
    final rowRect = tester.getRect(
      find.byKey(ValueKey('outline-row-${target.id}')),
    );
    // Rechts in der Zweig-Spalte, aber vor den übrigen Spalten.
    final to = Offset(rowRect.left + rowRect.width * 0.38, rowRect.center.dy);
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveBy(const Offset(0, 12));
    await tester.pump();
    await g.moveTo(to);
    await tester.pump();
    await g.moveTo(to + const Offset(1, 0));
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(doc.parentOf(laptop), same(target));
    await settle(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Filterleiste: Sofortfilter, Modus, Filter aufheben', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final doc = tab.document;
    final f = FilterController.of(tab);
    f.quick((x) => x.priorities.add(1), mode: FilterMode.show);
    await tester.pump();
    expect(find.byKey(const Key('filter-bar')), findsOneWidget);
    expect(find.text('Priorität 1'), findsOneWidget);
    expect(find.byKey(const Key('status-filter')), findsOneWidget);
    final hiddenShow = f.hiddenCount;
    expect(hiddenShow, greaterThan(10));
    // Gefilterte Zweige sind nicht im Layout.
    expect(tab.canvas.layout[topicByText(ws, 'Skihose').id], isNull);

    await tester.tap(find.byKey(const Key('filter-mode-fade')));
    await tester.pump();
    expect(f.hiddenCount, 0);
    expect(f.fadedCount, greaterThan(10));
    expect(tab.canvas.layout[topicByText(ws, 'Skihose').id], isNotNull);
    expect(
      MapViewState.of(tab).opacityOf(topicByText(ws, 'Skihose').id),
      lessThan(0.5),
    );

    await tester.tap(find.byKey(const Key('filter-clear')));
    await tester.pump();
    expect(find.byKey(const Key('filter-bar')), findsNothing);
    expect(f.isFiltered, isFalse);

    // Filter-Register: Häkchen „Erledigt" + Ausblenden.
    await pressKeys(tester, LogicalKeyboardKey.keyL, ctrl: true, shift: true);
    await tester.pump();
    expect(find.byKey(const Key('filter-panel')), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter-panel-mode-2')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('filter-progress-100')));
    await tester.pump();
    expect(topicByText(ws, 'Reisepass').hidden, isTrue);
    expect(topicByText(ws, 'Stirnlampe').hidden, isFalse);
    // Alt+Strg+Umschalt+A = Filter entfernen.
    await tester.tapAt(const Offset(500, 500));
    await tester.pump(const Duration(milliseconds: 400));
    await pressKeys(
      tester,
      LogicalKeyboardKey.keyA,
      ctrl: true,
      alt: true,
      shift: true,
    );
    expect(f.isFiltered, isFalse);
    expect(doc.canUndo, isTrue);
    await settle(tester);
  });

  testWidgets('Suchleiste: Strg+F, Tippen, Enter, Strg+H Alle ersetzen', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final doc = tab.document;
    await tester.tapAt(topicCenter(tester, ws, 'Kleidung'));
    await tester.pump(const Duration(milliseconds: 400));
    await pressKeys(tester, LogicalKeyboardKey.keyF, ctrl: true);
    await tester.pump();
    expect(find.byKey(const Key('search-bar')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('search-field')), 'socken');
    await tester.pump();
    final s = MapSearchController.of(tab);
    expect(s.hitTopics, isNotEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(doc.primary!.text.toLowerCase(), contains('socken'));
    expect(MapViewState.of(tab).searchCurrent, doc.primaryId);

    await pressKeys(tester, LogicalKeyboardKey.keyH, ctrl: true);
    await tester.pump();
    expect(find.byKey(const Key('replace-field')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('replace-field')), 'Strümpfe');
    await tester.tap(find.byKey(const Key('replace-all')));
    await tester.pump();
    expect(s.hitTopics, isEmpty);
    expect(
      doc.map.allTopics.where((t) => t.text.contains('Strümpfe')),
      isNotEmpty,
    );
    await tester.tap(find.byKey(const Key('search-close')));
    await tester.pump();
    expect(find.byKey(const Key('search-bar')), findsNothing);
    await tester.pump(const Duration(seconds: 5)); // Snackbar
  });

  testWidgets('F4: Zweig allein einblenden, Brotkrumen, zurück', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    await tester.tapAt(topicCenter(tester, ws, 'Kleidung'));
    await tester.pump(const Duration(milliseconds: 400));
    final kleidung = topicByText(ws, 'Kleidung');
    await pressKeys(tester, LogicalKeyboardKey.f4);
    await tester.pump();
    final view = MapViewState.of(tab);
    expect(view.drillRootId, kleidung.id);
    expect(tab.canvas.layout[kleidung.id]!.level, 0, reason: 'als Hauptthema');
    expect(tab.canvas.layout[tab.document.map.root.id], isNull);
    expect(find.byKey(const Key('drill-breadcrumb')), findsOneWidget);

    // Tiefer: einen Unterzweig allein, dann „Eine Ebene höher".
    final oben = topicByText(ws, 'oben');
    tab.document.select(oben.id);
    await pressKeys(tester, LogicalKeyboardKey.f4);
    expect(view.drillRootId, oben.id);
    await tester.tap(find.byKey(const Key('drill-up')));
    await tester.pump();
    expect(view.drillRootId, kleidung.id);

    // F4 auf dem allein gezeigten Zweig = andere einblenden.
    tab.document.select(kleidung.id);
    await pressKeys(tester, LogicalKeyboardKey.f4);
    await tester.pump();
    expect(view.isDrilled, isFalse);
    expect(find.byKey(const Key('drill-breadcrumb')), findsNothing);
    await settle(tester);
  });

  testWidgets('Präsentation: Folien, Pfeiltasten, Esc, Auswahl danach', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    await pressKeys(tester, LogicalKeyboardKey.f9, shift: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final page = tester.state<PresentationPageState>(
      find.byType(PresentationPage),
    );
    expect(page.slides.first.overview, isTrue);
    expect(page.slides.length, greaterThan(4));
    expect(find.text('1 / ${page.slides.length}'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));
    expect(page.index, 1);
    final slide = page.slides[1];
    expect(find.text('2 / ${page.slides.length}'), findsOneWidget);
    expect(find.text(slide.title), findsWidgets);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(page.index, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PresentationPage), findsNothing);
    expect(tab.document.primaryId, slide.topicId);
    await settle(tester);
  });
}
