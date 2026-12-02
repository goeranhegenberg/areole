// Kommentare, Zusammenfassungen und eigene Symbole: Befehle im Dokument,
// Layout, Bedienung im Register und .mmap-Runde.

import 'dart:convert';

import 'package:areole/design/icons/task_markers.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/markers/custom_icon_actions.dart';
import 'package:areole/features/review/review_actions.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/map_layout.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

Uint8List _png() => base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAGUlEQVR4nGNQKLjwnxLMMGrAqAGjBgwXAwDFsV8fzFMzQwAAAABJRU5ErkJggg==',
);

MapDocument _doc() => MapDocument(map: SampleMaps.winterSweden(), title: 'T');

Topic _main(MapDocument d) =>
    d.map.root.children.firstWhere((t) => t.children.isNotEmpty);

MindMap _roundTrip(MindMap m) => MmapReader.read(MmapWriter.write(m));

void main() {
  setUpAll(loadAppFonts);

  group('Zusammenfassung', () {
    test('einfügen, bearbeiten, Unterzweig, rückgängig', () {
      final d = _doc();
      final a = _main(d);
      d.select(a.id);
      final s = d.insertSummary(edit: false)!;
      final b = d.map.boundaries.firstWhere((b) => b.topicId == a.id);
      expect(b.shape!.isSummary, isTrue);
      expect(b.summary, same(s));
      expect(d.findById(s.id), same(s));
      expect(d.isSummary(s), isTrue);
      // Enter an der Zusammenfassung = Unterzweig (keine Geschwister).
      d.select(s.id);
      final k = d.insertSibling(edit: false);
      expect(s.children, [same(k)]);
      d.setText(s.id, 'Fazit');
      // Zweiter Aufruf wählt nur aus.
      d.select(a.id);
      expect(d.insertSummary(edit: false), same(s));
      d.undo();
      d.undo();
      d.undo();
      expect(d.map.boundaries.where((b) => b.topicId == a.id), isEmpty);
    });

    test('Layout: rechts neben der Klammer, Unterzweige dahinter', () {
      final d = _doc();
      final a = _main(d);
      d.select(a.id);
      final s = d.insertSummary(edit: false)!;
      d.select(s.id);
      final k = d.insertSubtopic(edit: false);
      final layout = (LayoutEngine(measurer: PainterTextMeasurer()))
          .layout(d.map);
      final owner = layout.boxes[a.id]!;
      final sb = layout.boxes[s.id]!, kb = layout.boxes[k.id]!;
      final kids = [for (final c in a.children) layout.boxes[c.id]!.rect];
      final outer = owner.side == BranchSide.left
          ? kids.map((r) => r.left).reduce((x, y) => x < y ? x : y)
          : kids.map((r) => r.right).reduce((x, y) => x > y ? x : y);
      if (owner.side == BranchSide.left) {
        expect(sb.rect.right, lessThan(outer));
        expect(kb.rect.right, lessThan(sb.rect.left));
      } else {
        expect(sb.rect.left, greaterThan(outer));
        expect(kb.rect.left, greaterThan(sb.rect.right));
      }
      expect(layout.connectors.any((c) => c.childId == s.id), isTrue);
    });

    test(
      'Löschen der Zusammenfassung und des Zweigs räumt Verbindungen auf',
      () {
        final d = _doc();
        final a = _main(d);
        d.select(a.id);
        final s = d.insertSummary(edit: false)!;
        d.addRelationship(d.map.root.id, s.id);
        d.select(s.id);
        d.deleteSelection();
        expect(
          d.map.boundaries.firstWhere((b) => b.topicId == a.id).summary,
          isNull,
        );
        d.undo();
        expect(d.findById(s.id), isNotNull);
        d.select(a.id);
        d.deleteSelection();
        expect(d.map.relationships.where((r) => r.toId == s.id), isEmpty);
      },
    );

    test('.mmap-Runde', () {
      final d = _doc();
      d.select(_main(d).id);
      final s = d.insertSummary(edit: false)!..text = 'Fazit';
      s.children.add(Topic(id: 'x', text: 'Detail'));
      final m2 = _roundTrip(d.map);
      final b = m2.boundaries.firstWhere((b) => b.summary != null);
      expect(b.summary!.text, 'Fazit');
      expect(b.summary!.children.single.text, 'Detail');
      expect(b.shape, BoundaryShape.summaryArc);
    });
  });

  group('Kommentare', () {
    test('anlegen, beantworten, ändern, löschen, springen', () {
      final d = _doc();
      CommentActions.now = () => DateTime(2026, 11, 19, 9, 15, 30, 500);
      CommentAuthor.name.value = 'Göran';
      final a = _main(d), b = d.map.root.children.last;
      CommentActions.add(d, a.id, '  Stimmt das?  ');
      CommentActions.reply(d, a.id, 0, 'Ja.');
      CommentActions.add(d, b.id, 'Zweiter Zweig');
      expect(a.comments.map((c) => c.text), ['Stimmt das?', '@Göran: Ja.']);
      expect(a.comments.first.dateTime, DateTime(2026, 11, 19, 9, 15, 30));
      CommentActions.edit(d, a.id, 1, 'Ja, passt.');
      expect(a.comments[1].text, 'Ja, passt.');
      d.select(d.map.root.id);
      expect(CommentActions.step(d)!.id, a.id);
      d.select(a.id);
      expect(CommentActions.step(d)!.id, b.id);
      d.select(b.id);
      expect(CommentActions.step(d)!.id, a.id);
      expect(CommentActions.step(d, forward: false)!.id, a.id);
      CommentActions.delete(d, a.id, 0);
      expect(a.comments.single.text, 'Ja, passt.');
      d.undo();
      expect(d.findById(a.id)!.comments, hasLength(2));
      final m2 = _roundTrip(d.map);
      final a2 = m2.findById(a.id)!;
      expect(a2.comments.map((c) => c.author), ['Göran', 'Göran']);
      CommentActions.deleteAll(d, [a.id, b.id]);
      expect(d.findById(a.id)!.comments, isEmpty);
      expect(d.findById(b.id)!.comments, isEmpty);
    });

    test('Kommentar-Symbol neben dem Zweig', () {
      final d = _doc();
      final a = _main(d);
      CommentActions.add(d, a.id, 'x');
      final layout = LayoutEngine(measurer: PainterTextMeasurer())
          .layout(d.map);
      expect(
        layout.boxes[a.id]!.content.indicatorRects.map((e) => e.$1),
        contains(TopicIndicator.comment),
      );
    });
  });

  group('Eigene Symbole', () {
    test('anlegen, setzen, .mmap-Runde', () {
      final d = _doc();
      final a = _main(d);
      d.select(a.id);
      final key = addCustomIcon(d, _png(), name: 'Blau');
      expect(a.icons, contains(key));
      final g = d.map.markerList!.groups.firstWhere(
        (g) => g.name == customIconGroupName,
      );
      expect(g.markers.single.urn, key);
      expect(g.exclusive, isFalse);
      // Zweites Mal: kein doppelter Eintrag.
      addCustomIcon(d, _png());
      expect(g.markers, hasLength(1));
      final m2 = _roundTrip(d.map);
      expect(m2.findById(a.id)!.icons, contains(key));
      expect(m2.customIcons[customIconSignature(key)], _png());
      expect(
        m2.markerList!.groups
            .firstWhere((g) => g.name == customIconGroupName)
            .markers
            .single
            .name,
        'Blau',
      );
      d.undo();
      d.undo();
      expect(d.findById(a.id)!.icons, isNot(contains(key)));
    });
  });

  testWidgets('Register „Kommentare": schreiben und beantworten', (
    tester,
  ) async {
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final t = doc.map.root.children.first;
    doc.select(t.id);
    CommentAuthor.name.value = 'Anna';
    await tester.pump();
    // Strg+F11 öffnet das Register mit Eingabe.
    ws.current!.canvas.requestFocus();
    await tester.pump();
    await pressKeys(tester, LogicalKeyboardKey.f11, ctrl: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(ws.sidebarPanel, 'comments');
    await tester.enterText(
      find.byKey(const Key('comment-input')),
      'Bitte prüfen',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('comment-send')));
    await tester.pump();
    expect(t.comments.single.text, 'Bitte prüfen');
    expect(find.text('Bitte prüfen'), findsOneWidget);
    await tester.tap(find.byTooltip('Antworten'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('comment-input')), 'Erledigt');
    await tester.pump();
    await tester.tap(find.byKey(const Key('comment-send')));
    await tester.pump();
    expect(t.comments.last.text, '@Anna: Erledigt');
    expect(doc.dirty, isTrue);
  });
}
