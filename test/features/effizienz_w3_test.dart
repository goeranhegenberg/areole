// Effizienz-Umbauten ohne Verhaltensänderung (Simplify Welle 3, Teil C):
// gleiche Ergebnisse wie die bisherigen Wege (Referenz-Implementierungen
// hier im Test, echte Packlisten), und Zähler belegen, dass weniger Arbeit
// anfällt – Merker je Dokumentstand, geteilte Dekodierung, Ebenen der
// Mini-Ansicht, Folien-Miniaturen beim Tippen.

import 'dart:convert';
import 'dart:typed_data';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/revision_memo.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/files/bin_images.dart';
import 'package:areole/features/filter/filter_controller.dart';
import 'package:areole/features/filter/filter_engine.dart';
import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/features/planning/gantt/gantt_painter.dart';
import 'package:areole/features/planning/planning_feature.dart';
import 'package:areole/features/planning/planning_state.dart';
import 'package:areole/features/present/slides_view.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/views/map_thumbnail.dart';
import 'package:areole/features/views/mini_view.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/layout/map_layout.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/model/task_rollup.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../planning/planning_sample.dart' as plan;
import '../support/app_harness.dart';
import '../support/test_fonts.dart';

/// Bisheriger Weg (rekursiv mit `yield*`) als Referenz für die Reihenfolge.
Iterable<(Topic, Topic?)> _walkRecursive(MindMap map) sync* {
  Iterable<(Topic, Topic?)> walk(Topic t, Topic? parent) sync* {
    yield (t, parent);
    for (final c in t.callouts) {
      yield* walk(c, t);
    }
    for (final c in t.children) {
      yield* walk(c, t);
    }
  }

  yield* walk(map.root, null);
  for (final f in map.floatingTopics) {
    yield* walk(f, null);
  }
}

/// Bisheriger Besitzer-Suchlauf über die ganze Map.
Topic? _ownerLinear(MindMap map, Topic callout) {
  for (final t in map.allTopics) {
    if (t.callouts.contains(callout)) return t;
  }
  return null;
}

List<MindMap> _maps() => [
  SampleMaps.winterSweden(),
  for (final f in packlistFixtures()) MmapReader.read(f.readAsBytesSync()),
];

/// 1×1-PNG (rot).
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
);

/// Medienspeicher, der Lesezugriffe zählt (je Dekodierung einer).
class _CountingMedia extends MemoryMedia {
  int reads = 0;

  @override
  Uint8List? read(String id) {
    reads++;
    return super.read(id);
  }
}

BuildContext _ctx(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('gleiches Ergebnis wie bisher (echte Packlisten)', () {
    test('walkWithParents: Reihenfolge und Eltern wie rekursiv', () {
      for (final m in _maps()) {
        final a = [for (final (t, p) in walkWithParents(m)) (t.id, p?.id)];
        final b = [for (final (t, p) in _walkRecursive(m)) (t.id, p?.id)];
        expect(a, b);
      }
    }, skip: packlistenSkip);

    test('filterCounts = ausgeblendet/abgeblendet/gefiltert', () {
      final now = DateTime(2026, 11, 19);
      for (final m in _maps()) {
        final doc = MapDocument(map: m);
        for (final mode in FilterMode.values) {
          applyFilter(doc, TopicFilter(text: 'e'), mode, now: now);
          final map = doc.map;
          final counts = filterCounts(map);
          var hidden = 0;
          void walk(Topic t, bool above) {
            final h = above || t.hidden;
            if (h) hidden++;
            for (final c in [...t.children, ...t.callouts]) {
              walk(c, h);
            }
          }

          walk(map.root, false);
          for (final f in map.floatingTopics) {
            walk(f, false);
          }
          final faded = _walkRecursive(map).where((e) => e.$1.faded).length;
          final filtered = _walkRecursive(
            map,
          ).any((e) => e.$1.hidden || e.$1.faded);
          expect(counts.hidden, hidden);
          expect(counts.faded, faded);
          expect(counts.hidden > 0 || counts.faded > 0, filtered);
          expect(isMapFiltered(map), filtered);
        }
      }
    }, skip: packlistenSkip);

    test('calloutOwnerOf über den Index = Suche über die Map', () {
      var callouts = 0;
      for (final m in _maps()) {
        final doc = MapDocument(map: m);
        for (final (t, _) in walkWithParents(doc.map)) {
          final owner = doc.calloutOwnerOf(t);
          expect(owner, same(_ownerLinear(doc.map, t)));
          if (owner != null) callouts++;
        }
      }
      expect(callouts, greaterThan(0));
    }, skip: packlistenSkip);

    test('calloutOwnerOf mitten in einer Änderung (Index noch alt)', () {
      final doc = MapDocument(map: SampleMaps.winterSweden());
      final owner = doc.map.root.children.first;
      final c = Topic(id: 'neu-callout', text: 'Anmerkung');
      Topic? seen;
      doc.mutate('Anmerkung', () {
        owner.callouts.add(c);
        seen = doc.calloutOwnerOf(c);
      });
      expect(seen, same(owner));
      expect(doc.calloutOwnerOf(c), same(owner));
    });

    test('isInRollupBranch über den Index = über die Map', () {
      final m = plan.planningSampleMap();
      final doc = MapDocument(map: m);
      for (final t in doc.map.allTopics) {
        expect(
          isInRollupBranch(doc.map, t, parentOf: doc.parentOf),
          isInRollupBranch(doc.map, t),
        );
      }
    });
  });

  group('weniger Arbeit', () {
    test('RevisionMemo rechnet nur nach Änderung, Undo oder neuem Schlüssel', () {
      final doc = MapDocument(map: SampleMaps.winterSweden());
      final memo = RevisionMemo<int>();
      var computed = 0;
      int get({Object? key}) => memo.of(doc, () => ++computed, key: key);
      for (var i = 0; i < 50; i++) {
        get();
      }
      expect(computed, 1);
      doc.mutate('x', () => doc.map.root.text = 'Neu');
      get();
      get();
      expect(computed, 2);
      doc.undo();
      get();
      expect(computed, 3);
      get(key: 'Kalender');
      get(key: 'Kalender');
      expect(computed, 4);
      memo.invalidate();
      get(key: 'Kalender');
      expect(computed, 5);
    });

    testWidgets('Filterzahlen je Dokumentstand, nach Änderung neu', (
      tester,
    ) async {
      final ws = await pumpAreole(tester);
      final tab = ws.current!;
      final f = FilterController.of(tab);
      expect(f.isFiltered, isFalse);
      f.quick((c) => c.text = 'Pullover');
      expect(f.isFiltered, isTrue);
      expect(f.hiddenCount, hiddenTopicCount(tab.document.map));
      expect(f.fadedCount, 0);
      f.mode = FilterMode.fade;
      expect(f.hiddenCount, 0);
      expect(f.fadedCount, fadedTopicCount(tab.document.map));
      f.clear();
      expect(f.isFiltered, isFalse);
      tab.document.undo();
      expect(f.isFiltered, isTrue, reason: 'Undo tauscht die Map aus');
    });

    testWidgets('Bilder: Vorladen nutzt die laufende Dekodierung der Fläche', (
      tester,
    ) async {
      final media = _CountingMedia();
      final ids = [for (var i = 0; i < 3; i++) media.add(_png)];
      final map = SampleMaps.winterSweden()..package = media;
      for (var i = 0; i < ids.length; i++) {
        map.root.children[i].image = TopicImage(binId: ids[i]);
      }
      final cache = BinImageCache.of(media);
      var ready = 0;
      await tester.runAsync(() async {
        // Fläche fragt zuerst (startet Dekodierung), dann wird vorgeladen.
        expect(cache.lookup(media, ids.first, () => ready++), isNull);
        await BinImageCache.preload(map);
        await Future<void>.delayed(Duration.zero);
      });
      expect(media.reads, ids.length, reason: 'jedes Bild genau einmal');
      expect(ready, 1, reason: 'die Fläche zeichnet nach ihrem Bild neu');
      for (final id in ids) {
        expect(cache.lookup(media, id, () => ready++), isNotNull);
      }
      expect(media.reads, ids.length);
    });

    testWidgets('Mini-Ansicht: Verschieben zeichnet nur den Sichtrahmen', (
      tester,
    ) async {
      final ws = await pumpAreole(tester);
      final tab = ws.current!;
      MiniViewState.of(tab).visible = true;
      await _settle(tester);
      // Aufzeichnung der Map-Ebene: neu gezeichnet = neues Bild in ihrer
      // Ebene, wiederverwendet = dasselbe.
      Object? picture() {
        final RenderRepaintBoundary b = tester.renderObject(
          find
              .ancestor(
                of: find.byWidgetPredicate(
                  (w) => w is CustomPaint && w.painter is MapThumbnailPainter,
                ),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        );
        final layer = b.debugLayer!.firstChild;
        return layer is PictureLayer ? layer.picture : layer;
      }

      final before = picture();
      expect(before, isNotNull);
      final frameFinder = find.descendant(
        of: find.byKey(const Key('mini-view-map')),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is ThumbnailFramePainter,
        ),
      );
      final frame0 = (tester.widget<CustomPaint>(frameFinder).painter!
              as ThumbnailFramePainter)
          .visible;
      for (var i = 0; i < 5; i++) {
        tab.canvas.viewport.panBy(const Offset(40, 25));
        await tester.pump();
      }
      final frame1 = (tester.widget<CustomPaint>(frameFinder).painter!
              as ThumbnailFramePainter)
          .visible;
      expect(frame1, isNot(frame0), reason: 'der Rahmen folgt der Ansicht');
      expect(picture(), same(before), reason: 'Map-Miniatur nicht neu');
      tab.document.mutate('x', () => tab.document.map.root.text = 'Neu');
      await tester.pump();
      expect(picture(), isNot(same(before)), reason: 'neues Layout');
    });

    testWidgets('Folien-Miniaturen: beim Tippen kein neues Layout', (
      tester,
    ) async {
      AreoleSpelling.enabled.value = false;
      final ws = await pumpAreole(tester);
      final tab = ws.current!;
      final doc = tab.document;
      final kleidung = topicByText(ws, 'Kleidung');
      doc.select(kleidung.id);
      await ws.commands['slides.fromTopic']!.run(
        CommandContext(ws, _ctx(tester)),
      );
      await ws.commands['view.mode.slides']!.run(
        CommandContext(ws, _ctx(tester)),
      );
      await _settle(tester);
      MapLayout thumb() =>
          (tester
                      .widget<CustomPaint>(
                        find.descendant(
                          of: find.byKey(const Key('slide-card-0')),
                          matching: find.byWidgetPredicate(
                            (w) =>
                                w is CustomPaint &&
                                w.painter is MapThumbnailPainter,
                          ),
                        ),
                      )
                      .painter!
                  as MapThumbnailPainter)
              .layout;
      final start = thumb();
      final pullover = topicByText(ws, 'Pullover');
      doc.beginEdit(pullover.id);
      for (final text in ['P', 'Pu', 'Pul', 'Pulli']) {
        doc.updateEditText(text);
        await tester.pump();
        expect(thumb(), same(start), reason: 'Tippen: Miniatur bleibt');
      }
      doc.commitEdit();
      await tester.pump();
      final after = thumb();
      expect(after, isNot(same(start)), reason: 'nach dem Übernehmen neu');
      expect(after.boxes.values.any((b) => b.topic.text == 'Pulli'), isTrue);
      await tester.pump();
      expect(thumb(), same(after), reason: 'ohne Änderung kein neues Layout');
      expect(SlidesViewState.of(tab).selected, isNotNull);
    });

    testWidgets('Gantt: Überlastung je Dokumentstand berechnet', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      plan.usePlanningClock();
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ws = createWorkspace()..themeMode = ThemeMode.light;
      final map = plan.planningSampleMap();
      final doc = MapDocument(map: map, title: 'Plan');
      doc.select(plan.byText(map, 'Design').id);
      ws.openDocument(doc);
      ws.views.activate(ws.current!, kGanttViewId);
      await tester.pumpWidget(AreoleApp(workspace: ws));
      await _settle(tester);
      PlanningState.of(ws.current!).showOverload = true;
      await _settle(tester);
      Set<DateTime> weeks() =>
          (tester
                      .widget<CustomPaint>(
                        find.byWidgetPredicate(
                          (w) =>
                              w is CustomPaint &&
                              w.painter is GanttBodyPainter,
                        ),
                      )
                      .painter!
                  as GanttBodyPainter)
              .overloadedWeeks;
      final first = weeks();
      doc.select(plan.byText(map, 'Kickoff').id);
      await _settle(tester);
      expect(weeks(), same(first), reason: 'Auswahl ändert die Map nicht');
      doc.mutate('x', () => plan.byText(doc.map, 'Kickoff').text = 'Start');
      await _settle(tester);
      expect(weeks(), isNot(same(first)));
    });
  });

  setUpAll(loadAppFonts);
}
