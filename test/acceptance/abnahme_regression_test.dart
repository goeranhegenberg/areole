// Regressionstests zu den Befunden der Abnahme 2026-11-02
// (docs/abnahme_2026-11-02.md). Bedien-Durchläufe stehen in
// user_flow_test.dart, die Packlisten-Prüfung in packlisten_shell_test.dart.

import 'dart:async';
import 'dart:io';

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/canvas/quick_add.dart';
import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/filter/filter_controller.dart';
import 'package:areole/features/markers/marker_menu.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/tasks/task_actions.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/stock_icons.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/rich_text.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/model/task_schedule.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';
import '../support/app_harness.dart';
import '../support/layout_checks.dart';
import '../support/test_fonts.dart';

/// Zweige, die unter einer schwebenden Leiste liegen.
List<String> topicsUnderBars(OpenMap tab) => [
  for (final o in tab.canvas.obstacles)
    for (final b in tab.canvas.layout.paintOrder)
      if (tab.canvas.viewport.toScreenRect(b.rect).overlaps(o)) b.topic.text,
];

/// Wählt einen Eintrag eines offenen Popup-Menüs (wie ein Klick: Wert
/// ausführen, Menü schließen).
void chooseMenuItem(WidgetTester tester, String label) {
  final item = tester.widget<PopupMenuItem<VoidCallback>>(
    find.ancestor(
      of: find.text(label),
      matching: find.byType(PopupMenuItem<VoidCallback>),
    ),
  );
  Navigator.of(tester.element(find.text(label))).pop();
  item.value!();
}

Future<void> runCommand(WidgetTester tester, Workspace ws, String id) async {
  final context = tester.element(find.byType(MapCanvas).first);
  await ws.commands[id]!.run(CommandContext(ws, context));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadAppFonts);

  group('Einpassen hält schwebende Leisten frei', () {
    for (final size in const [Size(1440, 900), Size(390, 844)]) {
      testWidgets('Abhak-Modus-Kopfzeile verdeckt nichts (${size.width})', (
        tester,
      ) async {
        final ws = await pumpAreole(tester, size: size);
        final tab = ws.current!;
        await tester.pump(const Duration(milliseconds: 300));
        await runCommand(tester, ws, 'packing.toggle');
        // Auf dem Handy startet die Checkliste – zurück zur Map.
        if (size.width < 600) {
          await runCommand(tester, ws, 'packing.list');
          // Am Handy startet die Map lesbar (nicht ganz eingepasst) – hier
          // geht es ums Einpassen.
          await runCommand(tester, ws, 'view.fit');
        }
        expect(tab.canvas.obstacles, isNotEmpty);
        expect(topicsUnderBars(tab), isEmpty);
      });
    }

    testWidgets('Zweig allein einblenden (F4) und Einpassen: Brotkrumen frei', (
      tester,
    ) async {
      final ws = await pumpAreole(tester);
      final tab = ws.current!;
      final doc = tab.document;
      doc.select(doc.map.root.children.first.id);
      await tester.pump(const Duration(milliseconds: 300));
      await pressKeys(tester, LogicalKeyboardKey.f4);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tab.canvas.obstacles, isNotEmpty);
      expect(topicsUnderBars(tab), isEmpty);
      // Strg+F5 = Map anpassen, ebenfalls frei von Leisten.
      tab.canvas.viewport.panBy(const Offset(0, -300));
      await pressKeys(tester, LogicalKeyboardKey.f5, ctrl: true);
      await tester.pump(const Duration(milliseconds: 100));
      expect(topicsUnderBars(tab), isEmpty);
    });
  });

  testWidgets('Suchleiste schließen gibt den Fokus an die Map zurück', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    // Fokus im Notiz-Editor, Suche öffnen, dann verschwindet der Editor
    // (anderes Register) – Schließen der Suche muss auf die Map zurück.
    doc.select(topicByText(ws, 'Buch').id);
    ws.sidebarPanel = 'notes';
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('note-editor-field')));
    await tester.pump(const Duration(milliseconds: 100));
    await pressKeys(tester, LogicalKeyboardKey.keyF, ctrl: true);
    await tester.pump(const Duration(milliseconds: 100));
    ws.sidebarPanel = 'link';
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('search-close')));
    await tester.pump(const Duration(milliseconds: 300));
    // Kürzel der Map wirken wieder (Entf löscht den gewählten Zweig).
    final n = doc.topicCount;
    await pressKeys(tester, LogicalKeyboardKey.delete);
    expect(doc.topicCount, n - 1);
  });

  testWidgets(
    'Dateischrift: gemessen und gezeichnet in derselben Systemschrift',
    (tester) async {
      Topic t(String text, {String? family}) =>
          Topic(id: newMmapId(), text: text)..font = FontSpec(family: family);
      final segoe = t('Isomatte Isomatte Isomatte', family: 'Segoe UI');
      final inter = t('Isomatte Isomatte Isomatte');
      final ranged = t('Isomatte fett')
        ..fontRanges = [
          FontRange(from: 0, to: 7, font: FontSpec(family: 'Segoe UI')),
        ];
      final map = MindMap(
        root: Topic(
          id: newMmapId(),
          text: 'R',
          children: [segoe, inter, ranged],
        ),
      );
      final layout = LayoutEngine(measurer: PainterTextMeasurer()).layout(map);
      final cs = layout[segoe.id]!.content;
      final ci = layout[inter.id]!.content;
      expect(cs.textStyle.family, 'Segoe UI');
      expect(ci.textStyle.family, isNull);
      // Gezeichnet wird mit demselben TextStyle wie gemessen.
      final style = cs.textStyle.toTextStyle(const Color(0xFF000000));
      expect(style.fontFamily, 'Segoe UI');
      expect(style.fontFamilyFallback, contains('Inter'));
      final tp = TextPainter(
        text: TextSpan(text: segoe.text, style: style),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: cs.maxTextWidth);
      expect(tp.width, closeTo(cs.textRect.width, 1.0));
      // Andere Schrift = andere Breite (vorher wurde alles in Inter gemessen).
      expect((cs.textRect.width - ci.textRect.width).abs(), greaterThan(1));
      // Zeichenformat pro Wort: Familie aus der Datei, Fallback Inter.
      final r = resolveFontRanges(ranged.text, ranged.fontRanges).first;
      final rs = rangeTextStyle(
        const TextStyle(fontFamily: 'Inter'),
        layout[ranged.id]!.content.textStyle,
        r.font,
      );
      expect(rs.fontFamily, 'Segoe UI');
    },
    skip: !Platform.isWindows,
  );

  testWidgets(
    '„+"-Knöpfe verdecken weder Text noch Symbole (alle Packlisten)',
    (tester) async {
      final engine = LayoutEngine(measurer: PainterTextMeasurer());
      final problems = <String>[];
      for (final file in packlistFixtures()) {
        final name = file.uri.pathSegments.last;
        final layout = engine.layout(MmapReader.read(file.readAsBytesSync()));
        for (final b in layout.paintOrder) {
          final c = b.content;
          final parts = <Rect>[
            c.textRect,
            ?c.progressRect,
            ?c.priorityRect,
            for (final (_, r) in c.iconRects) r,
            for (final (_, r) in c.indicatorRects) r,
            for (final (_, r) in c.tagRects) r,
            ?c.imageRect,
            ?c.taskCardRect,
            ?c.propertyCardRect,
          ].map(b.abs);
          for (final h in quickAddHandles(b)) {
            final circle = Rect.fromCircle(
              center: h.center,
              radius: QuickAddHandle.radius,
            );
            if (parts.any((p) => p.overlaps(circle)) ||
                (b.hasToggle && b.toggleRect.overlaps(circle))) {
              problems.add('$name: „${b.topic.text}" ${h.kind.name}');
            }
          }
        }
      }
      expect(problems, isEmpty, reason: problems.take(20).join(' | '));
    },
    skip: packlistenSkip != null,
  );

  testWidgets(
    'Marker-Kontextmenü: Schnellfilter „Zweige mit dieser Markierung"',
    (tester) async {
      final ws = await pumpAreole(tester);
      final tab = ws.current!;
      final t = topicByText(ws, 'Laptop');
      final box = tab.canvas.layout[t.id]!;
      final context = tester.element(find.byType(MapCanvas));
      unawaited(
        showMarkerMenu(
          context,
          tab.canvas,
          const Offset(400, 300),
          box,
          MarkerKind.icon,
          StockIcons.questionMark,
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('Zweige mit dieser Markierung ausblenden'),
        findsOneWidget,
      );
      chooseMenuItem(tester, 'Zweige mit dieser Markierung anzeigen');
      await tester.pump(const Duration(milliseconds: 400));
      final filter = FilterController.of(tab);
      expect(filter.isFiltered, isTrue);
      expect(tab.canvas.layout[t.id], isNotNull);
      expect(tab.canvas.layout[topicByText(ws, 'Smartphone').id], isNull);
      // Erneut öffnen: „Filter entfernen" ist da und hebt ihn auf.
      unawaited(
        showMarkerMenu(
          context,
          tab.canvas,
          const Offset(400, 300),
          tab.canvas.layout[t.id]!,
          MarkerKind.icon,
          StockIcons.questionMark,
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      chooseMenuItem(tester, 'Filter entfernen');
      await tester.pump(const Duration(milliseconds: 400));
      expect(filter.isFiltered, isFalse);
    },
  );

  test('Symbol „Unbekannt" übersteht das Speichern (gültiger XSD-Wert)', () {
    final map = MmapTemplate.newMap(rootText: 'Symbole', userName: 't');
    map.root.children = [
      Topic(id: newMmapId(), text: 'A')
        ..icons = ['${kUrn}Unknown', '${kUrn}FlagRed'],
    ];
    final back = MmapReader.read(MmapWriter.write(map));
    expect(back.root.children.single.icons, [
      '${kUrn}Unknown',
      '${kUrn}FlagRed',
    ]);
    // Jedes Symbol der Bibliothek ist für den Writer gültig.
    for (final info in StockIcons.catalog) {
      expect(isMmapStockIcon(info.urn), isTrue, reason: info.urn);
    }
  });

  testWidgets(
    'Alle Packlisten aufgeklappt und in jeder Anordnung ohne Überlappung',
    (tester) async {
      final engine = LayoutEngine(measurer: PainterTextMeasurer());
      final problems = <String>[];
      for (final file in packlistFixtures()) {
        final name = file.uri.pathSegments.last;
        for (final layout in [
          TopicLayout.map,
          TopicLayout.right,
          TopicLayout.treeRight,
          TopicLayout.orgChartDown,
          TopicLayout.timeline,
        ]) {
          final map = MmapReader.read(file.readAsBytesSync());
          for (final t in map.allTopics) {
            t.collapsed = false;
            t.hidden = false;
          }
          map.root.layout = layout;
          problems.addAll(
            layoutCollisions(engine.layout(map), label: '$name/${layout.name}'),
          );
        }
      }
      expect(problems, isEmpty, reason: problems.take(30).join(' | '));
    },
    skip: packlistenSkip != null,
  );

  group('Termine wie die Referenz (Fällig = Start + Dauer)', () {
    test('Werktage und Dauer passend zu Start/Fällig', () {
      // Mo 2.11. – Fr 20.11.2026 = 15 Werktage.
      final t = TaskInfo(
        startDate: DateTime(2026, 11, 2),
        dueDate: DateTime(2026, 11, 20),
      );
      expect(consistentDurationMinutes(t), 15 * minutesPerWorkday);
      // Passende Teil-Tage bleiben, unpassende Dauer wird ersetzt.
      t.dueDate = DateTime(2026, 11, 2);
      t.durationMinutes = 240;
      expect(consistentDurationMinutes(t), 240);
      t.dueDate = DateTime(2026, 11, 6);
      expect(consistentDurationMinutes(t), 5 * minutesPerWorkday);
      // Meilenstein: keine Dauer erzwingen.
      t.milestone = true;
      expect(consistentDurationMinutes(t), 240);
      expect(addWorkdays(DateTime(2026, 11, 6), 1), DateTime(2026, 11, 9));
    });

    test('Writer schreibt zu Start/Fällig die passende Dauer', () {
      final map = MmapTemplate.newMap(rootText: 'Termine', userName: 't');
      map.root.children = [
        Topic(id: newMmapId(), text: 'A')
          ..task = TaskInfo(
            startDate: DateTime(2026, 11, 2),
            dueDate: DateTime(2026, 11, 20),
            durationMinutes: 480,
          ),
      ];
      final back = MmapReader.read(MmapWriter.write(map));
      final a = back.root.children.single.task;
      expect(a.dueDate, DateTime(2026, 11, 20));
      expect(a.durationMinutes, 15 * minutesPerWorkday);
    });

    test('Dauer setzen rückt Fällig mit, Fällig setzen passt die Dauer an', () {
      final t = Topic(id: newMmapId(), text: 'Packen')
        ..task = TaskInfo(startDate: DateTime(2026, 11, 2));
      final doc = MapDocument(
        map: MindMap(
          root: Topic(id: newMmapId(), text: 'R', children: [t]),
        ),
      )..select(t.id);
      setDuration(doc, 3 * minutesPerWorkday);
      expect(t.task.dueDate, DateTime(2026, 11, 4));
      setDueDate(doc, DateTime(2026, 11, 13));
      expect(t.task.durationMinutes, 10 * minutesPerWorkday);
    });
  });
}
