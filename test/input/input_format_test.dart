// Weitere Links, Beschriftung, Kommentare und Erinnerung überstehen die
// .mmap- und .areole-Runde – im Dateiaufbau wie die Referenz 17 (per COM
// erzeugte Vergleichsdatei: `ap:HyperlinkGroup/ap:IndexedHyperlink`,
// `ap:Bookmark Name`, `ap:Comments/ap:Comment`).

import 'package:areole/document/map_document.dart';
import 'package:areole/features/input/input_actions.dart';
import 'package:areole/features/review/review_actions.dart';
import 'package:areole/format/areole/areole_format.dart';
import 'package:areole/format/mmap/mmap_input.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';

MapDocument _doc() {
  final map = MmapTemplate.newMap(rootText: 'Reise');
  final doc = MapDocument(map: map);
  doc.insertSubtopic(text: 'Zelt Plane Heringe', edit: false);
  doc.select(doc.map.root.id);
  doc.insertSubtopic(text: 'Ziel', edit: false);
  return doc;
}

Topic _byText(MindMap m, String text) =>
    m.allTopics.firstWhere((t) => t.text == text);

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
  test('alles zusammen: .mmap schreiben → lesen = gleich, Aufbau wie die '
      'Referenz', () {
    final doc = _doc();
    final a = _byText(doc.map, 'Zelt Plane Heringe');
    final ziel = _byText(doc.map, 'Ziel');
    doc.select(a.id);
    InputActions.addLink(doc, Hyperlink(url: 'https://intsode.com'));
    InputActions.addLink(doc, Hyperlink(url: 'https://example.org/x'));
    InputActions.addLink(doc, Hyperlink(url: r'D:\Listen\a.txt'));
    InputActions.setLabel(doc, ziel.id, 'Mein Anker 2');
    _comment(
      doc,
      ziel.id,
      'Prüfen!',
      author: 'Göran',
      now: DateTime(2026, 11, 19, 15, 30),
    );
    InputActions.setReminder(
      doc,
      ziel.id,
      TopicReminder(
        due: DateTime(2026, 12, 24, 18),
        subject: 'Geschenke',
        leadMinutes: 60,
        recurrence: ReminderRecurrence.yearly,
      ),
    );
    expect(a.hyperlink!.url, 'https://intsode.com');
    expect(a.moreLinks.map((l) => l.url), [
      'https://example.org/x',
      r'D:\Listen\a.txt',
    ]);
    expect(
      ziel.label,
      'Mein_Anker__',
      reason:
          'Wie die Referenz: Leerzeichen '
          'und Ziffern werden zu Unterstrichen',
    );

    final bytes = MmapWriter.write(doc.map);
    final xml = documentXmlOf(bytes);
    expect(xml, contains('<ap:HyperlinkGroup>'));
    expect(
      RegExp(
        r'<ap:IndexedHyperlink [^>]*Index="0"[^>]*HyperlinkId="[^"]+"'
        r'[^>]*Url="https://example.org/x"',
      ).hasMatch(xml),
      isTrue,
    );
    expect(xml, contains('Index="1"'));
    expect(
      xml,
      contains(
        '<ap:Bookmark Dirty="0000000000000001" '
        'Name="Mein_Anker__"/>',
      ),
    );
    expect(
      xml,
      contains(
        '<ap:Comment Text="Prüfen!" DateTime="2026-11-19T15:30:00" '
        'AuthorName="Göran" AuthorEmail=""/>',
      ),
    );
    expect(xml, contains('Uri="$areoleReminderUri"'));
    // XSD-Reihenfolge: Hyperlink … Bookmark · Comments … HyperlinkGroup.
    final topicXml = xml.substring(xml.indexOf('PlainText="Ziel"'));
    expect(
      topicXml.indexOf('ap:Bookmark'),
      lessThan(topicXml.indexOf('ap:Comments')),
    );

    final back = MmapReader.read(bytes);
    expect(diffMaps(doc.map, back), isEmpty);
    final b2 = _byText(back, 'Ziel');
    expect(b2.reminder!.subject, 'Geschenke');
    expect(b2.reminder!.recurrence, ReminderRecurrence.yearly);
    expect(b2.comments.single.author, 'Göran');

    // Zweite Runde ohne Änderung: XML bleibt gleich (nichts wird gepatcht).
    final again = MmapWriter.write(back);
    expect(documentXmlOf(again), documentXmlOf(MmapWriter.write(back)));
    expect(diffMaps(back, MmapReader.read(again)), isEmpty);
  });

  test('Datei der Referenz mit mehreren Links: lesen, Link entfernen, '
      'Reihenfolge ändern', () {
    final doc = _doc();
    final a = _byText(doc.map, 'Zelt Plane Heringe');
    doc.select(a.id);
    for (final u in ['https://a.de', 'https://b.de', 'https://c.de']) {
      InputActions.addLink(doc, Hyperlink(url: u));
    }
    var map = MmapReader.read(MmapWriter.write(doc.map));
    final d2 = MapDocument(map: map);
    final t = _byText(map, 'Zelt Plane Heringe');
    final ids = t.moreLinks.map((l) => l.id).toList();
    expect(ids.every((i) => i != null), isTrue);
    InputActions.moveLinkUp(d2, t.id, 2);
    expect(t.allLinks.map((l) => l.url), [
      'https://a.de',
      'https://c.de',
      'https://b.de',
    ]);
    InputActions.removeLink(d2, t.id, 0);
    expect(t.hyperlink!.url, 'https://c.de');
    expect(t.moreLinks.single.url, 'https://b.de');
    map = MmapReader.read(MmapWriter.write(d2.map));
    final t2 = _byText(map, 'Zelt Plane Heringe');
    expect(t2.allLinks.map((l) => l.url), ['https://c.de', 'https://b.de']);
    // Alle Links weg: Gruppe verschwindet.
    InputActions.removeLink(d2, t.id, 1);
    InputActions.removeLink(d2, t.id, 0);
    final xml = documentXmlOf(MmapWriter.write(d2.map));
    expect(xml, isNot(contains('HyperlinkGroup')));
    expect(
      xml
          .substring(xml.indexOf('Zelt Plane Heringe'))
          .split('</ap:Topic>')
          .first,
      isNot(contains('ap:Hyperlink')),
    );
  });

  test('Beschriftung, Kommentare, Erinnerung entfernen', () {
    final doc = _doc();
    final z = _byText(doc.map, 'Ziel');
    InputActions.setLabel(doc, z.id, 'Anker');
    _comment(doc, z.id, 'eins', author: 'A');
    InputActions.setReminder(
      doc,
      z.id,
      TopicReminder(due: DateTime(2027, 1, 1, 9)),
    );
    final map = MmapReader.read(MmapWriter.write(doc.map));
    final d2 = MapDocument(map: map);
    final t = _byText(map, 'Ziel');
    InputActions.setLabel(d2, t.id, null);
    CommentActions.delete(d2, t.id, 0);
    InputActions.setReminder(d2, t.id, null);
    final xml = documentXmlOf(MmapWriter.write(d2.map));
    final topic = xml.substring(xml.indexOf('PlainText="Ziel"'));
    final own = topic.substring(0, topic.indexOf('</ap:Topic>'));
    expect(own, isNot(contains('Bookmark')));
    expect(own, isNot(contains('Comments')));
    expect(own, isNot(contains(areoleReminderUri)));
  });

  test('.areole trägt alles verlustfrei', () {
    final doc = _doc();
    final z = _byText(doc.map, 'Ziel');
    doc.select(z.id);
    InputActions.addLink(doc, Hyperlink(url: 'https://a.de'));
    InputActions.addLink(doc, Hyperlink(url: 'notiz.txt', absolute: false));
    InputActions.setLabel(doc, z.id, 'Ziel');
    _comment(
      doc,
      z.id,
      'Kommentar',
      author: 'B',
      now: DateTime(2026, 1, 2, 3, 4),
    );
    InputActions.setReminder(
      doc,
      z.id,
      TopicReminder(
        due: DateTime(2026, 5, 1, 8, 30),
        subject: 'Los',
        leadMinutes: 10,
        snoozeUntil: DateTime(2026, 5, 1, 8, 25),
      ),
    );
    final format = AreoleFormat();
    final bytes = format.write(doc.map);
    final back = format.read(bytes);
    expect(diffMaps(doc.map, back), isEmpty);
    final t = _byText(back, 'Ziel');
    expect(t.moreLinks.single.absolute, isFalse);
    expect(t.reminder!.snoozeUntil, DateTime(2026, 5, 1, 8, 25));
  });

  test('Beispiel-Maps: Lesen und unverändert Schreiben bleibt gleich', () {
    for (final f in beispielFixtures()) {
      final bytes = f.readAsBytesSync();
      final map = MmapReader.read(bytes);
      final back = MmapReader.read(MmapWriter.write(map));
      expect(diffMaps(map, back), isEmpty, reason: f.path);
    }
  });
}
