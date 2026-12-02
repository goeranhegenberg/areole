// Erzeugt eine Prüf-Map mit allen Inhalten am Zweig für die
// Referenz-Abnahme (`tool/ref_check_inhalte.ps1`).
// Läuft nur, wenn AREOLE_REF_CHECK_DIR gesetzt ist.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/document/map_document.dart';
import 'package:areole/document/styled_text.dart';
import 'package:areole/features/content/content_actions.dart';
import 'package:areole/features/content/link_target.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';

const fixture = '2016_Bildungscamp_Zella-Mehlis_zwei Wochen.mmap';

void main() {
  final dir = Platform.environment['AREOLE_REF_CHECK_DIR'];

  testWidgets('Prüf-Map Inhalte schreiben', (tester) async {
    final doc = MapDocument(map: MmapReader.read(fixtureBytes(fixture)));
    final a = doc.map.root.children[0];
    final b = doc.map.root.children[1];
    final leaf = a.children.isEmpty ? a : a.children.first;

    // Notiz (Rich-Text) + unbekannte Tabelle
    ContentActions.setNote(
      doc,
      a.id,
      '<html xmlns="http://www.w3.org/1999/xhtml"><p><b>Fett</b> und '
      '<span style="font-size:14pt; color:#d93025">rot</span></p>'
      '<ul><li>Zelt</li><li>Plane</li></ul><ol><li>Eins</li></ol>'
      '<table><tr><td>A</td><td>B</td></tr></table></html>',
    );
    // Link auf Zweig
    doc.select(a.id);
    ContentActions.setLink(
      doc,
      Hyperlink(url: LinkTarget.topicUrl(b.id), absolute: false),
    );
    // Web-Link + Tags + Eigenschaften am zweiten Zweig
    doc.select(b.id);
    ContentActions.setLink(doc, Hyperlink(url: 'https://intsode.com'));
    ContentActions.addTag(doc, 'Göran');
    ContentActions.setProperty(doc, 'Gewicht', '1.25', type: 'number');
    // Anhang + Bild + Lage + Zeichenformat am Blatt
    ContentActions.addAttachments(doc, leaf.id, [
      ('liste.txt', Uint8List.fromList('Zelt, Plane'.codeUnits)),
    ]);
    final png = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawRect(
        const ui.Rect.fromLTWH(0, 0, 64, 32),
        ui.Paint()..color = const ui.Color(0xFF009FE3),
      );
      final img = await rec.endRecording().toImage(64, 32);
      final d = await img.toByteData(format: ui.ImageByteFormat.png);
      return d!.buffer.asUint8List();
    }))!;
    await tester.runAsync(() => ContentActions.setImage(doc, leaf.id, png));
    doc.select(leaf.id);
    ContentActions.setImagePosition(doc, ImagePosition.above);
    doc.mutate('Zeichenformat', () {
      final t = doc.findById(leaf.id)!;
      t.fontRanges = fontRangesFromSpans([
        AttrSpan(0, t.text.length.clamp(1, 3), const TextAttrs(bold: true)),
      ]);
    });

    final bytes = MmapWriter.write(doc.map);
    final back = MmapReader.read(bytes);
    expect(back.findById(leaf.id)!.attachments, hasLength(1));
    if (dir == null) return;
    final f = File(p.join(dir, 'inhalte_check.mmap'));
    await tester.runAsync(() => f.writeAsBytes(bytes));
    final ids = File(p.join(dir, 'inhalte_ids.txt'));
    await tester.runAsync(
      () => ids.writeAsString('${a.id}\n${b.id}\n${leaf.id}\n'),
    );
  }, skip: packlistenSkip != null);
}
