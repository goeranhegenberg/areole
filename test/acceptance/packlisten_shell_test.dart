// Abnahme: alle 50 Packlisten im echten Shell-Widget öffnen.
//
// Je Datei: rendert ohne Exception, keine Überlappung von Zweigen und ihren
// Inhalten (Rechteck-Kollisionstest), „Einpassen" zeigt die ganze Map im
// freien Bereich der Fläche. Mit `--dart-define=SHOTS=true` entstehen
// Screenshots typischer und ungewöhnlicher Packlisten in build/shots/abnahme_*.

import 'dart:io';

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/layout_checks.dart';
import '../support/shot_capture.dart';
import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

/// Typische Packlisten (Screenshot) und die ungewöhnlichsten (gefiltert
/// gespeichert, viele Callouts, sehr groß).
const _typical = [
  '2025_Winter_Schweden.mmap',
  '2024_Cat and Cow Festival.mmap',
  '2023_Rennsteiglauf.mmap',
  '2022_Teneriffa mit Elke.mmap',
  '2016_HILA_4 Tage.mmap',
  '2020_Island.mmap',
];

List<File> _fixtures() =>
    Directory(p.join('test', 'fixtures', 'packlisten'))
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.mmap'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

/// Tab schließen; die Datei-Schicht gibt den Lock in echter Zeit frei.
Future<void> closeTab(WidgetTester tester, Workspace ws, OpenMap tab) async {
  await tester.runAsync(() async {
    ws.closeTab(ws.tabs.indexOf(tab));
    await Future<void>.delayed(const Duration(milliseconds: 30));
  });
  await tester.pump();
}

/// Einpassen zeigt die ganze Map im freien Teil der Fläche.
List<String> fitProblems(WidgetTester tester, OpenMap tab, String name) {
  final canvasRect = tester.getRect(find.byType(MapCanvas));
  final shown = tab.canvas.viewport.toScreenRect(tab.canvas.layout.bounds);
  final out = <String>[];
  if (!(Offset.zero & canvasRect.size).inflate(1).contains(shown.topLeft) ||
      !(Offset.zero & canvasRect.size).inflate(1).contains(shown.bottomRight)) {
    out.add('$name: Einpassen zeigt nicht alles: $shown in ${canvasRect.size}');
  }
  for (final o in tab.canvas.obstacles) {
    // Die Map-Hülle darf eine Leiste nur dort berühren, wo keine Zweige sind:
    // geprüft wird jeder Zweig einzeln.
    for (final b in tab.canvas.layout.paintOrder) {
      final r = tab.canvas.viewport.toScreenRect(b.rect);
      if (r.overlaps(o)) {
        out.add('$name: „${b.topic.text}" liegt unter einer Leiste $o');
        break;
      }
    }
  }
  return out;
}

void main() {
  setUpAll(loadAppFonts);

  late Directory tmp;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_abnahme_');
  });
  tearDown(() {
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    // Windows hält Lock-/Backup-Dateien manchmal kurz offen (Virenscanner,
    // paralleler Testprozess) – Aufräumen darf den Test nicht scheitern lassen.
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // bleibt im Temp-Ordner liegen
    }
  });

  testWidgets('alle Packlisten: rendern, keine Überlappung, Einpassen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = MapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'tester',
      ),
      preview: (_) async => null,
    );
    final ws = createWorkspace();
    ws.themeMode = ThemeMode.light;
    registerFilesFeature(
      ws,
      service: service,
      lifecycle: false,
      quickFolders: false,
    );
    await tester.pumpWidget(shotApp(ws));

    final problems = <String>[];
    final stats =
        <
          String,
          ({
            int topics,
            int callouts,
            int rels,
            int bounds,
            bool filtered,
            double area,
          })
        >{};
    for (final f in _fixtures()) {
      final name = p.basename(f.path);
      final path = p.join(tmp.path, name);
      f.copySync(path);
      final tab = await tester.runAsync(() => ws.openPath(path));
      expect(tab, isNotNull, reason: name);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 600));
      final ex = tester.takeException();
      if (ex != null) problems.add('$name: Exception $ex');

      final layout = tab!.canvas.layout;
      problems.addAll(layoutCollisions(layout, label: name));

      // Einpassen: ganze Map im Sichtfenster, nichts unter schwebenden
      // Leisten (Filterleiste, Zoom …).
      problems.addAll(fitProblems(tester, tab, name));

      final map = tab.document.map;
      stats[name] = (
        topics: map.allTopics.length,
        callouts: map.allTopics.fold(0, (s, t) => s + t.callouts.length),
        rels: map.relationships.length,
        bounds: map.boundaries.length,
        filtered: map.allTopics.any((t) => t.hidden || t.faded),
        area: layout.bounds.width * layout.bounds.height,
      );
      if (_shots && _typical.contains(name)) {
        await captureApp(tester, 'abnahme_${name.replaceAll('.mmap', '')}');
      }
      await closeTab(tester, ws, tab);
    }

    // Die drei ungewöhnlichsten: größte Fläche, meiste Anmerkungen/Verbindungen,
    // gefiltert gespeichert.
    final byArea = stats.entries.toList()
      ..sort((a, b) => b.value.area.compareTo(a.value.area));
    final byExtras = stats.entries.toList()
      ..sort(
        (a, b) => (b.value.callouts + b.value.rels + b.value.bounds).compareTo(
          a.value.callouts + a.value.rels + a.value.bounds,
        ),
      );
    final filtered = stats.entries.where((e) => e.value.filtered).toList();
    final unusual = {
      byArea.first.key,
      byExtras.first.key,
      if (filtered.isNotEmpty) filtered.first.key,
    };
    debugPrint('Ungewöhnlich: $unusual');
    if (_shots) {
      for (final name in unusual) {
        final path = p.join(tmp.path, name);
        final tab = (await tester.runAsync(() => ws.openPath(path)))!;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
        await captureApp(tester, 'abnahme_x_${name.replaceAll('.mmap', '')}');
        await closeTab(tester, ws, tab);
      }
    }
    await tester.runAsync(service.closeAll);
    expect(stats.length, 50);
    expect(problems, isEmpty, reason: problems.take(60).join('\n'));
  }, skip: packlistenSkip != null);

  testWidgets('alle Packlisten am Handy (dunkel) und in der Gliederung', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = MapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'tester',
      ),
      preview: (_) async => null,
    );
    final ws = createWorkspace();
    ws.themeMode = ThemeMode.dark;
    registerFilesFeature(
      ws,
      service: service,
      lifecycle: false,
      quickFolders: false,
    );
    await tester.pumpWidget(shotApp(ws));
    final problems = <String>[];
    for (final f in _fixtures()) {
      final name = p.basename(f.path);
      final path = p.join(tmp.path, name);
      f.copySync(path);
      final tab = (await tester.runAsync(() => ws.openPath(path)))!;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final ex = tester.takeException();
      if (ex != null) problems.add('$name: Exception $ex');
      // Lesbare Startansicht: Hauptthema sichtbar, nicht unter einer Leiste.
      final root = tab.canvas.layout[tab.document.map.root.id]!;
      final r = tab.canvas.viewport.toScreenRect(root.rect);
      final area = Offset.zero & tab.canvas.viewport.size;
      if (!area.contains(r.center)) {
        problems.add('$name: Hauptthema nicht sichtbar $r');
      }
      for (final o in tab.canvas.obstacles) {
        if (o.overlaps(r)) problems.add('$name: Hauptthema unter Leiste');
      }
      // Gliederung derselben Map.
      ws.views.activate(tab, 'outline');
      await tester.pump(const Duration(milliseconds: 100));
      final ex2 = tester.takeException();
      if (ex2 != null) problems.add('$name: Gliederung $ex2');
      ws.views.activate(tab, 'map');
      await tester.pump(const Duration(milliseconds: 100));
      await closeTab(tester, ws, tab);
    }
    await tester.runAsync(service.closeAll);
    expect(problems, isEmpty, reason: problems.take(40).join(' | '));
  }, skip: packlistenSkip != null);
}
