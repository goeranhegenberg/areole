// Screenshots der Extras wie in der Referenz nach build/shots/extras_*.png:
// Berechnungen (Eigenschaften-Tabelle + Register „Rechnen"), Brainstorming,
// Map-Teile, Index, Verknüpfte Maps, lange Texte + Zweig-Vorschläge –
// hell/dunkel, Desktop und Handy.
//
//   flutter test test/extras/extras_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/brainstorm/brainstorm_mode.dart';
import 'package:areole/features/formulas/formula_actions.dart';
import 'package:areole/features/formulas/formula_panel.dart';
import 'package:areole/features/index/index_view.dart';
import 'package:areole/features/index/linked_maps_view.dart';
import 'package:areole/features/library/branch_suggestions.dart';
import 'package:areole/features/library/library_view.dart';
import 'package:areole/features/library/map_parts.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../format/format_test_utils.dart';
import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  debugDisableShadows = false;
  await tester.pump();
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/extras_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

class _Device {
  const _Device(this.name, this.size, this.dpr);
  final String name;
  final Size size;
  final double dpr;
  bool get phone => size.width < 600;
}

const _desktop = _Device('desktop', Size(1440, 900), 1);
const _phone = _Device('phone', Size(390, 844), 2);

Future<Workspace> _pump(
  WidgetTester tester,
  _Device d, {
  required bool dark,
  MapDocument? doc,
  String? select,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final document =
      doc ?? MapDocument(map: SampleMaps.winterSweden(), title: 'Winter Schweden');
  if (select != null) {
    document.select(
      document.map.allTopics.firstWhere((t) => t.text == select).id,
    );
  }
  ws.openDocument(document);
  await tester.pumpWidget(
    RepaintBoundary(key: _shotKey, child: AreoleApp(workspace: ws)),
  );
  await _settle(tester);
  return ws;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Packliste mit Gewichten: Blätter von „Kleidung" und „Hygiene" wiegen
/// etwas, jede Ebene summiert (`[Gewicht]=SUM(Children[Gewicht])`).
MapDocument _weightedDoc() {
  final doc = MapDocument(
    map: SampleMaps.winterSweden(),
    title: 'Winter Schweden',
  );
  final weights = {
    '2 Unterhemden': '0.3',
    '2 T-Shirts': '0.4',
    'Pullover': '0.55',
    'Fleecejacke': '0.45',
    'Anorak': '0.9',
    '3 Unterhosen': '0.2',
    'Skihose': '0.8',
    'Jogginghose': '0.35',
    'Regenhose': '0.3',
    'Zahnbürste + Zahnpasta': '0.12',
    'Duschgel': '0.25',
    'Sonnencreme': '0.1',
  };
  for (final e in weights.entries) {
    final t = doc.map.allTopics.where((t) => t.text == e.key).firstOrNull;
    if (t != null) FormulaActions.setInputValue(doc, [t.id], 'Gewicht', e.value);
  }
  for (final name in ['Kleidung', 'Hygiene']) {
    final t = doc.map.allTopics.firstWhere((t) => t.text == name);
    FormulaActions.applyBranchRollup(doc, t.id, 'Gewicht');
  }
  return doc;
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
    SuggestionStore.useIsolate = false;
  });

  for (final d in [_desktop, _phone]) {
    for (final dark in [false, true]) {
      final suffix = '${d.name}_${dark ? 'dunkel' : 'hell'}';

      testWidgets('Berechnungen $suffix', (tester) async {
        final ws = await _pump(
          tester,
          d,
          dark: dark,
          doc: _weightedDoc(),
          select: 'Kleidung',
        );
        final tab = ws.current!;
        if (!d.phone) ws.sidebarPanel = kFormulaPanelId;
        final kleidung = tab.document.map.allTopics.firstWhere(
          (t) => t.text == 'Kleidung',
        );
        tab.canvas.centerOnTopic(kleidung.id);
        await _settle(tester);
        await _capture(tester, 'berechnungen_$suffix');
      }, skip: !_enabled);

      testWidgets('Brainstorming $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        final mode = BrainstormMode.of(tab)..start();
        await _settle(tester);
        for (final s in [
          'Thermoskanne',
          'Spikes für die Schuhe',
          'Ersatzbatterien',
          'Kartenspiel',
          'Wärmepads',
        ]) {
          mode.addIdea(s);
        }
        mode.addGroup('Draußen');
        mode.addIdea('Schneeschuhe');
        mode.addIdea('Stirnlampe rot');
        mode.groupId = null;
        mode.startTimer(const Duration(minutes: 5));
        await _settle(tester);
        mode.fitView(bottom: d.phone ? 330 : 270);
        await _settle(tester);
        await _capture(tester, 'brainstorming_$suffix');
        mode.stop();
        await _settle(tester);
      }, skip: !_enabled);

      testWidgets('Map-Teile $suffix', (tester) async {
        final tmp = Directory.systemTemp.createTempSync('areole_shots_parts');
        addTearDown(() => tmp.deleteSync(recursive: true));
        final src = SampleMaps.winterSweden();
        final kleidung = src.allTopics.firstWhere((t) => t.text == 'Hygiene');
        await tester.runAsync(
          () => MapPartLibrary.save(src, kleidung, dir: tmp, name: 'Hygiene'),
        );
        LibraryState.ownDirOverride = tmp;
        LibraryState.installedOverride = null;
        addTearDown(() {
          LibraryState.ownDirOverride = null;
          LibraryState.instance
            ..open = false
            ..entries = const []
            ..category = '';
        });
        final ws = await _pump(tester, d, dark: dark, select: 'Kleidung');
        await tester.runAsync(() async {
          LibraryState.instance.open = true;
          await LibraryState.instance.reload();
        });
        ws.sidebarOpen = false;
        await _settle(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await _settle(tester);
        await _capture(tester, 'map_teile_$suffix');
      }, skip: !_enabled);

      testWidgets('Index $suffix', (tester) async {
        final ws = await _pump(tester, d, dark: dark);
        final tab = ws.current!;
        ws.views.activate(tab, kIndexViewId);
        await _settle(tester);
        await _capture(tester, 'index_$suffix');
      }, skip: !_enabled);

      testWidgets('Lange Texte und Vorschläge $suffix', (tester) async {
        final tmp = Directory.systemTemp.createTempSync('areole_shots_sugg');
        addTearDown(() => tmp.deleteSync(recursive: true));
        for (final f in packlistFixtures()) {
          f.copySync(p.join(tmp.path, p.basename(f.path)));
        }
        final path = p.join(tmp.path, '2023_Dienstreise Hamburg.mmap');
        final map = MmapReader.read(File(path).readAsBytesSync());
        final doc = MapDocument(map: map, path: path);
        final kl = map.allTopics.firstWhere(
          (t) => t.text.trim().toLowerCase() == 'kleinigkeiten',
        );
        doc.select(kl.id);
        // Ein langer Text zeigt das Kürzen mit „…".
        final first = kl.children.first;
        first.text = 'Taschenmesser mit Säge, Schere und Korkenzieher – '
            'vorher schärfen und das kleine Etui nicht vergessen, sonst '
            'klappert es in der Seitentasche des Rucksacks';
        await tester.runAsync(() => SuggestionStore.instance.load(path));
        final ws = await _pump(tester, d, dark: dark, doc: doc);
        final tab = ws.current!;
        tab.canvas.centerOnTopic(kl.id);
        await _settle(tester);
        tab.canvas.setHover(first.id, null);
        await _settle(tester);
        await _capture(tester, 'lange_texte_vorschlaege_$suffix');
        SuggestionStore.instance.clear();
      }, skip: !_enabled || packlistenSkip != null);
    }
  }

  testWidgets('Verknüpfte Maps desktop_hell', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('areole_shots_links');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final names = [
      '2020_Island.mmap',
      '2021_Hohe Tatra.mmap',
      '2022_Ostseetour_Band.mmap',
      '2023_Dienstreise Hamburg.mmap',
    ];
    final paths = [
      for (final n in names) p.join(tmp.path, n),
    ];
    for (var i = 0; i < names.length; i++) {
      File(paths[i]).writeAsBytesSync(fixtureBytes(names[i]));
    }
    final map = SampleMaps.winterSweden();
    final branches = map.root.children;
    for (var i = 0; i < 3; i++) {
      branches[i].hyperlink = Hyperlink(url: names[i + 1], absolute: false);
    }
    branches[3].hyperlink = Hyperlink(url: 'Verschoben.mmap', absolute: false);
    final self = p.join(tmp.path, 'Winter Schweden.mmap');
    File(self).writeAsBytesSync(MmapWriter.write(map));
    final doc = MapDocument(map: MmapReader.read(File(self).readAsBytesSync()), path: self);
    final ws = await _pump(tester, _desktop, dark: false, doc: doc);
    ws.views.activate(ws.current!, kLinkedMapsViewId);
    await _settle(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await _settle(tester);
    await _capture(tester, 'verknuepfte_maps_desktop_hell');
  }, skip: !_enabled || packlistenSkip != null);
}
