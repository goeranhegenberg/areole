// Markdown-Import: Überschriften und (verschachtelte) Listen werden Zweige.
//
// Versteht auch, was der Markdown-Export schreibt: Checkboxen `[ ]`/`[x]`
// (Fortschritt 0/100 %, `[ ] (50 %)`), ✅/⬜ in Überschriften, Prioritäts-
// Ziffern 1️⃣–9️⃣, Icon-Emojis, Links `[Text](url)`, Tags `#Tag` am Ende und
// Notizen als Zitat (`> …`). Absätze ohne Liste werden zur Notiz des
// vorigen Zweigs.
//
// Gliederung: `#` = Hauptthema (nur wenn es genau eins gibt, sonst wird
// [fallbackTitle] zum Hauptthema), `##` = Hauptzweig, tiefere Überschriften
// und Listen hängen darunter.

import '../../model/mind_map.dart';
import '../mmap/mmap_ids.dart';
import '../notes_xhtml.dart';
import '../stock_icons.dart';
import '../textformats/markdown_dialects.dart';
import 'ai_markdown_import.dart';

class MarkdownImport {
  MarkdownImport._();

  static const _keycaps = ['1️⃣', '2️⃣', '3️⃣', '4️⃣', '5️⃣', '6️⃣', '7️⃣', '8️⃣', '9️⃣'];

  static final _heading = RegExp(r'^(#{1,6})\s+(.*?)\s*#*\s*$');
  static final _item = RegExp(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$');
  static final _checkbox = RegExp(r'^\[( |x|X)\]\s*(?:\((\d{1,3})\s*%\)\s*)?');
  static final _quote = RegExp(r'^\s*>\s?(.*)$');
  static final _link = RegExp(r'^\[(.*)\]\(([^)\s]+)\)$');
  static final _tagsAtEnd = RegExp(r'(?:\s+#([\p{L}\p{N}_\-]+))+\s*$', unicode: true);

  /// Markdown → [MindMap].
  static MindMap import(String text, {String fallbackTitle = 'Map'}) {
    // „Markdown für KI" (Frontmatter, Zweig-IDs, Eigenschaftszeilen).
    if (AiMarkdownImport.looksLike(text)) {
      return AiMarkdownImport.import(text, fallbackTitle: fallbackTitle);
    }
    // Varianten anderer Programme (YAML-Kopf, Markmap, Logseq).
    if (MarkdownDialects.looksLike(text)) {
      return MarkdownDialects.import(text,
          fallbackTitle: fallbackTitle,
          base: (t, title) => _import(t, title));
    }
    return _import(text, fallbackTitle);
  }

  static MindMap _import(String text, String fallbackTitle) {
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    final h1 = lines.where((l) => RegExp(r'^#\s').hasMatch(l)).length;
    final root = Topic(id: newMmapId(), text: fallbackTitle);
    final useH1AsRoot = h1 == 1;

    // Stapel der offenen Überschriften (Ebene → Thema).
    final headings = <(int, Topic)>[(useH1AsRoot ? 1 : 0, root)];
    // Stapel der Listeneinträge (Einrückung → Thema) unter der Überschrift.
    var items = <(int, Topic)>[];
    Topic last = root;
    final notes = <Topic, List<String>>{};

    Topic headingParent() => headings.last.$2;

    for (final raw in lines) {
      final line = raw.replaceAll('\t', '    ');
      if (line.trim().isEmpty) continue;
      final q = _quote.firstMatch(line);
      if (q != null) {
        (notes[last] ??= []).add(_unescape(q.group(1)!));
        continue;
      }
      final h = _heading.firstMatch(line);
      if (h != null) {
        final level = h.group(1)!.length;
        items = [];
        if (useH1AsRoot && level == 1) {
          _apply(root, h.group(2)!, heading: true);
          last = root;
          continue;
        }
        while (headings.length > 1 && headings.last.$1 >= level) {
          headings.removeLast();
        }
        final t = Topic(id: newMmapId());
        _apply(t, h.group(2)!, heading: true);
        headingParent().children.add(t);
        headings.add((level, t));
        last = t;
        continue;
      }
      final m = _item.firstMatch(line);
      if (m != null) {
        final indent = m.group(1)!.length;
        while (items.isNotEmpty && items.last.$1 >= indent) {
          items.removeLast();
        }
        final parent = items.isEmpty ? headingParent() : items.last.$2;
        final t = Topic(id: newMmapId());
        _apply(t, m.group(3)!, heading: false);
        parent.children.add(t);
        items.add((indent, t));
        last = t;
        continue;
      }
      // Absatz: Notiz zum letzten Zweig.
      (notes[last] ??= []).add(_unescape(line.trim()));
    }
    for (final e in notes.entries) {
      final text = e.value.join('\n').trim();
      if (text.isNotEmpty) e.key.notesXhtml = notesFromPlainText(text);
    }
    return MindMap(root: root);
  }

  static void _apply(Topic t, String content, {required bool heading}) {
    var s = content.trim();
    if (heading) {
      if (s.startsWith('✅')) {
        t.task.percentage = 100;
        s = s.substring('✅'.length).trim();
      } else if (s.startsWith('⬜')) {
        t.task.percentage = 0;
        s = s.substring('⬜'.length).trim();
      }
    }
    final cb = _checkbox.firstMatch(s);
    if (cb != null) {
      final done = cb.group(1)!.toLowerCase() == 'x';
      final pct = cb.group(2) == null ? null : int.tryParse(cb.group(2)!);
      t.task.percentage = done ? 100 : (pct?.clamp(0, 100) ?? 0);
      s = s.substring(cb.end).trim();
    }
    // Priorität und Icon-Emojis am Anfang.
    var changed = true;
    while (changed && s.isNotEmpty) {
      changed = false;
      for (var i = 0; i < _keycaps.length; i++) {
        if (s.startsWith(_keycaps[i])) {
          t.task.priority = i + 1;
          s = s.substring(_keycaps[i].length).trimLeft();
          changed = true;
        }
      }
      for (final e in mmapStockIconEmoji.entries) {
        if (s.startsWith('${e.value} ')) {
          t.icons.add(e.key);
          s = s.substring(e.value.length).trimLeft();
          changed = true;
        }
      }
    }
    final tags = _tagsAtEnd.firstMatch(s);
    if (tags != null && tags.start > 0) {
      t.tags.addAll(RegExp(r'#([\p{L}\p{N}_\-]+)', unicode: true)
          .allMatches(tags.group(0)!)
          .map((m) => m.group(1)!.replaceAll('_', ' ')));
      s = s.substring(0, tags.start).trim();
    }
    final link = _link.firstMatch(s);
    if (link != null) {
      t.hyperlink = Hyperlink(url: link.group(2)!.replaceAll('%20', ' '));
      s = link.group(1)!;
    }
    // Inline-Auszeichnung entfernen (**fett**, *kursiv*, `code`).
    s = s
        .replaceAllMapped(RegExp(r'(\*\*|__)(.+?)\1'), (m) => m.group(2)!)
        .replaceAllMapped(RegExp(r'(?<![\\*])\*(?!\s)(.+?)(?<!\s)\*'), (m) => m.group(1)!)
        .replaceAllMapped(RegExp(r'`([^`]*)`'), (m) => m.group(1)!);
    t.text = _unescape(s);
  }

  static String _unescape(String s) =>
      s.replaceAllMapped(RegExp(r'\\([\\`*_\[\]<>#])'), (m) => m.group(1)!);
}
