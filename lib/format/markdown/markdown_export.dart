// Markdown-Export.
//
// Zentralthema = `#`, Hauptäste = `##`, alles darunter = verschachtelte
// Liste. Fortschrittsmarker werden in Listen zur Checkbox (`[x]` bei 100 %,
// sonst `[ ]`, Zwischenstände mit Prozentangabe), in Überschriften zu ✅/⬜.
// Stock-Icons werden Emojis, Prioritäten 1️⃣–9️⃣, Tags `#Tag`, Links
// `[Text](url)`, Notizen eingerückte Zitate.

import '../../model/mind_map.dart';
import '../notes_xhtml.dart';
import '../stock_icons.dart';

class MarkdownExport {
  MarkdownExport._();

  static const _keycaps = ['1️⃣', '2️⃣', '3️⃣', '4️⃣', '5️⃣', '6️⃣', '7️⃣', '8️⃣', '9️⃣'];

  /// [MindMap] → Markdown.
  static String export(MindMap map) {
    final out = StringBuffer();
    _heading(out, map.root, 1);
    for (final c in map.root.children) {
      out.writeln();
      _heading(out, c, 2);
      if (c.children.isNotEmpty) out.writeln();
      for (final g in c.children) {
        _item(out, g, 0);
      }
    }
    for (final f in map.floatingTopics) {
      out.writeln();
      _heading(out, f, 2);
      if (f.children.isNotEmpty) out.writeln();
      for (final g in f.children) {
        _item(out, g, 0);
      }
    }
    return out.toString();
  }

  static void _heading(StringBuffer out, Topic t, int level) {
    final mark = switch (t.task.percentage) {
      null => '',
      100 => '✅ ',
      _ => '⬜ ',
    };
    out.writeln('${'#' * level} $mark${_line(t)}');
    _notes(out, t, '');
  }

  static void _item(StringBuffer out, Topic t, int depth) {
    final indent = '  ' * depth;
    final p = t.task.percentage;
    final box = switch (p) {
      null => '',
      100 => '[x] ',
      0 => '[ ] ',
      _ => '[ ] ($p %) ',
    };
    out.writeln('$indent- $box${_line(t)}');
    _notes(out, t, '$indent  ');
    for (final c in t.children) {
      _item(out, c, depth + 1);
    }
  }

  static String _line(Topic t) {
    final parts = <String>[];
    final prio = t.task.priority;
    if (prio != null && prio >= 1 && prio <= 9) parts.add(_keycaps[prio - 1]);
    for (final icon in t.icons) {
      final emoji = mmapStockIconEmoji[icon];
      if (emoji != null) parts.add(emoji);
    }
    final text = escape(t.text.replaceAll(RegExp(r'\s*\n\s*'), ' '));
    final link = t.hyperlink;
    parts.add(link == null ? text : '[$text](${link.url.replaceAll(' ', '%20')})');
    for (final tag in t.tags) {
      parts.add('#${tag.replaceAll(RegExp(r'\s+'), '_')}');
    }
    return parts.join(' ');
  }

  static void _notes(StringBuffer out, Topic t, String indent) {
    final notes = t.notesXhtml;
    if (notes == null) return;
    final plain = notesToPlainText(notes);
    if (plain.isEmpty) return;
    for (final line in plain.split('\n')) {
      out.writeln(line.isEmpty ? '$indent>' : '$indent> ${escape(line)}');
    }
  }

  /// Maskiert Markdown-Steuerzeichen, die Text sonst verändern würden.
  static String escape(String s) =>
      s.replaceAllMapped(RegExp(r'([\\`*_\[\]<>])'), (m) => '\\${m[1]}');
}
