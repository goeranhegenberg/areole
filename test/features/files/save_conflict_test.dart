// Speichern, wenn die Datei seit dem Öffnen von außen geändert wurde
// (z. B. im Referenzprogramm gespeichert): Rückfrage „Überschreiben · Als
// Kopie speichern · Abbrechen". Dazu: Vorschau mit echten Bildern.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/bin_images.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/files/format_dialogs.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/features/shell/core_commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/main.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_fonts.dart';

final _fixture = File(
  p.join('test', 'fixtures', 'referenz17', 'synthetisch.mmap'),
);

void main() {
  late Directory tmp;
  late String mapPath;
  late MapFileService service;

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_conflict_');
    mapPath = p.join(tmp.path, 'Liste.mmap');
    _fixture.copySync(mapPath);
    service = MapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'tester',
      ),
    );
  });

  tearDown(() {
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    MapFileHooks.onResolveSaveConflict = null;
    MapFileHooks.onConfirmSave = null;
    tmp.deleteSync(recursive: true);
  });

  (Workspace, FilesFeature) setupWorkspace() {
    final ws = createWorkspace();
    final f = registerFilesFeature(
      ws,
      service: service,
      lifecycle: false,
      quickFolders: false,
    );
    return (ws, f);
  }

  /// Fremdes Programm speichert die Datei (anderer Inhalt, neue Zeit).
  Future<void> changeOutside() async {
    final m = MmapReader.read(await File(mapPath).readAsBytes());
    m.root.text = 'Von außen';
    final f = await MmapFile.open(
      mapPath,
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'b2')),
        userName: 'x',
        writeLock: false,
      ),
    );
    await f.save(m);
    await File(mapPath)
        .setLastModified(DateTime.now().add(const Duration(seconds: 5)));
  }

  Future<BuildContext> pumpHost(WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    return ctx;
  }

  testWidgets('Dialog: Überschreiben · Als Kopie speichern · Abbrechen', (
    tester,
  ) async {
    final ctx = await pumpHost(tester);
    for (final (key, want) in [
      ('conflict-overwrite', SaveConflictChoice.overwrite),
      ('conflict-copy', SaveConflictChoice.saveCopy),
      ('conflict-cancel', SaveConflictChoice.cancel),
    ]) {
      final answer = showSaveConflictDialog(
        ctx,
        fileName: 'Liste.mmap',
        copyName: 'Liste (Kopie).mmap',
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('„Liste.mmap" wurde geändert'),
        findsOneWidget,
      );
      expect(find.textContaining('Liste (Kopie).mmap'), findsOneWidget);
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(await answer, want);
    }
  });

  /// Strg+S-Ablauf mit echtem Dateidienst; der Dialog wird durch [choose]
  /// ersetzt (Dialog selbst: Test oben). Liefert, ob nachgefragt wurde.
  Future<(bool asked, bool saved)> saveWith(
    WidgetTester tester,
    Workspace ws,
    MapDocument doc,
    SaveConflictChoice choose,
  ) async {
    final ctx = await pumpHost(tester);
    var asked = false;
    MapFileHooks.onResolveSaveConflict = (c, d, path) async {
      if (!await service.changedSinceOpen(path)) return path;
      asked = true;
      return switch (choose) {
        SaveConflictChoice.overwrite => path,
        SaveConflictChoice.saveCopy => MapFileService.copyPathFor(path),
        SaveConflictChoice.cancel => null,
      };
    };
    final saved = (await tester.runAsync(() => saveDocument(ws, doc, ctx)))!;
    return (asked, saved);
  }

  testWidgets('ohne Änderung von außen: keine Rückfrage', (tester) async {
    final (ws, f) = setupWorkspace();
    expect(
      MapFileHooks.onResolveSaveConflict,
      isNotNull,
      reason: 'FilesFeature hängt die Rückfrage ein',
    );
    final doc = (await tester.runAsync(() => ws.openPath(mapPath)))!.document;
    doc.setText(doc.map.root.id, 'Neu');
    final (asked, saved) = await saveWith(
      tester,
      ws,
      doc,
      SaveConflictChoice.cancel,
    );
    expect(asked, isFalse);
    expect(saved, isTrue);
    expect(MmapReader.read(File(mapPath).readAsBytesSync()).root.text, 'Neu');
    // Auch die echte Rückfrage des Features meldet keinen Konflikt.
    final ctx = await pumpHost(tester);
    expect(
      await tester.runAsync(() => f.resolveSaveConflict(ctx, doc, mapPath)),
      mapPath,
    );
    await tester.runAsync(service.closeAll);
  });

  testWidgets('geändert → „Als Kopie speichern" lässt die fremde Fassung '
      'stehen', (tester) async {
    final (ws, _) = setupWorkspace();
    final doc = (await tester.runAsync(() => ws.openPath(mapPath)))!.document;
    await tester.runAsync(changeOutside);
    doc.setText(doc.map.root.id, 'Meine Fassung');
    final (asked, saved) = await saveWith(
      tester,
      ws,
      doc,
      SaveConflictChoice.saveCopy,
    );
    expect(asked, isTrue);
    expect(saved, isTrue);
    final copy = p.join(tmp.path, 'Liste (Kopie).mmap');
    expect(doc.path, copy);
    expect(
      MmapReader.read(File(mapPath).readAsBytesSync()).root.text,
      'Von außen',
    );
    expect(
      MmapReader.read(File(copy).readAsBytesSync()).root.text,
      'Meine Fassung',
    );
    await tester.runAsync(service.closeAll);
  });

  testWidgets('geändert → Abbrechen speichert nichts, Überschreiben schon', (
    tester,
  ) async {
    final (ws, _) = setupWorkspace();
    final doc = (await tester.runAsync(() => ws.openPath(mapPath)))!.document;
    await tester.runAsync(changeOutside);
    doc.setText(doc.map.root.id, 'Meine Fassung');

    var (asked, saved) = await saveWith(
      tester,
      ws,
      doc,
      SaveConflictChoice.cancel,
    );
    expect((asked, saved), (true, false));
    expect(
      MmapReader.read(File(mapPath).readAsBytesSync()).root.text,
      'Von außen',
    );

    (asked, saved) = await saveWith(
      tester,
      ws,
      doc,
      SaveConflictChoice.overwrite,
    );
    expect((asked, saved), (true, true));
    expect(
      MmapReader.read(File(mapPath).readAsBytesSync()).root.text,
      'Meine Fassung',
    );
    // Danach gilt die Datei wieder als eigener Stand: keine Rückfrage.
    expect(
      await tester.runAsync(() => service.changedSinceOpen(mapPath)),
      isFalse,
    );
    await tester.runAsync(service.closeAll);
  });

  test('Kopie-Namen sind frei', () {
    File(p.join(tmp.path, 'Liste (Kopie).mmap')).writeAsStringSync('x');
    expect(
      p.basename(MapFileService.copyPathFor(mapPath)),
      'Liste (Kopie 2).mmap',
    );
  });

  testWidgets('Vorschau beim Speichern zeigt die echten Bilder', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final map = MmapReader.read(_fixture.readAsBytesSync());
      Future<int> orange(Uint8List png) async {
        final codec = await ui.instantiateImageCodec(png);
        final img = (await codec.getNextFrame()).image;
        final data = (await img.toByteData())!;
        var n = 0;
        for (var i = 0; i < data.lengthInBytes; i += 4) {
          // Bild-Zweig der Fixture: einfarbig orange (255, 165, 0).
          if (data.getUint8(i) > 240 &&
              (data.getUint8(i + 1) - 165).abs() < 12 &&
              data.getUint8(i + 2) < 20) {
            n++;
          }
        }
        return n;
      }

      final withImages = await renderPreviewPng(map);
      final placeholder = await renderMapPng(map, maxSize: kPreviewMaxSize);
      expect(await orange(withImages), greaterThan(0));
      expect(await orange(placeholder), 0);
    });
  });
}
