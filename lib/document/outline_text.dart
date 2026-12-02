// Themen <-> eingerückter Text (Zwischenablage).
//
// Export: eine Zeile pro Thema, Einrückung mit Tabulatoren – so fügt
// die Referenz Text auch selbst ein. Import akzeptiert Tabs, Leerzeichen und
// Aufzählungszeichen (-, *, •) und baut daraus einen Themenbaum.

import '../model/mind_map.dart';
import 'topic_ids.dart';

String topicsToOutline(Iterable<Topic> topics) {
  final b = StringBuffer();
  void write(Topic t, int depth) {
    final text = t.text.replaceAll(RegExp(r'\s*\n\s*'), ' ');
    b.writeln('${'\t' * depth}$text');
    for (final c in t.children) {
      write(c, depth + 1);
    }
  }

  for (final t in topics) {
    write(t, 0);
  }
  return b.toString().trimRight();
}

/// Baut Themen aus eingerücktem Text. Leere Zeilen werden ignoriert.
List<Topic> outlineToTopics(String text) {
  final roots = <Topic>[];
  final stack = <(int, Topic)>[];
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    if (raw.trim().isEmpty) continue;
    var indent = 0;
    var i = 0;
    while (i < raw.length && (raw[i] == '\t' || raw[i] == ' ')) {
      indent += raw[i] == '\t' ? 4 : 1;
      i++;
    }
    var content = raw.substring(i);
    content = content.replaceFirst(RegExp(r'^([-*•·]|\d+[.)])\s+'), '');
    final topic = Topic(id: newTopicId(), text: content.trim());
    while (stack.isNotEmpty && stack.last.$1 >= indent) {
      stack.removeLast();
    }
    if (stack.isEmpty) {
      roots.add(topic);
    } else {
      stack.last.$2.children.add(topic);
    }
    stack.add((indent, topic));
  }
  return roots;
}
