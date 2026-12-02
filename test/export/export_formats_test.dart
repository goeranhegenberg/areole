// Export-Formate: Dateien sind gültig (PDF lesbar, DOCX entpackbar mit
// gültigem XML, SVG parsebar, CSV/HTML vollständig) – mit echten Packlisten
// und der Feldtest-Map. Die Ausgaben liegen danach in build/export_test/
// (zum Ansehen: PDF-Seiten per pdftoppm, SVG im Browser).

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:areole/document/sample_maps.dart';
import 'package:areole/features/export/csv_export.dart';
import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/features/export/outline_model.dart';
import 'package:areole/features/export/print_settings.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/vector/scene_builder.dart';
import 'package:areole/render/vector/vector_scene.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../format/format_test_utils.dart';
import '../format/full_map_builder.dart';
import '../support/test_fonts.dart';

Future<ByteData> fileAsset(String asset) async {
  final b = await File(asset).readAsBytes();
  return ByteData.view(b.buffer);
}

final _out = Directory('build/export_test');

Future<void> _save(String name, Uint8List bytes) async {
  await _out.create(recursive: true);
  await File('${_out.path}/$name').writeAsBytes(bytes);
}

MindMap _fixture(String name) => MmapReader.read(fixtureBytes(name));

void main() {
  setUpAll(loadAppFonts);

  group('Vektorszene', () {
    test('enthält alle Thementexte als echte Textzeilen', () {
      final map = SampleMaps.winterSweden();
      final ex = MapExporter(map, loadAsset: fileAsset);
      final scene = ex.scene();
      final texts = scene.texts.map((t) => t.text).join(' ');
      for (final t in ex.layout.paintOrder) {
        for (final word in t.topic.text.split(RegExp(r'\s+'))) {
          if (word.isEmpty) continue;
          expect(texts, contains(word), reason: 'Text „${t.topic.text}" fehlt');
        }
      }
      expect(scene.items.whereType<VShape>(), isNotEmpty);
      expect(scene.bounds.contains(ex.layout.bounds.center), isTrue);
    });

    test('Umbruch: lange Texte ergeben mehrere Zeilen in der Breite', () {
      final lines = SceneBuilder.textLines(
        'Ein sehr langer Thementext, der sicher umbrochen werden muss',
        const TopicTextStyle(fontSize: 14),
        const Color(0xFF000000),
        120,
        Offset.zero,
      );
      expect(lines.length, greaterThan(1));
      expect(lines.map((l) => l.text).join(' '),
          'Ein sehr langer Thementext, der sicher umbrochen werden muss');
      for (final l in lines) {
        expect(l.width, lessThanOrEqualTo(121));
      }
    });
  });

  group('SVG', () {
    test('ist gültiges XML mit Texten und viewBox', () async {
      final map = _fixture('2025_Winter_Schweden.mmap');
      final ex = MapExporter(map, mapName: '2025_Winter_Schweden', loadAsset: fileAsset);
      final bytes = await ex.export(ExportFormat.svg, ExportOptions());
      await _save('winter_2025.svg', bytes);
      final doc = XmlDocument.parse(utf8.decode(bytes));
      final svg = doc.rootElement;
      expect(svg.name.local, 'svg');
      expect(svg.getAttribute('viewBox'), isNotNull);
      final texts = svg.findAllElements('text').map((e) => e.innerText).toList();
      expect(texts, contains(map.root.text));
      expect(svg.findAllElements('path').length, greaterThan(50));
    }, skip: packlistenSkip);

    test('Feldtest-Map (Bild, Notiz, Beziehung, Umrandung) – transparent', () async {
      final ex = MapExporter(buildFullMap(), loadAsset: fileAsset);
      final bytes = await ex.export(ExportFormat.svg,
          ExportOptions(background: SceneBackground.transparent));
      await _save('feldtest.svg', bytes);
      final svg = XmlDocument.parse(utf8.decode(bytes)).rootElement;
      expect(svg.findAllElements('image'), isNotEmpty);
      expect(svg.findElements('rect'), isEmpty, reason: 'kein Hintergrund');
    });
  });

  group('PDF', () {
    test('eine Seite, eingepasst, mit Text', () async {
      final map = _fixture('2025_Winter_Schweden.mmap');
      final ex = MapExporter(map, mapName: '2025_Winter_Schweden', loadAsset: fileAsset);
      final o = ExportOptions(print: PrintSettings.forMap(map));
      o.print.pagesWide = 1;
      o.print.pagesTall = 1;
      final bytes = await ex.export(ExportFormat.pdf, o);
      await _save('winter_2025.pdf', bytes);
      _expectPdf(bytes);
      expect(_pdfPageCount(bytes), 1);
    }, skip: packlistenSkip);

    test('gekachelt 2×1 und mit Gliederung + Notizen', () async {
      final map = buildFullMap();
      final ex = MapExporter(map, mapName: 'Feldtest', loadAsset: fileAsset);
      final o = ExportOptions()
        ..print.pagesWide = 2
        ..print.pagesTall = 1
        ..print.includeOutline = true
        ..print.header = true
        ..print.pageNumbers = true;
      final bytes = await ex.export(ExportFormat.pdf, o);
      await _save('feldtest_kacheln.pdf', bytes);
      _expectPdf(bytes);
      // 2 Kachelseiten + mindestens eine Gliederungsseite.
      expect(_pdfPageCount(bytes), greaterThanOrEqualTo(3));
    });

    test('große Packliste: Gliederung über mehrere Seiten', () async {
      final map = _fixture('2025_Winter_Schweden_Alle.mmap');
      final ex = MapExporter(map, mapName: 'Alle', loadAsset: fileAsset);
      final o = ExportOptions()..print.includeOutline = true;
      final bytes = await ex.export(ExportFormat.pdf, o);
      await _save('winter_alle_gliederung.pdf', bytes);
      expect(_pdfPageCount(bytes), greaterThan(2));
    }, skip: packlistenSkip);
  });

  group('Word', () {
    test('DOCX ist ein ZIP mit gültigem XML und Überschriften', () async {
      final map = _fixture('2024_Winter_Schweden.mmap');
      final ex = MapExporter(map, mapName: '2024_Winter_Schweden', loadAsset: fileAsset);
      final bytes = await ex.export(ExportFormat.docx, ExportOptions());
      await _save('winter_2024.docx', bytes);
      final zip = ZipDecoder().decodeBytes(bytes);
      final names = zip.files.map((f) => f.name).toSet();
      expect(names, containsAll(['[Content_Types].xml', '_rels/.rels',
          'word/document.xml', 'word/styles.xml', 'docProps/core.xml']));
      for (final f in zip.files.where((f) => f.isFile)) {
        XmlDocument.parse(utf8.decode(f.content as List<int>));
      }
      final doc = XmlDocument.parse(
          utf8.decode(zip.findFile('word/document.xml')!.content as List<int>));
      final styles = doc.findAllElements('w:pStyle')
          .map((e) => e.getAttribute('w:val')).toSet();
      expect(styles, containsAll(['Title', 'Heading1', 'Heading2']));
      final text = doc.findAllElements('w:t').map((e) => e.innerText).join('|');
      expect(text, contains(map.root.children.first.text));
    }, skip: packlistenSkip);

    test('Feldtest: Notizen und Markierungen als Text', () async {
      final map = buildFullMap();
      final bytes = await MapExporter(map, loadAsset: fileAsset)
          .export(ExportFormat.docx, ExportOptions());
      await _save('feldtest.docx', bytes);
      final zip = ZipDecoder().decodeBytes(bytes);
      final xml = utf8.decode(zip.findFile('word/document.xml')!.content as List<int>);
      expect(xml, contains('Priorität 2'));
      expect(xml, contains('50 %'));
      expect(xml, contains('w:val="Notes"'));
    });
  });

  group('HTML, CSV, Text', () {
    test('HTML: eine Datei, aufklappbar, mit Map-SVG', () async {
      final map = _fixture('2025_Winter_Schweden.mmap');
      final bytes = await MapExporter(map, loadAsset: fileAsset)
          .export(ExportFormat.html, ExportOptions());
      await _save('winter_2025.html', bytes);
      final html = utf8.decode(bytes);
      expect(html, startsWith('<!DOCTYPE html>'));
      expect(html, contains('<details'));
      expect(html, contains('<svg'));
      expect(RegExp(r'<(link|script) [^>]*src=').hasMatch(html), isFalse,
          reason: 'keine externen Abhängigkeiten');
      for (final t in map.root.children) {
        expect(html, contains(t.text.replaceAll('&', '&amp;')));
      }
    }, skip: packlistenSkip);

    test('CSV: Kopfzeile + eine Zeile je Aufgabe, Excel-tauglich', () async {
      final map = _fixture('2025_Winter_Schweden.mmap');
      final bytes = await MapExporter(map, loadAsset: fileAsset)
          .export(ExportFormat.csv, ExportOptions());
      await _save('winter_2025.csv', bytes);
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      final lines = utf8.decode(bytes.sublist(3)).trim().split('\r\n');
      expect(lines.first, CsvExport.header.join(';'));
      final tasks = taskEntries(buildOutline(map)).where((e) => e.level > 0).length;
      expect(lines.length - 1, tasks);
    }, skip: packlistenSkip);

    test('Markdown/OPML/Text über die Format-Fassade', () async {
      final map = _fixture('2024_Winter_Schweden.mmap');
      final ex = MapExporter(map, loadAsset: fileAsset);
      for (final f in [ExportFormat.markdown, ExportFormat.opml, ExportFormat.text]) {
        final bytes = await ex.export(f, ExportOptions());
        await _save('winter_2024.${f.extension}', bytes);
        expect(utf8.decode(bytes), contains(map.root.children.first.text));
      }
    }, skip: packlistenSkip);
  });

  group('Seiteneinrichtung aus der .mmap-Datei', () {
    test('PrintingOptions der Datei werden übernommen', () {
      final map = _fixture('2025_Winter_Schweden.mmap');
      final s = PrintSettings.forMap(map);
      expect(s.fromFile, isTrue);
      expect(s.footer, isTrue);
      expect(s.footerText, contains('&{MAP_NAME}'));
    }, skip: packlistenSkip);

    test('Platzhalter werden ersetzt, leere Felder verschwinden', () {
      final map = MindMap(root: Topic(id: 'r', text: 'Reise'));
      final text = expandPlaceholders(
          '&{MAP_NAME} - &{MODIFICATION_DATE} - &{AUTHOR_NAME}', map,
          mapName: '2025_Reise');
      expect(text, '2025_Reise');
      map.metadata.author = 'Göran';
      map.metadata.modified = DateTime(2025, 4, 10);
      expect(
          expandPlaceholders(
              '&{MAP_NAME} - &{MODIFICATION_DATE} - &{AUTHOR_NAME}', map,
              mapName: 'X'),
          'X - 10.04.2025 - Göran');
    });

    test('Herstellername als Autor erscheint nicht in der Fußzeile', () {
      final map = _fixture('2025_Winter_Schweden.mmap');
      final s = PrintSettings.forMap(map);
      final text = expandPlaceholders(s.footerText, map, mapName: 'X');
      expect(text.toLowerCase(), isNot(contains('mind' 'jet')));
      expect(text.toLowerCase(), isNot(contains('mind' 'manager')));
      map.metadata.author = 'Mind' 'jet';
      expect(map.metadata.displayAuthor, isNull);
      expect(map.metadata.author, 'Mind' 'jet', reason: 'Datei bleibt verlustfrei');
    }, skip: packlistenSkip);
  });
}

void _expectPdf(Uint8List bytes) {
  expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
  expect(latin1.decode(bytes.sublist(bytes.length - 8)).trim(), endsWith('%%EOF'));
}

int _pdfPageCount(Uint8List bytes) {
  final s = latin1.decode(bytes);
  return RegExp(r'/Type\s*/Page[^s]').allMatches(s).length;
}
