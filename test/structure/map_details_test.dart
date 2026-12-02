// Map-Details wie Referenz 17 (per COM-Export/`GetBoundingRect`
// gemessen): Seite der Hauptzweige aus dem Vorzeichen von CX, frei
// positionierte Hauptzweige verdrängen die übrigen (Reihenfolge bleibt),
// freie Anmerkungen hängen an der linken unteren Ecke, Anmerkungen
// verschieben kippt keine Seite, Aufgaben-Abhängigkeiten tragen ihr Symbol
// (Klick, Rechtsklick, Doppelklick, Datei-Runde).

import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/map_layout.dart';
import 'package:areole/layout/structure_geometry.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/model/task_highlight.dart';
import 'package:archive/archive.dart';
import 'package:flutter/gestures.dart';
import 'package:areole/canvas/canvas_controller.dart';
import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/canvas/topic_look.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/structure_sample.dart';
import '../support/test_fonts.dart';

const mm = 96 / 25.4;

Offset screen(WidgetTester tester, Workspace ws, Offset map) =>
    tester.getTopLeft(find.byType(MapCanvas)) +
    ws.current!.canvas.viewport.toScreen(map);

MindMap _read(String path) => MmapReader.read(File(path).readAsBytesSync());
MindMap _packliste(String name) =>
    _read('test/fixtures/packlisten/$name.mmap');
MindMap _dependencies() =>
    _read('test/planning/fixtures/abhaengigkeiten_ref17.mmap');

Topic _byText(MindMap m, String text) =>
    m.allTopics.firstWhere((t) => t.text == text);

/// Hülle eines Teilbaums (alle sichtbaren Zweige darunter).
Rect _hull(MapLayout l, Topic t) {
  var r = l[t.id]!.rect;
  for (final d in t.descendants) {
    final b = l[d.id];
    if (b != null) r = r.expandToInclude(b.rect);
  }
  return r;
}

String _xml(MindMap map) {
  final zip = ZipDecoder().decodeBytes(MmapWriter.write(map));
  final f = zip.files.firstWhere((f) => f.name == 'Document.xml');
  return utf8.decode(f.content as List<int>);
}

void main() {
  setUpAll(loadAppFonts);
  late LayoutEngine engine;
  setUp(() => engine = LayoutEngine(measurer: PainterTextMeasurer()));

  group('Seiten der Hauptzweige', () {
    test('Alle CX > 0: alle Hauptzweige rechts (Referenz)', () {
      final m = _dependencies();
      final l = engine.layout(m);
      for (final k in m.root.children) {
        expect(l[k.id]!.side, BranchSide.right, reason: k.text);
      }
    });

    test('Neuer Hauptzweig ohne Offset füllt die leichtere Seite auf', () {
      final m = _packliste('2025_Winter_Schweden');
      final before = engine.layout(m);
      final sides = {for (final k in m.root.children) k.id: before[k.id]!.side};
      m.root.children.add(Topic(id: 'neu', text: 'Neu'));
      final after = engine.layout(m);
      for (final e in sides.entries) {
        expect(after[e.key]!.side, e.value);
      }
    }, skip: packlistenSkip);

    test('Anmerkung verschieben kippt keinen Hauptzweig auf die andere Seite',
        () {
      final m = structureSample();
      final owner = m.allTopics.firstWhere((t) => t.callouts.isNotEmpty);
      final callout = owner.callouts.first;
      final l0 = engine.layout(m);
      final sides = {for (final k in m.root.children) k.id: l0[k.id]!.side};
      for (final y in [-80.0, -40.0, 0.0, 20.0, 40.0, 80.0, 120.0]) {
        callout
          ..offsetX = 30
          ..offsetY = y;
        final l = engine.layout(m);
        for (final e in sides.entries) {
          expect(l[e.key]!.side, e.value, reason: 'Offset y = $y');
        }
      }
    });
  });

  group('Frei positionierte Hauptzweige', () {
    test('Offset = Unterkante, 7,3 mm vor der inneren Kante', () {
      final m = _packliste('2015_Schweden_drei Wochen');
      final k = _byText(m, 'Schlafzeug')
        ..offsetX = 40
        ..offsetY = -30
        ..offsetPinned = true;
      final l = engine.layout(m);
      final c = l[m.root.id]!.rect.center;
      final r = l[k.id]!.rect;
      expect(r.bottom, closeTo(c.dy - 30 * mm, 0.5));
      expect(r.left, closeTo(c.dx + (40 + LayoutEngine.mainPinInsetMm) * mm, 0.5));
    });

    test('Übrige Hauptzweige weichen aus und behalten die Reihenfolge', () {
      final m = _packliste('2015_Schweden_drei Wochen');
      final bade = _byText(m, 'Bade-/Wasch-/Hygienezeug');
      final schlaf = _byText(m, 'Schlafzeug')
        ..offsetX = 40
        ..offsetY = -30
        ..offsetPinned = true;
      final l = engine.layout(m);
      final hb = _hull(l, bade), hs = _hull(l, schlaf);
      expect(hb.overlaps(hs), isFalse, reason: '$hb ↔ $hs');
      // Bade steht in der Kind-Reihenfolge vor Schlafzeug → darüber.
      expect(hb.bottom, lessThanOrEqualTo(hs.top));
      expect(l[schlaf.id]!.rect.bottom,
          closeTo(l[m.root.id]!.rect.center.dy - 30 * mm, 0.5));
    });
  }, skip: packlistenSkip);

  test('Freie Anmerkung: Offset = linke untere Ecke (Referenz)', () {
    final m = _packliste('2015_Schweden_drei Wochen');
    final f = m.floatingTopics.single;
    final l = engine.layout(m);
    final c = l[m.root.id]!.rect.center;
    final r = l[f.id]!.rect;
    expect(r.left, closeTo(c.dx + f.offsetX! * mm, 0.5));
    expect(r.bottom, closeTo(c.dy + f.offsetY! * mm, 0.5));
  }, skip: packlistenSkip);

  test('Aufgaben-Hervorhebung: gefährdet gelb, überfällig rosa (Referenz)', () {
    final m = _dependencies();
    // Die Datei hebt alle Zweige hervor (HighlightRollupOnly="0").
    expect(m.taskHighlights, isTrue);
    final a = _byText(m, 'Aufgabe A');
    // Start 02.11., fällig 04.11.2026 08:00, nicht erledigt.
    TaskHighlightKind? at(DateTime now) => taskHighlightKind(a.task, now);
    expect(at(DateTime(2026, 11, 3, 12)), isNull);
    expect(at(DateTime(2026, 11, 4, 7)), TaskHighlightKind.atRisk);
    expect(at(DateTime(2026, 11, 4, 18)), TaskHighlightKind.atRisk);
    expect(at(DateTime(2026, 11, 5, 7)), TaskHighlightKind.pastDue);
    // Neue Maps heben wie die Referenz alle Zweige hervor.
    expect(MmapTemplate.newMap().taskHighlights, isTrue);
    // Layout und Optik passen zusammen (Füllung und Warnsymbol je Zustand).
    final c = MapCanvasController(document: MapDocument(map: m));
    final box = c.layout[a.id]!;
    final kind = at(DateTime.now());
    expect(box.content.highlight?.kind, kind);
    expect(
      classicLook(box, box.style!).fill,
      Color(kind == null
          ? box.style!.fill!
          : TaskHighlightColors.defaultOf(kind)),
    );
    expect(box.content.overdueRect != null, kind != null);
    a.task.percentage = 100;
    expect(at(DateTime(2026, 12, 1)), TaskHighlightKind.completed);
  });

  group('Aufgaben-Abhängigkeiten auf der Map', () {
    test('Symbol an der Kurvenmitte, trifft die Verbindung, liegt im Layout',
        () {
      final m = _dependencies();
      final l = engine.layout(m);
      expect(l.relationships, hasLength(3));
      for (final g in l.relationships) {
        final icon = dependencyIconRect(g.mid, g.p0, g.p3);
        expect((icon.center - g.mid).distance, lessThan(dependencyIconSize));
        expect(l.hitRelationship(icon.center)?.relationship.id,
            g.relationship.id);
        expect(l.bounds.contains(icon.topLeft) &&
            l.bounds.contains(icon.bottomRight), isTrue);
      }
    });

    Future<Workspace> pumpDependencies(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ws = createWorkspace();
      ws.themeMode = ThemeMode.light;
      ws.openDocument(MapDocument(map: _dependencies(), title: 'Abhängig'));
      await tester.pumpWidget(AreoleApp(workspace: ws));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      return ws;
    }

    Finder inMenu(String text) => find.descendant(
          of: find.byType(PopupMenuItem<VoidCallback>),
          matching: find.text(text),
        );

    testWidgets('Klick auf das Symbol wählt, Rechtsklick ändert den Typ', (
      tester,
    ) async {
      final ws = await pumpDependencies(tester);
      final c = ws.current!.canvas;
      final doc = ws.current!.document;
      final rel = doc.map.relationships.first;
      expect(rel.dependency, TaskDependency.finishToStart);
      Offset iconAt() {
        final g = c.layout.relationshipById(rel.id)!;
        return screen(tester, ws, dependencyIconRect(g.mid, g.p0, g.p3).center);
      }

      await tester.tapAt(iconAt());
      await tester.pump(const Duration(milliseconds: 500));
      expect(c.structure.selectedRelationshipId, rel.id);

      final g = await tester.startGesture(
        iconAt(),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await g.up();
      await tester.pumpAndSettle();
      expect(inMenu('Ende → Anfang'), findsOneWidget);
      expect(inMenu('Abhängigkeit entfernen'), findsOneWidget);
      // Eine Abhängigkeit hat keine Text-Beschriftung (Referenz: Symbol).
      expect(inMenu('Beschriftung bearbeiten'), findsNothing);
      await tester.tap(inMenu('Anfang → Anfang'));
      await tester.pumpAndSettle();
      expect(rel.dependency, TaskDependency.startToStart);

      // Datei-Runde: Typ geändert, Symbol-Thema genau einmal.
      final xml = _xml(doc.map);
      expect(RegExp('DependencyType="StartToStart"').allMatches(xml),
          hasLength(1));
      expect(RegExp('DependencyIcon="TRUE"').allMatches(xml), hasLength(3));
      final back = MmapReader.read(MmapWriter.write(doc.map));
      expect(back.relationships.firstWhere((r) => r.id == rel.id).dependency,
          TaskDependency.startToStart);

      // Doppelklick aufs Symbol öffnet dasselbe Menü; „entfernen" löscht.
      // Die Fläche erkennt Doppelklicks an der echten Uhr (< 420 ms): erst
      // echte Zeit verstreichen lassen, sonst zählt der Klick oben mit.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 450)));
      await tester.tapAt(iconAt());
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(iconAt());
      await tester.pumpAndSettle();
      expect(c.structure.editingLabelId, isNull);
      await tester.tap(inMenu('Abhängigkeit entfernen'));
      await tester.pumpAndSettle();
      expect(doc.map.relationships.any((r) => r.id == rel.id), isFalse);
      expect(RegExp('DependencyIcon="TRUE"').allMatches(_xml(doc.map)),
          hasLength(2));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Entf löscht die gewählte Abhängigkeit samt Symbol', (
      tester,
    ) async {
      final ws = await pumpDependencies(tester);
      final c = ws.current!.canvas;
      final doc = ws.current!.document;
      final rel = doc.map.relationships.last;
      final g = c.layout.relationshipById(rel.id)!;
      await tester.tapAt(
          screen(tester, ws, dependencyIconRect(g.mid, g.p0, g.p3).center));
      await tester.pump(const Duration(milliseconds: 500));
      expect(c.structure.selectedRelationshipId, rel.id);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(doc.map.relationships, hasLength(2));
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
