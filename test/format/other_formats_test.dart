// OPML, Markdown, eingerückter Text und die Fassade formats.dart.

import 'dart:io';

import 'package:areole/format/formats.dart';
import 'package:areole/format/markdown/markdown_export.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/format/opml/opml_format.dart';
import 'package:areole/format/text/indented_text.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'format_test_utils.dart';

/// Texte des Baums als eingerückte Liste (für Vergleiche).
List<String> outline(Topic t, [int depth = 0]) => [
      '${'  ' * depth}${t.text}',
      for (final c in t.children) ...outline(c, depth + 1),
    ];

void main() {
  late final packliste =
      MmapReader.read(fixtureBytes('2025_Fahrradtour Niederlande.mmap'));

  group('OPML', () {
    test('Export und Import ergeben denselben Baum', () {
      final opml = OpmlFormat.export(packliste);
      expect(opml, startsWith('<?xml version="1.0" encoding="UTF-8"?>'));
      expect(opml, contains('<opml version="2.0">'));
      final back = OpmlFormat.import(opml);
      expect(outline(back.root), outline(packliste.root));
    }, skip: packlistenSkip);

    test('Notizen und Links', () {
      final map = MindMap(
        root: Topic(id: 'r', text: 'Reise', children: [
          Topic(id: 'a', text: 'Bahn & Rad')
            ..notesXhtml = notesFromPlainText('Fahrradkarte\nnicht vergessen')
            ..hyperlink = Hyperlink(url: 'https://bahn.de'),
        ]),
      );
      final back = OpmlFormat.import(OpmlFormat.export(map));
      final a = back.root.children.single;
      expect(a.text, 'Bahn & Rad');
      expect(notesToPlainText(a.notesXhtml!), 'Fahrradkarte\nnicht vergessen');
      expect(a.hyperlink!.url, 'https://bahn.de');
    });

    test('mehrere äußere outlines werden Hauptäste unter dem Titel', () {
      const opml = '''<?xml version="1.0"?>
<opml version="1.0"><head><title>Einkauf</title></head><body>
  <outline text="Obst"><outline text="Äpfel"/></outline>
  <outline title="Brot"/>
</body></opml>''';
      final map = OpmlFormat.import(opml);
      expect(outline(map.root), ['Einkauf', '  Obst', '    Äpfel', '  Brot']);
    });

    test('kein OPML ergibt FormatException', () {
      expect(() => OpmlFormat.import('<html/>'), throwsFormatException);
      expect(() => OpmlFormat.import('kaputt <'), throwsFormatException);
    });
  });

  group('Markdown', () {
    test('Überschriften, Listen, Checkboxen und Marker', () {
      final map = MindMap(
        root: Topic(id: 'r', text: 'Packliste', children: [
          Topic(id: 'k', text: 'Kleidung', children: [
            Topic(id: '1', text: 'Jacke')..task.percentage = 100,
            Topic(id: '2', text: 'Mütze')
              ..task.percentage = 0
              ..icons = ['${kUrn}FlagRed'],
            Topic(id: '3', text: 'Handschuhe', children: [
              Topic(id: '4', text: 'dünn')..task.percentage = 50,
            ])
              ..tags = ['Göran']
              ..task.priority = 1,
          ]),
          Topic(id: 'z', text: 'Zelt')
            ..task.percentage = 100
            ..notesXhtml = notesFromPlainText('Heringe zählen')
            ..hyperlink = Hyperlink(url: 'https://example.com/zelt'),
        ]),
      );
      final md = MarkdownExport.export(map);
      expect(
        md,
        '# Packliste\n'
        '\n'
        '## Kleidung\n'
        '\n'
        '- [x] Jacke\n'
        '- [ ] 🚩 Mütze\n'
        '- 1️⃣ Handschuhe #Göran\n'
        '  - [ ] (50 %) dünn\n'
        '\n'
        '## ✅ [Zelt](https://example.com/zelt)\n'
        '> Heringe zählen\n',
      );
    });

    test('echte Packliste: jede Zeile ist ein Thema', () {
      final md = MarkdownExport.export(packliste);
      final count = packliste.allTopics.length;
      final lines = md
          .split('\n')
          .where((l) => l.startsWith('#') || l.trimLeft().startsWith('- '))
          .length;
      expect(lines, count);
      expect(md, contains('- [ ] Isomatte'));
    }, skip: packlistenSkip);

    test('Sonderzeichen werden maskiert', () {
      expect(MarkdownExport.escape('a*b_[c]'), r'a\*b\_\[c\]');
    });
  });

  group('Eingerückter Text', () {
    test('Export und Import mit Tabs', () {
      final text = IndentedText.export(packliste);
      final back = IndentedText.import(text);
      expect(outline(back.root), outline(packliste.root));
    }, skip: packlistenSkip);

    test('Leerzeichen und Aufzählungszeichen', () {
      const text = 'Reise\n'
          '  - Kleidung\n'
          '    * Jacke\n'
          '    • Mütze\n'
          '  - Essen\n'
          '\n'
          '    1. Brot\n';
      final map = IndentedText.import(text);
      expect(outline(map.root), [
        'Reise',
        '  Kleidung',
        '    Jacke',
        '    Mütze',
        '  Essen',
        '    Brot',
      ]);
    });

    test('mehrere Wurzeln bekommen ein Zentralthema', () {
      final map = IndentedText.import('A\n\tA1\nB', fallbackTitle: 'Liste');
      expect(outline(map.root), ['Liste', '  A', '    A1', '  B']);
    });
  });

  group('Fassade', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('areole_formats_'));
    tearDown(() => tmp.deleteSync(recursive: true));

    test('Format nach Endung', () {
      expect(MapFileFormat.forPath('a/B.MMAP'), MapFileFormat.mmap);
      expect(MapFileFormat.forPath('x.opml'), MapFileFormat.opml);
      expect(MapFileFormat.forPath('x.md'), MapFileFormat.markdown);
      expect(MapFileFormat.forPath('x.txt'), MapFileFormat.text);
      expect(MapFileFormat.forPath('x.docx'), isNull);
      expect(MapFileFormat.importExtensions,
          containsAll(['areole', 'mmap', 'opml', 'md', 'markdown', 'txt']));
    });

    test('exportFile/importFile für alle Formate', () async {
      for (final ext in ['mmap', 'opml', 'txt', 'md']) {
        final path = p.join(tmp.path, 'packliste.$ext');
        await exportFile(packliste, path);
        final back = await importFile(path);
        expect(outline(back.root), outline(packliste.root), reason: ext);
      }
      final md = p.join(tmp.path, 'packliste.md');
      await exportFile(packliste, md);
      expect(File(md).readAsStringSync(), startsWith('# '));
    }, skip: packlistenSkip);

    test('nicht unterstützte Endungen mit klarer Meldung', () async {
      // Erkennung am Inhalt: ein ZIP ohne Map-Inhalt ist keine Mindmap.
      final docx = File(p.join(tmp.path, 'x.docx'))
        ..writeAsBytesSync([0x50, 0x4B, 0x05, 0x06, ...List.filled(18, 0)]);
      await expectLater(importFile(docx.path),
          throwsA(isA<UnsupportedFormatException>().having((e) => e.message,
              'message', allOf(contains('„x.docx" ist keine Mindmap'),
                  contains('Mindmap (.mmap)'), contains('OPML (.opml)')))));
      await expectLater(exportFile(packliste, p.join(tmp.path, 'x.pdf')),
          throwsA(isA<UnsupportedError>()));
    }, skip: packlistenSkip);

    test('Text-Import mit Latin-1 und BOM', () async {
      final path = p.join(tmp.path, 'alt.txt');
      File(path).writeAsBytesSync([0x4d, 0xfc, 0x74, 0x7a, 0x65]); // "Mütze"
      expect((await importFile(path)).root.text, 'Mütze');
      File(path).writeAsBytesSync([0xef, 0xbb, 0xbf, 0x41]);
      expect((await importFile(path)).root.text, 'A');
    });
  });
}
