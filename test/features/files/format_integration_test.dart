// Anbindung der Format-Pakete an die App (feat/integration):
//  · Nachbardateien (Freeplane-Bilder in `<map>_dateien/`), Mitkopieren bei
//    „Speichern unter" in einen anderen Ordner, Verlustliste ohne Nachbar-
//    dateien (Android/Web).
//  · Canvas-Vault: Datei-Knoten werden am Desktop Bilder bzw. Anhänge.
//  · Hinweise beim Öffnen (`MapFormat.openNotes`) als ausblendbares Banner.
//  · Text-Extras-Schalter (Mermaid/PlantUML) im Format-Dialog.

import 'dart:convert';
import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/disk_sidecars.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/files/map_file_service.dart';
import 'package:areole/features/web/web_file_service.dart';
import 'package:areole/format/canvas/canvas_format.dart';
import 'package:areole/format/formats.dart';
import 'package:areole/format/freeplane/freeplane_format.dart';
import 'package:areole/format/mmap/mmap_file.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/simplemind/simplemind_format.dart';
import 'package:areole/format/simplemind/smmx_model.dart';
import 'package:areole/format/textformats/mermaid_format.dart';
import 'package:areole/format/textformats/plantuml_format.dart';
import 'package:areole/format/xmind/xmind_format.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';

import '../../formats/_shared/format_test_kit.dart' show fullFeatureMap;
import '../../support/test_fonts.dart';

final _png = File('test/fixtures/freeplane/kaktus.png').readAsBytesSync();

Topic _byText(MindMap map, String text) =>
    map.allTopicsDeep.firstWhere((t) => t.text == text);

void main() {
  late Directory tmp;
  late MapFileService service;

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('areole_integration_');
    service = MapFileService(
      config: MmapFileConfig(
        backupDir: Directory(p.join(tmp.path, 'backups')),
        userName: 'tester',
      ),
      preview: (_) async => null,
    );
  });

  tearDown(() async {
    await service.closeAll();
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onCloseRequested = null;
    MapFileHooks.onPickSavePath = null;
    MapFileHooks.onConfirmSave = null;
    MapFileHooks.onPickSaveFormat = null;
    MapFileHooks.onConfirmExit = null;
    MapFileHooks.saveInPlace = null;
    MapFileHooks.autoSaveAllowed = null;
    MapFileHooks.defaultSaveExtension = null;
    tmp.deleteSync(recursive: true);
  });

  String inTmp(String name) => p.join(tmp.path, name);

  group('Nachbardateien (DiskSidecars)', () {
    test('liest relativ, file: und absolut; schreibt in <map>_dateien', () {
      final dir = Directory(inTmp('maps'))..createSync();
      File(p.join(dir.path, 'bild eins.png')).writeAsBytesSync(_png);
      final s = DiskSidecars(p.join(dir.path, 'Reise.mm'));
      expect(s.read('bild%20eins.png'), _png);
      expect(s.read('bild eins.png'), _png);
      expect(s.read(Uri.file(p.join(dir.path, 'bild eins.png')).toString()), _png);
      expect(s.read(p.join(dir.path, 'bild eins.png')), _png);
      expect(s.read('fehlt.png'), isNull);
      expect(s.readRelative, {'bild%20eins.png', 'bild eins.png'});

      final uri = s.write('bild-ID_1.png', _png);
      expect(uri, 'Reise_dateien/bild-ID_1.png');
      final f = File(p.join(dir.path, 'Reise_dateien', 'bild-ID_1.png'));
      expect(f.readAsBytesSync(), _png);
      // Gleiche Bytes: Datei bleibt unberührt.
      final before = f.lastModifiedSync();
      expect(s.write('bild-ID_1.png', _png), uri);
      expect(f.lastModifiedSync(), before);
    });

    test('kopiert gelesene Dateien in einen anderen Ordner, nie über ..', () {
      final a = Directory(inTmp('a'))..createSync();
      Directory(p.join(a.path, 'Reise_dateien')).createSync();
      File(p.join(a.path, 'Reise_dateien', 'x.png')).writeAsBytesSync(_png);
      File(inTmp('aussen.png')).writeAsBytesSync(_png);
      final from = DiskSidecars(p.join(a.path, 'Reise.mm'))
        ..read('Reise_dateien/x.png')
        ..read('../aussen.png');
      final to = DiskSidecars(inTmp(p.join('b', 'Reise.mm')));
      expect(from.copyReadFilesTo(to), 1);
      expect(File(inTmp(p.join('b', 'Reise_dateien', 'x.png'))).readAsBytesSync(), _png);
      expect(File(inTmp(p.join('aussen.png'))).existsSync(), isTrue);
      // Gleicher Ordner: nichts zu tun.
      expect(from.copyReadFilesTo(DiskSidecars(p.join(a.path, 'Kopie.mm'))), 0);
    });
  });

  group('Freeplane in der App', () {
    test('Bild neben der Map wird geladen und bei „Speichern unter" mitkopiert',
        () async {
      service.install();
      final dir = Directory(inTmp('quelle'))..createSync();
      final mm = p.join(dir.path, 'freeplane.mm');
      File('test/fixtures/freeplane/freeplane_1_13.mm').copySync(mm);
      File(p.join(dir.path, 'kaktus.png')).writeAsBytesSync(_png);

      final doc = await MapDocument.open(mm);
      final img = doc.map.allTopicsDeep.firstWhere((t) => t.image != null).image!;
      expect(doc.map.media!.read(img.binId), _png);
      expect(service.openNotesFor(mm), isEmpty);
      expect(service.lossesFor(doc, mm).map((l) => l.feature),
          isNot(contains(MapFeature.images)));

      final target = inTmp(p.join('ziel', 'kopie.mm'));
      Directory(p.dirname(target)).createSync();
      await doc.save(asPath: target);
      expect(File(inTmp(p.join('ziel', 'kaktus.png'))).readAsBytesSync(), _png);
      expect(File(target).readAsStringSync(), contains('URI="kaktus.png"'));

      final again = await MapDocument.open(target);
      expect(again.map.allTopicsDeep.where((t) => t.image != null), hasLength(1));
    });

    test('neues Bild landet in <map>_dateien, ohne Nachbardatei: Hinweis', () async {
      service.install();
      final mm = inTmp('Alles.mm');
      final doc = MapDocument(map: fullFeatureMap(), title: 'Alles');
      expect(service.lossesFor(doc, mm).map((l) => l.feature),
          isNot(contains(MapFeature.images)),
          reason: 'Desktop schreibt Bilder als Nachbardateien');
      await doc.save(asPath: mm);
      final files = Directory(inTmp('Alles_dateien')).listSync();
      expect(files, hasLength(1));
      expect(File(mm).readAsStringSync(),
          contains('URI="Alles_dateien/${p.basename(files.single.path)}"'));

      // Nachbardatei weg → beim Öffnen ein Hinweis, der Verweis bleibt.
      files.single.deleteSync();
      final again = await MapDocument.open(mm);
      expect(service.openNotesFor(mm).single,
          '1 Bild (Datei neben der Map) wird nicht angezeigt – der Verweis bleibt erhalten');
      again.mutate('x', () => again.map.root.text = 'Alles (geändert)');
      await again.save();
      expect(File(mm).readAsStringSync(), contains('URI="Alles_dateien/'));
    });

    test('Android/Web: keine Nachbardateien, Bilder auf der Verlustliste', () {
      final web = WebMapFileService(preview: (_) async => null);
      expect(web.supportsSidecars, isFalse);
      expect(web.sidecarsFor('browser://1/x.mm'), isNull);
      final doc = MapDocument(map: fullFeatureMap(), title: 'Alles');
      final lost = {
        for (final l in const FreeplaneFormat()
            .losses(doc.map, options: web.lossOptionsFor(doc, 'x.mm')))
          l.feature,
      };
      expect(lost, containsAll([MapFeature.images, MapFeature.attachments]));
      expect(service.supportsSidecars, isTrue);
      expect(service.sidecarsFor('content://x#/a.mm'), isNull,
          reason: 'SAF-Pfade haben keine Nachbardateien');
    });
  });

  group('Canvas-Vault', () {
    String canvas(Map<String, Object?> doc) => const JsonEncoder().convert(doc);
    final doc = {
      'nodes': [
        {'id': 'r', 'type': 'text', 'text': '# Garten', 'x': 0, 'y': 0, 'width': 200, 'height': 60},
        {'id': 'b', 'type': 'file', 'file': 'medien/kaktus.png', 'x': 300, 'y': -100, 'width': 200, 'height': 200},
        {'id': 'd', 'type': 'file', 'file': 'medien/plan.pdf', 'x': 300, 'y': 200, 'width': 200, 'height': 60},
        {'id': 'f', 'type': 'file', 'file': 'fehlt/weg.png', 'x': 300, 'y': 400, 'width': 200, 'height': 60},
        {'id': 'g', 'type': 'group', 'label': 'Lose', 'x': 2000, 'y': 2000, 'width': 50, 'height': 50},
      ],
      'edges': [
        {'id': 'e1', 'fromNode': 'r', 'toNode': 'b'},
        {'id': 'e2', 'fromNode': 'r', 'toNode': 'd'},
        {'id': 'e3', 'fromNode': 'r', 'toNode': 'f'},
      ],
    };

    test('Vault mit .obsidian über der Datei: Bilder und Anhänge', () async {
      service.install();
      final vault = Directory(inTmp('vault'))..createSync();
      Directory(p.join(vault.path, '.obsidian')).createSync();
      Directory(p.join(vault.path, 'medien')).createSync();
      File(p.join(vault.path, 'medien', 'kaktus.png')).writeAsBytesSync(_png);
      File(p.join(vault.path, 'medien', 'plan.pdf')).writeAsBytesSync([1, 2, 3]);
      final sub = Directory(p.join(vault.path, 'boards', 'garten'))
        ..createSync(recursive: true);
      final path = p.join(sub.path, 'garten.canvas');
      File(path).writeAsStringSync(canvas(doc));
      expect(canvasVaultOf(path), vault.path);

      final map = (await MapDocument.open(path)).map;
      expect(map.media!.read(_byText(map, 'kaktus').image!.binId), _png);
      expect(_byText(map, 'plan.pdf').attachments.single.name, 'plan.pdf');
      expect(_byText(map, 'weg.png').hyperlink?.url, 'fehlt/weg.png');
      expect(service.openNotesFor(path), [
        '1 Gruppe bleibt erhalten, wird aber nicht angezeigt',
        '1 Datei-Knoten erscheint als Link (Datei im Vault nicht gefunden)',
      ]);
    });

    test('ohne .obsidian: Ordner der Datei; Pfade aus dem Vault heraus nie', () async {
      service.install();
      final dir = Directory(inTmp('lose'))..createSync();
      Directory(p.join(dir.path, 'medien')).createSync();
      File(p.join(dir.path, 'medien', 'kaktus.png')).writeAsBytesSync(_png);
      final path = p.join(dir.path, 'garten.canvas');
      File(path).writeAsStringSync(canvas(doc));
      expect(canvasVaultOf(path), dir.path);
      File(inTmp('aussen.png')).writeAsBytesSync(_png);
      expect(canvasVaultResolver(path)('../aussen.png'), isNull);
      final map = (await MapDocument.open(path)).map;
      expect(_byText(map, 'kaktus').image, isNotNull);
      expect(_byText(map, 'plan.pdf').hyperlink, isNotNull,
          reason: 'fehlt im Ordner → Link');
    });

    test('ohne Auflöser (Android/Web): Datei-Knoten als Link mit Hinweis', () {
      final map = const CanvasFormat().read(utf8.encode(canvas(doc)));
      expect(_byText(map, 'kaktus.png').hyperlink, isNotNull);
      expect(const CanvasFormat().openNotes(map),
          contains('3 Datei-Knoten erscheinen als Link (Dateien im Vault nicht gefunden)'));
    });
  });

  group('Hinweise beim Öffnen', () {
    test('Standard: keine; XMind, Freeplane, SimpleMind, Canvas liefern sie', () {
      expect(const MermaidFormat().openNotes(MmapTemplate.newMap()), isEmpty);
      final xmind = const XmindFormat().read(
          File('test/fixtures/xmind/xmindparser_zen_2019.xmind').readAsBytesSync());
      expect(const XmindFormat().openNotes(xmind),
          contains('1 weiteres Blatt (Areole zeigt Blatt 1)'));

      final smmx = const SimplemindFormat()
          .read(File('test/fixtures/simplemind/gartenfest.smmx').readAsBytesSync());
      final src = sourceOf(smmx.source, smmxFormatId)! as SmmxMapSource;
      final mm = src.document.findAllElements('mindmap').first;
      // Gartenfest hat einen Gruppenrand (in SimpleMind angelegt).
      expect(const SimplemindFormat().openNotes(smmx),
          ['1 Gruppenrand bleibt erhalten, wird aber nicht angezeigt']);
      mm.findAllElements('node-groups').single.children
          .add(XmlElement(XmlName.parts('node-group')));
      mm.findAllElements('topic').first.children.add(XmlElement(XmlName.parts('voice-memo')));
      expect(const SimplemindFormat().openNotes(smmx), [
        '2 Gruppenränder bleiben erhalten, werden aber nicht angezeigt',
        '1 Sprachnotiz bleibt erhalten, wird aber nicht abgespielt',
      ]);
    });

    testWidgets('Banner über der Fläche, ausblendbar', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ws = createWorkspace();
      registerFilesFeature(ws, service: service, lifecycle: false, quickFolders: false);
      await tester.pumpWidget(AreoleApp(workspace: ws));
      final path = inTmp('zen.xmind');
      await tester.runAsync(() async {
        File('test/fixtures/xmind/xmindparser_zen_2019.xmind').copySync(path);
        await ws.openPath(path);
      });
      await tester.pumpAndSettle();
      final banner = find.byKey(const Key('banner-open-notes'));
      expect(banner, findsOneWidget);
      expect(find.descendant(of: banner, matching: find.textContaining('XMind: 1 weiteres Blatt')),
          findsOneWidget);
      await tester.tap(find.descendant(of: banner, matching: find.text('Ausblenden')));
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
    });
  });

  group('Text-Extras', () {
    final map = MmapTemplate.newMap(rootText: 'Plan');
    map.root.children.add(Topic(id: 'a', text: 'A')
      ..task.percentage = 50
      ..notesXhtml = '<html xmlns="http://www.w3.org/1999/xhtml"><p>Notiz</p></html>');

    test('Schalter wirkt auf Schreiben und Verlustliste', () {
      for (final f in [const MermaidFormat(), const PlantumlFormat()]) {
        expect(f.hasTextExtras, isTrue);
        expect(f.losses(map), isEmpty, reason: f.id);
        const off = MapWriteOptions(textExtras: false);
        final lost = {for (final l in f.losses(map, options: off)) l.feature};
        expect(lost, containsAll([MapFeature.progress, MapFeature.notes]), reason: f.id);
        final text = utf8.decode(f.write(map, options: off));
        expect(text, isNot(contains('areole:')), reason: f.id);
        expect(utf8.decode(f.write(map)), contains('areole:'), reason: f.id);
      }
      expect(const MermaidFormat(areoleComments: false).hasTextExtras, isFalse);
      expect(const FreeplaneFormat().hasTextExtras, isFalse);
    });

    testWidgets('Format-Dialog: Häkchen nur für Text-Formate, Verluste passen sich an',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ws = createWorkspace();
      final files = registerFilesFeature(ws,
          service: service, lifecycle: false, quickFolders: false);
      await tester.pumpWidget(AreoleApp(workspace: ws));
      final doc = MapDocument(map: map.deepCopy(), title: 'Plan');
      final chosen = files.pickSaveFormat(ws.navigatorKey.currentContext!, doc);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-format-extras')), findsNothing,
          reason: '.areole hat keine Zusatzdaten');
      final mermaid = find.byKey(const Key('save-format-mermaid'));
      await tester.ensureVisible(mermaid);
      await tester.tap(mermaid);
      await tester.pumpAndSettle();
      expect(find.descendant(of: mermaid, matching: find.text('Verlustfrei – alles bleibt erhalten')),
          findsOneWidget);
      final box = find.byKey(const Key('save-format-extras'));
      expect(find.text('Areole-Zusatzdaten als Kommentar mitschreiben'), findsOneWidget);
      await tester.ensureVisible(box);
      await tester.tap(box);
      await tester.pumpAndSettle();
      expect(find.descendant(of: mermaid, matching: find.textContaining('Verliert:')),
          findsOneWidget);
      await tester.tap(find.byKey(const Key('save-format-ok')));
      await tester.pumpAndSettle();
      expect(await chosen, 'mmd');
      expect(service.textExtrasFor(doc), isFalse);

      // Speichern nutzt den Schalter; die Verlustliste für Strg+S ebenso.
      final path = inTmp('Plan.mmd');
      service.install();
      await tester.runAsync(() => doc.save(asPath: path));
      expect(File(path).readAsStringSync(), isNot(contains('areole:')));
      expect(service.lossesFor(doc, path), isNotEmpty);
    });
  });
}
