// Brainstorming-Modus: Ideen per Enter in die Ideen-Wolke (freie
// Anmerkungen mit Glühbirne), Gruppen, Timer, Einsortieren per Ziehen auf
// einen Zweig, Gruppen als Hauptzweige, Undo und .mmap-Runde.

import 'package:areole/features/brainstorm/brainstorm_mode.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Ideen tippen, gruppieren, auf Zweig ziehen, Undo, .mmap', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final tab = ws.current!;
    final doc = tab.document;
    final ctx = CommandContext(ws, tester.element(find.byType(Scaffold).first));
    await ws.commands['brainstorm.toggle']!.run(ctx);
    await tester.pump();
    final mode = BrainstormMode.of(tab);
    expect(mode.active, isTrue);
    expect(find.byKey(const Key('brainstorm-bar')), findsOneWidget);
    // Hauptthema hat schon Text → gleich „Ideen sammeln".
    expect(mode.step, BrainstormStep.ideas);

    Future<void> type(String s) async {
      await tester.enterText(find.byKey(const Key('brainstorm-input')), s);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }

    final floatingBefore = doc.map.floatingTopics.length;
    await type('Thermoskanne');
    await type('Spikes für die Schuhe');
    expect(doc.map.floatingTopics.length, floatingBefore + 2);
    final idea = doc.map.floatingTopics.last;
    expect(idea.text, 'Spikes für die Schuhe');
    expect(idea.icons, [ideaIcon]);
    // Wolke unter der Map, nebeneinander.
    final first = doc.map.floatingTopics[floatingBefore];
    expect(first.offsetY, greaterThan(0));
    expect(idea.offsetX, isNot(first.offsetX));
    // Leiste zeigt beide Ideen als ziehbare Kärtchen.
    expect(find.byKey(ValueKey('idea-${idea.id}')), findsOneWidget);

    // Gruppe: neue Ideen landen darin.
    final g = mode.addGroup('Draußen');
    await type('Schneeschuhe');
    expect(g.children.single.text, 'Schneeschuhe');
    expect(mode.cloudIdeas.length, 3);

    // Idee auf „Hygiene" ziehen → wird Unterzweig (wie die Referenz).
    tab.canvas.centerOnTopic(topicByText(ws, 'Hygiene').id);
    await tester.pump();
    final target = topicCenter(tester, ws, 'Hygiene');
    final chip = find.byKey(ValueKey('idea-${idea.id}'));
    final gesture = await tester.startGesture(tester.getCenter(chip));
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.moveTo(target + const Offset(1, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    final hygiene = topicByText(ws, 'Hygiene');
    expect(hygiene.children.map((c) => c.text), contains('Spikes für die Schuhe'));
    expect(doc.map.floatingTopics.any((f) => f.id == idea.id), isFalse);
    expect(tab.canvas.dragging, isEmpty);

    // Undo nimmt das Einsortieren zurück.
    doc.undo();
    expect(doc.map.floatingTopics.any((f) => f.id == idea.id), isTrue);

    // .mmap-Runde: Ideen bleiben freie Anmerkungen mit Glühbirne.
    final back = MmapReader.read(MmapWriter.write(doc.map));
    final readIdea = back.floatingTopics.firstWhere((f) => f.id == idea.id);
    expect(readIdea.icons, ['${kUrn}Lightbulb']);
    expect(
      readIdea.offsetY,
      closeTo(doc.findById(idea.id)!.offsetY!, 0.01),
    );
    expect(
      back.floatingTopics.firstWhere((f) => f.id == g.id).children.single.text,
      'Schneeschuhe',
    );

    // Schritt 3: Gruppen werden Hauptzweige.
    expect(mode.groupsToMainTopics(), 1);
    expect(doc.map.root.children.last.text, 'Draußen');
    expect(doc.map.root.children.last.offsetY, isNull);

    // Beenden blendet die Leiste aus.
    mode.stop();
    await tester.pump();
    expect(find.byKey(const Key('brainstorm-bar')), findsNothing);
  });

  testWidgets('Herausforderung und Timer', (tester) async {
    final ws = await pumpAreole(tester, openSample: false);
    ws.newMap();
    await tester.pump();
    final tab = ws.current!;
    final mode = BrainstormMode.of(tab)..start();
    await tester.pump();
    expect(mode.step, BrainstormStep.challenge);
    await tester.enterText(
      find.byKey(const Key('brainstorm-input')),
      'Was brauche ich für Island?',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(tab.document.map.root.text, 'Was brauche ich für Island?');
    expect(mode.step, BrainstormStep.ideas);

    mode.startTimer(const Duration(seconds: 2));
    await tester.pump();
    expect(find.byKey(const Key('brainstorm-timer')), findsOneWidget);
    expect(find.text('00:02'), findsOneWidget);
    mode.tick();
    mode.tick();
    await tester.pump();
    expect(mode.timerRunning, isFalse);
    // Zeit um → Einsortieren.
    expect(mode.step, BrainstormStep.sort);
    expect(find.byKey(const Key('brainstorm-groups-to-main')), findsOneWidget);
    mode.stop();
    await tester.pump();
  });
}
