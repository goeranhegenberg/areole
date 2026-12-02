// Suchen & Ersetzen (reines Dart): Treffer in Zweigtext, Notizen und Tags.
// Ersetzen in Notizen ändert nur Textknoten des XHTML, nie Markup.

import '../../model/mind_map.dart';

/// Wo gesucht wird.
enum SearchField {
  text('Zweigtext'),
  notes('Notizen'),
  tags('Tags');

  const SearchField(this.label);
  final String label;
}

class SearchQuery {
  const SearchQuery(
    this.text, {
    this.matchCase = false,
    this.wholeWord = false,
    this.fields = const {SearchField.text, SearchField.notes, SearchField.tags},
  });

  final String text;
  final bool matchCase;
  final bool wholeWord;
  final Set<SearchField> fields;

  bool get isEmpty => text.isEmpty;

  RegExp get pattern {
    final esc = RegExp.escape(text);
    final src = wholeWord
        ? r'(?<![\p{L}\p{N}_])'
              '$esc'
              r'(?![\p{L}\p{N}_])'
        : esc;
    return RegExp(src, caseSensitive: matchCase, unicode: true);
  }
}

/// Ein Treffer: Thema, Feld und Stelle (bei Tags: Index des Tags).
class SearchHit {
  const SearchHit(
    this.topicId,
    this.field,
    this.start,
    this.length, {
    this.tag = -1,
  });
  final String topicId;
  final SearchField field;
  final int start;
  final int length;
  final int tag;
}

/// Themen in Dokumentreihenfolge (Hauptthema, Callouts, Unterzweige, freie
/// Anmerkungen) – die Reihenfolge der Treffer-Navigation.
Iterable<Topic> documentOrder(MindMap map) sync* {
  Iterable<Topic> walk(Topic t) sync* {
    yield t;
    for (final c in t.callouts) {
      yield* walk(c);
    }
    for (final c in t.children) {
      yield* walk(c);
    }
  }

  yield* walk(map.root);
  for (final f in map.floatingTopics) {
    yield* walk(f);
  }
}

/// Alle Treffer von [q] in [topics].
List<SearchHit> findHits(Iterable<Topic> topics, SearchQuery q) {
  if (q.isEmpty) return const [];
  final re = q.pattern;
  final hits = <SearchHit>[];
  for (final t in topics) {
    if (q.fields.contains(SearchField.text)) {
      for (final m in re.allMatches(t.text)) {
        if (m.end > m.start) {
          hits.add(SearchHit(t.id, SearchField.text, m.start, m.end - m.start));
        }
      }
    }
    if (q.fields.contains(SearchField.notes) && t.notesXhtml != null) {
      for (final seg in _textSegments(t.notesXhtml!)) {
        for (final m in re.allMatches(_decode(seg))) {
          hits.add(
            SearchHit(t.id, SearchField.notes, m.start, m.end - m.start),
          );
        }
      }
    }
    if (q.fields.contains(SearchField.tags)) {
      for (var i = 0; i < t.tags.length; i++) {
        for (final m in re.allMatches(t.tags[i])) {
          hits.add(
            SearchHit(t.id, SearchField.tags, m.start, m.end - m.start, tag: i),
          );
        }
      }
    }
  }
  return hits;
}

/// Ersetzt alle Vorkommen von [q] in [t] durch [replacement] (nur in den
/// Feldern der Suche). Liefert die Zahl der Ersetzungen.
int replaceInTopic(Topic t, SearchQuery q, String replacement) {
  if (q.isEmpty) return 0;
  final re = q.pattern;
  var n = 0;
  String rep(String s) => s.replaceAllMapped(re, (m) {
    n++;
    return replacement;
  });
  if (q.fields.contains(SearchField.text)) {
    final before = n;
    final nt = rep(t.text);
    if (n != before) {
      t.text = nt;
      // Formatierte Abschnitte passen nach dem Ersetzen nicht mehr sicher.
      t.fontRanges = [];
    }
  }
  if (q.fields.contains(SearchField.notes) && t.notesXhtml != null) {
    final before = n;
    final parts = t.notesXhtml!.split(_tag);
    final tags = _tag.allMatches(t.notesXhtml!).map((m) => m[0]!).toList();
    final out = StringBuffer();
    for (var i = 0; i < parts.length; i++) {
      final seg = parts[i];
      if (seg.isEmpty) {
        out.write(seg);
      } else {
        final decoded = _decode(seg);
        final replaced = rep(decoded);
        out.write(replaced == decoded ? seg : _encode(replaced));
      }
      if (i < tags.length) out.write(tags[i]);
    }
    if (n != before) t.notesXhtml = out.toString();
  }
  if (q.fields.contains(SearchField.tags)) {
    final before = n;
    final nt = t.tags.map(rep).where((x) => x.trim().isNotEmpty).toList();
    if (n != before) t.tags = nt;
  }
  return n;
}

final _tag = RegExp(r'<[^>]*>');

Iterable<String> _textSegments(String xhtml) =>
    xhtml.split(_tag).where((s) => s.isNotEmpty);

String _decode(String s) => s
    .replaceAll('&nbsp;', '\u00a0')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');

String _encode(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('\u00a0', '&nbsp;');
