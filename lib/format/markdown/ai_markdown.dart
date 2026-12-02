// „Markdown für KI": vollständige, verlustarme Text-Fassung einer Map, die
// Sprachmodelle gut lesen und Areole wieder einlesen kann
// (`ai_markdown_import.dart`).
//
//   ---
//   title: "Winter Schweden"          YAML-Frontmatter: Titel, Autor, Datum,
//   author: "Göran Hegenberg"         Zahl der Zweige, Formatkennung
//   date: 2026-11-04
//   topics: 42
//   format: areole-markdown/1
//   ---
//
//   # Winter Schweden <!-- id:… -->   Hauptthema = H1 (Zweig-IDs optional)
//
//   ## [ ] (50 %) Kleidung            Hauptzweige als Überschrift (wählbar),
//   Priorität: 1                      darunter Eigenschaftszeilen
//   > Notiz                           Notizen als Zitat
//
//   - [x] Mütze                       tiefere Ebenen als verschachtelte Liste
//     Symbole: 🚩 Flagge rot
//
//   ## Freie Zweige <!-- areole:floating -->
//   ## Beziehungen <!-- areole:relations -->
//   - Aufgabe → Mit allem — hängt ab von
//   ## Abhängigkeiten <!-- areole:dependencies -->
//
// Eigenschaftszeilen (je eine, Reihenfolge fest): Priorität, Start, Fällig,
// Dauer, Aufwand, Meilenstein, Ressourcen, Symbole, Tags, Link, Anhang, Bild,
// Eigenschaft <Name> (<Typ>), Formel, Umrandung, Anmerkung.

import '../../model/mind_map.dart';
import '../notes_xhtml.dart';
import '../stock_icons.dart';
import 'icon_names.dart';

/// Wie die Hierarchie geschrieben wird.
enum AiMarkdownHierarchy {
  /// Nur das Hauptthema als Überschrift, alles andere verschachtelte Liste.
  list('Liste'),

  /// Hauptthema und Hauptzweige als Überschrift, darunter Liste.
  mainHeadings('Hauptzweige als Überschriften'),

  /// Überschriften bis Ebene 6, tiefer als Liste.
  headings('Überschriften');

  const AiMarkdownHierarchy(this.label);
  final String label;
}

class AiMarkdownOptions {
  const AiMarkdownOptions({
    this.hierarchy = AiMarkdownHierarchy.mainHeadings,
    this.includeIds = false,
    this.frontmatter = true,
  });

  final AiMarkdownHierarchy hierarchy;

  /// Stabile Zweig-IDs als `<!-- id:… -->` (für gezieltes Zurückspielen).
  final bool includeIds;
  final bool frontmatter;
}

/// Formatkennung im Frontmatter.
const aiMarkdownFormat = 'areole-markdown/1';

/// Abschnitts-Marken (HTML-Kommentare, unsichtbar beim Rendern).
const aiFloatingMarker = '<!-- areole:floating -->';
const aiRelationsMarker = '<!-- areole:relations -->';
const aiDependenciesMarker = '<!-- areole:dependencies -->';

/// Platzhalter für Zweige ohne Text.
const aiEmptyText = '(leer)';

/// Deutsche Kurzform je Abhängigkeitstyp.
const aiDependencyNames = {
  TaskDependency.finishToStart: 'Ende-Anfang',
  TaskDependency.startToStart: 'Anfang-Anfang',
  TaskDependency.finishToFinish: 'Ende-Ende',
  TaskDependency.startToFinish: 'Anfang-Ende',
};

/// Deutsche Namen der Eigenschaftstypen (Text ohne Zusatz).
const aiPropertyTypes = {
  'number': 'Zahl',
  'currency': 'Währung',
  'date': 'Datum',
  'boolean': 'Ja/Nein',
};

/// Name eines Symbols mit Emoji, z. B. „🚩 Flagge rot".
String aiIconLabel(String urn) {
  final name = stockIconNames[urn];
  final emoji = mmapStockIconEmoji[urn];
  if (name == null) return urn;
  return emoji == null ? name : '$emoji $name';
}

/// Datum wie `2026-11-02` bzw. `2026-11-02 08:00`.
String aiDate(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  final day = '${d.year}-${two(d.month)}-${two(d.day)}';
  return d.hour == 0 && d.minute == 0 ? day : '$day ${two(d.hour)}:${two(d.minute)}';
}

/// Dauer in Minuten → „2 Tage" (8-h-Werktage), „3 h" oder „90 min".
String aiDuration(int minutes) {
  if (minutes > 0 && minutes % 480 == 0) {
    final d = minutes ~/ 480;
    return d == 1 ? '1 Tag' : '$d Tage';
  }
  if (minutes > 0 && minutes % 60 == 0) return '${minutes ~/ 60} h';
  return '$minutes min';
}

class AiMarkdownExport {
  AiMarkdownExport._();

  /// [map] als Markdown für KI. [branch] = nur dieser Zweig samt
  /// Unterzweigen (Beziehungen nur innerhalb des Zweigs). [title] ersetzt
  /// den Titel im Frontmatter (sonst Map-Titel bzw. Hauptthema), [now] das
  /// Datum, falls die Map keins trägt.
  static String export(
    MindMap map, {
    AiMarkdownOptions options = const AiMarkdownOptions(),
    Topic? branch,
    String? title,
    DateTime? now,
  }) =>
      _Writer(map, options, branch).write(title: title, now: now);

  /// Maskiert Markdown-Steuerzeichen; Zeilenumbrüche werden `<br>`.
  static String escapeText(String s) {
    if (s.isEmpty) return aiEmptyText;
    var e = s.replaceAllMapped(RegExp(r'([\\`*_\[\]<>])'), (m) => '\\${m[1]}');
    // „#" nur am Anfang (Überschrift) und am Ende (schließende Rauten).
    e = e.replaceFirst(RegExp(r'^#'), r'\#').replaceFirst(RegExp(r'#$'), r'\#');
    // „1. " am Anfang würde in Überschriften zur nummerierten Liste.
    e = e.replaceFirstMapped(RegExp(r'^(\d+)([.)])(\s)'), (m) => '${m[1]}\\${m[2]}${m[3]}');
    return e.replaceAll(RegExp(r'\r?\n'), '<br>');
  }

  /// YAML-Zeichenkette in doppelten Anführungszeichen.
  static String yamlString(String s) =>
      '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', r'\n')}"';
}

class _Writer {
  _Writer(this.map, this.o, this.branch);

  final MindMap map;
  final AiMarkdownOptions o;
  final Topic? branch;
  final out = _Out();
  late final Set<String> _boundaries = {for (final b in map.boundaries) b.topicId};
  final Map<String, Topic> _byId = {};

  Topic get _root => branch ?? map.root;

  String write({String? title, DateTime? now}) {
    _index(map.root);
    for (final f in map.floatingTopics) {
      _index(f);
    }
    final topics = branch == null
        ? map.allTopics.length
        : 1 + branch!.descendants.length;
    if (o.frontmatter) {
      final md = map.metadata;
      final t = title ?? md.title ?? map.root.text;
      out.writeln('---');
      out.writeln('title: ${AiMarkdownExport.yamlString(t.trim().isEmpty ? 'Map' : t)}');
      final author = md.displayAuthor;
      if (author != null) out.writeln('author: ${AiMarkdownExport.yamlString(author)}');
      final date = md.modified ?? md.created ?? now ?? DateTime.now();
      out.writeln('date: ${aiDate(DateTime(date.year, date.month, date.day))}');
      if (branch != null) {
        out.writeln('branch: ${AiMarkdownExport.yamlString(branch!.text)}');
      }
      out.writeln('topics: $topics');
      out.writeln('format: $aiMarkdownFormat');
      out.writeln('---');
      out.writeln();
    }
    _topic(_root, 0);
    if (branch == null && map.floatingTopics.isNotEmpty) {
      _blank();
      out.writeln('## Freie Zweige $aiFloatingMarker');
      out.writeln();
      for (final f in map.floatingTopics) {
        _listItem(f, 0);
      }
    }
    final inScope = branch == null
        ? null
        : {branch!.id, ...branch!.descendants.map((d) => d.id)};
    bool keep(Relationship r) =>
        inScope == null ||
        (inScope.contains(r.fromId) && inScope.contains(r.toId));
    final rels = map.relationships.where((r) => r.dependency == null && keep(r)).toList();
    final deps = map.relationships.where((r) => r.dependency != null && keep(r)).toList();
    if (rels.isNotEmpty) {
      _blank();
      out.writeln('## Beziehungen $aiRelationsMarker');
      out.writeln();
      for (final r in rels) {
        _relation(r, r.label.trim().isEmpty ? null : r.label.trim());
      }
    }
    if (deps.isNotEmpty) {
      _blank();
      out.writeln('## Abhängigkeiten $aiDependenciesMarker');
      out.writeln();
      for (final r in deps) {
        _relation(r, aiDependencyNames[r.dependency]);
      }
    }
    return out.toString();
  }

  void _index(Topic t) {
    _byId[t.id] = t;
    for (final c in t.children) {
      _index(c);
    }
    for (final c in t.callouts) {
      _index(c);
    }
  }

  /// Sorgt für genau eine Leerzeile vor einem neuen Block.
  void _blank() {
    final s = out.toString();
    if (s.isEmpty || s.endsWith('\n\n')) return;
    out.writeln();
  }

  bool _isHeading(int depth) => switch (o.hierarchy) {
        AiMarkdownHierarchy.list => depth == 0,
        AiMarkdownHierarchy.mainHeadings => depth <= 1,
        AiMarkdownHierarchy.headings => depth <= 5,
      };

  /// [depth] im Baum (0 = Hauptthema bzw. Zweig); Überschriften bis zur
  /// gewählten Tiefe, darunter eine verschachtelte Liste.
  void _topic(Topic t, int depth) {
    _blank();
    out.writeln('${'#' * (depth + 1)} ${_line(t)}');
    _details(t, '');
    var listStarted = false;
    for (final c in t.children) {
      if (_isHeading(depth + 1)) {
        _topic(c, depth + 1);
      } else {
        if (!listStarted) _blank();
        listStarted = true;
        _listItem(c, 0);
      }
    }
  }

  void _listItem(Topic t, int listDepth) {
    final indent = '  ' * listDepth;
    out.writeln('$indent- ${_line(t)}');
    _details(t, '$indent  ');
    for (final c in t.children) {
      _listItem(c, listDepth + 1);
    }
  }

  String _id(String id) => o.includeIds ? ' <!-- id:$id -->' : '';

  String _line(Topic t) {
    final p = t.task.percentage;
    final box = switch (p) {
      null => '',
      >= 100 => '[x] ',
      <= 0 => '[ ] ',
      _ => '[ ] ($p %) ',
    };
    return '$box${AiMarkdownExport.escapeText(t.text)}${_id(t.id)}';
  }

  void _details(Topic t, String indent) {
    void attr(String key, String value) => out.writeln('$indent$key: $value');
    final task = t.task;
    if (task.priority != null) attr('Priorität', '${task.priority}');
    if (task.startDate != null) attr('Start', aiDate(task.startDate!));
    if (task.dueDate != null) attr('Fällig', aiDate(task.dueDate!));
    if (task.durationMinutes != null) attr('Dauer', aiDuration(task.durationMinutes!));
    if (task.effortMinutes != null) attr('Aufwand', aiDuration(task.effortMinutes!));
    if (task.milestone) attr('Meilenstein', 'ja');
    if (task.resources.isNotEmpty) attr('Ressourcen', task.resources.join(', '));
    if (t.icons.isNotEmpty) attr('Symbole', t.icons.map(aiIconLabel).join(', '));
    if (t.tags.isNotEmpty) attr('Tags', t.tags.join(', '));
    if (t.hyperlink != null) attr('Link', t.hyperlink!.url);
    for (final a in t.attachments) {
      attr('Anhang', a.name);
    }
    if (t.image != null) attr('Bild', 'ja');
    final computed = {
      for (final f in t.formulas)
        if (RegExp(r'^\s*\[([^\]]+)\]\s*=').firstMatch(f) case final m?) m.group(1)!,
    };
    for (final prop in t.properties) {
      final type = [
        ?aiPropertyTypes[prop.type],
        if (computed.contains(prop.name)) 'berechnet',
      ];
      attr('Eigenschaft ${prop.name}${type.isEmpty ? '' : ' (${type.join(', ')})'}',
          prop.value);
    }
    for (final f in t.formulas) {
      attr('Formel', f);
    }
    if (_boundaries.contains(t.id)) attr('Umrandung', 'ja');
    for (final c in t.callouts) {
      final text = [c.text, ...c.descendants.map((d) => d.text)].join(' / ');
      attr('Anmerkung', '${AiMarkdownExport.escapeText(text)}${_id(c.id)}');
    }
    final notes = t.notesXhtml == null ? '' : notesToPlainText(t.notesXhtml!).trim();
    if (notes.isNotEmpty) {
      for (final line in notes.split('\n')) {
        out.writeln(line.trim().isEmpty ? '$indent>' : '$indent> ${_escapeNote(line)}');
      }
    }
  }

  String _escapeNote(String s) =>
      s.replaceAllMapped(RegExp(r'([\\`*_\[\]<>])'), (m) => '\\${m[1]}');

  void _relation(Relationship r, String? suffix) {
    final from = _byId[r.fromId];
    final to = _byId[r.toId];
    String name(Topic? t, String id) =>
        t == null ? '(unbekannt)' : AiMarkdownExport.escapeText(t.text);
    final ids = o.includeIds ? ' <!-- id:${r.id} from:${r.fromId} to:${r.toId} -->' : '';
    final tail = suffix == null ? '' : ' — ${AiMarkdownExport.escapeText(suffix)}';
    out.writeln('- ${name(from, r.fromId)} → ${name(to, r.toId)}$tail$ids');
  }
}

/// Ausgabe, die weiß, ob zuletzt eine Leerzeile kam (Blöcke trennen).
class _Out {
  final _b = StringBuffer();
  bool atBlank = true;

  void writeln([String line = '']) {
    _b.writeln(line);
    atBlank = line.isEmpty;
  }

  @override
  String toString() => _b.toString();
}
