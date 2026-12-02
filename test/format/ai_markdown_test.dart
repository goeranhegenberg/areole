// „Markdown für KI": Golden-Text der Feldtest-Map, Roundtrip (Export →
// Import → Export identisch, auch mit IDs), Sonderzeichen, Symbolnamen.

import 'dart:io';

import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/format/markdown/ai_markdown.dart';
import 'package:areole/format/markdown/ai_markdown_import.dart';
import 'package:areole/format/markdown/icon_names.dart';
import 'package:areole/format/markdown/markdown_import.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ai_test_map.dart';

const _golden = 'test/format/goldens/ai_markdown_full.md';

String _withoutDataLines(String md) => md
    .split('\n')
    .where((l) => !RegExp(r'^\s*(Anhang|Bild): ').hasMatch(l))
    .join('\n');

void main() {
  test('Symbolnamen gleich der Symbol-Bibliothek', () {
    expect(stockIconNames.length, StockIcons.catalog.length);
    for (final i in StockIcons.catalog) {
      expect(stockIconNames[i.urn], i.label, reason: i.urn);
    }
  });

  test('Golden: Feldtest-Map mit allen Elementen', () {
    final md = AiMarkdownExport.export(aiTestMap());
    final f = File(_golden);
    if (!f.existsSync() || const bool.fromEnvironment('UPDATE_GOLDEN')) {
      f
        ..createSync(recursive: true)
        ..writeAsStringSync(md);
    }
    expect(md, f.readAsStringSync().replaceAll('\r\n', '\n'));
    // Stichproben, damit ein falsch erzeugtes Golden auffällt.
    expect(md, startsWith('---\ntitle: "Feldtest"\nauthor: "Göran Hegenberg"\n'
        'date: 2026-11-04\ntopics: '));
    expect(md, contains('format: areole-markdown/1'));
    expect(md, contains('## [ ] (50 %) Aufgabe\nPriorität: 2\n'
        'Start: 2026-11-02 08:00\nFällig: 2026-11-20 17:30\nDauer: 1 Tag\n'
        'Aufwand: 4 h\nMeilenstein: ja\nRessourcen: Göran, Elke\n'));
    expect(md, contains('Symbole: 🚩 Flagge rot, ✔️ Erledigt'));
    expect(md, contains('Tags: Göran, Packen'));
    expect(md, contains('Link: https://intsode.com/areole'));
    expect(md, contains('Anhang: notiz.txt'));
    expect(md, contains('Eigenschaft Gewicht (Zahl, berechnet): 1.25'));
    expect(md, contains('Eigenschaft Laden: Globetrotter'));
    expect(md, contains('Formel: [Gewicht]=SUM(Children[Gewicht])'));
    expect(md, contains('Umrandung: ja'));
    expect(md, contains('Anmerkung: Callout-Hinweis'));
    expect(md, contains('> Erste Zeile\n> Zweite Zeile & mehr'));
    expect(md, contains('- [x] Socken\n  - [ ] Wolle'));
    expect(md, contains('## Freie Zweige <!-- areole:floating -->\n\n- Freies Thema'));
    expect(md, contains('- Aufgabe → Mit allem — hängt ab von'));
    expect(md, contains('## Abhängigkeiten <!-- areole:dependencies -->\n\n'
        '- Aufgabe → Formatiert — Anfang-Anfang'));
    expect(md, isNot(contains('<!-- id:')));
  });

  for (final h in AiMarkdownHierarchy.values) {
    test('Roundtrip mit IDs (${h.name})', () {
      final map = aiTestMap();
      final o = AiMarkdownOptions(hierarchy: h, includeIds: true);
      final md = AiMarkdownExport.export(map, options: o);
      final back = MarkdownImport.import(md);
      // Gleiche IDs, Texte, Aufgaben, Symbole … → gleicher Text (ohne Bilddaten).
      final again = AiMarkdownExport.export(back, options: o);
      expect(again, _withoutDataLines(md));

      expect(back.root.id, map.root.id);
      final orig = {for (final t in map.allTopics) t.id: t};
      for (final t in back.allTopics) {
        final o = orig[t.id];
        expect(o, isNotNull, reason: t.text);
        expect(t.text, o!.text);
        expect(t.task.percentage, o.task.percentage);
        expect(t.task.priority, o.task.priority);
        expect(t.task.startDate, o.task.startDate);
        expect(t.task.dueDate, o.task.dueDate);
        expect(t.task.durationMinutes, o.task.durationMinutes);
        expect(t.task.resources, o.task.resources);
        expect(t.icons, o.icons);
        expect(t.tags, o.tags);
        expect(t.hyperlink?.url, o.hyperlink?.url);
        expect(t.formulas, o.formulas);
        expect([for (final p in t.properties) '${p.name}=${p.value}:${p.type}'],
            [for (final p in o.properties) '${p.name}=${p.value}:${p.type}']);
        expect(t.callouts.map((c) => c.id), o.callouts.map((c) => c.id));
        expect(t.notesXhtml == null ? '' : notesToPlainText(t.notesXhtml!),
            o.notesXhtml == null ? '' : notesToPlainText(o.notesXhtml!));
      }
      expect(back.allTopics.length, map.allTopics.length);
      expect(back.floatingTopics.single.id, map.floatingTopics.single.id);
      expect(back.boundaries.map((b) => b.topicId), map.boundaries.map((b) => b.topicId));
      expect([for (final r in back.relationships) '${r.id} ${r.fromId} ${r.toId} ${r.label} ${r.dependency}'],
          [for (final r in map.relationships) '${r.id} ${r.fromId} ${r.toId} ${r.label} ${r.dependency}']);
      expect(back.metadata.title, 'Feldtest');
      expect(back.metadata.author, 'Göran Hegenberg');
    });
  }

  test('Roundtrip ohne IDs findet Beziehungen über den Text', () {
    final map = aiTestMap();
    final md = AiMarkdownExport.export(map);
    final back = AiMarkdownImport.import(md);
    expect(back.relationships, hasLength(3));
    final dep = back.relationships.firstWhere((r) => r.dependency != null);
    expect(back.findById(dep.fromId)!.text, 'Aufgabe');
    expect(back.findById(dep.toId)!.text, 'Formatiert');
    expect(dep.dependency, TaskDependency.startToStart);
    expect(_withoutDataLines(AiMarkdownExport.export(back)), _withoutDataLines(md));
  });

  test('Sonderzeichen bleiben erhalten', () {
    final texts = [
      'Stern * und _Unterstrich_ **fett**',
      '[x] kein Haken',
      '# keine Überschrift #',
      '1. keine Nummer',
      'Zeile 1\nZeile 2',
      'Pfeil → und — Strich',
      r'Backslash \ und `Code` <b>kein HTML</b> <br>',
      'Emoji 🚩 ✔️ „Anführung" \'x\' & %',
      'Priorität: 2',
      '- Strich am Anfang',
      '> kein Zitat',
      '',
      '(leer) ist Platzhalter',
    ];
    final root = Topic(id: newMmapId(), text: 'Sonder "Zeichen" \\ Map');
    for (final t in texts) {
      root.children.add(Topic(id: newMmapId(), text: t)
        ..children = [Topic(id: newMmapId(), text: t)]);
    }
    final map = MindMap(root: root)
      ..metadata.title = 'Titel mit "Anführung" und \\ Backslash';
    for (final h in AiMarkdownHierarchy.values) {
      final md = AiMarkdownExport.export(map,
          options: AiMarkdownOptions(hierarchy: h, includeIds: true));
      final back = AiMarkdownImport.read(md);
      expect(back.frontmatter['title'], map.metadata.title);
      expect(back.map.root.text, root.text);
      final got = back.map.root.children.map((c) => c.text).toList();
      // „(leer)" als echter Text ist der einzige bekannte Grenzfall.
      expect(got.sublist(0, got.length - 1), texts.sublist(0, texts.length - 1),
          reason: md);
      for (final c in back.map.root.children) {
        expect(c.children.single.text, c.text);
      }
    }
  });

  test('Von einer KI bearbeiteter Text (ohne Frontmatter, freie Form)', () {
    const md = '''
# Reise <!-- id:AAAAAAAAAAAAAAAAAAAAAA== -->

## Kleidung
- [x] Mütze
  Priorität: 1
  Fällig: 03.12.2026
  Symbole: Flagge rot, 🟩
  Tags: Winter; Kopf
- [ ] (25 %) Handschuhe <!-- id:kaputt -->
  Das ist eine Notiz als Absatz.
  Start: morgen
- Neue Sache
''';
    final map = MarkdownImport.import(md);
    expect(map.root.id, 'AAAAAAAAAAAAAAAAAAAAAA==');
    final k = map.root.children.single;
    expect(k.text, 'Kleidung');
    final m = k.children[0];
    expect(m.task.percentage, 100);
    expect(m.task.priority, 1);
    expect(m.task.dueDate, DateTime(2026, 12, 3));
    expect(m.icons, ['${kUrn}FlagRed', '${kUrn}FlagGreen']);
    expect(m.tags, ['Winter', 'Kopf']);
    final h = k.children[1];
    expect(h.task.percentage, 25);
    expect(h.id, isNot('kaputt'));
    expect(notesToPlainText(h.notesXhtml!), 'Das ist eine Notiz als Absatz.\nStart: morgen');
    expect(k.children[2].text, 'Neue Sache');
  });

  test('Teilbaum-Export: nur der Zweig, Beziehungen innerhalb', () {
    final map = aiTestMap();
    final rich = map.root.children.firstWhere((t) => t.text == 'Mit allem');
    final md = AiMarkdownExport.export(map, branch: rich);
    expect(md, contains('branch: "Mit allem"'));
    expect(md, contains('topics: 3'));
    expect(md, contains('# Mit allem'));
    expect(md, isNot(contains('Freie Zweige')));
    expect(md, isNot(contains('Beziehungen')));
  });

  test('Datumsformate und Dauer', () {
    expect(parseAiDate('2026-11-02'), DateTime(2026, 11, 2));
    expect(parseAiDate('2026-11-02T08:30:00'), DateTime(2026, 11, 2, 8, 30));
    expect(parseAiDate('31.02.2026'), isNull);
    expect(parseAiDuration('2 Tage'), 960);
    expect(parseAiDuration('1,5 Tage'), 720);
    expect(parseAiDuration('3 h'), 180);
    expect(parseAiDuration('90 min'), 90);
    expect(aiDuration(960), '2 Tage');
    expect(aiDuration(90), '90 min');
  });
}
