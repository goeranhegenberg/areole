// Screenshots des Bereichs „Eingabe“ nach build/shots/eingabe_*.png –
// Kontextleiste, Symbole (mehrere Links, Kommentar, Erinnerung,
// Beschriftung), Dialoge, Tab-Kontextmenü; hell/dunkel, Desktop + Handy.
//
//   flutter test test/shots/input_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/design/icons/task_markers.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/input/input_dialogs.dart';
import 'package:areole/features/input/input_feature.dart';
import 'package:areole/features/input/input_ids.dart';
import 'package:areole/features/input/input_indicators.dart';
import 'package:areole/features/input/shortcut_help.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pump();
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/eingabe_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}

/// Beispiel-Map mit allen Eingabe-Elementen.
MindMap _map() {
  final m = SampleMaps.winterSweden();
  Topic find(String text) => m.allTopics.firstWhere((t) => t.text == text);
  find('Anorak')
    ..comments = [
      TopicComment(
        text: 'Imprägnieren!',
        dateTime: DateTime(2026, 11, 19, 9, 30),
        author: 'Göran',
      ),
    ]
    ..reminder = TopicReminder(
      due: DateTime(2026, 11, 28, 18),
      subject: 'Anorak imprägnieren',
      leadMinutes: 60,
    );
  find('Fährticket Rostock–Trelleborg').moreLinks = [
    Hyperlink(url: r'D:\Reisen\Fähre_Buchung.pdf', id: 'x1'),
    Hyperlink(url: 'mailto:buchung@example.org', id: 'x2'),
  ];
  find('Dokumente').label = 'Dokumente';
  return m;
}

class _Device {
  const _Device(this.size, this.dpr);
  final Size size;
  final double dpr;
}

const _desktop = _Device(Size(1440, 900), 1);
const _phone = _Device(Size(390, 844), 2);

Future<Workspace> _pump(
  WidgetTester tester,
  _Device d, {
  required bool dark,
  String select = 'Hygiene',
}) async {
  SharedPreferences.setMockInitialValues({});
  ReminderWatcher.timersEnabled = false;
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  debugDisableShadows = false;
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
  final map = _map();
  final doc = MapDocument(map: map, title: 'Winter Schweden');
  doc.select(map.allTopics.firstWhere((t) => t.text == select).id);
  ws.openDocument(doc);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: AreoleApp(workspace: ws),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
  return ws;
}

Future<void> _center(
  WidgetTester tester,
  Workspace ws,
  String text, {
  double scale = 1,
}) async {
  final tab = ws.current!;
  final t = tab.document.map.allTopics.firstWhere((t) => t.text == text);
  tab.canvas.viewport.setScale(scale);
  tab.canvas.centerOnTopic(t.id);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

CommandContext _ctx(WidgetTester tester, Workspace ws) =>
    CommandContext(ws, tester.element(find.byType(Scaffold).first));

void _shot(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    debugDisableShadows = true;
  }, skip: !_enabled);
}

void main() {
  setUpAll(loadAppFonts);

  for (final dark in [false, true]) {
    final mode = dark ? 'dunkel' : 'hell';

    _shot('Kontextleiste und Symbole desktop $mode', (tester) async {
      final ws = await _pump(tester, _desktop, dark: dark, select: 'Anorak');
      await _center(tester, ws, 'Anorak', scale: 1.3);
      await _capture(tester, 'kontextleiste_desktop_$mode');
      final doc = ws.current!.document;
      doc.select(
        doc.map.allTopics
            .firstWhere((t) => t.text == 'Fährticket Rostock–Trelleborg')
            .id,
      );
      await _center(tester, ws, 'Fährticket Rostock–Trelleborg', scale: 1.3);
      await _capture(tester, 'links_beschriftung_desktop_$mode');
    });

    _shot('Dialoge desktop $mode', (tester) async {
      final ws = await _pump(tester, _desktop, dark: dark, select: 'Anorak');
      final ctx = _ctx(tester, ws);
      ws.commands[InputIds.reminder]!.run(ctx);
      await tester.pumpAndSettle();
      await _capture(tester, 'erinnerung_dialog_desktop_$mode');
      Navigator.of(tester.element(find.byType(Dialog))).pop();
      await tester.pumpAndSettle();

      showDateTimeDialog(ctx.context, now: DateTime(2026, 11, 19, 15, 42));
      await tester.pumpAndSettle();
      await _capture(tester, 'datum_dialog_desktop_$mode');
      Navigator.of(tester.element(find.byType(Dialog))).pop();
      await tester.pumpAndSettle();

      showPasteSpecialDialog(
        ctx.context,
        available: PasteSpecial.values.toSet()..remove(PasteSpecial.image),
      );
      await tester.pumpAndSettle();
      await _capture(tester, 'inhalte_einfuegen_desktop_$mode');
      Navigator.of(tester.element(find.byType(Dialog))).pop();
      await tester.pumpAndSettle();

      final t = ws.current!.document.primary!;
      showReminderAlert(
        ctx.context,
        DueReminder(
          mapTitle: 'Winter Schweden',
          topicId: t.id,
          topicText: t.text,
          reminder: t.reminder!,
        ),
        now: DateTime(2026, 11, 29, 8),
      );
      await tester.pumpAndSettle();
      await _capture(tester, 'erinnerung_meldung_desktop_$mode');
      Navigator.of(tester.element(find.byType(Dialog))).pop();
      await tester.pumpAndSettle();

      showShortcutHelp(ctx);
      await tester.pumpAndSettle();
      await _capture(tester, 'tastenkuerzel_desktop_$mode');
      Navigator.of(tester.element(find.byType(Dialog))).pop();
      await tester.pumpAndSettle();

      ws.commands[InputIds.fillColor]!.run(ctx);
      await tester.pumpAndSettle();
      await _capture(tester, 'fuellfarbe_desktop_$mode');
    });

    _shot('Tab-Kontextmenü desktop $mode', (tester) async {
      final ws = await _pump(tester, _desktop, dark: dark);
      ws.newMap();
      ws.newMap();
      ws.activate(0);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(
        find.byKey(const Key('tab-0')),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await _capture(tester, 'tab_menue_desktop_$mode');
      await tester.tapAt(const Offset(700, 400));
      await tester.pumpAndSettle();
      // Link-Liste mehrerer Links (mit „Nach oben" / „Entfernen").
      final fahrt = ws.current!.document.map.allTopics
          .firstWhere((t) => t.text == 'Fährticket Rostock–Trelleborg');
      InputIndicators.onTap(
        _ctx(tester, ws),
        fahrt,
        TopicIndicator.links,
        const Offset(600, 300),
      );
      await tester.pumpAndSettle();
      await _capture(tester, 'links_menue_desktop_$mode');
      await tester.tapAt(const Offset(100, 800));
      await tester.pumpAndSettle();
      // Ziehen: Einfügestrich sichtbar.
      final g = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('tab-0'))),
      );
      await g.moveBy(const Offset(20, 0));
      await tester.pump();
      await g.moveTo(
        tester.getCenter(find.byKey(const Key('tab-2'))) + const Offset(30, 0),
      );
      await tester.pump();
      await _capture(tester, 'tab_ziehen_desktop_$mode');
      await g.up();
      await tester.pumpAndSettle();
    });

    _shot('Handy $mode', (tester) async {
      final ws = await _pump(tester, _phone, dark: dark, select: 'Anorak');
      await _center(tester, ws, 'Anorak', scale: 1);
      await _capture(tester, 'symbole_phone_$mode');
      ws.commands[InputIds.reminder]!.run(_ctx(tester, ws));
      await tester.pumpAndSettle();
      await _capture(tester, 'erinnerung_dialog_phone_$mode');
      Navigator.of(tester.element(find.byType(Dialog))).pop();
      await tester.pumpAndSettle();
      // Menüs erscheinen auf dem Handy als Bottom-Sheet.
      ws.commands[InputIds.fillColor]!.run(_ctx(tester, ws));
      await tester.pumpAndSettle();
      await _capture(tester, 'fuellfarbe_phone_$mode');
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pumpAndSettle();
      final fahrt = ws.current!.document.map.allTopics
          .firstWhere((t) => t.text == 'Fährticket Rostock–Trelleborg');
      InputIndicators.onTap(
        _ctx(tester, ws),
        fahrt,
        TopicIndicator.links,
        const Offset(200, 400),
      );
      await tester.pumpAndSettle();
      await _capture(tester, 'links_menue_phone_$mode');
    });
  }
}
