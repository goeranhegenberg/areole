// Markdown für JSON-Canvas-Textknoten (Obsidian-Dialekt): Zweigtext
// maskieren und zurücklesen, Notiz-XHTML ↔ Markdown. Reines Dart.
//
// Ziel ist eine lesbare Darstellung in Obsidian. Genau zurück kommt der Text
// über die Areole-Zusatzfelder; diese Umwandlung greift erst, wenn jemand den
// Knoten in Obsidian geändert hat (oder bei fremden Canvas-Dateien).

import 'package:xml/xml.dart';

import '../mmap/mmap_xml.dart' show xhtmlNs;

// ---------------------------------------------------------------- Maskieren

final _entityLike = RegExp(r'^&(#[0-9]+|#[xX][0-9a-fA-F]+|[A-Za-z][A-Za-z0-9]*);');
final _tagLike = RegExp(r'^<[A-Za-z/!?]');
final _wikiLink = RegExp(r'^\[\[[^\[\]\n]+\]\]');

/// Maskiert Markdown-Zeichen in einem Textstück (keine Zeilenumbrüche), so
/// dass Obsidian es wörtlich zeigt: `* _ ` [ ] \ $ ~ =`, `#` vor einem Wort
/// (Tag), `<` vor einem Tag, `&` vor einer Entität, `%%` (Kommentar).
String mdEscapeInline(String s) {
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    final rest = s.substring(i);
    // Obsidian-Wikilinks (`[[Notiz]]`, `[[Notiz|Text]]`) bleiben Links.
    final wiki = c == '[' ? _wikiLink.firstMatch(rest) : null;
    if (wiki != null) {
      out.write(wiki.group(0));
      i += wiki.group(0)!.length - 1;
      continue;
    }
    final next = i + 1 < s.length ? s[i + 1] : '';
    final esc = switch (c) {
      r'\' || '*' || '_' || '`' || '[' || ']' || r'$' || '~' || '=' => true,
      '#' => next.isNotEmpty && next != ' ' && next != '\t',
      '<' => _tagLike.hasMatch(rest),
      '&' => _entityLike.hasMatch(rest),
      '%' => next == '%',
      _ => false,
    };
    if (esc) out.write(r'\');
    out.write(c);
  }
  return out.toString();
}

final _lineStart = RegExp(r'^(#|>|[-+](?=\s|$)|\d+(?=[.)]))');

/// Maskiert eine ganze Zeile: [mdEscapeInline] plus Zeichen, die am
/// Zeilenanfang Überschrift, Zitat oder Liste wären. Führende Leerzeichen
/// fallen weg (vier davon wären sonst ein Code-Block).
String mdEscapeLine(String s) => mdProtectLineStart(mdEscapeInline(s.trimLeft()));

/// Schützt den Zeilenanfang eines schon maskierten Texts.
String mdProtectLineStart(String escaped) {
  final m = _lineStart.firstMatch(escaped);
  if (m == null) return escaped;
  final g = m.group(0)!;
  if (RegExp(r'^\d+$').hasMatch(g)) {
    // `1.` → `1\.`
    return '$g\\${escaped.substring(g.length)}';
  }
  return '\\$escaped';
}

const _punct = r'''!"#$%&'()*+,-./:;<=>?@[\]^_`{|}~''';

const _namedEntities = {
  'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': '\u00a0', //
};

/// Liest maskierten Markdown-Text zurück: `\x` → `x` (ASCII-Satzzeichen),
/// Entitäten → Zeichen.
String mdUnescape(String s) {
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c == r'\' && i + 1 < s.length && _punct.contains(s[i + 1])) {
      out.write(s[i + 1]);
      i += 2;
      continue;
    }
    if (c == '&') {
      final m = _entityLike.firstMatch(s.substring(i));
      if (m != null) {
        final decoded = _decodeEntity(m.group(1)!);
        if (decoded != null) {
          out.write(decoded);
          i += m.group(0)!.length;
          continue;
        }
      }
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

String? _decodeEntity(String body) {
  if (body.startsWith('#x') || body.startsWith('#X')) {
    final v = int.tryParse(body.substring(2), radix: 16);
    return v == null || v > 0x10ffff ? null : String.fromCharCode(v);
  }
  if (body.startsWith('#')) {
    final v = int.tryParse(body.substring(1));
    return v == null || v > 0x10ffff ? null : String.fromCharCode(v);
  }
  return _namedEntities[body];
}

// ---------------------------------------------------------------- XHTML → Markdown

/// Notiz-XHTML als Markdown (Absätze, Überschriften, Listen, Zitate, Code,
/// fett/kursiv/durchgestrichen/unterstrichen, Links). Unbekanntes wird Text.
String notesToMarkdown(String xhtml) {
  final XmlDocumentFragment frag;
  try {
    frag = XmlDocumentFragment.parse(xhtml);
  } on XmlException {
    return xhtml.split('\n').map(mdEscapeLine).join('\n');
  }
  final lines = <String>[];
  var lastWasList = false;
  void block(List<String> add, {bool list = false}) {
    if (add.isEmpty) return;
    // Listen und Absätze durch eine Leerzeile trennen (sonst gehört der
    // Absatz in Markdown noch zum letzten Listenpunkt).
    if (lines.isNotEmpty && (list != lastWasList)) lines.add('');
    lines.addAll(add);
    lastWasList = list;
  }

  void walkBlocks(Iterable<XmlNode> nodes) {
    final inlineRun = <XmlNode>[];
    void flushInline() {
      if (inlineRun.isEmpty) return;
      final text = _inline(inlineRun);
      inlineRun.clear();
      final ls = [
        for (final l in text.split('\n'))
          if (l.trim().isNotEmpty) mdProtectLineStart(l.trim()),
      ];
      block(ls);
    }

    for (final n in nodes) {
      if (n is! XmlElement) {
        inlineRun.add(n);
        continue;
      }
      final name = n.name.local.toLowerCase();
      switch (name) {
        case 'html' || 'body' || 'div' || 'section' || 'article':
          flushInline();
          walkBlocks(n.children);
        case 'p':
          flushInline();
          inlineRun.addAll(n.children);
          flushInline();
        case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
          flushInline();
          final level = int.parse(name.substring(1));
          final t = _inline(n.children).replaceAll('\n', ' ').trim();
          if (t.isNotEmpty) block(['${'#' * level} $t']);
        case 'ul' || 'ol':
          flushInline();
          block(_list(n, ''), list: true);
        case 'blockquote':
          flushInline();
          final t = _inline(n.children);
          block([
            for (final l in t.split('\n'))
              if (l.trim().isNotEmpty) '> ${l.trim()}',
          ]);
        case 'pre':
          flushInline();
          final t = n.innerText.replaceAll('\r\n', '\n');
          block(['```', ...t.split('\n'), '```']);
        case 'table':
          flushInline();
          block([
            for (final tr in n.findAllElements('tr', namespaceUri: '*'))
              [
                for (final cell in tr.childElements)
                  _inline(cell.children).replaceAll('\n', ' ').trim(),
              ].join(' · '),
          ]);
        case 'hr':
          flushInline();
          block(['***']);
        default:
          inlineRun.add(n);
      }
    }
    flushInline();
  }

  walkBlocks(frag.children);
  return lines.join('\n').trim();
}

List<String> _list(XmlElement list, String indent) {
  final ordered = list.name.local.toLowerCase() == 'ol';
  final out = <String>[];
  var i = 1;
  for (final li in list.childElements) {
    final nested = <XmlElement>[];
    final inline = <XmlNode>[];
    for (final c in li.children) {
      if (c is XmlElement &&
          (c.name.local.toLowerCase() == 'ul' || c.name.local.toLowerCase() == 'ol')) {
        nested.add(c);
      } else {
        inline.add(c);
      }
    }
    final marker = ordered ? '${i++}. ' : '- ';
    final text = _inline(inline).replaceAll('\n', ' ').trim();
    out.add('$indent$marker${mdProtectLineStart(text)}');
    for (final n in nested) {
      out.addAll(_list(n, '$indent${' ' * marker.length}'));
    }
  }
  return out;
}

String _inline(Iterable<XmlNode> nodes) {
  final b = StringBuffer();
  for (final n in nodes) {
    b.write(_inlineNode(n));
  }
  return b.toString();
}

String _wrap(String inner, String mark) {
  final t = inner.trim();
  if (t.isEmpty) return inner;
  final lead = inner.substring(0, inner.indexOf(t[0]));
  final trail = inner.substring(inner.lastIndexOf(t[t.length - 1]) + 1);
  return '$lead$mark$t$mark$trail';
}

String _inlineNode(XmlNode n) {
  if (n is XmlText || n is XmlCDATA) {
    return mdEscapeInline(n.value!.replaceAll(RegExp(r'\s+'), ' '));
  }
  if (n is! XmlElement) return '';
  final name = n.name.local.toLowerCase();
  final inner = _inline(n.children);
  return switch (name) {
    'br' => '\n',
    'b' || 'strong' => _wrap(inner, '**'),
    'i' || 'em' => _wrap(inner, '*'),
    's' || 'strike' || 'del' => _wrap(inner, '~~'),
    'u' || 'ins' => inner.trim().isEmpty ? inner : '<u>$inner</u>',
    'code' => '`${n.innerText.replaceAll('`', "'")}`',
    'a' => () {
        final href = n.getAttribute('href');
        if (href == null || href.isEmpty) return inner;
        return '[$inner](${mdLinkTarget(href)})';
      }(),
    'img' => '',
    'p' || 'div' || 'li' => '$inner\n',
    _ => inner,
  };
}

/// Linkziel für `[text](ziel)`: mit Leerzeichen oder Klammern in `<…>`.
String mdLinkTarget(String url) =>
    RegExp(r'[\s()<>]').hasMatch(url) ? '<${url.replaceAll('>', '%3E')}>' : url;

// ---------------------------------------------------------------- Markdown → XHTML

final _heading = RegExp(r'^(#{1,6})\s+(.*?)\s*#*\s*$');
final _listItem = RegExp(r'^(\s*)([-*+]|(\d+)[.)])\s+(.*)$');
final _quote = RegExp(r'^\s*>\s?(.*)$');

/// Markdown-Text (Obsidian) → Notiz-XHTML wie die Referenz es speichert:
/// eine Zeile = ein Absatz, Listen, Überschriften, Zitate, Code-Blöcke;
/// fett, kursiv, durchgestrichen, Code und Links im Text.
String markdownToNotes(String md) {
  final lines = md.replaceAll('\r\n', '\n').split('\n');
  final out = StringBuffer();
  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    if (line.trim().isEmpty) {
      i++;
      continue;
    }
    if (line.trimLeft().startsWith('```')) {
      final code = <String>[];
      i++;
      while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
        code.add(lines[i]);
        i++;
      }
      i++;
      out.write('<pre>${_xml(code.join('\n'))}</pre>');
      continue;
    }
    final h = _heading.firstMatch(line);
    if (h != null) {
      final level = h.group(1)!.length;
      out.write('<h$level>${mdInlineToXhtml(h.group(2)!)}</h$level>');
      i++;
      continue;
    }
    if (_listItem.hasMatch(line)) {
      final ordered = _listItem.firstMatch(line)!.group(3) != null;
      final tag = ordered ? 'ol' : 'ul';
      out.write('<$tag>');
      while (i < lines.length) {
        final m = _listItem.firstMatch(lines[i]);
        if (m == null) break;
        out.write('<li>${mdInlineToXhtml(m.group(4)!)}</li>');
        i++;
      }
      out.write('</$tag>');
      continue;
    }
    if (_quote.hasMatch(line)) {
      out.write('<blockquote>');
      while (i < lines.length) {
        final m = _quote.firstMatch(lines[i]);
        if (m == null || lines[i].trim().isEmpty) break;
        out.write('<p>${mdInlineToXhtml(m.group(1)!)}</p>');
        i++;
      }
      out.write('</blockquote>');
      continue;
    }
    out.write('<p>${mdInlineToXhtml(line.trim())}</p>');
    i++;
  }
  return '<html xmlns="$xhtmlNs">$out</html>';
}

String _xml(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// Inline-Markdown → XHTML-Fragment (Text maskiert).
String mdInlineToXhtml(String md) {
  // Maskierte Zeichen und Code zuerst durch Platzhalter ersetzen, damit die
  // Formatierungs-Muster sie nicht sehen.
  final held = <String>[];
  String hold(String xhtml) {
    held.add(xhtml);
    return '\u{E000}${held.length - 1}\u{E001}';
  }

  var s = md.replaceAllMapped(RegExp(r'`([^`]+)`'),
      (m) => hold('<code>${_xml(m.group(1)!)}</code>'));
  s = s.replaceAllMapped(RegExp(r'\\([!-/:-@\[-`{-~])'), (m) => hold(_xml(m.group(1)!)));
  s = mdUnescape(s); // Entitäten
  s = _xml(s);
  s = s.replaceAllMapped(
      RegExp(r'\[([^\]]*)\]\((?:&lt;(.+?)&gt;|([^)\s]+))\)'),
      (m) => '<a href="${(m.group(2) ?? m.group(3))!.replaceAll('"', '&quot;')}">'
          '${m.group(1)}</a>');
  s = s.replaceAllMapped(RegExp(r'\*\*(\S(?:.*?\S)?)\*\*'), (m) => '<b>${m.group(1)}</b>');
  s = s.replaceAllMapped(RegExp(r'\*(\S(?:.*?\S)?)\*'), (m) => '<i>${m.group(1)}</i>');
  s = s.replaceAllMapped(RegExp(r'~~(\S(?:.*?\S)?)~~'), (m) => '<s>${m.group(1)}</s>');
  s = s.replaceAllMapped(
      RegExp(r'&lt;u&gt;(.*?)&lt;/u&gt;'), (m) => '<u>${m.group(1)}</u>');
  return s.replaceAllMapped(
      RegExp('\u{E000}(\\d+)\u{E001}'), (m) => held[int.parse(m.group(1)!)]);
}
