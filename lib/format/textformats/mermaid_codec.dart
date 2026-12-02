// Mermaid-Mindmap lesen und schreiben (Syntax wie Mermaid 11/12:
// `mindmap`, Einrückung = Ebene, Formen `[]` `()` `(())` `))((` `)(` `{{}}`,
// `::icon(…)`, `:::klasse`, Markdown-Texte, `%%`-Kommentare, YAML-Kopf).
// Reines Dart.
//
// Text: Mermaid liest jeden Text als Markdown und kennt Entities der Form
// `#40;` (wird vor dem Zerlegen geschützt). Der Writer maskiert deshalb
// Zeichen, die Mermaid sonst als Syntax, HTML oder Markdown liest, als
// `#<Zahl>;` und schreibt Zeilenumbrüche als `<br>`.
//
// Zusatzdaten (Notiz, Aufgabe, Verbindungen …) stehen in Kommentaren
// `%% areole: {…}` unter dem Zweig bzw. `%% areole-map: {…}` (siehe
// `text_extras.dart`). Freie Zweige schreibt Mermaid als Hauptzweige mit
// `"floating": true` im Kommentar (Mermaid erlaubt nur eine Wurzel).

import '../../model/mind_map.dart';
import '../mmap/mmap_ids.dart';
import 'inline_markup.dart';
import 'text_extras.dart';
import 'text_icons.dart';

/// Formen der Mermaid-Mindmap.
enum MermaidShape {
  plain('', ''),
  rect('[', ']'),
  rounded('(', ')'),
  circle('((', '))'),
  bang('))', '(('),
  cloud(')', '('),
  hexagon('{{', '}}');

  const MermaidShape(this.open, this.close);
  final String open;
  final String close;

  /// Form in Areole (Wolke und Knall gibt es nicht: Standard).
  TopicShape get areole => switch (this) {
        rect => TopicShape.rectangle,
        rounded => TopicShape.roundedRectangle,
        circle => TopicShape.ellipse,
        hexagon => TopicShape.hexagon,
        _ => TopicShape.inherit,
      };

  /// Nächste Mermaid-Form zu einer Areole-Form.
  static MermaidShape of(TopicShape s) => switch (s) {
        TopicShape.rectangle => rect,
        TopicShape.roundedRectangle || TopicShape.capsule => rounded,
        TopicShape.ellipse => circle,
        TopicShape.hexagon => hexagon,
        _ => plain,
      };
}

/// Rohdaten eines gelesenen Zweigs (für das unveränderte Zurückschreiben).
class MermaidNodeSource {
  const MermaidNodeSource({
    required this.raw,
    required this.shape,
    required this.text,
    required this.emph,
    this.id,
    this.icon,
    this.icons = const [],
    this.classes,
    this.before = const [],
  });

  /// Knoten wie in der Datei (ohne Einrückung), z. B. `id["Text"]`.
  final String raw;
  final MermaidShape shape;

  /// Gelesener Text und seine Auszeichnung ([emphSignature]).
  final String text;
  final String emph;

  /// Eigene ID des Knotens (`id[Text]`), null = keine.
  final String? id;

  /// `::icon(…)` wie in der Datei und die daraus gelesenen Areole-Symbole.
  final String? icon;
  final List<String> icons;

  /// `:::klasse …` wie in der Datei.
  final String? classes;

  /// Kommentarzeilen vor dem Knoten (ohne Areole-Kommentare).
  final List<String> before;
}

/// Rohdaten der Datei außerhalb der Zweige.
class MermaidDocSource {
  const MermaidDocSource({
    this.frontmatter,
    this.header = const [],
    this.trailing = const [],
    this.title,
  });

  /// Zeilen des YAML-Kopfs zwischen den `---` (null = keiner).
  final List<String>? frontmatter;

  /// Zeilen vor `mindmap` (Direktiven, Kommentare).
  final List<String> header;

  /// Kommentare nach dem letzten Zweig.
  final List<String> trailing;

  /// Titel aus dem Kopf.
  final String? title;
}

const _formatId = 'mermaid';
const _emph = Emph.bold | Emph.italic;

// ---------------------------------------------------------------- Lesen

class MermaidReader {
  MermaidReader({this.fallbackTitle = 'Map'});

  final String fallbackTitle;

  MindMap read(String input) {
    final lines = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    var i = 0;
    List<String>? front;
    String? title;
    while (i < lines.length && lines[i].trim().isEmpty) {
      i++;
    }
    if (i < lines.length && lines[i].trim() == '---') {
      final end = lines.indexWhere((l) => l.trim() == '---', i + 1);
      if (end > i) {
        front = lines.sublist(i + 1, end);
        title = _yamlTitle(front);
        i = end + 1;
      }
    }
    final header = <String>[];
    var found = false;
    for (; i < lines.length; i++) {
      final l = lines[i].trim();
      if (l.isEmpty) continue;
      if (RegExp(r'^mindmap\b', caseSensitive: false).hasMatch(l)) {
        found = true;
        i++;
        break;
      }
      if (l.startsWith('%%')) {
        header.add(l);
        continue;
      }
      throw FormatException(
          'Keine Mermaid-Mindmap: Die Datei beginnt mit „${_short(l)}“ statt '
          'mit „mindmap“. Andere Mermaid-Diagramme (flowchart, graph …) kann '
          'Areole nicht öffnen.');
    }
    if (!found) {
      throw const FormatException(
          'Keine Mermaid-Mindmap: Die Zeile „mindmap“ fehlt.');
    }

    final nodes = <(int, Topic, _NodeData)>[];
    final roots = <Topic>[];
    final ids = <String>{};
    Map<String, Object?>? mapJson;
    var pending = <String>[];

    for (; i < lines.length; i++) {
      var line = lines[i];
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.startsWith('%%')) {
        final extras = parseExtrasComment(trimmed.substring(2));
        if (extras != null) {
          if (extras.$1) {
            mapJson = extras.$2;
          } else if (nodes.isNotEmpty) {
            nodes.last.$3.extras = extras.$2;
          }
        } else {
          pending.add(trimmed);
        }
        continue;
      }
      final icon = RegExp(r'^::icon\((.*)\)\s*$').firstMatch(trimmed);
      if (icon != null) {
        if (nodes.isNotEmpty) nodes.last.$3.icon = icon.group(1)!.trim();
        continue;
      }
      if (trimmed.startsWith(':::')) {
        if (nodes.isNotEmpty) nodes.last.$3.classes = trimmed.substring(3).trim();
        continue;
      }
      // Markdown-Text über mehrere Zeilen: "` … `"
      while (_openMarkdownString(line) && i + 1 < lines.length) {
        i++;
        line = '$line\n${lines[i]}';
      }
      final level = RegExp(r'^\s*').firstMatch(line)!.group(0)!.length;
      final data = _NodeData(_parseNode(line.substring(level).trimRight()))
        ..before = pending;
      pending = [];
      final t = Topic(id: newMmapId());
      ids.add(t.id);
      applyRuns(t, data.spec.runs);
      t.shape = data.spec.shape.areole;
      Topic? parent;
      for (var k = nodes.length - 1; k >= 0; k--) {
        if (nodes[k].$1 < level) {
          parent = nodes[k].$2;
          break;
        }
      }
      if (parent == null) {
        roots.add(t);
      } else {
        parent.children.add(t);
      }
      nodes.add((level, t, data));
    }

    if (roots.isEmpty) {
      roots.add(Topic(id: newMmapId(), text: title ?? fallbackTitle));
    }
    for (final (_, t, d) in nodes) {
      final icons = <String>[];
      final fa = d.icon == null ? null : fontAwesomeName(d.icon!);
      final urn = fa == null ? null : mermaidIcons.toAreole(fa);
      if (urn != null) icons.add(urn);
      t.icons = icons;
      t.source = ForeignSource(_formatId, MermaidNodeSource(
        raw: d.spec.raw,
        shape: d.spec.shape,
        text: t.text,
        emph: emphSignature(t, _emph),
        id: d.spec.id,
        icon: d.icon,
        icons: List.unmodifiable(icons),
        classes: d.classes,
        before: List.unmodifiable(d.before),
      ));
      final extras = d.extras;
      if (extras != null) {
        applyTopicExtras(t, extras, ids, signature: mermaidSignature);
      }
    }

    final root = roots.first;
    final floating = <Topic>[...roots.skip(1)];
    final main = <Topic>[];
    for (final c in root.children) {
      final d = nodes.firstWhere((n) => identical(n.$2, c)).$3;
      (extrasFloating(d.extras) ? floating : main).add(c);
    }
    root.children = main;
    final map = MindMap(root: root)..floatingTopics = floating;
    if (mapJson != null) applyMapExtras(map, mapJson);
    map.metadata.title = title ?? map.metadata.title;
    map.source = ForeignSource(_formatId, MermaidDocSource(
      frontmatter: front,
      header: header,
      trailing: pending,
      title: title,
    ));
    return map;
  }

  static String _short(String s) => s.length > 40 ? '${s.substring(0, 40)}…' : s;
}

/// Rohdaten von [source], falls sie aus Mermaid stammen.
T? mermaidSource<T>(Object? source) {
  final raw = sourceOf(source, _formatId);
  return raw is T ? raw : null;
}

class _NodeData {
  _NodeData(this.spec);
  final _NodeSpec spec;
  String? icon;
  String? classes;
  List<String> before = const [];
  Map<String, Object?>? extras;
}

class _NodeSpec {
  _NodeSpec(this.raw, this.shape, this.runs, this.id);
  final String raw;
  final MermaidShape shape;
  final List<StyledRun> runs;
  final String? id;
}

bool _openMarkdownString(String line) {
  final start = line.indexOf('"`');
  if (start < 0) return false;
  return !line.substring(start + 2).contains('`"');
}

const _starts = ['((', '))', '{{', '(', ')', '['];

_NodeSpec _parseNode(String rest) {
  final idEnd = RegExp(r'^[^()\[{}]*').firstMatch(rest)!.end;
  if (idEnd < rest.length) {
    final idPart = rest.substring(0, idEnd);
    final r = rest.substring(idEnd);
    for (final open in _starts) {
      if (!r.startsWith(open)) continue;
      final body = r.substring(open.length);
      String? descr;
      String after;
      var markdown = false;
      if (body.startsWith('"`')) {
        final end = body.indexOf('`"', 2);
        if (end < 0) break;
        descr = body.substring(2, end);
        after = body.substring(end + 2);
        markdown = true;
      } else if (body.startsWith('"')) {
        final end = body.indexOf('"', 1);
        if (end < 0) break;
        descr = body.substring(1, end);
        after = body.substring(end + 1);
      } else {
        final m = RegExp(r'^[^)\](}]*').firstMatch(body)!;
        descr = m.group(0)!;
        after = body.substring(m.end);
      }
      final close = after.trim();
      final shape = _shapeOf(open, close);
      if (shape == null) break;
      final id = idPart.trim();
      return _NodeSpec(
        rest,
        shape,
        _textRuns(markdown ? descr : descr.trim(), markdown: markdown),
        id.isEmpty ? null : id,
      );
    }
  }
  return _NodeSpec(rest, MermaidShape.plain, _textRuns(rest.trim()), null);
}

MermaidShape? _shapeOf(String open, String close) => switch ((open, close)) {
      ('[', ']') => MermaidShape.rect,
      ('(', ')') => MermaidShape.rounded,
      ('(', '(') || (')', '(') || (')', ')') => MermaidShape.cloud,
      ('((', '))') => MermaidShape.circle,
      ('))', '((') || ('))', '(') => MermaidShape.bang,
      ('{{', '}}') => MermaidShape.hexagon,
      _ => null,
    };

List<StyledRun> _textRuns(String raw, {bool markdown = false}) {
  var s = raw;
  if (markdown) {
    // Zeilen im Markdown-Text: Einrückung der Fortsetzungszeilen weg.
    s = s.split('\n').map((l) => l.trim()).join('\n');
  }
  final runs = resolveMarkup(_markdownTokens(s), decodeMermaidText);
  if (runs.length == 1 && runs.single.text == _zeroWidth) {
    return const [StyledRun('', 0)];
  }
  return runs;
}

final _zeroWidth = String.fromCharCode(0x200B);

bool _isSpace(String? c) => c == null || c.trim().isEmpty;
bool _isPunct(String? c) =>
    c != null && RegExp(r'''^[!-/:-@\[-`{-~]$''').hasMatch(c);

List<MarkupToken> _markdownTokens(String raw) {
  final tokens = <MarkupToken>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isNotEmpty) tokens.add(MarkupToken.text(buf.toString()));
    buf.clear();
  }

  var i = 0;
  while (i < raw.length) {
    final c = raw[i];
    if (c == r'\' && i + 1 < raw.length && '*_`\\'.contains(raw[i + 1])) {
      buf.write(raw[i + 1] == '\\' ? '#92;' : '#${raw.codeUnitAt(i + 1)};');
      i += 2;
      continue;
    }
    if (c == '*' || c == '_') {
      var n = 1;
      while (i + n < raw.length && raw[i + n] == c) {
        n++;
      }
      final prev = i > 0 ? raw[i - 1] : null;
      final next = i + n < raw.length ? raw[i + n] : null;
      final left = !_isSpace(next) &&
          (!_isPunct(next) || _isSpace(prev) || _isPunct(prev));
      final right = !_isSpace(prev) &&
          (!_isPunct(prev) || _isSpace(next) || _isPunct(next));
      final canOpen = c == '*' ? left : left && (!right || _isPunct(prev));
      final canClose = c == '*' ? right : right && (!left || _isPunct(next));
      final run = raw.substring(i, i + n);
      if (n <= 3 && (canOpen || canClose)) {
        flush();
        tokens.add(MarkupToken.delim(
          run,
          switch (n) { 1 => Emph.italic, 2 => Emph.bold, _ => Emph.bold | Emph.italic },
          canOpen: canOpen,
          canClose: canClose,
        ));
      } else {
        buf.write(run);
      }
      i += n;
      continue;
    }
    buf.write(c);
    i++;
  }
  flush();
  return tokens;
}

const _named = {
  'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': '\u00a0', //
  'hash': '#', 'num': '#', 'semi': ';', 'colon': ':', 'lpar': '(', 'rpar': ')',
  'lsqb': '[', 'rsqb': ']', 'lcub': '{', 'rcub': '}', 'ast': '*', 'lowbar': '_',
  'grave': '`', 'bsol': r'\', 'percnt': '%', 'tilde': '~',
};

final _entity = RegExp(
    r'#(\d+);|#([A-Za-z]\w*);|&#(\d+);|&#[xX]([0-9A-Fa-f]+);|&([A-Za-z]+);|<br\s*/?>',
    caseSensitive: false);

/// Mermaid-Text → Klartext: `#40;`, `&amp;`, `<br>` werden aufgelöst.
String decodeMermaidText(String raw) => raw.replaceAllMapped(_entity, (m) {
      String code(String? d, {int radix = 10}) {
        final v = int.tryParse(d!, radix: radix);
        return v == null || v > 0x10FFFF ? m[0]! : String.fromCharCode(v);
      }

      if (m[1] != null) return code(m[1]);
      if (m[2] != null) return _named[m[2]!.toLowerCase()] ?? m[0]!;
      if (m[3] != null) return code(m[3]);
      if (m[4] != null) return code(m[4], radix: 16);
      if (m[5] != null) return _named[m[5]!.toLowerCase()] ?? m[0]!;
      return '\n';
    });

String? _yamlTitle(List<String> front) {
  for (final l in front) {
    final m = RegExp(r'^title\s*:\s*(.*)$').firstMatch(l);
    if (m != null) return yamlScalar(m.group(1)!);
  }
  return null;
}

/// Einfacher YAML-Wert (ohne, mit "…" oder '…').
String yamlScalar(String v) {
  final s = v.trim();
  if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
    return s
        .substring(1, s.length - 1)
        .replaceAllMapped(RegExp(r'\\(.)'), (m) => switch (m[1]) {
              'n' => '\n',
              't' => '\t',
              _ => m[1]!,
            });
  }
  if (s.length >= 2 && s.startsWith("'") && s.endsWith("'")) {
    return s.substring(1, s.length - 1).replaceAll("''", "'");
  }
  final hash = s.indexOf(' #');
  return hash >= 0 ? s.substring(0, hash).trimRight() : s;
}

/// YAML-Wert in doppelten Anführungszeichen.
String yamlQuoted(String s) {
  final e = s
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n')
      .replaceAll('\t', r'\t');
  return '"$e"';
}

/// Was Mermaid von [t] je Gruppe sichtbar zeigt (Abgleich mit Kommentaren).
String mermaidSignature(Topic t, ExtrasGroup g) => switch (g) {
      ExtrasGroup.shape => MermaidShape.of(t.shape).name,
      ExtrasGroup.icons => _firstMapped(t.icons) ?? '',
      ExtrasGroup.font => emphSignature(t, _emph),
      _ => '',
    };

String? _firstMapped(List<String> icons) {
  for (final i in icons) {
    final f = mermaidIcons.toForeign(i);
    if (f != null) return f;
  }
  return null;
}

// ---------------------------------------------------------------- Schreiben

class MermaidWriter {
  MermaidWriter({this.extras = true});

  /// Areole-Kommentare schreiben.
  final bool extras;

  final _out = StringBuffer();
  late Set<String> _referenced;

  String write(MindMap map) {
    _referenced = extras ? referencedIds(map) : const {};
    final doc = mermaidSource<MermaidDocSource>(map.source);
    final title = map.metadata.title;
    final front = _frontmatter(doc, title);
    if (front != null) {
      _out.writeln('---');
      front.forEach(_out.writeln);
      _out.writeln('---');
    }
    doc?.header.forEach(_out.writeln);
    _out.writeln('mindmap');
    if (extras) {
      final m = mapExtras(map, visibleTitle: true);
      if (m != null) _out.writeln('  %% $mapExtrasTag ${encodeExtras(m)}');
    }
    _topic(map.root, 1);
    for (final f in map.floatingTopics) {
      _topic(f, 2, floating: true);
    }
    doc?.trailing.forEach((c) => _out.writeln('  $c'));
    return _out.toString();
  }

  List<String>? _frontmatter(MermaidDocSource? doc, String? title) {
    final lines = [...?doc?.frontmatter];
    final at = lines.indexWhere((l) => RegExp(r'^title\s*:').hasMatch(l));
    if (doc != null && doc.title == title && doc.frontmatter != null) {
      return lines;
    }
    if (at >= 0) lines.removeAt(at);
    if (title != null && title.isNotEmpty) {
      lines.insert(at >= 0 ? at : 0, 'title: ${yamlQuoted(title)}');
    }
    return lines.every((l) => l.trim().isEmpty) ? null : lines;
  }

  void _topic(Topic t, int depth, {bool floating = false}) {
    final indent = '  ' * depth;
    final src = mermaidSource<MermaidNodeSource>(t.source);
    for (final c in src?.before ?? const <String>[]) {
      _out.writeln('$indent$c');
    }
    final shape = src != null && src.shape.areole == t.shape
        ? src.shape
        : MermaidShape.of(t.shape);
    final unchanged = src != null &&
        src.shape == shape &&
        src.text == t.text &&
        src.emph == emphSignature(t, _emph);
    _out.writeln('$indent${unchanged ? src.raw : _node(t, shape, src?.id)}');
    final icon = src != null && _sameList(src.icons, t.icons)
        ? src.icon
        : _firstMapped(t.icons) == null
            ? null
            : 'fa fa-${_firstMapped(t.icons)}';
    if (icon != null) _out.writeln('$indent  ::icon($icon)');
    if (src?.classes case final c? when c.isNotEmpty) {
      _out.writeln('$indent  :::$c');
    }
    if (extras) {
      final e = topicExtras(
        t,
        visible: _visibleKeys(t),
        keepId: _referenced.contains(t.id),
        floating: floating,
      );
      if (e != null) _out.writeln('$indent  %% $topicExtrasTag ${encodeExtras(e)}');
    }
    for (final c in t.children) {
      _topic(c, depth + 1);
    }
  }

  static Set<String> _visibleKeys(Topic t) => {
        if (MermaidShape.of(t.shape).areole == t.shape) 'shape',
        if (t.icons.isEmpty ||
            (t.icons.length == 1 &&
                mermaidIcons.toAreole(mermaidIcons.toForeign(t.icons.single) ?? '') ==
                    t.icons.single))
          'icons',
        if (emphOnly(t, _emph)) ...['font', 'textRanges'],
      };

  static String _node(Topic t, MermaidShape shape, String? id) {
    final runs = runsOf(t, _emph);
    final plain = shape == MermaidShape.plain;
    final text = _markup(runs, bare: plain);
    if (plain) return text;
    final needsQuotes = RegExp(r'[()\[\]{}"]').hasMatch(text) ||
        text.startsWith('"');
    final body = needsQuotes ? '"${text.replaceAll('"', '#34;')}"' : text;
    return '${id ?? ''}${shape.open}$body${shape.close}';
  }
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _markup(List<StyledRun> runs, {required bool bare}) {
  final total = runs.fold<int>(0, (n, r) => n + r.text.length);
  if (total == 0) return '#8203;';
  final out = StringBuffer();
  var pos = 0;
  for (final r in runs) {
    final start = pos;
    pos += r.text.length;
    if (r.emph == 0) {
      out.write(encodeMermaidText(r.text, bare: bare, start: start == 0, end: pos == total));
      continue;
    }
    // Leerraum gehört vor bzw. hinter die Auszeichnung.
    final lead = RegExp(r'^\s*').firstMatch(r.text)!.group(0)!;
    final core = r.text.trim();
    final trail = core.isEmpty ? '' : RegExp(r'\s*$').firstMatch(r.text)!.group(0)!;
    final d = switch (r.emph) {
      Emph.bold => '**',
      Emph.italic => '*',
      _ => '***',
    };
    out.write(encodeMermaidText(lead, bare: bare, start: start == 0, end: core.isEmpty && pos == total));
    if (core.isNotEmpty) {
      out
        ..write(d)
        ..write(encodeMermaidText(core, bare: bare, start: false, end: false))
        ..write(d)
        ..write(encodeMermaidText(trail, bare: bare, start: false, end: pos == total));
    }
  }
  return out.toString();
}

/// Maskiert [s] für einen Mermaid-Text. [bare] = ohne Formklammern (dort sind
/// auch `( ) [ { }` Syntax), [start]/[end] = Anfang bzw. Ende des ganzen Texts.
String encodeMermaidText(String s,
    {required bool bare, bool start = true, bool end = true}) {
  final out = StringBuffer();
  final lead = start ? RegExp(r'^[ \t]*').firstMatch(s)!.end : 0;
  final trailFrom = end ? RegExp(r'[ \t]*$').firstMatch(s)!.start : s.length;
  final listMark = start ? RegExp(r'^\d+([.)])(?=\s|$)').firstMatch(s) : null;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    String ent() => '#${s.codeUnitAt(i)};';
    if ((i < lead || i >= trailFrom) && (c == ' ' || c == '\t')) {
      out.write(ent());
      continue;
    }
    if (c == '\n') {
      out.write('<br>');
      continue;
    }
    final atStart = start && i == lead;
    final next = i + 1 < s.length ? s[i + 1] : null;
    final escape = switch (c) {
      '<' || '>' || '*' || '_' || '`' || r'\' || '~' => true,
      '#' => (atStart && RegExp(r'^#{1,6}(\s|$)').hasMatch(s.substring(i))) ||
          RegExp(r'^#\w+;').hasMatch(s.substring(i)),
      // Vor einer Maskierung (`#…;`) entstünde sonst `&#…;`.
      '&' => RegExp(r'^&(#|\w+;)').hasMatch(s.substring(i)) ||
          (next != null && !RegExp(r'[\s\w]').hasMatch(next)),
      '%' => next == '%' || atStart,
      '-' || '+' => atStart && (next == null || next == ' ' || next == '\t'),
      ':' => atStart && bare,
      '(' || ')' || '[' || '{' || '}' => bare,
      _ => listMark != null && i == listMark.start + listMark.group(0)!.length - 1,
    };
    out.write(escape ? ent() : c);
  }
  return out.toString();
}
