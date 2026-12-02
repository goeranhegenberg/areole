// Markdown-Varianten anderer Programme beim Lesen: Markmap, Obsidian
// (Gliederung und Plugin „Enhancing Mindmap"), Logseq. Reines Dart.
//
// - YAML-Kopf (`---` … `---`): wird nicht mehr zur Notiz. `title` →
//   Dokumenttitel (und Hauptthema, wenn die Datei keines vorgibt), `tags` →
//   Tags am Hauptthema, `author` → Autor. Markmap-Optionen (`markmap:`) und
//   `mindmap-plugin:` werden übergangen.
// - Markmap: `<!-- markmap: fold -->` (bzw. `foldAll`) am Zweig → eingeklappt.
// - Logseq: Blöcke `- …` (Tabs), Eigenschaften `schluessel:: wert` →
//   Eigenschaften (`collapsed:: true` → eingeklappt, `id::` entfällt),
//   Seiten-Eigenschaften am Anfang → Hauptthema, `TODO`/`DOING`/`NOW`/`LATER`/
//   `WAITING` → Haken offen, `DONE` → erledigt, `[#A]`–`[#C]` → Priorität 1–3,
//   `SCHEDULED:`/`DEADLINE:` → Start/Fällig, Folgezeilen → Notiz.
//
// Der Rest (Überschriften, Listen, Haken, Links, Tags) bleibt beim Markdown-
// Import (`lib/format/markdown/markdown_import.dart`), der diese Datei über
// [MarkdownDialects.looksLike] aufruft.

import '../../model/mind_map.dart';
import '../mmap/mmap_ids.dart';
import '../notes_xhtml.dart';

/// Liest Markdown; `base` ist der gewöhnliche Markdown-Import.
typedef MarkdownBaseImport = MindMap Function(String text, String fallbackTitle);

class MarkdownDialects {
  MarkdownDialects._();

  static final _fold = RegExp(r'\s*<!--\s*markmap:\s*fold(All)?\s*-->', caseSensitive: false);
  static final _logseqProperty = RegExp(r'^\s*([A-Za-z][\w\-]*)::(?:\s+(.*?))?\s*$');
  static final _logseqMarker =
      RegExp(r'^\s*-\s+(TODO|DOING|NOW|LATER|WAITING|WAIT|DONE|CANCELED|CANCELLED)\s');

  /// Braucht [text] die Varianten-Behandlung (YAML-Kopf, Markmap-Marke,
  /// Logseq-Eigenschaften oder -Aufgaben)?
  static bool looksLike(String text) =>
      _frontmatter(text) != null ||
      _fold.hasMatch(text) ||
      _isLogseq(text);

  /// Logseq: Eigenschaften `a:: b` oder Aufgaben `- TODO …`, aber keine
  /// Überschriften außerhalb von Blöcken (sonst gewöhnliches Markdown).
  static bool _isLogseq(String text) {
    var hit = false;
    for (final l in text.split('\n')) {
      if (_heading.hasMatch(l)) return false;
      if (_logseqProperty.hasMatch(l) || _logseqMarker.hasMatch(l)) hit = true;
    }
    return hit;
  }

  /// Liest [text]; [base] = gewöhnlicher Markdown-Import für den Rest.
  static MindMap import(String text,
      {required String fallbackTitle, required MarkdownBaseImport base}) {
    text = text.replaceAll('\r\n', '\n');
    final front = _frontmatter(text);
    final body = front == null ? text : text.substring(front.$2);
    final fields = front?.$1 ?? const <String, Object>{};
    final title = fields['title'] is String ? fields['title'] as String : null;

    final MindMap map;
    if (_isLogseq(body)) {
      map = _logseq(body, title ?? fallbackTitle);
    } else {
      final h1 = RegExp(r'^#\s', multiLine: true).allMatches(body).length;
      final root = h1 == 1 ? fallbackTitle : (title ?? fallbackTitle);
      map = _withFolds(body, root, base, synthRoot: h1 != 1);
    }
    if (title != null) map.metadata.title = title;
    final author = fields['author'];
    if (author is String) map.metadata.author = author;
    final tags = fields['tags'];
    for (final t in tags is List<String> ? tags : tags is String ? [tags] : const <String>[]) {
      if (!map.root.tags.contains(t)) map.root.tags.add(t);
    }
    return map;
  }

  // ---------------------------------------------------------------- YAML-Kopf

  /// Einfacher YAML-Kopf: (Felder, Länge bis nach dem zweiten `---`).
  /// Werte: Text oder Liste (`[a, b]` bzw. `- a`-Zeilen).
  static (Map<String, Object>, int)? _frontmatter(String text) {
    final m = RegExp(r'^---[ \t]*\r?\n([\s\S]*?)\r?\n---[ \t]*(\r?\n|$)')
        .firstMatch(text);
    if (m == null) return null;
    final fields = <String, Object>{};
    String? listKey;
    for (final line in m.group(1)!.split('\n')) {
      if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
      final item = RegExp(r'^\s+-\s+(.*)$').firstMatch(line);
      if (item != null && listKey != null) {
        (fields[listKey] as List<String>).add(_scalar(item.group(1)!));
        continue;
      }
      final kv = RegExp(r'^([\w\-]+)\s*:\s*(.*)$').firstMatch(line);
      if (kv == null) continue;
      final key = kv.group(1)!, value = kv.group(2)!.trim();
      listKey = null;
      if (value.isEmpty) {
        fields[key] = <String>[];
        listKey = key;
      } else if (value.startsWith('[') && value.endsWith(']')) {
        fields[key] = [
          for (final v in value.substring(1, value.length - 1).split(','))
            if (v.trim().isNotEmpty) _scalar(v),
        ];
      } else {
        fields[key] = _scalar(value);
      }
    }
    return (fields, m.end);
  }

  static String _scalar(String v) {
    final s = v.trim();
    if (s.length >= 2 &&
        ((s.startsWith('"') && s.endsWith('"')) ||
            (s.startsWith("'") && s.endsWith("'")))) {
      return s.substring(1, s.length - 1);
    }
    return s.startsWith('#') ? s.substring(1) : s;
  }

  // ---------------------------------------------------------------- Markmap

  static final _heading = RegExp(r'^(#{1,6})\s+(.*?)\s*#*\s*$');
  static final _item = RegExp(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$');
  static final _quote = RegExp(r'^\s*>\s?(.*)$');

  /// Liest mit [base] und klappt die Zweige mit Markmap-Marke ein. Die
  /// Zuordnung geht über die Reihenfolge: jede Überschrift und jeder
  /// Listeneintrag ist (in Dateireihenfolge) ein Zweig.
  static MindMap _withFolds(String body, String fallbackTitle,
      MarkdownBaseImport base, {required bool synthRoot}) {
    final lines = body.split('\n');
    final folded = <int>[];
    var n = 0;
    final cleaned = <String>[];
    for (final raw in lines) {
      final line = raw.replaceAll('\t', '    ');
      final isTopic = line.trim().isNotEmpty &&
          !_quote.hasMatch(line) &&
          (_heading.hasMatch(line) || _item.hasMatch(line));
      if (isTopic) {
        if (_fold.hasMatch(raw)) folded.add(n);
        n++;
      }
      cleaned.add(raw.replaceAll(_fold, ''));
    }
    final map = base(cleaned.join('\n'), fallbackTitle);
    final order = <Topic>[];
    void walk(Topic t) {
      order.add(t);
      t.children.forEach(walk);
    }

    if (synthRoot) {
      map.root.children.forEach(walk);
    } else {
      walk(map.root);
    }
    if (order.length == n) {
      for (final i in folded) {
        order[i].collapsed = true;
      }
    }
    return map;
  }

  // ---------------------------------------------------------------- Logseq

  static final _block = RegExp(r'^([ \t]*)-(?:\s+(.*))?$');
  static final _priority = RegExp(r'^\[#([ABC])\]\s*');
  static final _tags =
      RegExp(r'(?:\s+#(\[\[[^\]]+\]\]|[\p{L}\p{N}_\-/]+))+\s*$', unicode: true);
  static final _date = RegExp(r'^(SCHEDULED|DEADLINE):\s*<(\d{4}-\d{2}-\d{2})(?:\s+\w+)?(?:\s+(\d{1,2}):(\d{2}))?[^>]*>');

  static MindMap _logseq(String body, String title) {
    final root = Topic(id: newMmapId(), text: title);
    final stack = <(int, Topic)>[];
    final notes = <Topic, List<String>>{};
    var started = false;
    final unit = _indentUnit(body);
    for (final raw in body.split('\n')) {
      if (raw.trim().isEmpty) continue;
      final b = _block.firstMatch(raw);
      if (b != null) {
        started = true;
        final depth = _depth(b.group(1)!, unit);
        while (stack.isNotEmpty && stack.last.$1 >= depth) {
          stack.removeLast();
        }
        final t = Topic(id: newMmapId());
        _logseqContent(t, b.group(2) ?? '');
        (stack.isEmpty ? root : stack.last.$2).children.add(t);
        stack.add((depth, t));
        continue;
      }
      final target = started && stack.isNotEmpty ? stack.last.$2 : root;
      final line = raw.trim();
      final p = _logseqProperty.firstMatch(line);
      if (p != null) {
        _logseqProp(target, p.group(1)!, p.group(2) ?? '', page: !started);
        continue;
      }
      final d = _date.firstMatch(line);
      if (d != null) {
        final day = DateTime.parse(d.group(2)!);
        final at = d.group(3) == null
            ? day
            : day.add(Duration(
                hours: int.parse(d.group(3)!), minutes: int.parse(d.group(4)!)));
        if (d.group(1) == 'SCHEDULED') {
          target.task.startDate = at;
        } else {
          target.task.dueDate = at;
        }
        continue;
      }
      (notes[target] ??= []).add(line);
    }
    for (final e in notes.entries) {
      e.key.notesXhtml = notesFromPlainText(e.value.join('\n'));
    }
    return MindMap(root: root);
  }

  static int _indentUnit(String body) {
    var unit = 0;
    for (final l in body.split('\n')) {
      final b = _block.firstMatch(l);
      if (b == null) continue;
      final spaces = b.group(1)!.replaceAll('\t', '').length;
      if (spaces > 0 && (unit == 0 || spaces < unit)) unit = spaces;
    }
    return unit == 0 ? 2 : unit;
  }

  static int _depth(String indent, int unit) =>
      '\t'.allMatches(indent).length + indent.replaceAll('\t', '').length ~/ unit;

  static void _logseqContent(Topic t, String content) {
    var s = content.trim();
    final marker = RegExp(r'^(TODO|DOING|NOW|LATER|WAITING|WAIT|DONE)\s+').firstMatch(s);
    if (marker != null) {
      t.task.percentage = marker.group(1) == 'DONE' ? 100 : 0;
      s = s.substring(marker.end);
    }
    final prio = _priority.firstMatch(s);
    if (prio != null) {
      t.task.priority = 'ABC'.indexOf(prio.group(1)!) + 1;
      s = s.substring(prio.end);
    }
    final tags = _tags.firstMatch(s);
    if (tags != null && tags.start > 0) {
      for (final m in RegExp(r'#(\[\[[^\]]+\]\]|[\p{L}\p{N}_\-/]+)', unicode: true)
          .allMatches(tags.group(0)!)) {
        final tag = m.group(1)!;
        t.tags.add(tag.startsWith('[[') ? tag.substring(2, tag.length - 2) : tag);
      }
      s = s.substring(0, tags.start).trim();
    }
    final link = RegExp(r'^\[([^\]]*)\]\(([^)\s]+)\)$').firstMatch(s);
    if (link != null) {
      t.hyperlink = Hyperlink(url: link.group(2)!);
      s = link.group(1)!;
    }
    t.text = s;
  }

  static void _logseqProp(Topic t, String key, String value, {required bool page}) {
    switch (key.toLowerCase()) {
      case 'collapsed':
        t.collapsed = value.trim() == 'true';
      case 'id' || 'heading':
        break; // Interne Logseq-Angaben.
      case 'title' when page:
        if (value.isNotEmpty) t.text = value;
      case 'tags' when page:
        for (final v in value.split(',')) {
          final tag = v.trim().replaceAll(RegExp(r'^\[\[|\]\]$'), '').replaceFirst('#', '');
          if (tag.isNotEmpty && !t.tags.contains(tag)) t.tags.add(tag);
        }
      default:
        t.properties.add(CustomProperty(name: key, value: value));
    }
  }
}
