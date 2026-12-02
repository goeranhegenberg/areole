// Markdown-Import: eigene Exporte kommen gleich zurück, normale
// Markdown-Listen (Überschriften, Checkboxen, Notizen) werden Zweige.

import 'package:areole/format/markdown/markdown_export.dart';
import 'package:areole/format/markdown/markdown_import.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../format/format_test_utils.dart';

String _tree(Topic t, [int d = 0]) => [
      '${'  ' * d}${t.text}|${t.task.percentage}|${t.task.priority}|${t.icons.join(',')}',
      for (final c in t.children) _tree(c, d + 1),
    ].join('\n');

void main() {
  test('Export → Import aller Packlisten: gleicher Baum mit Haken', () {
    for (final f in packlistFixtures()) {
      final map = MmapReader.read(f.readAsBytesSync());
      final back = MarkdownImport.import(MarkdownExport.export(map));
      // Freie Anmerkungen stehen im Markdown als weitere ## – beim Import
      // werden sie Hauptzweige.
      map.root.children.addAll(map.floatingTopics);
      // Mehrzeilige Texte werden im Export zu einer Zeile.
      for (final t in map.allTopics) {
        t.text = t.text.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
      }
      expect(_tree(back.root), _tree(map.root), reason: f.path);
    }
  }, skip: packlistenSkip);

  test('übliches Markdown: Überschriften, Listen, Checkboxen, Notizen, Links', () {
    const md = '''
# Wochenende

Kurzer Trip an die Ostsee.

## Kleidung
- [x] Badehose
- [ ] Pullover
  - [ ] (50 %) dicker Pullover
* Regenjacke

## Technik
1. [Ladekabel](https://example.com/kabel) #Elektro
2. Powerbank
   > voll laden!

### Kamera
- Akku
''';
    final m = MarkdownImport.import(md, fallbackTitle: 'x');
    expect(m.root.text, 'Wochenende');
    expect(notesToPlainText(m.root.notesXhtml!), 'Kurzer Trip an die Ostsee.');
    final kleidung = m.root.children[0];
    expect(kleidung.children.map((t) => t.text),
        ['Badehose', 'Pullover', 'Regenjacke']);
    expect(kleidung.children[0].task.percentage, 100);
    expect(kleidung.children[1].task.percentage, 0);
    expect(kleidung.children[1].children.single.task.percentage, 50);
    expect(kleidung.children[2].task.percentage, isNull);
    final technik = m.root.children[1];
    expect(technik.children.map((t) => t.text),
        ['Ladekabel', 'Powerbank', 'Kamera']);
    expect(technik.children[0].hyperlink!.url, 'https://example.com/kabel');
    expect(technik.children[0].tags, ['Elektro']);
    expect(notesToPlainText(technik.children[1].notesXhtml!), 'voll laden!');
    expect(technik.children[2].children.single.text, 'Akku');
  });

  test('ohne oder mit mehreren H1: Dateiname als Hauptthema', () {
    final m = MarkdownImport.import('- a\n- b\n  - c', fallbackTitle: 'Liste');
    expect(m.root.text, 'Liste');
    expect(m.root.children.map((t) => t.text), ['a', 'b']);
    expect(m.root.children[1].children.single.text, 'c');
    final two = MarkdownImport.import('# A\n# B\n- x', fallbackTitle: 'Datei');
    expect(two.root.text, 'Datei');
    expect(two.root.children.map((t) => t.text), ['A', 'B']);
  });

  test('importierte Map übersteht eine .mmap-Runde', () {
    final m = MarkdownImport.import('# Reise\n## Packen\n- [ ] Zelt\n- [x] Schlafsack');
    final back = MmapReader.read(MmapWriter.write(m));
    expect(_tree(back.root), _tree(m.root));
  });
}
