// Weitere Exporte und Importe der Office-Welle: Bild als JPEG/BMP/GIF,
// Vektorbild EMF, Word-Import (.docx), Pack & Go und die interaktive
// HTML-Map. Dateien landen zum Ansehen in build/office_test/.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:areole/design/areole_theme.dart';
import 'package:areole/features/export/docx_export.dart';
import 'package:areole/features/export/html_interactive.dart';
import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/features/export/pack_and_go.dart';
import 'package:areole/format/formats.dart';
import 'package:areole/format/mmap/mmap_format.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/office/docx_format.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/map_image.dart';
import 'package:areole/render/raster_encode.dart';
import 'package:areole/render/vector/emf_writer.dart';
import 'package:areole/render/vector/scene_builder.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';
import '../format/full_map_builder.dart';
import '../support/test_fonts.dart';
import 'export_formats_test.dart' show fileAsset;

final _out = Directory('build/office_test');

Future<void> _save(String name, List<int> bytes) async {
  await _out.create(recursive: true);
  await File('${_out.path}/$name').writeAsBytes(bytes);
}

void main() {
  setUpAll(loadAppFonts);

  group('Bild', () {
    testWidgets('JPEG, BMP, GIF aus dem gerenderten PNG', (tester) async {
      await tester.runAsync(() async {
        final map = buildFullMap();
        final ex = MapExporter(map, loadAsset: fileAsset,
            pngRenderer: (m, r, t) => renderMapPng(m, maxSize: const Size(1600, 1000), pixelRatio: r, transparent: t));
        for (final (f, magic) in [
          (ExportFormat.jpeg, [0xFF, 0xD8]),
          (ExportFormat.bmp, [0x42, 0x4D]),
          (ExportFormat.gif, [0x47, 0x49]),
        ]) {
          final bytes = await ex.export(f, ExportOptions(pngScale: 1));
          expect(bytes.sublist(0, 2), magic, reason: f.name);
          final back = img.decodeImage(bytes)!;
          expect(back.width, greaterThan(100));
          await _save('feldtest.${f.extension}', bytes);
        }
        // Durchsichtig wird bei JPEG weiß gefüllt.
        final png = await renderMapPng(map, maxSize: const Size(400, 300), transparent: true);
        final jpg = img.decodeJpg(encodeRaster(png, RasterType.jpeg))!;
        final corner = jpg.getPixel(0, 0);
        expect(corner.r, greaterThan(245));
      });
    });
  });

  group('EMF', () {
    test('Kopf, Datensätze, Texte und Ende', () async {
      final map = buildFullMap();
      final ex = MapExporter(map, loadAsset: fileAsset);
      final bytes = await ex.export(ExportFormat.emf, ExportOptions());
      await _save('feldtest.emf', bytes);
      final recs = emfRecords(bytes);
      expect(recs.first.$1, 1, reason: 'EMR_HEADER');
      expect(recs.last, (14, 20), reason: 'EMR_EOF');
      final d = ByteData.sublistView(bytes);
      expect(d.getUint32(40, Endian.little), 0x464D4520);
      expect(d.getUint32(48, Endian.little), bytes.length);
      expect(d.getUint32(52, Endian.little), recs.length);
      expect(recs.fold<int>(0, (s, r) => s + r.$2), bytes.length);
      expect(recs.where((r) => r.$1 == 84).length, ex.scene().texts.length, reason: 'je Zeile ein EXTTEXTOUTW');
      expect(recs.any((r) => r.$1 == 81), isTrue, reason: 'Bild als DIB');
      for (final r in recs) {
        expect(r.$2 % 4, 0);
      }
    });

    test('Packliste als EMF', () async {
      final map = MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap'));
      final bytes = await MapExporter(map, loadAsset: fileAsset).export(ExportFormat.emf, ExportOptions());
      await _save('winter_2025.emf', bytes);
      expect(emfRecords(bytes).last.$1, 14);
    }, skip: packlistenSkip);
  });

  group('Word-Import', () {
    const docx = DocxFormat();

    test('eigener Word-Export kommt als gleiche Gliederung zurück', () {
      for (final f in packlistFixtures().take(15)) {
        final map = MmapReader.read(f.readAsBytesSync());
        final bytes = DocxExport.export(map);
        expect(MapFormats.instance.detect(bytes)?.id, 'docx');
        final back = docx.read(bytes, title: 'x');
        expect(back.root.text, map.root.text, reason: f.path);
        List<String> texts(MindMap m) {
          final out = <String>[];
          void walk(Topic t, int d) {
            out.add('$d:${t.text.trim().isEmpty ? '(ohne Text)' : t.text.replaceAll(RegExp(r'\s+'), ' ').trim()}');
            for (final c in t.children) {
              walk(c, d + 1);
            }
          }

          for (final c in [...m.root.children, ...m.floatingTopics]) {
            walk(c, 1);
          }
          return out;
        }

        final want = texts(map).where((s) => int.parse(s.split(':').first) <= 9).toList();
        expect(texts(back), want, reason: f.path);
        final done = map.allTopics.where((t) => t != map.root && t.task.percentage == 100).length;
        expect(back.allTopics.where((t) => t.task.percentage == 100).length, done, reason: f.path);
      }
    }, skip: packlistenSkip);

    test('Feldtest: Notizen, Links, Kästchen', () {
      final map = buildFullMap();
      final back = docx.read(DocxExport.export(map));
      final noted = map.allTopics.where((t) => t.notesXhtml != null && t != map.root).length;
      expect(back.allTopics.where((t) => t.notesXhtml != null).length, noted);
      final linked = map.allTopics.where((t) => t.hyperlink != null && t != map.root).length;
      expect(back.allTopics.where((t) => t.hyperlink != null).length, linked);
    });

    test('Word-Dokument aus Word (Überschriften, Fließtext, Liste, Tabelle)', () {
      final f = File('test/fixtures/docx/reiseplanung_word.docx');
      final map = docx.read(f.readAsBytesSync(), title: 'reiseplanung_word');
      expect(map.root.text, 'Reiseplanung Sommer');
      expect(map.root.children.map((t) => t.text), ['Vorbereitung', 'Unterwegs', 'Nach der Reise']);
      final vorb = map.root.children.first;
      expect(vorb.children.map((t) => t.text), ['Unterlagen', 'Gepäck']);
      expect(vorb.children[1].children.map((t) => t.text), ['Kleidung']);
      expect(vorb.notesXhtml, contains('Vier Wochen vorher anfangen'));
      final gep = vorb.children[1];
      expect(gep.notesXhtml, contains('• Rucksack'));
      expect(map.root.children[1].notesXhtml, contains('Tag | Ort'));
      expect(map.root.notesXhtml, contains('Einleitung'));
    });
  });

  group('Pack & Go', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('areole_pack_'));
    tearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } on FileSystemException {
        // Virenscanner – egal.
      }
    });

    test('Map und verknüpfte Dateien, Links relativ, fehlende bleiben', () async {
      final docs = Directory(p.join(tmp.path, 'Unterlagen'))..createSync();
      File(p.join(docs.path, 'Ticket.pdf')).writeAsBytesSync([1, 2, 3]);
      final other = Directory(p.join(tmp.path, 'anderswo'))..createSync();
      File(p.join(other.path, 'Ticket.pdf')).writeAsBytesSync([4, 5]);
      File(p.join(other.path, 'Karte.mmap')).writeAsBytesSync([6]);
      final mapPath = p.join(tmp.path, '2026_Reise.mmap');
      final map = MmapReader.read(beispielBytes('radtour_ostsee.mmap'));
      final kids = map.root.children;
      kids[0].hyperlink = Hyperlink(url: r'Unterlagen\Ticket.pdf', absolute: false);
      kids[1].hyperlink = Hyperlink(url: p.join(other.path, 'Ticket.pdf'));
      kids[2].hyperlink = Hyperlink(url: p.join(other.path, 'Karte.mmap'));
      kids[3].hyperlink = Hyperlink(url: 'https://example.org');
      map.root.hyperlink = Hyperlink(url: p.join(tmp.path, 'fehlt.docx'));
      File(mapPath).writeAsBytesSync(const MmapFormat().write(map));

      final links = PackAndGo.linkedFiles(map, mapPath: mapPath);
      expect(links.map((l) => l.zipName), containsAll(['Ticket.pdf', 'Ticket (2).pdf', 'Karte.mmap', 'fehlt.docx']));
      await PackAndGo.probe(links);
      expect(links.where((l) => l.size == null).map((l) => l.zipName), ['fehlt.docx']);

      final ex = MapExporter(map, mapName: '2026_Reise', mapPath: mapPath, loadAsset: fileAsset);
      final zip = await ex.export(ExportFormat.packAndGo, ExportOptions(packComment: 'Für Anna'));
      await _save('pack_and_go.zip', zip);
      final a = ZipDecoder().decodeBytes(zip);
      expect(a.files.first.name, '2026_Reise.mmap');
      expect(a.files.map((f) => f.name),
          containsAll(['Verknüpfte Dateien/Ticket.pdf', 'Verknüpfte Dateien/Ticket (2).pdf', 'Verknüpfte Dateien/Karte.mmap', 'Lies mich.txt']));
      expect(a.find('Verknüpfte Dateien/Ticket (2).pdf')!.readBytes(), [4, 5]);
      expect(utf8.decode(a.find('Lies mich.txt')!.readBytes()!), contains('fehlt.docx'));
      final packed = MmapReader.read(a.find('2026_Reise.mmap')!.readBytes()!);
      expect(packed.root.children[0].hyperlink!.url, 'Verknüpfte Dateien/Ticket.pdf');
      expect(packed.root.children[0].hyperlink!.absolute, isFalse);
      expect(packed.root.children[1].hyperlink!.url, 'Verknüpfte Dateien/Ticket (2).pdf');
      expect(packed.root.hyperlink!.url, p.join(tmp.path, 'fehlt.docx'), reason: 'fehlende Datei: Link bleibt');
      // Original-Map unverändert.
      expect(map.root.children[0].hyperlink!.url, r'Unterlagen\Ticket.pdf');
    });

    test('mit Kennwort (AES)', () async {
      final map = buildFullMap();
      final zip = await PackAndGo.build(map,
          mapFileName: 'Feldtest.areole',
          writeMap: (m) => MapFormats.instance.native.write(m),
          password: 'geheim');
      expect(() => ZipDecoder().decodeBytes(zip).files.first.readBytes(), throwsA(anything));
      final a = ZipDecoder().decodeBytes(zip, password: 'geheim');
      final back = MapFormats.instance.native.read(a.find('Feldtest.areole')!.readBytes()!);
      expect(back.root.text, map.root.text);
    });
  });

  group('HTML: interaktive Map', () {
    test('Gruppen je Zweig, Daten, eingeklappter Zustand', () {
      final map = buildFullMap();
      final collapsed = map.root.children.firstWhere((t) => t.children.isNotEmpty)..collapsed = true;
      final html = HtmlInteractiveExport.export(map);
      final json = RegExp(r'<script id="data" type="application/json">(.*?)</script>', dotAll: true)
          .firstMatch(html)!
          .group(1)!
          .replaceAll(r'<\/', '</');
      final data = jsonDecode(json) as Map<String, dynamic>;
      final topics = (data['t'] as List).cast<Map<String, dynamic>>();
      final visible = map.allTopics.where((t) => !t.hidden).length;
      expect(topics.length, greaterThanOrEqualTo(visible), reason: 'alles aufgeklappt gelayoutet');
      final c = topics.firstWhere((t) => t['t'] == collapsed.text);
      expect(c['c'], 1);
      expect(c['tg'], isNotNull);
      for (var i = 0; i < topics.length; i++) {
        expect(html, contains('id="t$i"'));
      }
      expect(html, isNot(contains('<script src')), reason: 'eine Datei, keine Abhängigkeiten');
    });

    test('Packlisten als interaktive Map', () async {
      for (final f in packlistFixtures().take(3)) {
        final map = MmapReader.read(f.readAsBytesSync());
        final bytes = await MapExporter(map, loadAsset: fileAsset)
            .export(ExportFormat.html, ExportOptions(htmlTemplate: HtmlTemplate.interactive));
        if (f == packlistFixtures().first) await _save('interaktiv_${p.basenameWithoutExtension(f.path)}.html', bytes);
        expect(utf8.decode(bytes), contains('window.areoleMap'));
      }
      final w = MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap'));
      await _save('interaktiv_winter_2025.html',
          await MapExporter(w, loadAsset: fileAsset).export(ExportFormat.html, ExportOptions(htmlTemplate: HtmlTemplate.interactive)));
      await _save('interaktiv_feldtest.html', HtmlInteractiveExport.bytes(buildFullMap()));
    }, skip: packlistenSkip);
  });

  test('Szene meldet Gruppen für jedes Element', () {
    final map = buildFullMap();
    final marks = <String>{};
    var covered = 0;
    final scene = SceneBuilder(
      palette: AreolePalette.light,
      onItems: (k, id, s, e) {
        marks.add(k);
        covered += e - s;
      },
    ).build(layoutMap(map), map);
    expect(marks, containsAll(['topic', 'connector', 'rel', 'boundary']));
    expect(covered, scene.items.length);
  });
}
