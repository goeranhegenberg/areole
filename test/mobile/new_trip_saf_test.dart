// „Neue Reise aus alter Reise" mit einer per Dateiauswahl (SAF) geöffneten
// Map: die alte Reise kommt aus dem Dokument, die neue Datei legt
// „Speichern unter" an (CLAUDE.md §7, früher PathNotFoundException).

import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/mobile/android_file_service.dart';
import 'package:areole/features/mobile/saf_path.dart';
import 'package:areole/features/templates/new_trip_dialog.dart';
import 'package:areole/features/templates/templates_feature.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/test_fonts.dart';
import 'fake_saf.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('SAF-Map: neue Reise per Speichern unter', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('areole_trip_saf_');
    final saf = FakeSafProvider();
    addTearDown(() {
      saf.dispose();
      MapFileHooks.onOpenRequested = null;
      MapFileHooks.onSaveRequested = null;
      MapFileHooks.onCloseRequested = null;
      MapFileHooks.onPickSavePath = null;
      tmp.deleteSync(recursive: true);
    });
    AndroidMapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'Areole',
        writeLock: false,
      ),
      preview: (_) async => null,
      inboxDir: () async => Directory(p.join(tmp.path, 'Eingang')),
    ).install();

    // Alte Reise mit Haken, per SAF geöffnet.
    final old = MmapReader.read(
      File('test/fixtures/beispiele/radtour_ostsee.mmap').readAsBytesSync(),
    );
    for (final t in old.allTopics.take(4)) {
      t.task.percentage = 100;
    }
    final done = old.allTopics.where((t) => t.task.percentage == 100).length;
    final uri = saf.add('2025_Radtour Ostsee.mmap', MmapWriter.write(old));
    final path = SafPath(uri, '2025_Radtour Ostsee.mmap').path;
    final doc = await tester.runAsync(() => MapDocument.open(path));
    // Wie `tripSources`: Dokument-Adressen kommen mit den Bytes der Map.
    final source = TripSource(path, liveBytes: MmapWriter.write(doc!.map));
    expect(source.isDocumentUri, isTrue);

    NewTripResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showNewTripDialog(
                context,
                sources: [source],
                saveElsewhere: (trip, name) =>
                    saveTripElsewhere(trip.map, name),
                now: DateTime(2026, 11, 19),
              );
            },
            child: const Text('los'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('los'));
    await tester.pumpAndSettle();
    expect(find.text('2026_Radtour Ostsee.mmap'), findsOneWidget);
    expect(find.textContaining('Speichern unter'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('trip.create')));
      for (var i = 0; i < 40 && result == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    final created = SafPath.tryParse(result!.path)!;
    expect(created.name, '2026_Radtour Ostsee.mmap');
    final map = MmapReader.read(saf.files[created.uri]!);
    expect(map.allTopics.every((t) => (t.task.percentage ?? 0) == 0), isTrue);
    expect(result!.resetCount, greaterThanOrEqualTo(4));
    // Die alte Reise bleibt unverändert.
    expect(
      MmapReader.read(saf.files[uri]!).allTopics
          .where((t) => t.task.percentage == 100),
      hasLength(done),
    );
  });
}
