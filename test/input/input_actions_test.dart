// Logik der Eingabe-Befehle: Zweig aufteilen, Datum/Uhrzeit, Einfügen-
// Sonderformen, Beschriftung, Erinnerungen (je ein Undo-Schritt, .mmap-Runde).

import 'package:areole/document/map_document.dart';
import 'package:areole/features/content/link_target.dart';
import 'package:areole/features/input/input_actions.dart';
import 'package:areole/format/mmap/mmap_input.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

MapDocument _doc(List<String> mains) {
  final doc = MapDocument(map: MmapTemplate.newMap(rootText: 'Reise'));
  for (final m in mains) {
    doc.select(doc.map.root.id);
    doc.insertSubtopic(text: m, edit: false);
  }
  return doc;
}

Topic _t(MapDocument d, String text) =>
    d.map.allTopics.firstWhere((t) => t.text == text);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Systemzwischenablage im Test (sonst gilt nur die interne).
  String? clip;
  setUp(() {
    clip = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clip = (call.arguments as Map)['text'] as String?;
          }
          if (call.method == 'Clipboard.getData') {
            return clip == null ? null : {'text': clip};
          }
          return null;
        });
  });

  group('Zweig aufteilen', () {
    test('als mehrere Zweige: erstes Wort bleibt, Rest danach', () {
      final doc = _doc(['Zelt Plane  Heringe', 'Kocher']);
      final t = _t(doc, 'Zelt Plane  Heringe');
      doc.select(t.id);
      InputActions.splitSelection(doc, asSubtopics: false);
      expect(doc.map.root.children.map((c) => c.text), [
        'Zelt',
        'Plane',
        'Heringe',
        'Kocher',
      ]);
      expect(doc.selection.length, 3);
      doc.undo();
      expect(doc.map.root.children.map((c) => c.text), [
        'Zelt Plane  Heringe',
        'Kocher',
      ], reason: 'Areole kann es rückgängig machen');
    });

    test('als mehrere Unterzweige; am Hauptthema immer Unterzweige', () {
      final doc = _doc(['Erste Hilfe Set']);
      final t = _t(doc, 'Erste Hilfe Set');
      doc.select(t.id);
      InputActions.splitSelection(doc, asSubtopics: true);
      expect(t.text, 'Erste');
      expect(t.children.map((c) => c.text), ['Hilfe', 'Set']);
      doc.map.root.text = 'Sommer Urlaub';
      doc.select(doc.map.root.id);
      InputActions.splitSelection(doc, asSubtopics: false);
      expect(doc.map.root.text, 'Sommer');
      expect(doc.map.root.children.last.text, 'Urlaub');
      final back = MmapReader.read(MmapWriter.write(doc.map));
      expect(diffMaps(doc.map, back), isEmpty);
    });

    test('am Cursor teilen: Rest wird Nebenzweig bzw. Unterzweig', () {
      final doc = _doc(['Schlafsack warm']);
      final t = _t(doc, 'Schlafsack warm');
      final s = InputActions.splitAtCaret(
        doc,
        t.id,
        'Schlafsack warm',
        10,
        asSubtopic: false,
      );
      expect(t.text, 'Schlafsack');
      expect(s!.text, 'warm');
      expect(doc.map.root.children.map((c) => c.text), ['Schlafsack', 'warm']);
      final u = InputActions.splitAtCaret(
        doc,
        s.id,
        'warm bis -5',
        4,
        asSubtopic: true,
      );
      expect(s.text, 'warm');
      expect(s.children.single, u);
      expect(u!.text, 'bis -5');
      expect(
        InputActions.splitAtCaret(doc, s.id, 'warm', 4, asSubtopic: true),
        isNull,
      );
    });
  });

  group('Datum und Uhrzeit', () {
    final when = DateTime(2026, 11, 19, 9, 5);
    test('Formate', () {
      expect(formatDateTime(when, DateTimeStyle.dateTime), '19.11.2026 09:05');
      expect(formatDateTime(when, DateTimeStyle.dateShortYear), '19.11.26');
      expect(
        formatDateTime(when, DateTimeStyle.dateLong),
        'Donnerstag, 19. November 2026',
      );
      expect(
        formatDateTime(when, DateTimeStyle.isoDateTime),
        '2026-11-19 09:05',
      );
    });

    test('ersetzt Platzhalter, sonst vorne; Formate rücken nach', () {
      final doc = _doc(['Hauptzweig', 'Abfahrt']);
      final a = _t(doc, 'Abfahrt');
      a.fontRanges = [FontRange(from: 0, to: 2, font: FontSpec()..bold = true)];
      doc.setSelection([_t(doc, 'Hauptzweig').id, a.id]);
      InputActions.insertDateTime(doc, when, DateTimeStyle.date);
      expect(doc.map.root.children.map((c) => c.text), [
        '19.11.2026',
        '19.11.2026 Abfahrt',
      ]);
      expect(a.fontRanges.single.from, 11);
      expect(a.fontRanges.single.to, 13);
    });
  });

  group('Einfügen-Sonderformen', () {
    test('als Anmerkung, als nächsten Zweig, innerhalb', () async {
      final doc = _doc(['Zelt', 'Kocher', 'Gas']);
      doc.select(_t(doc, 'Gas').id);
      await doc.copySelection();
      final zelt = _t(doc, 'Zelt');
      doc.select(zelt.id);
      expect(await InputActions.pasteAsCallout(doc), isTrue);
      expect(zelt.callouts.single.text, 'Gas');
      doc.select(zelt.id);
      expect(await InputActions.pasteAsNextTopic(doc), isTrue);
      expect(doc.map.root.children.map((c) => c.text), [
        'Zelt',
        'Gas',
        'Kocher',
        'Gas',
      ]);
      doc.select(_t(doc, 'Kocher').id);
      clip = 'mit  Kartusche\n';
      expect(await InputActions.pasteInside(doc), isTrue);
      expect(doc.primary!.text, 'Kocher mit  Kartusche');
      // Am Hauptthema gibt es keine Anmerkung (wie die Referenz).
      doc.select(doc.map.root.id);
      expect(await InputActions.pasteAsCallout(doc), isFalse);
    });

    test('unformatiert, als Link, als Notiz; Als Link kopieren', () async {
      final doc = _doc(['Ziel', 'Start']);
      final ziel = _t(doc, 'Ziel');
      doc.select(ziel.id);
      final url = await InputActions.copyAsLink(doc);
      expect(clip, url);
      expect(LinkTarget.topicIdOf(url!), ziel.id);
      final start = _t(doc, 'Start');
      doc.select(start.id);
      expect(await InputActions.pasteAsLink(doc), isTrue);
      expect(start.hyperlink!.url, url);
      expect(start.hyperlink!.absolute, isFalse);
      clip = 'www.intsode.com';
      expect(await InputActions.pasteAsLink(doc), isTrue);
      expect(start.moreLinks.single.url, 'https://www.intsode.com');
      clip = 'kein link';
      expect(await InputActions.pasteAsLink(doc), isFalse);
      clip = 'Zeile 1\nZeile <2>';
      expect(await InputActions.pasteAsNotes(doc), isTrue);
      expect(start.notesXhtml, contains('<p>Zeile &lt;2></p>'));
      clip = 'A\n\tB';
      expect(await InputActions.pastePlainText(doc), isTrue);
      expect(start.children.single.text, 'A');
      expect(start.children.single.children.single.text, 'B');
      final back = MmapReader.read(MmapWriter.write(doc.map));
      expect(diffMaps(doc.map, back), isEmpty);
    });

    test('Link-Erkennung', () {
      expect(InputActions.linkFromClipboard('a@b.de'), 'mailto:a@b.de');
      expect(
        InputActions.linkFromClipboard(r'C:\Daten\x.pdf'),
        r'C:\Daten\x.pdf',
      );
      expect(InputActions.linkFromClipboard('www.x.de'), 'https://www.x.de');
      expect(InputActions.linkFromClipboard('hallo welt'), isNull);
    });
  });

  test('Beschriftung wie die Referenz normalisiert', () {
    expect(normalizeLabelName('Mein Ziel 2!'), 'Mein_Ziel___');
    expect(normalizeLabelName('Über_Ä'), 'Über_Ä');
    final doc = _doc(['Ziel']);
    final t = _t(doc, 'Ziel');
    InputActions.setLabel(doc, t.id, 'Sprung ziel');
    expect(t.label, 'Sprung_ziel');
    expect(InputActions.labels(doc.map)['Sprung_ziel'], t);
    InputActions.setLabel(doc, t.id, '');
    expect(t.label, isNull);
  });

  group('Erinnerung', () {
    test('fällig, schlummern, verwerfen', () {
      final doc = _doc(['Tanken']);
      final t = _t(doc, 'Tanken');
      InputActions.setReminder(
        doc,
        t.id,
        TopicReminder(due: DateTime(2026, 11, 20, 8), leadMinutes: 30),
      );
      final r = t.reminder!;
      expect(r.isDue(DateTime(2026, 11, 20, 7, 29)), isFalse);
      expect(r.isDue(DateTime(2026, 11, 20, 7, 30)), isTrue);
      InputActions.snoozeReminder(
        doc,
        t.id,
        const Duration(minutes: 15),
        now: DateTime(2026, 11, 20, 7, 30),
      );
      expect(r.isDue(DateTime(2026, 11, 20, 7, 40)), isFalse);
      expect(r.isDue(DateTime(2026, 11, 20, 7, 45)), isTrue);
      InputActions.dismissReminder(doc, t.id);
      expect(r.dismissed, isTrue);
      expect(r.isDue(DateTime(2027)), isFalse);
      final back = MmapReader.read(MmapWriter.write(doc.map));
      expect(
        back.allTopics.firstWhere((x) => x.id == t.id).reminder!.dismissed,
        isTrue,
      );
    });

    test('Serie: Verwerfen springt zum nächsten Termin', () {
      final doc = _doc(['Gießen']);
      final t = _t(doc, 'Gießen');
      final now = DateTime.now();
      InputActions.setReminder(
        doc,
        t.id,
        TopicReminder(
          due: DateTime(
            now.year,
            now.month,
            now.day,
            now.hour,
          ).subtract(const Duration(days: 3)),
          recurrence: ReminderRecurrence.daily,
        ),
      );
      InputActions.dismissReminder(doc, t.id);
      final r = t.reminder!;
      expect(r.dismissed, isFalse);
      expect(r.due.isAfter(now), isTrue);
      expect(r.due.difference(now).inHours, lessThan(24));
      final m = TopicReminder(
        due: DateTime(2026, 1, 31, 9),
        recurrence: ReminderRecurrence.monthly,
      );
      expect(m.nextOccurrence(), DateTime(2026, 2, 28, 9));
    });
  });
}
