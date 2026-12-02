// Logik der Markierungen und Aufgaben: Gruppen-Regeln, Markierungsliste,
// Rollup, Aufgabeninfo – jeweils mit .mmap-Runde auf echten Fixtures.

import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/markers/marker_actions.dart';
import 'package:areole/features/planning/resource_actions.dart';
import 'package:areole/features/tasks/task_actions.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/task_card.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/model/task_rollup.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';

const _fixture = '2025_Winter_Schweden.mmap';

MapDocument _doc() {
  final m = MmapReader.read(fixtureBytes(_fixture));
  return MapDocument(map: m, title: 'Test');
}

Topic _find(MapDocument d, String text) =>
    d.map.allTopics.firstWhere((t) => t.text == text);

MindMap _roundTrip(MindMap m) => MmapReader.read(MmapWriter.write(m));

void main() {
  group('Symbole und Gruppen', () {
    test('Flaggen schließen sich aus, Einzelsymbole nicht', () {
      final d = _doc();
      final t = _find(d, 'Anorak');
      d.select(t.id);
      toggleIconExclusive(d, StockIcons.flagGreen);
      toggleIconExclusive(d, StockIcons.thumbsUp);
      toggleIconExclusive(d, StockIcons.flagRed);
      expect(t.icons, [StockIcons.flagRed, StockIcons.thumbsUp]);
      // Noch einmal: alle haben es → entfernen.
      toggleIconExclusive(d, StockIcons.flagRed);
      expect(t.icons, [StockIcons.thumbsUp]);
      // Undo in einem Schritt je Aktion.
      d.undo();
      expect(_find(d, 'Anorak').icons, [
        StockIcons.flagRed,
        StockIcons.thumbsUp,
      ]);
      final back = _roundTrip(d.map);
      expect(back.allTopics.firstWhere((x) => x.text == 'Anorak').icons, [
        StockIcons.flagRed,
        StockIcons.thumbsUp,
      ]);
    }, skip: packlistenSkip);

    test('Mehrfachauswahl: gemischter Zustand setzt erst bei allen', () {
      final d = _doc();
      final a = _find(d, 'Anorak'), b = _find(d, 'Jeans');
      a.icons.add(StockIcons.questionMark);
      d.setSelection([a.id, b.id]);
      expect(selectionHasIcon(d, StockIcons.questionMark), isFalse);
      expect(selectionHasIconPartly(d, StockIcons.questionMark), isTrue);
      toggleIconExclusive(d, StockIcons.questionMark);
      expect(a.icons, [StockIcons.questionMark]);
      expect(b.icons, [StockIcons.questionMark]);
    }, skip: packlistenSkip);

    test('eigene Gruppe: Klick am Zweig schaltet in der Liste weiter', () {
      final d = _doc();
      addGroup(d, 'Wer packt?');
      final gi = markerListOf(d).groups.length - 1;
      addIconToGroup(d, gi, StockIcons.resource1, 'Göran');
      addIconToGroup(d, gi, StockIcons.resource2, 'Robin');
      final t = _find(d, 'Anorak');
      d.select(t.id);
      toggleIconExclusive(d, StockIcons.resource1);
      expect(d.nextIconInGroup(StockIcons.resource1), StockIcons.resource2);
      d.cycleMarker(t.id, MarkerKind.icon, urn: StockIcons.resource1);
      expect(t.icons, [StockIcons.resource2]);
      // Exklusiv: Göran ersetzt Robin.
      toggleIconExclusive(d, StockIcons.resource1);
      expect(t.icons, [StockIcons.resource1]);
      final back = _roundTrip(d.map);
      final g = back.markerList!.groups.last;
      expect(g.name, 'Wer packt?');
      expect(g.markers.map((m) => m.name), ['Göran', 'Robin']);
    }, skip: packlistenSkip);

    test('Ersetzen und Entfernen am Zweig (Kontextmenü)', () {
      final d = _doc();
      final t = _find(d, 'Anorak')
        ..icons.addAll([StockIcons.flagGreen, StockIcons.thumbsUp]);
      replaceIcon(d, t.id, StockIcons.flagGreen, StockIcons.flagBlue);
      expect(t.icons, [StockIcons.flagBlue, StockIcons.thumbsUp]);
      removeIcon(d, t.id, StockIcons.thumbsUp);
      expect(t.icons, [StockIcons.flagBlue]);
    }, skip: packlistenSkip);

    test(
      'Map ohne Liste: Umbenennen legt die Liste an, Undo nimmt sie weg',
      () {
        final m = MindMap(
          root: Topic(
            id: 'r',
            text: 'Neu',
            children: [Topic(id: 'a')],
          ),
        );
        final d = MapDocument(map: m, title: 'Neu');
        expect(d.map.markerList, isNull);
        renameIconMarker(d, 0, 0, 'Eingepackt');
        expect(d.map.markerList!.groups.first.markers.first.name, 'Eingepackt');
        d.undo();
        expect(d.map.markerList, isNull);
      },
    );

    test('Farben, Ressourcen und Bedeutungen überstehen die .mmap-Runde', () {
      final d = _doc();
      final t = _find(d, 'Anorak');
      d.select(t.id);
      addColorMarker(d, fill: true, color: 0xffffe0b2, name: 'kaufen');
      toggleFillColor(d, 0xffffe0b2);
      assignResourceToSelection(d, 'Robin');
      renameProgressMarker(d, 100, 'Gepackt');
      renamePriorityMarker(d, 7, 'Irgendwann');
      renameHeading(d, MarkerHeading.progress, 'Packstatus');
      final back = _roundTrip(d.map);
      final l = back.markerList!;
      expect(l.fillColors.single.name, 'kaufen');
      expect(l.progressLabel(100), 'Gepackt');
      expect(l.priorityLabel(7), 'Irgendwann');
      expect(l.progressName, 'Packstatus');
      expect(l.resources.map((r) => r.name), contains('Robin'));
      final bt = back.allTopics.firstWhere((x) => x.text == 'Anorak');
      expect(bt.fillColor, 0xffffe0b2);
      expect(bt.task.resources, ['Robin']);
      renameResource(d, 'Robin', 'Robin K.');
      expect(t.task.resources, ['Robin K.']);
    }, skip: packlistenSkip);

    test('Bibliothek: 71 Icons, alle gezeichnet, Namen eindeutig', () {
      expect(StockIcons.catalog, hasLength(71));
      expect(StockIcons.catalog.map((i) => i.urn).toSet(), hasLength(71));
      for (final i in StockIcons.catalog) {
        expect(StockIcons.isKnown(i.urn), isTrue, reason: i.urn);
      }
    });
  });

  group('Fortschritt (Rollup)', () {
    test('Durchschnitt der Unterzweige, Zähler, Schreiben auf Wunsch', () {
      final a = Topic(id: 'a', text: 'a')..task.percentage = 100;
      final b = Topic(id: 'b', text: 'b')..task.percentage = 0;
      final c = Topic(id: 'c', text: 'c')..task.percentage = 50;
      final none = Topic(id: 'n', text: 'Notiz ohne Marker');
      final sub = Topic(id: 's', text: 's', children: [b, c]);
      final main = Topic(id: 'm', text: 'm', children: [a, sub, none]);
      final map = MindMap(
        root: Topic(id: 'r', children: [main]),
      );
      final r = TaskRollup.of(map);
      expect(r.computed('s'), 25);
      expect(r.computed('m'), 63); // (100 + 25) / 2
      expect(r.computed('a'), isNull);
      expect(r.doneCount('m'), 1);
      expect(r.totalCount('m'), 3);
      expect(r.isDone('a'), isTrue);
      expect(main.task.percentage, isNull, reason: 'nur Anzeige');
      expect(TaskRollup.writeComputed(map), 3);
      expect(main.task.percentage, 63);
      expect(sub.task.percentage, 25);
    });

    test('Fortschritt berechnen schreibt echte TaskPercentage (Packliste)', () {
      final d = _doc();
      final kleidung = _find(d, 'Kleidung');
      for (final t in kleidung.descendants.where((t) => t.children.isEmpty)) {
        t.task.percentage = 100;
      }
      final n = writeRollupToFile(d);
      expect(n, greaterThan(0));
      expect(kleidung.task.percentage, 100);
      final back = _roundTrip(d.map);
      expect(
        back.allTopics.firstWhere((t) => t.text == 'Kleidung').task.percentage,
        100,
      );
    }, skip: packlistenSkip);
  });

  group('Aufgabeninfo', () {
    test('Termine rücken mit, Dauer/Aufwand/Meilenstein, .mmap-Runde', () {
      final d = _doc();
      final t = _find(d, 'Anorak');
      d.select(t.id);
      setDueDate(d, DateTime(2026, 9, 11));
      setStartDate(d, DateTime(2026, 9, 14, 13, 30));
      expect(t.task.startDate, DateTime(2026, 9, 14));
      expect(t.task.dueDate, DateTime(2026, 9, 14), reason: 'rückt mit');
      setDueDate(d, DateTime(2026, 9, 18));
      setDuration(d, 2 * minutesPerWorkday);
      setEffort(d, 90);
      setMilestone(d, true);
      assignResourceToSelection(d, 'Göran');
      final back = _roundTrip(d.map);
      final b = back.allTopics.firstWhere((x) => x.text == 'Anorak').task;
      expect(b.startDate, DateTime(2026, 9, 14));
      expect(b.dueDate, DateTime(2026, 9, 14), reason: 'Meilenstein');
      expect(b.durationMinutes, 960);
      expect(b.effortMinutes, 90);
      expect(b.milestone, isTrue);
      expect(b.resources, ['Göran']);
      clearTaskInfo(d);
      expect(t.task.startDate, isNull);
      expect(t.task.resources, isEmpty);
      expect(t.task.percentage, 0, reason: 'Status bleibt');
    }, skip: packlistenSkip);

    test('Kartenzeilen deutsch, überfällig nur offen', () {
      final t = TaskInfo(
        startDate: DateTime(2026, 9, 7),
        dueDate: DateTime(2026, 9, 11),
        resources: ['Göran', 'Robin'],
        percentage: 0,
      );
      final today = DateTime(2026, 11, 2);
      final lines = taskCardLines(t, today);
      expect(lines.first.text, '07.09. – 11.09. : 5 Werktage');
      expect(lines.first.overdue, isTrue);
      expect(lines.last.text, 'R: Göran, Robin');
      t.percentage = 100;
      expect(taskCardLines(t, today).first.overdue, isFalse);
      expect(formatTaskMinutes(90), '1,5 Std.');
      expect(formatTaskMinutes(480), '1 Werktag');
      expect(formatTaskDate(DateTime(2027, 1, 3), year: 2026), '03.01.2027');
    });

    test('Layout: Karte unter dem Text, Rollup-Ring am Elternzweig', () {
      final leaf = Topic(id: 'l', text: 'Zelt')
        ..task.percentage = 0
        ..task.dueDate = DateTime(2026, 9, 11);
      final plain = Topic(id: 'p', text: 'Zelt');
      final parent = Topic(id: 'x', text: 'Schlafen', children: [leaf]);
      final map = MindMap(
        root: Topic(id: 'r', text: 'Reise', children: [parent, plain]),
      );
      final engine = LayoutEngine(measurer: PainterTextMeasurer());
      final layout = engine.layout(map);
      final withCard = layout['l']!.content;
      final without = layout['p']!.content;
      expect(withCard.taskCardRect, isNotNull);
      expect(withCard.size.height, greaterThan(without.size.height + 10));
      expect(
        withCard.taskCardRect!.top,
        greaterThanOrEqualTo(withCard.textRect.bottom),
      );
      expect(layout['x']!.content.progressRect, isNotNull);
      expect(layout['p']!.content.progressRect, isNull);
    });
  });
}
