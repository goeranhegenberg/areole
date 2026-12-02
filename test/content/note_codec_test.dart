// Notizen: XHTML ⇄ Editor-Inhalt, Listenlogik und Zeichenformate.

import 'package:areole/document/styled_text.dart';
import 'package:areole/features/content/notes/note_codec.dart';
import 'package:areole/features/content/notes/note_controller.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

/// Notiz wie aus der Referenz-17-Vorlage „Meeting" (Qt-XHTML, eingerückt).
const refNote = '''<html xmlns="http://www.w3.org/1999/xhtml">
                <p>
                  <font face="Calibri">
                    <span style=" font-size:11pt">Dieser Bereich ist nicht der eigentliche Zweck</span>
                    <span style=" font-size:11pt">
                      <u>dieses</u>
                    </span>
                    <span style=" font-size:11pt">Meetings.</span>
                  </font>
                </p>
                <p><br/></p>
                <ul style="margin-top: 0px;"><li style="margin-left: 0px;">Zelt</li><li>Schlafsack</li></ul>
              </html>''';

String canon(String xml) {
  final d = XmlDocumentFragment.parse(xml);
  return d.toXmlString();
}

void main() {
  group('StyledText', () {
    test('Diff findet Einfügung am Cursor auch bei Wiederholungen', () {
      final e = StyledText.diff('aa', 'aaa', caret: 1);
      expect((e.start, e.oldEnd, e.newEnd), (0, 0, 1));
    });

    test('Formate wandern mit, Eingabe erbt das Format davor', () {
      var spans = [const AttrSpan(0, 5, TextAttrs(bold: true))];
      spans = StyledText.adjust(spans, const TextEdit(5, 5, 7), 9);
      expect(spans, [const AttrSpan(0, 7, TextAttrs(bold: true))]);
      spans = StyledText.adjust(spans, const TextEdit(0, 2, 0), 7);
      expect(spans, [const AttrSpan(0, 5, TextAttrs(bold: true))]);
    });

    test('FontRange mit inklusivem To ⇄ Abschnitte', () {
      final ranges = [
        FontRange(from: 0, to: 4, font: FontSpec(bold: true)),
        FontRange(from: 2, to: 6, font: FontSpec(color: 0xffff0000)),
      ];
      final spans = spansFromFontRanges(ranges, 10);
      expect(spans, [
        const AttrSpan(0, 2, TextAttrs(bold: true)),
        const AttrSpan(2, 5, TextAttrs(bold: true, color: 0xffff0000)),
        const AttrSpan(5, 7, TextAttrs(color: 0xffff0000)),
      ]);
      final back = fontRangesFromSpans(spans);
      expect(back.map((r) => '${r.from}-${r.to}'), ['0-1', '2-4', '5-6']);
    });
  });

  group('Notiz lesen', () {
    test(
      'XHTML der Referenz: Absätze, Größe, Schrift, Unterstreichung, Liste',
      () {
        final c = parseNote(refNote);
        expect(
          c.text,
          'Dieser Bereich ist nicht der eigentliche Zweck dieses Meetings.\n'
          '\n'
          '• Zelt\n'
          '• Schlafsack',
        );
        final u = c.text.indexOf('dieses');
        final a = StyledText.attrsAt(c.spans, u);
        expect(a.underline, isTrue);
        expect(a.sizePt, 11);
        expect(a.family, 'Calibri');
        expect(StyledText.attrsAt(c.spans, 0).underline, isNull);
        expect(c.lines[2].tag, 'li');
        expect(c.lines[2].listAttrs['style'], 'margin-top: 0px;');
      },
    );

    test('Unbekannte Elemente bleiben Zeichen für Zeichen erhalten', () {
      const table =
          '<table border="1"><tr><td>Zelt</td><td class="x">2 kg</td></tr></table>';
      const img = '<p>Foto: <img src="mmarch://bin/abc.bin" width="20"/></p>';
      final c = parseNote(
        '<html xmlns="http://www.w3.org/1999/xhtml"><p>Vorher</p>$table$img<p>Nachher</p></html>',
      );
      // Tabelle = ein geschütztes Zeichen auf eigener Zeile, Bild = ein
      // Zeichen im Absatz „Foto: ".
      final lines = c.text.split('\n');
      expect(lines[1], hasLength(1));
      expect(c.objects[lines[1]]!.label, startsWith('▦ Tabelle'));
      expect(NoteContent.kindOf(lines[1], c.lines[1]), NoteLineKind.block);
      expect(lines[2], startsWith('Foto: '));
      expect(c.objects[lines[2].substring(6)]!.label, '▦ Bild');
      expect(c.plainText, contains('▦ Tabelle'));
      final out = encodeNote(c)!;
      expect(out, contains(table));
      expect(out, contains('<img src="mmarch://bin/abc.bin" width="20"/>'));
      expect(out, contains('<p>Vorher</p>'));
      expect(out, contains('<p>Nachher</p>'));
    });

    test('Bild im Absatz (wie die Referenz es einfügt): Text daneben '
        'bearbeiten behält das Bild', () {
      const note = '<html xmlns="http://www.w3.org/1999/xhtml"><p>Zeile 1</p>'
          '<p>Zeile 2 mit &lt;Tag&gt; &amp; ä<img src="mmnotes://0.png" '
          'align="bottom" width="40" height="30" border="0" transparent="0" '
          'alt="graphic"/></p></html>';
      final c = parseNote(note);
      final lines = c.text.split('\n');
      expect(lines, hasLength(2));
      expect(lines[1], startsWith('Zeile 2 mit <Tag> & ä'));
      // Unverändert: Bild an derselben Stelle.
      expect(encodeNote(c), contains('ä<img src="mmnotes://0.png"'));
      // Nutzer tippt in der Bild-Zeile und in Zeile 1.
      final ctrl = NoteEditingController(c);
      final at = ctrl.text.indexOf('ä') + 1;
      ctrl.value = TextEditingValue(
        text: ctrl.text.replaceRange(at, at, ' neu'),
        selection: TextSelection.collapsed(offset: at + 4),
      );
      ctrl.value = TextEditingValue(
        text: ctrl.text.replaceFirst('Zeile 1', 'Zeile eins'),
      );
      final out = encodeNote(ctrl.content)!;
      expect(out, contains('<p>Zeile eins</p>'));
      expect(out, contains('ä neu<img src="mmnotes://0.png"'));
      // Nie ein Platzhalter als Text.
      expect(out, isNot(contains('▦')));
      expect(RegExp('[\uE000-\uF8FF]').hasMatch(out), isFalse);
      XmlDocument.parse(out);
    });

    test('Platzhalter gelöscht = Objekt weg; Platzhalter nie als Text', () {
      final c = parseNote('<html xmlns="http://www.w3.org/1999/xhtml">'
          '<p>A</p><table><tr><td>T</td></tr></table>'
          '<p>B<img src="x.png"/></p></html>');
      final ctrl = NoteEditingController(c);
      final lines = ctrl.text.split('\n');
      // Tabellen-Zeile: davor und danach Text tippen.
      ctrl.value = TextEditingValue(
          text: ctrl.text.replaceFirst(lines[1], 'vor${lines[1]}nach'));
      var out = encodeNote(ctrl.content)!;
      expect(out, contains('vor<table><tr><td>T</td></tr></table>nach'));
      expect(out, isNot(contains('▦')));
      // Bild-Zeichen löschen.
      final img = ctrl.text.lastIndexOf(RegExp('[\uE000-\uEFFF]'));
      ctrl.value = TextEditingValue(text: ctrl.text.replaceRange(img, img + 1, ''));
      out = encodeNote(ctrl.content)!;
      expect(out, isNot(contains('<img')));
      expect(out, contains('<p>B</p>'));
      // Fremdes Zeichen aus dem Privatbereich (eingefügt) wird nie
      // geschrieben – weder als Text noch als falsches Objekt.
      ctrl.value = TextEditingValue(text: '${ctrl.text}\uEABC');
      out = encodeNote(ctrl.content)!;
      expect(RegExp('[\uE000-\uF8FF]').hasMatch(out), isFalse);
    });

    test('Zeichen aus dem Privatbereich im Original bleiben erhalten', () {
      final c = parseNote(
          '<html xmlns="http://www.w3.org/1999/xhtml"><p>Symbol \uF04A da</p></html>');
      final out = encodeNote(c)!;
      expect(XmlDocument.parse(out).innerText, contains('Symbol \uF04A da'));
    });

    test('Umbruch <br/> im Absatz bleibt ein Absatz', () {
      final c = parseNote(
        '<html xmlns="http://www.w3.org/1999/xhtml"><p style="a">eins<br/>zwei</p></html>',
      );
      expect(c.text, 'eins\nzwei');
      expect(
        encodeNote(c),
        '<html xmlns="http://www.w3.org/1999/xhtml"><p style="a">eins<br/>zwei</p></html>',
      );
    });

    test('Klartext-Notiz aus dem Format-Layer', () {
      final c = parseNote(notesFromPlainText('Ersatzbatterien\nim Deckelfach'));
      expect(c.text, 'Ersatzbatterien\nim Deckelfach');
    });
  });

  group('Notiz schreiben', () {
    test('Formate werden zu span/b/i/u/a, Listen zu ul/ol', () {
      final c = NoteContent(
        text: 'Fett und rot\n• Punkt\n1. Erstens\nLink',
        spans: const [
          AttrSpan(0, 4, TextAttrs(bold: true)),
          AttrSpan(9, 12, TextAttrs(color: 0xffd93025, sizePt: 14)),
          AttrSpan(32, 36, TextAttrs(link: 'https://intsode.com')),
        ],
        lines: [NoteLine(), NoteLine(), NoteLine(), NoteLine()],
      );
      final x = encodeNote(c)!;
      expect(
        x,
        '<html xmlns="http://www.w3.org/1999/xhtml">'
        '<p><b>Fett</b> und <span style="font-size:14pt; color:#d93025">rot</span></p>'
        '<ul><li>Punkt</li></ul>'
        '<ol><li>Erstens</li></ol>'
        '<p><a href="https://intsode.com">Link</a></p>'
        '</html>',
      );
      // Wieder lesen ergibt denselben Inhalt.
      final back = parseNote(x);
      expect(back.text, c.text);
      expect(back.spans, c.spans);
    });

    test('Leere Notiz ergibt null (Notiz entfernen)', () {
      expect(
        encodeNote(parseNote('<html xmlns="$kXhtmlNs"><p> </p></html>')),
        isNull,
      );
    });

    test('Notiz der Referenz nach Lesen/Schreiben semantisch gleich', () {
      final c = parseNote(refNote);
      final again = parseNote(encodeNote(c));
      expect(again.text, c.text);
      expect(again.spans, c.spans);
      expect(
        again.lines.map((l) => l.listAttrs),
        c.lines.map((l) => l.listAttrs),
      );
    });
  });

  group('Editor-Controller', () {
    NoteEditingController ctl(String text) =>
        NoteEditingController(parseNote(notesFromPlainText(text)));

    void type(NoteEditingController c, String s) {
      final sel = c.selection;
      final t = c.text.replaceRange(sel.start, sel.end, s);
      c.value = TextEditingValue(
        text: t,
        selection: TextSelection.collapsed(offset: sel.start + s.length),
      );
    }

    test('Enter in Aufzählung setzt fort, Enter auf leerem Punkt beendet', () {
      final c = ctl('Packen')
        ..selection = const TextSelection.collapsed(offset: 6);
      c.toggleList(NoteList.bullet);
      expect(c.text, '• Packen');
      c.selection = TextSelection.collapsed(offset: c.text.length);
      type(c, '\n');
      expect(c.text, '• Packen\n• ');
      type(c, 'Zelt');
      type(c, '\n');
      type(c, '\n');
      expect(c.text, '• Packen\n• Zelt\n');
      expect(
        encodeNote(c.content),
        contains('<ul><li>Packen</li><li>Zelt</li></ul>'),
      );
    });

    test('Nummerierung zählt automatisch weiter', () {
      final c = ctl('a\nb\nc')
        ..selection = const TextSelection(baseOffset: 0, extentOffset: 5);
      c.toggleList(NoteList.ordered);
      expect(c.text, '1. a\n2. b\n3. c');
      // Zweiten Punkt löschen → neu durchnummeriert.
      c.value = const TextEditingValue(
        text: '1. a\n3. c',
        selection: TextSelection.collapsed(offset: 4),
      );
      expect(c.text, '1. a\n2. c');
    });

    test('Fett auf Markierung, Strg+B ohne Markierung gilt fürs Wort', () {
      final c = ctl('Zelt und Plane')
        ..selection = const TextSelection(baseOffset: 0, extentOffset: 4);
      c.toggle(NoteToggle.bold);
      expect(c.isActive(NoteToggle.bold), isTrue);
      c.selection = const TextSelection.collapsed(offset: 11);
      c.toggle(NoteToggle.italic);
      expect(
        encodeNote(c.content),
        '<html xmlns="http://www.w3.org/1999/xhtml">'
        '<p><b>Zelt</b> und <i>Plane</i></p></html>',
      );
    });
  });
}
