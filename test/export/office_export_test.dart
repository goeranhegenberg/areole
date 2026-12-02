// Office-Exporte ohne Office: PowerPoint (.pptx) und Excel (.xlsx) aus
// Packlisten-Kopien und der Feldtest-Map. Prüft Paketaufbau, gültiges XML,
// echte Zellentypen und das Einpassen der Folien. Die Dateien landen in
// build/office_test/ – `tool/office_check.ps1` öffnet sie unsichtbar in
// PowerPoint/Excel und rendert die Folien als PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/features/export/pptx_export.dart';
import 'package:areole/features/export/xlsx_export.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/office/pptx_writer.dart';
import 'package:areole/format/office/xlsx_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../format/format_test_utils.dart';
import '../format/full_map_builder.dart';
import '../support/test_fonts.dart';
import 'export_formats_test.dart' show fileAsset;

final _out = Directory('build/office_test');

Future<void> _save(String name, Uint8List bytes) async {
  await _out.create(recursive: true);
  await File('${_out.path}/$name').writeAsBytes(bytes);
}

/// Alle XML-Teile eines OOXML-Pakets parsen; Inhalt je Pfad.
Map<String, XmlDocument> _parts(Uint8List zip) {
  final a = ZipDecoder().decodeBytes(zip);
  expect(a.files.first.name, '[Content_Types].xml');
  return {
    for (final f in a.files)
      if (f.name.endsWith('.xml') || f.name.endsWith('.rels'))
        f.name: XmlDocument.parse(_utf8(f.readBytes()!)),
  };
}

String _utf8(List<int> b) => utf8.decode(b);

/// Jede Beziehung zeigt auf einen vorhandenen Teil.
void _expectRelsResolve(Uint8List zip) {
  final a = ZipDecoder().decodeBytes(zip);
  final names = {for (final f in a.files) f.name};
  for (final f in a.files.where((f) => f.name.endsWith('.rels'))) {
    final dir = f.name.replaceFirst(RegExp(r'_rels/[^/]*\.rels$'), '');
    final doc = XmlDocument.parse(_utf8(f.readBytes()!));
    for (final r in doc.rootElement.childElements) {
      if (r.getAttribute('TargetMode') == 'External') continue;
      final target = r.getAttribute('Target')!;
      final path = _normalize('$dir$target');
      expect(names, contains(path), reason: '${f.name} → $target');
    }
  }
}

String _normalize(String p) {
  final out = <String>[];
  for (final s in p.split('/')) {
    if (s == '..') {
      out.removeLast();
    } else if (s.isNotEmpty && s != '.') {
      out.add(s);
    }
  }
  return out.join('/');
}

void main() {
  setUpAll(loadAppFonts);

  group('PowerPoint', () {
    testWidgets('Feldtest-Map: Titel, Übersicht, Folien, Notizen, Bilder', (tester) async {
      await tester.runAsync(() async {
        final map = buildFullMap();
        Future<Uint8List?> render(MindMap Function() m) =>
            renderMapPng(m(), maxSize: const Size(1600, 900), pixelRatio: 1.5);
        final slides = await PptxExport.slides(map,
            options: const PptxOptions(branchImages: true), render: render, now: DateTime(2026, 11, 19));
        expect(slides.first.kind, PptxSlideKind.title);
        expect(slides.first.title, map.root.text);
        expect(slides[1].imageOnly, isTrue);
        expect(slides.skip(2).map((s) => s.title), [for (final t in map.root.children) t.text, for (final f in map.floatingTopics) f.text]);
        final bytes = await PptxExport.export(map,
            options: const PptxOptions(branchImages: true), render: render, now: DateTime(2026, 11, 19));
        await _save('feldtest.pptx', bytes);
        final parts = _parts(bytes);
        _expectRelsResolve(bytes);
        final slideCount = parts.keys.where((k) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(k)).length;
        expect(slideCount, PptxWriter.plan(slides).length);
        final pres = parts['ppt/presentation.xml']!;
        expect(pres.findAllElements('p:sldId'), hasLength(slideCount));
        final media = ZipDecoder().decodeBytes(bytes).files.where((f) => f.name.startsWith('ppt/media/'));
        expect(media, isNotEmpty);
        // Notizen landen als Sprechernotiz.
        final withNotes = map.root.children.where((t) => t.notesXhtml != null && t.children.isNotEmpty);
        if (withNotes.isNotEmpty) {
          expect(parts.keys.where((k) => k.startsWith('ppt/notesSlides/')), isNotEmpty);
        }
      });
    });

    test('Notizen als Sprechernotizen (mit Notizen-Master)', () async {
      final map = MindMap(root: Topic(id: 'r', text: 'Vortrag'));
      map.root.children.add(Topic(id: 'a', text: 'Einstieg', children: [Topic(id: 'a1', text: 'Frage ans Publikum')])
        ..notesXhtml = '<html xmlns="http://www.w3.org/1999/xhtml"><p>Langsam sprechen</p><p>Pause machen</p></html>');
      final bytes = await PptxExport.export(map, options: const PptxOptions(mapOverview: false));
      await _save('notizen.pptx', bytes);
      final parts = _parts(bytes);
      _expectRelsResolve(bytes);
      expect(parts.keys, containsAll(['ppt/notesMasters/notesMaster1.xml', 'ppt/notesSlides/notesSlide2.xml']));
      expect(parts['ppt/notesSlides/notesSlide2.xml']!.innerText, contains('Pause machen'));
    });

    test('lange Aufzählung: zweispaltig, dann Folgefolien', () {
      final many = [for (var i = 0; i < 30; i++) PptxBullet('Punkt $i')];
      final two = PptxWriter.plan([PptxSlide(title: 'Viel', bullets: many)]);
      expect(two, hasLength(1));
      expect(two.single.columns, hasLength(2));
      final lots = [for (var i = 0; i < 140; i++) PptxBullet('Ein etwas längerer Punkt Nummer $i')];
      final pages = PptxWriter.plan([PptxSlide(title: 'Sehr viel', bullets: lots)]);
      expect(pages.length, greaterThan(1));
      expect(pages.first.title, 'Sehr viel (1/${pages.length})');
      expect(pages.expand((p) => p.columns).expand((c) => c).length, 140);
    });

    testWidgets('Packliste mit Map-Übersicht', (tester) async {
      await tester.runAsync(() async {
        final map = MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap'));
        final ex = MapExporter(map, mapName: '2025_Winter_Schweden', loadAsset: fileAsset,
            pngRenderer: (m, r, t) => renderMapPng(m, maxSize: const Size(2400, 1400), pixelRatio: r));
        final bytes = await ex.export(ExportFormat.pptx, ExportOptions());
        await _save('winter_2025.pptx', bytes);
        _parts(bytes);
        _expectRelsResolve(bytes);
        final slides = ZipDecoder().decodeBytes(bytes).files.where((f) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(f.name));
        expect(slides.length, greaterThanOrEqualTo(map.root.children.length + 2));
      });
    }, skip: packlistenSkip != null);
  });

  group('Excel', () {
    test('Gliederung: Ebenen, Gruppierung, echte Typen', () async {
      final map = buildFullMap();
      final t = XlsxExport.table(map);
      expect(t.header.first, 'Ebene 1');
      expect(t.header, containsAll(XlsxExport.taskColumns));
      expect(t.rows.length, map.allTopics.where((x) => !identical(x, map.root) && !x.hidden).length);
      final bytes = XlsxExport.export(map, now: DateTime(2026, 11, 19));
      await _save('feldtest.xlsx', bytes);
      final parts = _parts(bytes);
      _expectRelsResolve(bytes);
      final sheet = parts['xl/worksheets/sheet1.xml']!;
      expect(sheet.findAllElements('pane').single.getAttribute('state'), 'frozen');
      expect(sheet.findAllElements('autoFilter'), hasLength(1));
      expect(sheet.findAllElements('row').where((r) => r.getAttribute('outlineLevel') != null), isNotEmpty);
    });

    test('Filterbereich zeigt auf den eindeutig gemachten Blattnamen', () {
      XlsxSheet sheet(String name) => XlsxSheet(
            name: name,
            header: const ['Zweig'],
            rows: [XlsxRow(const [XlsxCell('x')])],
          );
      final bytes = XlsxWriter.write([
        sheet('Aufgaben'),
        sheet('aufgaben'),
        sheet("Paul's [Liste]"),
      ]);
      final wb = _parts(bytes)['xl/workbook.xml']!;
      final names = [
        for (final e in wb.findAllElements('sheet')) e.getAttribute('name'),
      ];
      expect(names, ['Aufgaben', 'aufgaben (2)', "Paul's  Liste"]);
      final filters = {
        for (final e in wb.findAllElements('definedName'))
          e.getAttribute('localSheetId'): e.innerText,
      };
      expect(filters['0'], r"'Aufgaben'!$A$1:$A$2");
      expect(filters['1'], r"'aufgaben (2)'!$A$1:$A$2");
      expect(filters['2'], r"'Paul''s  Liste'!$A$1:$A$2");
    });

    test('Datum und Prozent als Zahl mit Format', () {
      final map = MindMap(root: Topic(id: 'r', text: 'Plan'));
      map.root.children.add(Topic(id: 'a', text: 'Aufgabe')
        ..task.startDate = DateTime(2026, 6, 1)
        ..task.dueDate = DateTime(2026, 6, 3, 17)
        ..task.percentage = 50
        ..task.priority = 2
        ..task.durationMinutes = 960
        ..task.milestone = true
        ..properties = [
          CustomProperty(name: 'Kosten', value: '12.5', type: 'currency'),
          CustomProperty(name: 'Anzahl', value: '3.', type: 'number'),
          CustomProperty(name: 'Bis', value: '2026-07-01T00:00:00', type: 'date'),
          CustomProperty(name: 'Ok', value: 'true', type: 'boolean'),
        ]);
      final bytes = XlsxExport.export(map);
      final parts = _parts(bytes);
      final cells = {
        for (final c in parts['xl/worksheets/sheet1.xml']!.findAllElements('c'))
          c.getAttribute('r')!: c,
      };
      String? v(String r) => cells[r]?.getElement('v')?.innerText;
      // Spalten: Ebene 1, Priorität, Fortschritt, Start, Fällig, Dauer, Aufwand, Ressourcen, Meilenstein, Eigenschaften …
      expect(v('B2'), '2');
      expect(v('C2'), '0.5');
      expect(cells['C2']!.getAttribute('s'), '4');
      expect(v('D2'), '${XlsxWriter.serial(DateTime(2026, 6, 1)).toInt()}');
      expect(cells['D2']!.getAttribute('s'), '2');
      expect(double.parse(v('E2')!), closeTo(XlsxWriter.serial(DateTime(2026, 6, 3, 17)), 1e-9));
      expect(v('F2'), '2');
      expect(cells['I2']!.getAttribute('t'), 'b');
      expect(v('J2'), '12.5');
      expect(cells['J2']!.getAttribute('s'), '9');
      expect(v('K2'), '3');
      expect(v('L2'), '${XlsxWriter.serial(DateTime(2026, 7, 1)).toInt()}');
      expect(cells['M2']!.getAttribute('t'), 'b');
      expect(XlsxWriter.fromSerial(XlsxWriter.serial(DateTime(2026, 6, 3, 17))), DateTime(2026, 6, 3, 17));
      expect(XlsxWriter.columnName(27), 'AB');
    });

    test('Tabelle und Pivot: eine Zeile je Endzweig', () {
      final map = buildFullMap();
      final leaves = <Topic>[];
      void walk(Topic t) {
        if (t.hidden) return;
        if (t.children.where((c) => !c.hidden).isEmpty) leaves.add(t);
        t.children.forEach(walk);
      }

      map.root.children.forEach(walk);
      map.floatingTopics.forEach(walk);
      final pivot = XlsxExport.table(map, options: const XlsxOptions(layout: XlsxLayout.pivot));
      final table = XlsxExport.table(map, options: const XlsxOptions(layout: XlsxLayout.table));
      expect(pivot.rows, hasLength(leaves.length));
      expect(table.rows, hasLength(leaves.length));
      // Pivot wiederholt die Hauptzweige, Tabelle nicht.
      int filled(XlsxTable t) => t.rows.where((r) => r.cells.first != null).length;
      expect(filled(pivot), leaves.length);
      expect(filled(table), lessThanOrEqualTo(filled(pivot)));
    });

    test('Packlisten: jede Zeile ein Zweig, Fortschritt als Prozent', () async {
      for (final f in packlistFixtures().take(12)) {
        final map = MmapReader.read(f.readAsBytesSync());
        final bytes = XlsxExport.export(map);
        final parts = _parts(bytes);
        final rows = parts['xl/worksheets/sheet1.xml']!.findAllElements('row').length;
        final topics = XlsxExport.table(map).rows.length;
        expect(rows, topics + 1, reason: f.path);
      }
      final w = MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap'));
      await _save('winter_2025.xlsx', XlsxExport.export(w));
      await _save('winter_2025_pivot.xlsx', XlsxExport.export(w, options: const XlsxOptions(layout: XlsxLayout.pivot)));
    }, skip: packlistenSkip);
  });
}
