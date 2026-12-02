// Bedienung der Register „Markierungen" und „Aufgabe" sowie des
// Marker-Kontextmenüs an der Map-Fläche.

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/features/shell/sidebar_panels.dart';
import 'package:areole/layout/task_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Markierungen: Flagge setzen, ersetzen, Bedeutung ändern', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final t = topicByText(ws, 'Anorak');
    doc.select(t.id);
    ws.sidebarPanel = SidebarPanels.markers;
    await tester.pump();
    expect(find.byKey(const Key('markers-panel')), findsOneWidget);

    final green = find.byKey(const Key('icon-row-${StockIcons.flagGreen}'));
    await tester.ensureVisible(green);
    await tester.tap(green);
    await tester.pump();
    expect(t.icons, [StockIcons.flagGreen]);
    final red = find.byKey(const Key('icon-row-${StockIcons.flagRed}'));
    await tester.ensureVisible(red);
    await tester.tap(red);
    await tester.pump();
    expect(t.icons, [StockIcons.flagRed], reason: 'Flaggen schließen sich aus');

    // Bedeutung über das ⋯-Menü der Zeile ändern.
    await tester.tap(
      find.descendant(of: red, matching: find.byTooltip('Mehr')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bedeutung ändern…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('prompt-field')), 'Vergessen!');
    await tester.tap(find.byKey(const Key('prompt-ok')));
    await tester.pumpAndSettle();
    expect(doc.map.markerList!.iconName(StockIcons.flagRed), 'Vergessen!');
    expect(find.text('Vergessen!'), findsOneWidget);

    // Priorität als Kachel, nochmal = entfernen.
    await tester.scrollUntilVisible(
      find.byKey(const Key('prio-3')),
      -200,
      scrollable: find.descendant(
        of: find.byKey(const Key('markers-panel')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('prio-3')));
    await tester.pump();
    expect(t.task.priority, 3);
    await tester.tap(find.byKey(const Key('prio-3')));
    await tester.pump();
    expect(t.task.priority, isNull);
  });

  testWidgets('Strg+1 setzt Flagge rot, Strg+4 ersetzt sie (Gruppe)', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final t = topicByText(ws, 'Anorak');
    ws.current!.document.select(t.id);
    await tester.pump();
    await pressKeys(tester, LogicalKeyboardKey.digit1, ctrl: true);
    expect(t.icons, [StockIcons.flagRed]);
    await pressKeys(tester, LogicalKeyboardKey.digit4, ctrl: true);
    expect(t.icons, [StockIcons.flagGreen]);
    await pressKeys(tester, LogicalKeyboardKey.digit3, ctrl: true, shift: true);
    expect(t.task.priority, 3);
  });

  testWidgets('Rechtsklick aufs Symbol: Ersetzen durch / Entfernen', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final t = topicByText(ws, 'Laptop');
    expect(t.icons, [StockIcons.questionMark]);
    doc.mutate('Test', () => t.icons = [StockIcons.flagGreen]);
    doc.select(t.id);
    await tester.pump();
    final canvas = ws.current!.canvas;
    canvas.centerOnTopic(t.id);
    await tester.pump();
    final box = canvas.layout[t.id]!;
    final (_, rect) = box.content.iconRects.single;
    final pos =
        tester.getTopLeft(find.byType(MapCanvas)) +
        canvas.viewport.toScreen(box.abs(rect).center);
    final g = await tester.startGesture(
      pos,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('Weitere Symbole…'), findsOneWidget);
    await tester.tap(find.text('Ersetzen durch Vielleicht'));
    await tester.pumpAndSettle();
    expect(t.icons, [StockIcons.flagYellow]);
  });

  testWidgets('Aufgabe: Fällig per deutschem Datumswähler, überfällig', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final t = topicByText(ws, 'Anorak');
    doc.select(t.id);
    ws.sidebarPanel = SidebarPanels.task;
    await tester.pump();
    await tester.tap(find.byKey(const Key('date-Fällig')));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    const months = [
      'Januar',
      'Februar',
      'März',
      'April',
      'Mai',
      'Juni',
      'Juli',
      'August',
      'September',
      'Oktober',
      'November',
      'Dezember',
    ];
    expect(find.text('${months[now.month - 1]} ${now.year}'), findsOneWidget);
    expect(find.text('Mo'), findsOneWidget);
    await tester.tap(find.byKey(const Key('picker-prev')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-3')));
    await tester.pumpAndSettle();
    expect(t.task.dueDate, DateTime(now.year, now.month - 1, 3));
    expect(find.byKey(const Key('overdue-banner')), findsOneWidget);
    // Karte am Zweig mit überfälligem Termin.
    final box = ws.current!.canvas.layout[t.id]!;
    expect(box.content.taskCardRect, isNotNull);
    expect(taskCardLines(t.task, now).first.overdue, isTrue);

    // Aufwand in Stunden eintippen.
    await tester.enterText(find.byKey(const Key('minutes-Aufwand')), '2,5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(t.task.effortMinutes, 150);

    // Meilenstein umschalten.
    await tester.tap(find.byKey(const Key('milestone-switch')));
    await tester.pump();
    expect(t.task.milestone, isTrue);
  });
}
