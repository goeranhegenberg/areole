// Referenz-Abnahme der Eingabe-Elemente (`tool/ref_check_eingabe.ps1`):
// 1. schreibt eine Prüf-Map mit mehreren Links, Beschriftung, Kommentar,
//    Erinnerung und aufgeteiltem Zweig,
// 2. liest die von der Referenz gespeicherte Kopie zurück (Runde
//    Areole → Referenz → Areole).
// Läuft nur, wenn AREOLE_REF_CHECK_DIR gesetzt ist.

import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/input/input_actions.dart';
import 'package:areole/features/review/review_actions.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Kommentar wie das Feature „Überprüfen“ (Strg+F11) ihn anlegt.
void _comment(
  MapDocument doc,
  String id,
  String text, {
  required String author,
  DateTime? now,
}) {
  if (now != null) CommentActions.now = () => now;
  CommentActions.add(doc, id, text, author: author);
}

void main() {
  final dir = Platform.environment['AREOLE_REF_CHECK_DIR'];
  final skip = dir == null ? 'nur mit AREOLE_REF_CHECK_DIR' : null;

  test('Prüf-Map Eingabe schreiben', () {
    final doc = MapDocument(map: MmapTemplate.newMap(rootText: 'Eingabe'));
    doc.insertSubtopic(text: 'Links', edit: false);
    final links = doc.primary!;
    doc.select(doc.map.root.id);
    doc.insertSubtopic(text: 'Ziel mit Anker', edit: false);
    final ziel = doc.primary!;
    doc.select(doc.map.root.id);
    doc.insertSubtopic(text: 'Zelt Plane Heringe', edit: false);
    InputActions.splitSelection(doc, asSubtopics: true);

    doc.select(links.id);
    InputActions.addLink(doc, Hyperlink(url: 'https://intsode.com'));
    InputActions.addLink(doc, Hyperlink(url: 'https://example.org/zwei'));
    InputActions.addLink(doc, Hyperlink(url: 'mailto:a@example.org'));
    InputActions.setLabel(doc, ziel.id, 'Mein Anker');
    _comment(
      doc,
      ziel.id,
      'Bitte prüfen',
      author: 'Areole-Test',
      now: DateTime(2026, 11, 19, 15, 30),
    );
    InputActions.setReminder(
      doc,
      ziel.id,
      TopicReminder(
        due: DateTime(2026, 12, 24, 18),
        subject: 'Geschenke',
        leadMinutes: 60,
      ),
    );
    final out = Directory(dir!)..createSync(recursive: true);
    File(p.join(out.path, 'eingabe_check.mmap'))
        .writeAsBytesSync(MmapWriter.write(doc.map));
    File(p.join(out.path, 'eingabe_ids.txt'))
        .writeAsStringSync('${links.id}\n${ziel.id}\n');
  }, skip: skip);

  test('Von der Referenz gespeicherte Kopie zurücklesen', () {
    final f = File(p.join(dir!, 'eingabe_ref_saved.mmap'));
    if (!f.existsSync()) {
      markTestSkipped('Noch keine Kopie der Referenz');
      return;
    }
    final ids = File(p.join(dir, 'eingabe_ids.txt')).readAsLinesSync();
    final map = MmapReader.read(f.readAsBytesSync());
    final links = map.allTopics.firstWhere((t) => t.id == ids[0]);
    final ziel = map.allTopics.firstWhere((t) => t.id == ids[1]);
    expect(links.allLinks.map((l) => l.url), [
      'https://intsode.com',
      'https://example.org/zwei',
      'mailto:a@example.org',
    ]);
    expect(ziel.label, 'Mein_Anker');
    expect(ziel.comments.single.text, 'Bitte prüfen');
    expect(ziel.comments.single.author, 'Areole-Test');
    expect(
      ziel.reminder?.subject,
      'Geschenke',
      reason: 'Die Referenz führt den Areole-Eintrag (cor:Custom) mit',
    );
    expect(
      map.allTopics.map((t) => t.text),
      containsAll(['Zelt', 'Plane', 'Heringe']),
    );
  }, skip: skip);
}
