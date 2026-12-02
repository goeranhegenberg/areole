// Screenshots der Inhalte am Zweig (Notiz, Link-Dialog, Bild, formatierter
// Text, Tags) nach build/shots/inhalte_*.png – hell/dunkel, Desktop + Handy.
//
//   flutter test test/shots/content_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/design/icons/task_markers.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/content/content_commands.dart';
import 'package:areole/features/content/content_store.dart';
import 'package:areole/features/content/link_dialog.dart';
import 'package:areole/features/content/link_target.dart';
import 'package:areole/features/content/notes/notes_window.dart';
import 'package:areole/features/inspector/tags_panel.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/sidebar_panels.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

const _enabled = bool.fromEnvironment('SHOTS');
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  // Bilder (Image.memory, Bild am Zweig) in echter Zeit dekodieren lassen.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump();
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/shots/inhalte_$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}

/// Kleines „Foto" (Berge, Sonne, Zelt) als PNG für das Bild am Zweig.
Future<Uint8List> _photo() async {
  const w = 240.0, h = 160.0;
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  c.drawRect(
    const ui.Rect.fromLTWH(0, 0, w, h),
    ui.Paint()
      ..shader = ui.Gradient.linear(
        const ui.Offset(0, 0),
        const ui.Offset(0, h),
        [const ui.Color(0xFF7FC8EE), const ui.Color(0xFFE2F4FD)],
      ),
  );
  c.drawCircle(
    const ui.Offset(188, 42),
    18,
    ui.Paint()..color = const ui.Color(0xFFFFD27A),
  );
  ui.Path tri(double x, double base, double top, double hw) => ui.Path()
    ..moveTo(x - hw, base)
    ..lineTo(x, top)
    ..lineTo(x + hw, base)
    ..close();
  c.drawPath(
    tri(70, h, 40, 95),
    ui.Paint()..color = const ui.Color(0xFF4A90B8),
  );
  c.drawPath(
    tri(170, h, 62, 90),
    ui.Paint()..color = const ui.Color(0xFF1C4E66),
  );
  c.drawPath(
    tri(70, 66, 40, 20),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  c.drawRect(
    const ui.Rect.fromLTWH(0, 128, w, 32),
    ui.Paint()..color = const ui.Color(0xFFF1F4F6),
  );
  c.drawPath(
    tri(120, 140, 104, 26),
    ui.Paint()..color = const ui.Color(0xFFFF7600),
  );
  c.drawPath(
    tri(120, 140, 118, 7),
    ui.Paint()..color = const ui.Color(0xFF2E3338),
  );
  final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

const _richNote =
    '<html xmlns="http://www.w3.org/1999/xhtml">'
    '<p><b>Reiseapotheke</b> vor der Abfahrt prüfen – Ablaufdaten!</p>'
    '<ul><li>Ibuprofen 400</li><li>Pflaster und <span style="color:#d93025">Blasenpflaster</span></li>'
    '<li>Rettungsdecke</li></ul>'
    '<p>Liste der Apotheke: <a href="https://intsode.com">intsode.com</a></p>'
    '<ol><li>Rezept einlösen</li><li><i>Kühl lagern</i></li></ol>'
    '</html>';

/// Beispiel-Map mit allen Inhalten.
Future<MindMap> _contentMap(WidgetTester tester) async {
  final m = SampleMaps.winterSweden();
  Topic find(String text) => m.allTopics.firstWhere((t) => t.text == text);
  find('Medikamente').notesXhtml = _richNote;
  final photo = (await tester.runAsync(_photo))!;
  final binId = ContentStore.addBin(m, photo);
  find('Reisepass')
    ..image = TopicImage(binId: binId, width: 21, height: 14)
    ..imagePosition = ImagePosition.above;
  find('Stirnlampe')
    ..tags = ['Göran', 'Jaspal']
    ..fontRanges = [
      FontRange(from: 0, to: 5, font: FontSpec(bold: true, color: 0xFF009FE3)),
    ];
  find('Laptop')
    ..text = 'Laptop nur mit Ladekabel'
    ..fontRanges = [
      FontRange(from: 7, to: 9, font: FontSpec(italic: true)),
      FontRange(
        from: 15,
        to: 23,
        font: FontSpec(underline: true, color: 0xFFD93025),
      ),
    ]
    ..attachments = [
      Attachment(
        name: 'Garantie.pdf',
        binId: ContentStore.addBin(
          m,
          Uint8List.fromList(List.filled(42000, 1)),
        ),
      ),
    ];
  find('Smartphone').tags = ['Göran'];
  find('Skihose').properties = [
    CustomProperty(name: 'Gewicht', value: '0.9', type: 'number'),
    CustomProperty(name: 'Preis', value: '129.95', type: 'currency'),
    CustomProperty(
      name: 'Kaufdatum',
      value: '2024-11-02T00:00:00',
      type: 'date',
    ),
    CustomProperty(name: 'Gepackt', value: 'true', type: 'boolean'),
  ];
  find('Skihose').tags = ['Göran', 'Wäsche'];
  find('Fährticket Rostock–Trelleborg').hyperlink = Hyperlink(
    url: LinkTarget.topicUrl(find('Reisepass').id),
  );
  return m;
}

class _Device {
  const _Device(this.name, this.size, this.dpr);
  final String name;
  final Size size;
  final double dpr;
}

const _desktop = _Device('desktop', Size(1440, 900), 1);
const _phone = _Device('phone', Size(390, 844), 2);

Future<Workspace> _pump(
  WidgetTester tester,
  _Device d, {
  required bool dark,
  required MindMap map,
  String select = 'Medikamente',
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = d.size * d.dpr;
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);
  debugDisableShadows = false;
  final ws = createWorkspace();
  ws.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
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
  await tester.pump(const Duration(milliseconds: 600));
  // Bilder dekodieren (echte Zeit), danach neu zeichnen.
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pump();
  }
  return ws;
}

/// Ansicht auf einen Zweig zentrieren.
Future<void> _center(WidgetTester tester, Workspace ws, String text) async {
  final tab = ws.current!;
  final t = tab.document.map.allTopics.firstWhere((t) => t.text == text);
  tab.canvas.viewport.setScale(1);
  tab.canvas.centerOnTopic(t.id);
  await tester.pump();
}

CommandContext _ctx(WidgetTester tester, Workspace ws) =>
    CommandContext(ws, tester.element(find.byType(Scaffold).first));

/// Screenshot-Test: nur mit SHOTS=true, Schatten danach wieder aus
/// (Test-Invariante von flutter_test).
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

    _shot('Notiz in der Seitenleiste desktop $mode', (tester) async {
      final ws = await _pump(
        tester,
        _desktop,
        dark: dark,
        map: await _contentMap(tester),
      );
      ws.sidebarPanel = SidebarPanels.notes;
      await _center(tester, ws, 'Medikamente');
      ws.current!.canvas.setHoverIndicator((
        ws.current!.document.primaryId!,
        TopicIndicator.note,
      ));
      await tester.pump(const Duration(milliseconds: 300));
      await _capture(tester, 'notiz_desktop_$mode');
    });

    _shot('Notizenfenster desktop $mode', (tester) async {
      final ws = await _pump(
        tester,
        _desktop,
        dark: dark,
        map: await _contentMap(tester),
      );
      ws.sidebarPanel = SidebarPanels.link;
      NotesWindow.open(_ctx(tester, ws));
      await tester.pump(const Duration(milliseconds: 300));
      await _capture(tester, 'notizfenster_desktop_$mode');
      NotesWindow.close(ws);
      await tester.pump();
    });

    _shot('Link-Dialog desktop $mode', (tester) async {
      final ws = await _pump(
        tester,
        _desktop,
        dark: dark,
        map: await _contentMap(tester),
        select: 'Fährticket Rostock–Trelleborg',
      );
      final ctx = _ctx(tester, ws);
      showLinkDialog(
        ctx.context,
        doc: ws.current!.document,
        topicId: ws.current!.document.primaryId,
      );
      await tester.pumpAndSettle();
      await _capture(tester, 'link_dialog_zweig_desktop_$mode');
      await tester.tap(find.byKey(const Key('link-kind-file')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('link-file')),
        r'D:\Allgemein\Packlisten\Fähre_Buchung.pdf',
      );
      await tester.pumpAndSettle();
      await _capture(tester, 'link_dialog_datei_desktop_$mode');
    });

    _shot('Bild, Tags, Format, Link-Register desktop $mode', (tester) async {
      final ws = await _pump(
        tester,
        _desktop,
        dark: dark,
        map: await _contentMap(tester),
        select: 'Reisepass',
      );
      ws.sidebarPanel = SidebarPanels.link;
      await _center(tester, ws, 'Reisepass');
      await tester.pump(const Duration(milliseconds: 300));
      await _capture(tester, 'bild_desktop_$mode');
      final doc = ws.current!.document;
      doc.select(
        doc.map.allTopics
            .firstWhere((t) => t.text == 'Laptop nur mit Ladekabel')
            .id,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await _capture(tester, 'anhang_desktop_$mode');
      doc.select(doc.map.allTopics.firstWhere((t) => t.text == 'Skihose').id);
      ws.sidebarPanel = kTagsPanelId;
      await _center(tester, ws, 'Skihose');
      await tester.pump(const Duration(milliseconds: 300));
      await _capture(tester, 'tags_desktop_$mode');
    });

    _shot('Formatierter Text im Inline-Editor desktop $mode', (tester) async {
      final ws = await _pump(
        tester,
        _desktop,
        dark: dark,
        map: await _contentMap(tester),
        select: 'Laptop nur mit Ladekabel',
      );
      await _center(tester, ws, 'Laptop nur mit Ladekabel');
      final doc = ws.current!.document;
      doc.beginEdit(doc.primaryId!);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('inline-format-color')));
      await tester.pump(const Duration(milliseconds: 100));
      await _capture(tester, 'format_editor_desktop_$mode');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await _capture(tester, 'format_map_desktop_$mode');
    });

    _shot('Handy $mode', (tester) async {
      final ws = await _pump(
        tester,
        _phone,
        dark: dark,
        map: await _contentMap(tester),
        select: 'Reisepass',
      );
      await _center(tester, ws, 'Reisepass');
      ws.current!.canvas.viewport.setScale(1.1);
      ws.current!.canvas.centerOnTopic(ws.current!.document.primaryId!);
      await tester.pump(const Duration(milliseconds: 300));
      await _capture(tester, 'bild_phone_$mode');

      final doc = ws.current!.document;
      doc.select(
        doc.map.allTopics.firstWhere((t) => t.text == 'Medikamente').id,
      );
      await tester.pump();
      await runContentCommand(_ctx(tester, ws), ContentCommandIds.notes);
      await tester.pumpAndSettle();
      await _capture(tester, 'notiz_phone_$mode');
      Navigator.of(tester.element(find.byKey(const Key('note-editor-field'))))
          .pop();
      await tester.pumpAndSettle();

      showLinkDialog(
        _ctx(tester, ws).context,
        doc: doc,
        topicId: doc.primaryId,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('link-web')),
        'www.apotheken.de',
      );
      await tester.pumpAndSettle();
      await _capture(tester, 'link_dialog_phone_$mode');
    });
  }
}
