// PlantUML-Mindmap lesen und schreiben (`@startmindmap` … `@endmindmap`).
// Reines Dart.
//
// Lesen: Ebenen als `*` (OrgMode), `+`/`-` (rechts/links) oder eingerückte
// `*` (Markdown-Schreibweise); `left side`/`right side`; Farbe `[#Orange]`
// bzw. `[#FFBBCC]`; ohne Kasten `_`; mehrzeilig `:…;`; Creole-Auszeichnung
// (`**fett**`, `//kursiv//`, `__unterstrichen__`, `--durch--`, `<b>` …),
// OpenIconic-Symbole `<&flag>`, Links `[[url Text]]`, `title`. Mehrere
// Wurzeln = freie Zweige. Übrige Zeilen (Stile, `skinparam`, Legende …)
// bleiben erhalten.
//
// Schreiben: OrgMode-`*` (bzw. `+`/`-`, wenn die Datei so geschrieben war).
// Text wird mit `<U+XXXX>` maskiert, wo PlantUML sonst Creole, HTML oder
// Syntax sähe. Zusatzdaten stehen in `' areole: {…}`-Kommentaren.

import '../../model/mind_map.dart';
import '../mmap/mmap_ids.dart';
import 'inline_markup.dart';
import 'plantuml_colors.dart';
import 'text_extras.dart';
import 'text_icons.dart';

const _formatId = 'plantuml';
const _emph = Emph.bold | Emph.italic | Emph.underline | Emph.strike;

/// Seiten-Offset, den PlantUML-Zweige links bekommen (wie die Referenz: CX).
const plantumlLeftOffset = -30.0;

/// Rohdaten eines gelesenen Zweigs.
class PlantumlNodeSource {
  const PlantumlNodeSource({
    required this.raw,
    required this.multiline,
    required this.text,
    required this.emph,
    this.color,
    this.fill,
    this.boxless = false,
    this.icons = const [],
    this.link,
    this.before = const [],
  });

  /// Text wie in der Datei (nach Ebene, Farbe und Trenner; mehrzeilig ohne
  /// das abschließende `;`).
  final String raw;
  final bool multiline;

  /// Gelesener Text, Auszeichnung, Symbole und Link.
  final String text;
  final String emph;
  final List<String> icons;
  final String? link;

  /// Farbangabe wie in der Datei (ohne `[#`/`]`) und ihr Wert.
  final String? color;
  final int? fill;
  final bool boxless;

  /// Kommentarzeilen vor dem Zweig (ohne Areole-Kommentare).
  final List<String> before;
}

/// Rohdaten der Datei außerhalb der Zweige.
class PlantumlDocSource {
  const PlantumlDocSource({
    this.start = '@startmindmap',
    this.header = const [],
    this.trailing = const [],
    this.title,
    this.arithmetic = false,
    this.indented = false,
  });

  /// `@startmindmap` samt Name.
  final String start;

  /// Zeilen, die keine Zweige sind (Stile, `skinparam`, Richtung, Legende …).
  final List<String> header;
  final List<String> trailing;
  final String? title;

  /// Ebenen als `+`/`-` geschrieben.
  final bool arithmetic;

  /// Ebenen als eingerückte `*` (Markdown-Schreibweise) geschrieben.
  final bool indented;
}

T? plantumlSource<T>(Object? source) {
  final raw = sourceOf(source, _formatId);
  return raw is T ? raw : null;
}

// ---------------------------------------------------------------- Lesen

final _nodeLine = RegExp(
    r'^(\s*)(\*+|\++|-+)(?:\[#([^\]]*)\])?(_)?(?=$|\s|:)(:?)(.*)$');
final _blockEnds = <RegExp, RegExp>{
  RegExp(r'^<style\b', caseSensitive: false): RegExp(r'^</style>', caseSensitive: false),
  RegExp(r'^legend\b', caseSensitive: false): RegExp(r'^end\s?legend\b', caseSensitive: false),
  RegExp(r'^skinparam\b.*\{\s*$', caseSensitive: false): RegExp(r'^\}'),
};

class PlantumlReader {
  PlantumlReader({this.fallbackTitle = 'Map'});
  final String fallbackTitle;

  MindMap read(String input) {
    final lines =
        input.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    var i = 0;
    while (i < lines.length && lines[i].trim().isEmpty) {
      i++;
    }
    if (i >= lines.length ||
        !lines[i].trim().toLowerCase().startsWith('@startmindmap')) {
      final first = i < lines.length ? lines[i].trim() : '';
      throw FormatException(first.startsWith('@start')
          ? 'Kein PlantUML-Mindmap-Diagramm: Die Datei beginnt mit „$first“. '
              'Areole öffnet nur @startmindmap … @endmindmap.'
          : 'Keine PlantUML-Mindmap: Die erste Zeile muss „@startmindmap“ sein.');
    }
    final start = lines[i].trim();
    i++;

    // Zeilen der Zweige sammeln (mehrzeilige Texte zusammengefasst).
    final header = <String>[];
    final entries = <_Entry>[];
    var pending = <String>[];
    Map<String, Object?>? mapJson;
    String? title;
    var leftSide = false;
    var arithmetic = false;
    var indented = false;
    for (; i < lines.length; i++) {
      final line = lines[i];
      final t = line.trim();
      if (t.isEmpty) continue;
      if (t.toLowerCase().startsWith('@endmindmap')) break;
      if (t.startsWith("/'")) {
        final buf = [line];
        while (!lines[i].trimRight().endsWith("'/") && i + 1 < lines.length) {
          buf.add(lines[++i]);
        }
        pending.add(buf.join('\n'));
        continue;
      }
      if (t.startsWith("'")) {
        final extras = parseExtrasComment(t.substring(1));
        if (extras == null) {
          pending.add(t);
        } else if (extras.$1) {
          mapJson = extras.$2;
        } else if (entries.isNotEmpty) {
          entries.last.extras = extras.$2;
        }
        continue;
      }
      final lower = t.toLowerCase();
      if (lower == 'left side') {
        leftSide = true;
        continue;
      }
      if (lower == 'right side') {
        leftSide = false;
        continue;
      }
      final m = _nodeLine.firstMatch(line);
      if (m != null) {
        final multiline = m.group(5) == ':';
        var raw = m.group(6)!;
        if (multiline) {
          final buf = [raw];
          while (!buf.last.trimRight().endsWith(';') && i + 1 < lines.length) {
            buf.add(lines[++i]);
          }
          final last = buf.removeLast().trimRight();
          buf.add(last.substring(0, last.length - 1));
          raw = buf.join('\n');
        }
        final marker = m.group(2)!;
        if (marker[0] != '*') arithmetic = true;
        if (marker == '*' && m.group(1)!.isNotEmpty) indented = true;
        entries.add(_Entry(
          indent: m.group(1)!.replaceAll('\t', '    ').length,
          tabs: m.group(1)!.contains('\t'),
          marker: marker,
          color: m.group(3),
          boxless: m.group(4) != null,
          multiline: multiline,
          raw: multiline ? raw : raw.trim(),
          left: marker[0] == '-' || (marker[0] == '*' && leftSide),
        )..before = pending);
        pending = [];
        continue;
      }
      final tm = RegExp(r'^title\s+(.*)$', caseSensitive: false).firstMatch(t);
      if (tm != null && title == null) {
        title = decodePlantumlText(tm.group(1)!);
        continue;
      }
      // Stile, Legenden … unverändert behalten.
      final blockEnd = _blockEnds.entries
          .where((e) => e.key.hasMatch(t))
          .map((e) => e.value)
          .firstOrNull;
      final block = [line];
      if (blockEnd != null && !blockEnd.hasMatch(t)) {
        while (i + 1 < lines.length && !blockEnd.hasMatch(lines[i + 1].trim())) {
          block.add(lines[++i]);
        }
        if (i + 1 < lines.length) block.add(lines[++i]);
      }
      header.add(block.join('\n'));
    }

    // Ebenen: Anzahl der Zeichen, bei eingerückten Einzel-`*` die Einrückung.
    final spaced = [
      for (final e in entries)
        if (e.marker == '*' && e.indent > 0 && !e.tabs) e.indent,
    ];
    final unit = spaced.isEmpty ? 4 : spaced.reduce((a, b) => a < b ? a : b);
    final ids = <String>{};
    final roots = <Topic>[];
    final stack = <(int, Topic)>[];
    for (final e in entries) {
      final depth = e.marker == '*' && e.indent > 0
          ? (e.tabs ? e.indent ~/ 4 : e.indent ~/ unit) + 1
          : e.marker.length;
      final t = Topic(id: newMmapId());
      ids.add(t.id);
      _applyText(t, e);
      while (stack.isNotEmpty && stack.last.$1 >= depth) {
        stack.removeLast();
      }
      if (stack.isEmpty) {
        roots.add(t);
      } else {
        stack.last.$2.children.add(t);
        if (stack.length == 1 && e.left) {
          t
            ..offsetX = plantumlLeftOffset
            ..offsetY = 0;
        }
      }
      stack.add((depth, t));
      final extras = e.extras;
      if (extras != null) {
        final d = stack.length;
        applyTopicExtras(t, extras, ids,
            signature: (x, g) => plantumlSignature(x, g, depth: d));
      }
    }
    if (roots.isEmpty) {
      roots.add(Topic(id: newMmapId(), text: title ?? fallbackTitle));
    }
    final map = MindMap(root: roots.first)
      ..floatingTopics = roots.skip(1).toList();
    if (mapJson != null) applyMapExtras(map, mapJson);
    map.metadata.title = title ?? map.metadata.title;
    map.source = ForeignSource(
        _formatId,
        PlantumlDocSource(
          start: start,
          header: header,
          trailing: pending,
          title: title,
          arithmetic: arithmetic,
          indented: indented && !arithmetic,
        ));
    return map;
  }

  void _applyText(Topic t, _Entry e) {
    var s = e.raw;
    if (e.multiline) {
      s = s.split('\n').map((l) => l.trim()).join('\n');
    }
    // Symbole am Anfang.
    final icons = <String>[];
    final iconPrefix = RegExp(r'^(\s*<&([\w-]+)[^>]*>)+\s*').firstMatch(s);
    if (iconPrefix != null) {
      for (final m in RegExp(r'<&([\w-]+)').allMatches(iconPrefix.group(0)!)) {
        final urn = plantumlIcons.toAreole(m.group(1)!);
        if (urn != null) icons.add(urn);
      }
      s = s.substring(iconPrefix.end);
    }
    // Ganzer Text ein Link: [[url Text]].
    String? url;
    final link = RegExp(r'^\[\[([^\s\]{]+)(\{[^}]*\})?(?:\s+(.*?))?\]\]$')
        .firstMatch(s.trim());
    if (link != null) {
      url = link.group(1)!;
      s = link.group(3) ?? url;
    }
    applyRuns(t, resolveMarkup(_creoleTokens(s), decodePlantumlText));
    if (t.text == _zeroWidth) t.text = '';
    t
      ..icons = icons
      ..shape = e.boxless ? TopicShape.line : TopicShape.inherit
      ..fillColor = e.color == null ? null : plantumlColor(e.color!);
    if (url != null) {
      t.hyperlink = Hyperlink(url: url, absolute: isAbsoluteUrl(url));
    }
    t.source = ForeignSource(
        _formatId,
        PlantumlNodeSource(
          raw: e.raw,
          multiline: e.multiline,
          text: t.text,
          emph: emphSignature(t, _emph),
          color: e.color,
          fill: t.fillColor,
          boxless: e.boxless,
          icons: List.unmodifiable(icons),
          link: url,
          before: List.unmodifiable(e.before),
        ));
  }
}

class _Entry {
  _Entry({
    required this.indent,
    required this.tabs,
    required this.marker,
    required this.color,
    required this.boxless,
    required this.multiline,
    required this.raw,
    required this.left,
  });
  final int indent;
  final bool tabs;
  final String marker;
  final String? color;
  final bool boxless;
  final bool multiline;
  final String raw;
  final bool left;
  List<String> before = const [];
  Map<String, Object?>? extras;
}

final _zeroWidth = String.fromCharCode(0x200B);

/// Ist [url] absolut (Schema, Laufwerk, `/`, `\\` oder Sprung `#`)?
bool isAbsoluteUrl(String url) =>
    RegExp(r'^([a-zA-Z][\w+.\-]*:|[\\/#])').hasMatch(url);

/// Farbe aus `[#…]` (Name oder Hex), null = unbekannt (Verlauf, Stil …).
int? plantumlColor(String spec) {
  final s = spec.trim().toLowerCase();
  final named = plantumlColorNames[s];
  if (named != null) return named;
  final hex = s.startsWith('#') ? s.substring(1) : s;
  if (!RegExp(r'^[0-9a-f]+$').hasMatch(hex)) return null;
  return switch (hex.length) {
    3 => 0xff000000 |
        int.parse(hex.split('').map((c) => '$c$c').join(), radix: 16),
    6 => 0xff000000 | int.parse(hex, radix: 16),
    8 => () {
        // PlantUML: #RRGGBBAA
        final v = int.parse(hex, radix: 16);
        return ((v & 0xff) << 24) | (v >> 8);
      }(),
    _ => null,
  };
}

const _htmlTags = {
  'b': Emph.bold, 'strong': Emph.bold, 'i': Emph.italic, 'em': Emph.italic, //
  'u': Emph.underline, 's': Emph.strike, 'strike': Emph.strike,
  'del': Emph.strike,
};

const _pairs = {
  '*': Emph.bold, '/': Emph.italic, '_': Emph.underline, '-': Emph.strike,
};

List<MarkupToken> _creoleTokens(String raw) {
  final tokens = <MarkupToken>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isNotEmpty) tokens.add(MarkupToken.text(buf.toString()));
    buf.clear();
  }

  var i = 0;
  while (i < raw.length) {
    final c = raw[i];
    if (c == '~' && i + 1 < raw.length) {
      buf.write(_hide(raw[i + 1]));
      i += 2;
      continue;
    }
    if (c == '<') {
      final tag = RegExp(r'^<(/?)([a-zA-Z]+)(:[^>]*)?>').firstMatch(raw.substring(i));
      if (tag != null) {
        final name = tag.group(2)!.toLowerCase();
        final emph = _htmlTags[name];
        if (emph != null && tag.group(3) == null) {
          flush();
          final close = tag.group(1) == '/';
          tokens.add(MarkupToken.delim('<$name>', emph,
              canOpen: !close, canClose: close));
          i += tag.end;
          continue;
        }
        if (const {'color', 'size', 'back', 'font', 'sub', 'sup', 'w', 'plain'}
            .contains(name)) {
          // Nur Darstellung: entfällt im Text (Rohtext bleibt in der Quelle).
          i += tag.end;
          continue;
        }
      }
      final emoji = RegExp(r'^<:([0-9a-fA-F]{4,6}):>').firstMatch(raw.substring(i));
      if (emoji != null) {
        buf.write(_hide(String.fromCharCode(int.parse(emoji.group(1)!, radix: 16))));
        i += emoji.end;
        continue;
      }
    }
    final e = _pairs[c];
    if (e != null && i + 1 < raw.length && raw[i + 1] == c) {
      flush();
      tokens.add(MarkupToken.delim('$c$c', e, canOpen: true, canClose: true));
      i += 2;
      continue;
    }
    buf.write(c);
    i++;
  }
  flush();
  return tokens;
}

/// Zeichen, das schon Klartext ist, vor dem Dekodieren schützen.
String _hide(String c) => '<U+${c.runes.first.toRadixString(16).toUpperCase().padLeft(4, '0')}>';

final _escape = RegExp(r'<U\+([0-9A-Fa-f]{1,6})>|&#(\d+);|&#[xX]([0-9A-Fa-f]+);|\\n');

/// PlantUML-Text → Klartext (`<U+0041>`, `&#65;`, `\n`).
String decodePlantumlText(String raw) => raw.replaceAllMapped(_escape, (m) {
      if (m[0] == r'\n') return '\n';
      final v = m[1] != null
          ? int.tryParse(m[1]!, radix: 16)
          : m[2] != null
              ? int.tryParse(m[2]!)
              : int.tryParse(m[3]!, radix: 16);
      return v == null || v > 0x10FFFF ? m[0]! : String.fromCharCode(v);
    });

/// Was PlantUML von [t] je Gruppe sichtbar zeigt; [depth] 2 = Hauptzweig.
String plantumlSignature(Topic t, ExtrasGroup g, {required int depth}) =>
    switch (g) {
      ExtrasGroup.shape => _boxless(t.shape) ? 'ohne Kasten' : '',
      ExtrasGroup.icons => [
          for (final i in t.icons) ?plantumlIcons.toForeign(i),
        ].join(','),
      ExtrasGroup.font => emphSignature(t, _emph),
      ExtrasGroup.fill => t.fillColor == null
          ? ''
          : (t.fillColor! & 0xffffff).toRadixString(16),
      ExtrasGroup.link =>
        (t.text.contains('\n') ? null : _visibleLink(t.hyperlink)) ?? '',
      ExtrasGroup.offset =>
        depth == 2 && (t.offsetX ?? 0) < 0 ? 'links' : '',
    };

bool _boxless(TopicShape s) => s == TopicShape.line || s == TopicShape.none;

String? _visibleLink(Hyperlink? h) {
  if (h == null || !RegExp(r'^[^\s\[\]{}|]+$').hasMatch(h.url)) return null;
  return h.url;
}

// ---------------------------------------------------------------- Schreiben

class PlantumlWriter {
  PlantumlWriter({this.extras = true});
  final bool extras;

  final _out = StringBuffer();
  late Set<String> _referenced;
  var _left = false;
  var _arithmetic = false;
  var _indented = false;

  String write(MindMap map) {
    _referenced = extras ? referencedIds(map) : const {};
    final doc = plantumlSource<PlantumlDocSource>(map.source);
    _arithmetic = doc?.arithmetic ?? false;
    _indented = doc?.indented ?? false;
    _out.writeln(doc?.start ?? '@startmindmap');
    final title = map.metadata.title;
    if (title != null && title.isNotEmpty) {
      _out.writeln('title ${encodePlantumlLine(title.replaceAll('\n', ' '))}');
    }
    doc?.header.forEach(_out.writeln);
    if (extras) {
      final m = mapExtras(map, visibleTitle: true);
      if (m != null) _out.writeln("' $mapExtrasTag ${encodeExtras(m)}");
    }
    // `left side`/`right side` gilt in PlantUML bis zum nächsten Wechsel,
    // auch über weitere Wurzeln hinweg.
    for (final root in [map.root, ...map.floatingTopics]) {
      _topic(root, 1, false);
    }
    doc?.trailing.forEach(_out.writeln);
    _out.writeln('@endmindmap');
    return _out.toString();
  }

  void _topic(Topic t, int depth, bool left) {
    final src = plantumlSource<PlantumlNodeSource>(t.source);
    if (depth == 2 && !_arithmetic && left != _left) {
      _out.writeln(left ? 'left side' : 'right side');
      _left = left;
    }
    src?.before.forEach(_out.writeln);
    final marker = _indented
        ? '${'	' * (depth - 1)}*'
        : (_arithmetic ? (left ? '-' : '+') : '*') * depth;
    final fill = t.fillColor;
    final color = src != null && src.fill == fill && src.color != null
        ? src.color
        : fill == null
            ? null
            : (fill & 0xffffff).toRadixString(16).padLeft(6, '0');
    final boxless = _boxless(t.shape);
    final link = t.text.contains('\n') ? null : _visibleLink(t.hyperlink);
    final unchanged = src != null &&
        src.text == t.text &&
        src.emph == emphSignature(t, _emph) &&
        _sameList(src.icons, t.icons) &&
        src.link == link;
    final String raw;
    final bool multiline;
    if (unchanged) {
      raw = src.raw;
      multiline = src.multiline;
    } else {
      (raw, multiline) = _text(t, link);
    }
    final head = '$marker${color == null ? '' : '[#$color]'}${boxless ? '_' : ''}';
    _out.writeln(multiline ? '$head:$raw;' : '$head $raw'.trimRight());
    if (extras) {
      final e = topicExtras(
        t,
        visible: _visibleKeys(t, depth),
        keepId: _referenced.contains(t.id),
      );
      if (e != null) _out.writeln("' $topicExtrasTag ${encodeExtras(e)}");
    }
    for (final c in t.children) {
      _topic(c, depth + 1, depth == 1 ? (c.offsetX ?? 0) < 0 : left);
    }
  }

  static Set<String> _visibleKeys(Topic t, int depth) {
    final icons = [for (final i in t.icons) plantumlIcons.toForeign(i)];
    return {
      if (t.shape == TopicShape.inherit || t.shape == TopicShape.line) 'shape',
      if (icons.every((f) => f != null) &&
          [for (final f in icons) plantumlIcons.toAreole(f!)].join(',') ==
              t.icons.join(','))
        'icons',
      if (emphOnly(t, _emph)) ...['font', 'textRanges'],
      if (t.fillColor == null || t.fillColor! >>> 24 == 0xff) 'fill',
      if (t.hyperlink == null ||
          (!t.text.contains('\n') &&
              _visibleLink(t.hyperlink) != null &&
              isAbsoluteUrl(t.hyperlink!.url) == t.hyperlink!.absolute))
        'link',
      if ((t.offsetX == null && t.offsetY == null && !t.offsetPinned) ||
          (depth == 2 &&
              t.offsetX == plantumlLeftOffset &&
              t.offsetY == 0 &&
              !t.offsetPinned))
        'offset',
    };
  }

  /// Text eines Zweigs (Symbole, Link, Creole) und ob er mehrzeilig ist.
  static (String, bool) _text(Topic t, String? link) {
    final icons = [
      for (final i in t.icons) ?plantumlIcons.toForeign(i),
    ];
    final runs = runsOf(t, _emph);
    final lines = <List<StyledRun>>[[]];
    for (final r in runs) {
      final parts = r.text.split('\n');
      for (var k = 0; k < parts.length; k++) {
        if (k > 0) lines.add([]);
        lines.last.add(StyledRun(parts[k], r.emph));
      }
    }
    final multiline = lines.length > 1;
    final encoded = [
      for (var k = 0; k < lines.length; k++)
        _markup(lines[k], continuation: k > 0, last: multiline),
    ];
    var text = encoded.join('\n');
    if (text.isEmpty) text = '<U+200B>';
    if (link != null) {
      text = '[[$link${t.text == link ? '' : ' $text'}]]';
    }
    final prefix = icons.map((i) => '<&$i>').join();
    return ('${prefix.isEmpty ? '' : '$prefix '}$text', multiline);
  }
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

const _delims = [
  (Emph.bold, '**'),
  (Emph.italic, '//'),
  (Emph.underline, '__'),
  (Emph.strike, '--'),
];

String _markup(List<StyledRun> runs,
    {required bool continuation, required bool last}) {
  final total = runs.fold<int>(0, (n, r) => n + r.text.length);
  final out = StringBuffer();
  var pos = 0;
  for (final r in runs) {
    final start = pos == 0;
    pos += r.text.length;
    final end = pos == total;
    if (r.emph == 0 || r.text.trim().isEmpty) {
      out.write(encodePlantumlLine(r.text,
          start: start, end: end, continuation: continuation, last: last));
      continue;
    }
    final lead = RegExp(r'^\s*').firstMatch(r.text)!.group(0)!;
    final core = r.text.trim();
    final trail = RegExp(r'\s*$').firstMatch(r.text)!.group(0)!;
    final open = [for (final (b, d) in _delims) if (r.emph & b != 0) d];
    out
      ..write(encodePlantumlLine(lead,
          start: start, end: false, continuation: continuation, last: false))
      ..write(open.join())
      ..write(encodePlantumlLine(core,
          start: false, end: false, continuation: false, last: false))
      ..write(open.reversed.join())
      ..write(encodePlantumlLine(trail,
          start: false, end: end, continuation: false, last: last));
  }
  return out.toString();
}

String _u(String c) =>
    '<U+${c.codeUnitAt(0).toRadixString(16).toUpperCase().padLeft(4, '0')}>';

/// Maskiert eine Textzeile für PlantUML. [start]/[end] = Anfang/Ende des
/// Texts, [continuation] = Fortsetzungszeile eines mehrzeiligen Texts,
/// [last] = Zeile eines mehrzeiligen Texts (ein `;` am Zeilenende beendet ihn).
String encodePlantumlLine(String s,
    {bool start = true,
    bool end = true,
    bool continuation = false,
    bool last = false}) {
  final out = StringBuffer();
  final lead = start || continuation ? RegExp(r'^[ \t]*').firstMatch(s)!.end : 0;
  final trailFrom = end ? RegExp(r'[ \t]*$').firstMatch(s)!.start : s.length;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if ((i < lead || i >= trailFrom) && (c == ' ' || c == '\t')) {
      out.write(_u(c));
      continue;
    }
    final first = i == lead && (start || continuation);
    final prev = i > 0 ? s[i - 1] : null;
    final next = i + 1 < s.length ? s[i + 1] : null;
    final escape = switch (c) {
      '<' || '~' || r'\' || '[' || ']' => true,
      '&' => next == '#',
      '*' || '/' || '_' || '-' || '"' =>
        prev == c || next == c || i == 0 || i == s.length - 1,
      '#' || '=' || '|' || '!' || '@' || "'" || '+' || ':' => first,
      ';' => last && i == s.length - 1,
      _ => false,
    };
    out.write(escape ? _u(c) : c);
  }
  return out.toString();
}
