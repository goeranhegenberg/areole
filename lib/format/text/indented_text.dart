// Eingerückter Text: eine Zeile = ein Thema, Einrückung = Tiefe.
//
// Export mit Tabs. Import erkennt Tabs oder Leerzeichen (kleinste
// Einrückung = eine Stufe) und entfernt übliche Aufzählungszeichen
// (`-`, `*`, `•`, `+`). Mehrere Zeilen ohne Einrückung werden zu
// Hauptästen unter einem Zentralthema [fallbackTitle].

import '../../model/mind_map.dart';
import '../mmap/mmap_ids.dart';

class IndentedText {
  IndentedText._();

  /// [MindMap] → eingerückter Text (Tabs, Zeilenende `\n`).
  static String export(MindMap map) {
    final out = StringBuffer();
    void walk(Topic t, int depth) {
      out.writeln('${'\t' * depth}${t.text.replaceAll(RegExp(r'\s*\n\s*'), ' ')}');
      for (final c in t.children) {
        walk(c, depth + 1);
      }
    }

    walk(map.root, 0);
    for (final f in map.floatingTopics) {
      walk(f, 1);
    }
    return out.toString();
  }

  static final _bullet = RegExp(r'^([-*+•]|\d+[.)])\s+');

  /// Eingerückter Text → [MindMap].
  static MindMap import(String text, {String fallbackTitle = 'Map'}) {
    final lines = text
        .replaceAll('\r\n', '\n')
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return MindMap(root: Topic(id: newMmapId(), text: fallbackTitle));
    }
    // Einrückungsbreite je Zeile (Tab = eine Stufe, Leerzeichen gezählt).
    final usesTabs = lines.any((l) => l.startsWith('\t'));
    int width(String l) {
      final m = RegExp(r'^[ \t]*').firstMatch(l)!.group(0)!;
      return usesTabs ? '\t'.allMatches(m).length : m.length;
    }

    final widths = lines.map(width).toList();
    final steps = widths.where((w) => w > 0).toList();
    final unit = usesTabs || steps.isEmpty
        ? 1
        : steps.reduce((a, b) => a < b ? a : b);

    final top = <Topic>[];
    // Stapel aus (Tiefe, Thema).
    final stack = <(int, Topic)>[];
    for (var i = 0; i < lines.length; i++) {
      final depth = (widths[i] / unit).round();
      final label = lines[i].trim().replaceFirst(_bullet, '');
      final t = Topic(id: newMmapId(), text: label);
      while (stack.isNotEmpty && stack.last.$1 >= depth) {
        stack.removeLast();
      }
      if (stack.isEmpty) {
        top.add(t);
      } else {
        stack.last.$2.children.add(t);
      }
      stack.add((depth, t));
    }
    if (top.length == 1) return MindMap(root: top.single);
    return MindMap(
      root: Topic(id: newMmapId(), text: fallbackTitle, children: top),
    );
  }
}
