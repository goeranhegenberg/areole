// Abhak-Modus „Packen": Logik, Bedienung auf Fläche und Liste (Desktop und
// Handy), Speichern als echte TaskPercentage im .mmap-Format.

import 'dart:async';
import 'dart:io';

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/packing/packing_mode.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/app_harness.dart';
import '../support/test_fonts.dart';

const _fixture = '2025_Winter_Schweden.mmap';

Future<({Workspace ws, MapDocument doc})> _pumpPacklist(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = ThemeMode.light;
  final doc = MapDocument(
    map: MmapReader.read(fixtureBytes(_fixture)),
    title: 'Packliste',
  );
  doc.select(doc.map.root.id);
  ws.openDocument(doc);
  await tester.pumpWidget(AreoleApp(workspace: ws));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 500));
  return (ws: ws, doc: doc);
}

Topic _find(MapDocument d, String text) =>
    d.map.allTopics.firstWhere((t) => t.text == text);

void main() {
  setUpAll(loadAppFonts);

  test('Logik: Eintrag, Zweig, Hauptthema, Zurücksetzen, nur Offenes', () {
    final m = MmapReader.read(fixtureBytes(_fixture));
    final d = MapDocument(map: m, title: 't');
    // Ohne Shell: Zustand direkt an einem Tab.
    final mode = PackingMode.of(OpenMap(d));
    final anorak = _find(d, 'Anorak');
    expect(mode.toggle(anorak.id), isNull);
    expect(anorak.task.percentage, 100);
    mode.toggle(anorak.id);
    expect(anorak.task.percentage, 0);

    final oben = _find(d, 'oben');
    final msg = mode.toggle(oben.id)!;
    expect(msg, contains('komplett abgehakt'));
    expect(oben.children.every((c) => c.task.percentage == 100), isTrue);
    expect(mode.rollup.isDone(oben.id), isTrue);
    // Nochmal: ganzer Zweig zurück.
    mode.toggle(oben.id);
    expect(oben.children.every((c) => c.task.percentage == 0), isTrue);

    // Hauptthema wird nicht abgehakt.
    expect(mode.toggle(m.root.id), contains('Hauptthema'));
    expect(m.root.task.percentage, anyOf(isNull, 0));

    mode.toggle(oben.id);
    final filtered = mode.openOnly(d.map);
    expect(
      filtered.allTopics.any((t) => t.id == oben.id),
      isFalse,
      reason: 'erledigter Zweig ausgeblendet',
    );
    expect(d.map.allTopics.any((t) => t.id == oben.id), isTrue);

    final (done, total, _) = mode.overall;
    expect(done, oben.children.length);
    expect(total, greaterThan(done));
    expect(mode.resetAll(), greaterThan(0));
    expect(mode.overall.$1, 0);
    // Ein Undo-Schritt für das Zurücksetzen.
    d.undo();
    expect(mode.overall.$1, oben.children.length);
  }, skip: packlistenSkip);

  testWidgets('Desktop: Umschalter, Tippen hakt ab statt auszuwählen', (
    tester,
  ) async {
    final r = await _pumpPacklist(tester);
    final ws = r.ws, doc = r.doc;
    await tester.tap(find.byKey(const Key('quick-packing.toggle')));
    await tester.pump();
    final mode = PackingMode.of(ws.current!);
    expect(mode.active, isTrue);
    expect(mode.listView, isFalse, reason: 'Desktop startet mit der Map');
    expect(doc.selection, isEmpty);
    expect(find.byKey(const Key('packing-header')), findsOneWidget);
    expect(find.text('0 von 49 gepackt'), findsOneWidget);

    final anorak = _find(doc, 'Anorak');
    ws.current!.canvas.centerOnTopic(anorak.id);
    await tester.pump();
    await tester.tapAt(topicCenter(tester, ws, 'Anorak'));
    await tester.pump();
    expect(anorak.task.percentage, 100);
    expect(doc.selection, isEmpty, reason: 'nicht auswählen');
    expect(doc.editingId, isNull);
    expect(find.text('1 von 49 gepackt'), findsOneWidget);

    // Großer Trefferrand: knapp neben dem Text trifft noch.
    final box = ws.current!.canvas.layout[anorak.id]!;
    final origin = tester.getTopLeft(find.byType(MapCanvas));
    final vp = ws.current!.canvas.viewport;
    final edge = vp.toScreen(box.rect.centerRight + const Offset(7, 0));
    await tester.tapAt(origin + edge);
    await tester.pump();
    expect(anorak.task.percentage, 0);

    // Ziehen verschiebt die Ansicht, hakt nicht ab.
    final before = vp.offset;
    await tester.dragFrom(
      topicCenter(tester, ws, 'Anorak'),
      const Offset(80, 40),
    );
    await tester.pump();
    expect(anorak.task.percentage, 0);
    expect(vp.offset, isNot(before));

    // „Nur Offenes": erledigtes verschwindet aus dem Layout.
    final oben = _find(doc, 'oben');
    mode.toggle(oben.id);
    await tester.tap(find.byKey(const Key('packing-only-open')));
    await tester.pump();
    expect(ws.current!.canvas.layout[oben.id], isNull);
    expect(doc.map.findById(oben.id), isNotNull);

    // „Fertig" beendet den Modus, Auswahl geht wieder.
    await tester.tap(find.byKey(const Key('packing-close')));
    await tester.pump();
    expect(mode.active, isFalse);
    expect(ws.current!.canvas.layout[oben.id], isNotNull);
    await tester.tapAt(topicCenter(tester, ws, 'Jeans'));
    await tester.pump();
    expect(doc.selection, [_find(doc, 'Jeans').id]);
  }, skip: packlistenSkip != null);

  testWidgets('Alle Haken zurücksetzen fragt nach', (tester) async {
    final r = await _pumpPacklist(tester);
    final ws = r.ws, doc = r.doc;
    final mode = PackingMode.of(ws.current!);
    await tester.tap(find.byKey(const Key('quick-packing.toggle')));
    await tester.pump();
    mode.toggle(_find(doc, 'oben').id);
    await tester.pump();
    final ctx = tester.element(find.byKey(const Key('packing-header')));
    // Befehl aus der Palette/dem Menü „Aufgaben".
    unawaited(ws.commands['packing.reset']!.run(CommandContext(ws, ctx)));
    await tester.pumpAndSettle();
    expect(find.text('Alle Haken zurücksetzen?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(mode.overall.$1, greaterThan(0));
    // Über das ⋯-Menü der Kopfzeile, diesmal bestätigen.
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('packing-header')),
        matching: find.byTooltip('Mehr'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alle Haken zurücksetzen…'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-ok')));
    await tester.pumpAndSettle();
    expect(mode.overall.$1, 0);
  }, skip: packlistenSkip != null);

  testWidgets('Handy 390 px: Liste, große Zeilen, Abschnitt abhaken', (
    tester,
  ) async {
    final r = await _pumpPacklist(tester, size: const Size(390, 844));
    final ws = r.ws, doc = r.doc;
    await tester.tap(find.byKey(const Key('mobile-packing')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final mode = PackingMode.of(ws.current!);
    expect(mode.listView, isTrue);
    expect(find.byKey(const Key('fab-subtopic')), findsNothing);
    final anorak = _find(doc, 'Anorak');
    final row = find.byKey(Key('packing-item-${anorak.id}'));
    await tester.ensureVisible(row);
    await tester.pump();
    // Zeilen mindestens 48 px hoch (Daumen).
    expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
    await tester.tap(row);
    await tester.pump();
    expect(anorak.task.percentage, 100);
    // Ganzen Hauptzweig über den Ring im Abschnittskopf abhaken.
    final technik = _find(doc, 'Technik');
    final ring = find.byKey(Key('packing-section-ring-${technik.id}'));
    await tester.ensureVisible(ring);
    await tester.pump();
    await tester.tap(ring);
    await tester.pump();
    expect(mode.rollup.isDone(technik.id), isTrue);
    expect(find.textContaining('komplett abgehakt'), findsOneWidget);
    // Rückgängig aus der Kurzmeldung.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Rückgängig'));
    await tester.pump();
    expect(mode.rollup.isDone(technik.id), isFalse);
    expect(tester.takeException(), isNull);
  }, skip: packlistenSkip != null);

  test(
    'Packlisten-Kopie: abhaken → speichern → lesen; nur Haken geändert',
    () async {
      final dir = await Directory.systemTemp.createTemp('areole_pack_');
      addTearDown(() => dir.delete(recursive: true));
      final path = p.join(dir.path, 'Packliste_Kopie.mmap');
      await File(path).writeAsBytes(fixtureBytes(_fixture));
      final doc = MapDocument(
        map: MmapReader.read(await File(path).readAsBytes()),
        title: 'Kopie',
        path: path,
      );
      final mode = PackingMode.of(OpenMap(doc));
      final anorak = _find(doc, 'Anorak');
      final oben = _find(doc, 'oben');
      mode.toggle(anorak.id);
      mode.toggle(oben.id);
      final before = documentXmlOf(fixtureBytes(_fixture));
      await File(path).writeAsBytes(MmapWriter.write(doc.map));
      final bytes = await File(path).readAsBytes();
      final after = documentXmlOf(bytes);
      final again = MmapReader.read(bytes);
      expect(
        again.allTopics.firstWhere((t) => t.text == 'Anorak').task.percentage,
        100,
      );
      final ob = again.allTopics.firstWhere((t) => t.text == 'oben');
      expect(ob.children.every((c) => c.task.percentage == 100), isTrue);
      // Nur TaskPercentage-Zeilen (und Zeitstempel/Statistik) geändert.
      final d = stableDiff(before, after);
      final relevant = d.added.where(
        (l) =>
            !l.contains('DateTimeStamps') &&
            !l.contains('/Statistics') &&
            !l.contains('LastModificator') &&
            !l.contains('DocumentGroup'),
      );
      for (final l in relevant) {
        expect(l, contains('/Task['), reason: l);
        expect(l, contains('TaskPercentage=100'), reason: l);
      }
      // Anorak gehört zu „oben" – zusammen genau die Kinder von „oben".
      expect(oben.children, contains(anorak));
      expect(relevant.length, oben.children.length);
      // Referenz-Prüfung (Muster tool/ref_check.ps1) nutzt diese
      // Kopie, wenn das Referenzprogramm nicht läuft.
      final keep = Platform.environment['AREOLE_KEEP_PACK_COPY'];
      if (keep != null && keep.isNotEmpty) {
        await File(path).copy(keep);
      }
      // Writer bleibt stabil: erneutes Schreiben ändert nichts mehr.
      final again2 = MmapWriter.write(again);
      expect(
        stableDiff(
          after,
          documentXmlOf(again2),
        ).added.where((l) => !l.contains('DateTimeStamps')),
        isEmpty,
      );
    },
    skip: packlistenSkip,
  );

  testWidgets('Tastatur: Strg+Alt+K hakt Auswahl ab', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final t = topicByText(ws, 'Anorak');
    doc.select(t.id);
    await tester.pump();
    await pressKeys(tester, LogicalKeyboardKey.keyK, ctrl: true, alt: true);
    expect(t.task.percentage, 100);
  });
}
