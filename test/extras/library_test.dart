// Map-Teile: Bibliothek der Referenz lesen (ohne SharePoint/Excel), Teil mit
// Bild und Formeln einfügen (neue IDs, Bin kopiert), eigenen Zweig als
// `.mmmp` (Wurzel ap:MapPart) speichern und wieder einfügen, Galerie-Klick
// fügt unter dem gewählten Zweig ein, .mmap-Runde.

import 'dart:io';

import 'package:areole/canvas/drag_drop.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/library/library_view.dart';
import 'package:areole/features/library/map_parts.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';
import '../support/app_harness.dart';
import '../support/test_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  final installedDirs = MapPartLibrary.installedDirs();
  final hasInstalled = installedDirs.isNotEmpty;

  test(
    'Bibliothek der Referenz: Kategorien ohne Anbindungen',
    () {
      final all = MapPartLibrary.scan(installed: installedDirs);
      expect(all.length, greaterThan(40));
      final cats = all.map((e) => e.category).toSet();
      expect(cats, containsAll(['Analyse', 'Brainstorm', 'Meetings', 'Projekte']));
      expect(cats.any((c) => c.toLowerCase().contains('sharepoint')), isFalse);
      expect(all.every((e) => e.installed), isTrue);
      final budget = all.firstWhere((e) => e.name == 'Budget');
      expect(budget.preview, isNotNull);
    },
    skip: hasInstalled ? false : 'Referenz 17 nicht installiert',
  );

  test(
    'Map-Teil „Budget" der Referenz einfügen: neue IDs, Bild, Formeln, Undo',
    () {
      final entry = MapPartLibrary.scan(installed: installedDirs)
          .firstWhere((e) => e.name == 'Budget');
      final part = MapPartLibrary.read(entry.path);
      final map = MmapReader.read(fixtureBytes('2020_Island.mmap'));
      final doc = MapDocument(map: map);
      final parent = map.root.children.first;
      final copy = MapPartLibrary.insertUnder(doc, part, parent.id);
      final inserted = doc.map.findById(copy.id)!;
      expect(inserted.text, 'Budget');
      expect(doc.parentOf(inserted)!.id, parent.id);
      expect(inserted.id, isNot(part.root.id));
      expect(inserted.formulas, part.root.formulas);
      expect(inserted.children.length, part.root.children.length);
      // Bild des Teils liegt jetzt im Paket der Ziel-Map.
      final binId = inserted.image!.binId;
      expect((doc.map.package as MmapPackage).binBytes(binId), isNotNull);
      final back = MmapReader.read(MmapWriter.write(doc.map));
      final b = back.findById(copy.id)!;
      expect(b.image!.binId, binId);
      expect((back.package as MmapPackage).binBytes(binId), isNotNull);
      expect(b.formulas, isNotEmpty);
      doc.undo();
      expect(doc.map.findById(copy.id), isNull);
    },
    skip: packlistenSkip ??
        (hasInstalled ? false : 'Referenz 17 nicht installiert'),
  );

  test('eigenen Zweig als .mmmp speichern und einfügen (auch frei/davor)', () async {
    final tmp = await Directory.systemTemp.createTemp('areole_parts');
    addTearDown(() => tmp.delete(recursive: true));
    final map = MmapReader.read(fixtureBytes('2020_Island.mmap'));
    final branch = map.root.children.firstWhere((t) => t.children.length > 2);
    final file = await MapPartLibrary.save(
      map,
      branch,
      dir: tmp,
      name: 'Meine ${branch.text}',
    );
    expect(p.extension(file.path), '.mmmp');
    // Wurzel wie die Referenz: ap:MapPart.
    final pkg = MmapPackage.decode(file.readAsBytesSync());
    expect(pkg.document.rootElement.name.local, 'MapPart');
    // Nie überschreiben.
    final again = await MapPartLibrary.save(map, branch, dir: tmp, name: 'Meine ${branch.text}');
    expect(again.path, isNot(file.path));

    final entries = MapPartLibrary.scan(own: tmp, installed: const []);
    expect(entries.length, 2);
    expect(entries.first.category, 'Meine Map-Teile');
    final part = MapPartLibrary.read(file.path);
    expect(part.root.text, branch.text);
    expect(
      part.root.descendants.map((t) => t.text).toList(),
      branch.descendants.map((t) => t.text).toList(),
    );

    final target = MapDocument.blank();
    final rootId = target.map.root.id;
    final a = MapPartLibrary.insert(
      target,
      part,
      DropPreview(DropKind.child, rootId, Offset.zero),
    );
    final b = MapPartLibrary.insert(
      target,
      part,
      DropPreview(DropKind.before, a.id, Offset.zero),
    );
    final c = MapPartLibrary.insert(
      target,
      part,
      const DropPreview(DropKind.floating, null, Offset(200, 100)),
    );
    expect(target.map.root.children.map((t) => t.id), [b.id, a.id]);
    expect(target.map.floatingTopics.single.id, c.id);
    expect(c.offsetX, closeTo(200 * 25.4 / 96, 0.01));
    // Alle IDs eindeutig.
    final ids = target.map.allTopics.map((t) => t.id).toList();
    expect(ids.toSet().length, ids.length);
    final back = MmapReader.read(MmapWriter.write(target.map));
    expect(back.root.children.first.descendants.length,
        branch.descendants.length);
  }, skip: packlistenSkip);

  testWidgets('Galerie: Klick fügt unter dem gewählten Zweig ein', (
    tester,
  ) async {
    final tmp = Directory.systemTemp.createTempSync('areole_parts_ui');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final src = MmapReader.read(fixtureBytes('2020_Island.mmap'));
    await tester.runAsync(
      () => MapPartLibrary.save(
        src,
        src.root.children.first,
        dir: tmp,
        name: 'Kochen',
      ),
    );
    LibraryState.ownDirOverride = tmp;
    LibraryState.installedOverride = const [];
    addTearDown(() {
      LibraryState.ownDirOverride = null;
      LibraryState.installedOverride = null;
      LibraryState.instance
        ..open = false
        ..entries = const [];
    });
    final ws = await pumpAreole(tester);
    final doc = ws.current!.document;
    final hygiene = topicByText(ws, 'Hygiene');
    doc.select(hygiene.id);
    final ctx = CommandContext(ws, tester.element(find.byType(Scaffold).first));
    await tester.runAsync(() async {
      await ws.commands['library.toggle']!.run(ctx);
      await LibraryState.instance.reload();
    });
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('library-panel')), findsOneWidget);
    final before = hygiene.children.length;
    await tester.tap(find.text('Kochen'));
    await tester.pump();
    final h = topicByText(ws, 'Hygiene');
    expect(h.children.length, before + 1);
    expect(h.children.last.text, src.root.children.first.text);
    await tester.tap(find.byKey(const Key('library-close')));
    await tester.pump();
    expect(find.byKey(const Key('library-panel')), findsNothing);
  }, skip: packlistenSkip != null);
}
