// Kleine Bausteine: Werteformate, XSD-Reihenfolge, Notiz-Umwandlung.

import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_xml.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  test('Zahlen, Farben und Datumswerte wie die Referenz', () {
    expect(formatMmFloat(30), '30.');
    expect(formatMmFloat(-12.395572662353516), '-12.395572662353516');
    expect(parseMmFloat('30.'), 30);
    expect(formatMmColor(0xffedf6f0), 'ffedf6f0');
    expect(formatMmColor(0x0000ff00), '0000ff00');
    expect(parseMmColor('57999999'), 0x57999999);
    expect(formatMmDate(DateTime(2026, 1, 9, 15, 39, 26)), '2026-01-09T15:39:26');
    expect(binIdFromUri('mmarch://bin/13B0432C-70F2-458F-B552-BEB4E6C557C3.bin'),
        '13B0432C-70F2-458F-B552-BEB4E6C557C3');
    expect(uriForBinId('ABC'), 'mmarch://bin/ABC.bin');
  });

  test('neue OIds und GUIDs', () {
    final id = newMmapId();
    expect(isValidOId(id), isTrue);
    expect(isValidOId('FNIOEO5Czk+tp3ZBVAikoQ=='), isTrue);
    expect(isValidOId('n1'), isFalse);
    expect(newGuidString(),
        matches(RegExp(r'^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$')));
  });

  test('insertOrdered beachtet die XSD-Sequenz und überspringt Unbekanntes', () {
    final topic = XmlDocument.parse('<ap:Topic xmlns:ap="$apNs" xmlns:x="urn:x">'
            '<ap:SubTopics/><ap:TopicViewGroup ViewIndex="0"/><x:Fremd/>'
            '<ap:Text PlainText="a"><ap:Font/></ap:Text><ap:Task/></ap:Topic>')
        .rootElement;
    insertOrdered(topic, newAp('Offset'), topicChildOrder);
    insertOrdered(topic, newAp('OneImage'), topicChildOrder);
    insertOrdered(topic, newAp('TextLabels'), topicChildOrder);
    expect(topic.childElements.map((e) => e.name.local), [
      'SubTopics',
      'OneImage',
      'TopicViewGroup',
      'Fremd',
      'Text',
      'Offset',
      'Task',
      'TextLabels',
    ]);
  });

  test('Notizen: Klartext ↔ XHTML', () {
    final xhtml = notesFromPlainText('Zeile 1\nZeile <2> & 3');
    expect(xhtml,
        '<html xmlns="$xhtmlNs"><p>Zeile 1</p><p>Zeile &lt;2&gt; &amp; 3</p></html>');
    expect(notesToPlainText(xhtml), 'Zeile 1\nZeile <2> & 3');
    expect(notesPreviewText(xhtml), 'Zeile 1<br>Zeile <2> & 3');
    // Echte Notiz des Referenzprogramms mit Zeilenumbrüchen und Listen.
    const mm = '<html xmlns="$xhtmlNs"><p>Tipps<br/>für die Vorlage</p>'
        '<ul><li>eins</li><li>zwei</li></ul></html>';
    expect(notesToPlainText(mm), 'Tipps\nfür die Vorlage\neins\nzwei');
    expect(notesToPlainText('kein XML <'), 'kein XML <');
  });
}
