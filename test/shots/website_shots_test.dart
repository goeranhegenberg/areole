// Screenshots für die Projektseite areole.intsode.com nach
// build/shots/website/*.png – mit erfundenen Beispiel-Maps (Sommerfest im
// Gemeinschaftsgarten, Packliste für eine Radtour), keine echten Dateien.
//
//   flutter test test/shots/website_shots_test.dart --dart-define=SHOTS=true
//
// Danach verkleinert `tool/deploy_website.ps1` (bzw. `tool/website/build_site.py`)
// die Bilder zu WebP für die Seite.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/planning/plan_dates.dart';
import 'package:areole/features/planning/planning_feature.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

/// Fester „heute"-Tag der Beispiele (Planung).
final _today = DateTime(2027, 5, 10);

Topic _t(
  String text, {
  List<Topic> children = const [],
  List<String> icons = const [],
  int? progress,
  int? priority,
  DateTime? start,
  DateTime? due,
  int? days,
  List<String> resources = const [],
  List<String> tags = const [],
  bool milestone = false,
  bool collapsed = false,
}) {
  final t = Topic(id: newMmapId(), text: text, children: [...children])
    ..icons = [...icons]
    ..collapsed = collapsed;
  t.task
    ..percentage = progress
    ..priority = priority
    ..startDate = start
    ..dueDate = due
    ..durationMinutes = days == null ? null : days * 480
    ..resources = [...resources]
    ..milestone = milestone;
  t.tags = [...tags];
  return t;
}

DateTime _d(int month, int day) => DateTime(2027, month, day);

/// Erfundenes Projekt: Sommerfest im Gemeinschaftsgarten. Ohne [planning]
/// nur Zweige, Symbole, Priorität und Fortschritt (ruhigeres Titelbild).
MindMap gardenPartyMap({bool planning = true}) {
  final map = MmapTemplate.newMap(rootText: 'Sommerfest 2027');
  final ort = _t(
    'Ort & Termin',
    icons: [StockIcons.calendar],
    children: [
      _t('Samstag, 19. Juni', progress: 100),
      _t('Gemeinschaftsgarten', progress: 100),
      _t(
        'Schlechtwetter: Zelt leihen',
        progress: 50,
        priority: 2,
        start: _d(5, 17),
        due: _d(5, 21),
        days: 5,
        resources: ['Mia'],
        tags: ['In Arbeit'],
      ),
    ],
  );
  final essen = _t(
    'Essen & Trinken',
    children: [
      _t(
        'Grillgut bestellen',
        progress: 0,
        priority: 1,
        start: _d(6, 7),
        due: _d(6, 11),
        days: 5,
        resources: ['Jonas'],
        tags: ['Offen'],
      ),
      _t(
        'Salat-Buffet',
        progress: 25,
        resources: ['Lena'],
        tags: ['In Arbeit'],
      ),
      _t(
        'Getränke',
        progress: 0,
        start: _d(6, 14),
        due: _d(6, 16),
        days: 3,
        resources: ['Jonas'],
        tags: ['Offen'],
      ),
      _t(
        'Kuchen',
        progress: 100,
        icons: [StockIcons.smileyHappy],
        tags: ['Erledigt'],
      ),
    ],
  );
  final programm = _t(
    'Programm',
    children: [
      _t(
        'Live-Musik',
        progress: 75,
        priority: 1,
        start: _d(5, 10),
        due: _d(5, 28),
        days: 15,
        resources: ['Mia'],
        tags: ['In Arbeit'],
      ),
      _t('Kinderschminken', progress: 0, tags: ['Offen']),
      _t('Pflanzentausch', progress: 0, icons: [StockIcons.flagGreen]),
    ],
  );
  final helfer = _t(
    'Helfer',
    children: [
      _t(
        'Aufbau Freitag',
        progress: 0,
        start: _d(6, 18),
        due: _d(6, 18),
        days: 1,
        resources: ['Jonas', 'Lena'],
      ),
      _t('Kasse', progress: 0, resources: ['Lena']),
      _t('Abbau Sonntag', progress: 0),
    ],
  );
  final werbung = _t(
    'Werbung',
    icons: [StockIcons.megaphone],
    children: [
      _t(
        'Plakate drucken',
        progress: 100,
        start: _d(5, 3),
        due: _d(5, 7),
        days: 5,
        resources: ['Lena'],
        tags: ['Erledigt'],
      ),
      _t(
        'Newsletter',
        progress: 0,
        priority: 3,
        start: _d(5, 31),
        due: _d(6, 2),
        days: 3,
        resources: ['Mia'],
        tags: ['Offen'],
      ),
    ],
  );
  final fest = _t('Fest', milestone: true, start: _d(6, 19), due: _d(6, 19));
  final budget = _t(
    'Budget',
    icons: [StockIcons.euro],
    collapsed: true,
    children: [_t('Spenden'), _t('Zuschuss Stadtteil')],
  );
  map.root.children.addAll([ort, essen, programm, helfer, werbung, budget]);
  if (planning) {
    helfer.children.add(fest);
  } else {
    for (final t in map.allTopics) {
      t.task
        ..startDate = null
        ..dueDate = null
        ..durationMinutes = null
        ..resources = [];
      t.tags = [];
    }
  }

  // Notiz, Anmerkung, Umrandung, Verbindung.
  essen.children[1].notesXhtml =
      '<html xmlns="http://www.w3.org/1999/xhtml"><body><p>Jede Familie '
      'bringt eine Schüssel mit.</p></body></html>';
  programm.children[0].callouts.add(
    Topic(id: newMmapId(), text: 'Bühne bis 22 Uhr'),
  );
  map.boundaries.add(Boundary(topicId: essen.id));
  map.relationships.add(
    Relationship(
      id: newMmapId(),
      fromId: helfer.children[0].id,
      toId: ort.children[2].id,
      label: 'Zelt mit aufbauen',
    ),
  );
  return map;
}

/// Erfundene Packliste: eine Woche Radtour an der Ostsee.
MindMap bikeTripMap() {
  final map = MmapTemplate.newMap(rootText: 'Radtour Ostsee');
  Topic item(String text, int p) => _t(text, progress: p);
  map.root.children.addAll([
    _t(
      'Rad & Werkzeug',
      progress: 0,
      children: [
        item('Flickzeug', 100),
        item('Ersatzschlauch', 100),
        item('Minipumpe', 0),
        item('Kettenöl', 0),
        item('Schloss', 100),
      ],
    ),
    _t(
      'Kleidung',
      progress: 0,
      children: [
        item('Regenjacke', 100),
        item('Radhose', 0),
        item('Fleece', 0),
        item('Badesachen', 0),
        item('Mütze', 100),
      ],
    ),
    _t(
      'Zelten',
      progress: 0,
      children: [
        item('Zelt', 100),
        item('Isomatte', 0),
        item('Schlafsack', 0),
        item('Stirnlampe', 0),
      ],
    ),
    _t(
      'Küche',
      progress: 0,
      children: [item('Kocher', 0), item('Topf', 0), item('Kaffee', 100)],
    ),
    _t(
      'Dokumente',
      progress: 0,
      children: [
        item('Ausweis', 100),
        item('Fahrkarte', 0),
        item('Karte Küstenradweg', 0),
      ],
    ),
  ]);
  return map;
}

class _Device {
  const _Device(this.name, this.size, this.dpr);
  final String name;
  final Size size;
  final double dpr;
}

const _desktop = _Device('desktop', Size(1440, 900), 2);
const _phone = _Device('handy', Size(390, 844), 3);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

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
    image.dispose();
    final f = File('build/shots/website/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

Future<Workspace> _pump(
  WidgetTester tester,
  _Device d, {
  required MindMap map,
  required String title,
  bool dark = false,
  String? select,
  String? view,
}) async {
  SharedPreferences.setMockInitialValues({});
  PlanningClock.now = () => _today;
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final doc = MapDocument(map: map, title: title);
  doc.select(
    select == null
        ? map.root.id
        : map.allTopics.firstWhere((t) => t.text == select).id,
  );
  ws.openDocument(doc);
  if (view != null) ws.views.activate(ws.current!, view);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: AreoleApp(workspace: ws),
    ),
  );
  await _settle(tester);
  return ws;
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AreoleSpelling.enabled.value = false;
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';
    testWidgets('Map Desktop $mode', (tester) async {
      await _pump(
        tester,
        _desktop,
        map: gardenPartyMap(planning: false),
        title: 'Sommerfest 2027',
        dark: dark,
        select: 'Salat-Buffet',
      );
      await _capture(tester, 'map_desktop_$mode');
    }, skip: !_enabled);
  }

  testWidgets('Gantt Desktop', (tester) async {
    final ws = await _pump(
      tester,
      _desktop,
      map: gardenPartyMap(),
      title: 'Sommerfest 2027',
      select: 'Live-Musik',
      view: kGanttViewId,
    );
    ws.current!.canvas.fitToView();
    await _settle(tester);
    await _capture(tester, 'gantt_desktop_hell');
  }, skip: !_enabled);

  testWidgets('Kanban Desktop', (tester) async {
    await _pump(
      tester,
      _desktop,
      map: gardenPartyMap(),
      title: 'Sommerfest 2027',
      select: 'Live-Musik',
      view: kKanbanViewId,
    );
    await _capture(tester, 'kanban_desktop_hell');
  }, skip: !_enabled);

  testWidgets('Export-Dialog Desktop', (tester) async {
    final ws = await _pump(
      tester,
      _desktop,
      map: gardenPartyMap(planning: false),
      title: 'Sommerfest 2027',
    );
    final ctx = CommandContext(ws, tester.element(find.byType(Scaffold).first));
    ws.commands['export.dialog']!.run(ctx);
    await _settle(tester);
    await _capture(tester, 'export_desktop_hell');
  }, skip: !_enabled);

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';
    testWidgets('Packliste Handy $mode', (tester) async {
      await _pump(
        tester,
        _phone,
        map: bikeTripMap(),
        title: 'Radtour Ostsee',
        dark: dark,
      );
      await tester.tap(find.byKey(const Key('mobile-packing')));
      await _settle(tester);
      await _capture(tester, 'packen_handy_$mode');
    }, skip: !_enabled);
  }

  testWidgets('Map Handy', (tester) async {
    await _pump(
      tester,
      _phone,
      map: gardenPartyMap(planning: false),
      title: 'Sommerfest 2027',
    );
    await _capture(tester, 'map_handy_hell');
  }, skip: !_enabled);
}
