// PDF-Schriften: Die Systemschrift der Zweige (Referenz: Segoe UI) wird
// eingebettet, Umlaute/ß stehen mit echtem Glyph darin; fehlende Familien
// und Zeichen fallen auf Inter bzw. Ersatzschriften zurück.

import 'dart:convert';
import 'dart:io';

import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/render/vector/pdf_scene.dart';
import 'package:areole/render/vector/system_fonts.dart';
import 'package:areole/render/vector/system_fonts_io.dart';
import 'package:areole/render/vector/vector_scene.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../format/format_test_utils.dart';
import '../support/test_fonts.dart';

Future<ByteData> _asset(String asset) async =>
    ByteData.sublistView(await File(asset).readAsBytes());

/// Liefert für „Testschrift" Inter-Bold, sonst nichts.
class _FakeFinder implements SystemFontFinder {
  final requests = <String>[];

  @override
  Future<Uint8List?> load(String family, FontWeight weight, bool italic) async {
    requests.add(family);
    if (family != 'Testschrift') return null;
    return File('assets/fonts/Inter-Bold.ttf').readAsBytes();
  }
}

final _segoe = File(
    '${Platform.environment['WINDIR'] ?? r'C:\Windows'}\\Fonts\\segoeui.ttf');

void main() {
  setUpAll(loadAppFonts);

  test('Familie aus dem Finder, unbekannte Familie fällt auf Inter zurück',
      () async {
    final finder = _FakeFinder();
    final fonts = await PdfFontSet.load(_asset, system: finder);
    VText text(String family) => VText(
          text: 'Größe',
          origin: Offset.zero,
          fontSize: 12,
          color: const Color(0xFF000000),
          width: 30,
          family: family,
        );
    await fonts.prepare([
      VectorScene(
        bounds: const Rect.fromLTWH(0, 0, 10, 10),
        items: [text('Testschrift'), text('Unbekannt')],
      ),
    ]);
    expect(finder.requests, containsAll(['Testschrift', 'Unbekannt']));
    final test = fonts.font('Testschrift', FontWeight.w400, false);
    expect(test, isNot(same(fonts.regular)));
    expect(fonts.runs('Größe', 'Testschrift', FontWeight.w400, false).single.$1,
        same(test));
    expect(fonts.font('Unbekannt', FontWeight.w400, false), same(fonts.regular));
    expect(fonts.runs('Größe', 'Unbekannt', FontWeight.w400, false).single.$1,
        same(fonts.regular));
  });

  test('Ersatz pro Zeichen: was Inter nicht hat, kommt aus einer Ersatzschrift',
      () async {
    final fonts = await PdfFontSet.load(_asset, system: _FakeFinder());
    final runs = fonts.runs('Größe', null, FontWeight.w700, false);
    expect(runs.single.$1, same(fonts.bold));
    expect(runs.single.$2, 'Größe');
  });

  group('Systemschriften (Windows)', () {
    test('Segoe UI wird mit allen Schnitten gefunden', () async {
      final faces = await IoSystemFontFinder().faces('Segoe UI');
      expect(faces.map((f) => f.weight), containsAll([400, 700]));
      expect(faces.where((f) => f.italic), isNotEmpty);
      final bold = bestFace(faces, FontWeight.w700, false)!;
      expect(bold.weight, 700);
      expect(bold.italic, isFalse);
      final semi = bestFace(faces, FontWeight.w600, false)!;
      expect(semi.weight, inInclusiveRange(600, 700));
    }, skip: !_segoe.existsSync());

    test('PDF einer Packliste bettet Segoe UI ein, Umlaute mit Glyph',
        () async {
      final map = MmapReader.read(
          File('test/fixtures/packlisten/2025_Winter_Schweden.mmap')
              .readAsBytesSync());
      final ex = MapExporter(map, loadAsset: _asset);
      final fonts = await ex.fonts();
      final scene = ex.scene();
      expect(scene.texts.where((t) => t.family == 'Segoe UI'), isNotEmpty);
      await fonts.prepare([scene]);
      final segoe = fonts.font('Segoe UI', FontWeight.w400, false);
      expect(segoe, isNot(same(fonts.regular)));
      // Alle Zeichen der Map (Umlaute, ß, €) liegen in Segoe UI selbst.
      for (final t in scene.texts.where((t) => t.family == 'Segoe UI')) {
        final runs = fonts.runs(t.text, t.family, t.weight, t.italic);
        expect(runs.length, 1, reason: t.text);
        expect(runs.single.$1, isNot(same(fonts.pick(t.weight, t.italic))),
            reason: t.text);
      }
      final ttf = TtfParser((segoe as pw.TtfFont).data);
      for (final r in 'äöüÄÖÜß€'.runes) {
        expect(ttf.charToGlyphIndexMap[r], isNotNull,
            reason: String.fromCharCode(r));
      }
      final bytes = await ex.export(ExportFormat.pdf, ExportOptions());
      final pdf = latin1.decode(bytes);
      expect(RegExp(r'/BaseFont\s*/SegoeUI').hasMatch(pdf), isTrue);
      // Unicode-Zuordnung für Suche/Kopieren (Umlaute bleiben Umlaute).
      expect(pdf, contains('/ToUnicode'));
    }, skip: packlistenSkip ?? !_segoe.existsSync());
  });
}
