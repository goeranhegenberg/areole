// HTML in FreeMind/Freeplane (`<richcontent TYPE="NODE|NOTE|DETAILS">`) ↔
// Areole (Zweigtext mit Zeichenformaten, Notiz-XHTML). Reines Dart.
//
// Freeplane legt HTML eingerückt ab (`<html><head/><body><p>…</p></body>`),
// Leerraum zählt wie im Browser; geschützte Leerzeichen (U+00A0) halten
// mehrere Leerzeichen fest. Areole-Notizen sind XHTML-Fragmente
// `<html xmlns="http://www.w3.org/1999/xhtml">…</html>`.

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../notes_xhtml.dart';
import 'freeplane_xml.dart';

const _xhtmlNs = 'http://www.w3.org/1999/xhtml';

const _blocks = {
  'p', 'div', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'tr', 'blockquote', //
  'pre', 'ul', 'ol', 'table', 'body', 'html',
};

/// Text mit Zeichenformaten (wie `Topic.text` + `Topic.fontRanges`).
class RichText {
  RichText(this.text, this.ranges);
  final String text;
  final List<FontRange> ranges;
}

/// Inhalt (`html`-Element oder Text) eines `richcontent`-Elements.
XmlElement? htmlOf(XmlElement richcontent) => richcontent.descendantElements
    .where((e) => e.name.local.toLowerCase() == 'html')
    .firstOrNull;

/// Reiner Text eines `richcontent` ohne HTML (`<text>…</text>` oder Text).
String plainOf(XmlElement richcontent) {
  final t = kid(richcontent, 'text');
  return (t ?? richcontent).innerText.trim();
}

// ---------------------------------------------------------------- HTML → Text

/// HTML → Text mit Formatläufen (Absätze/`br` = Zeilenumbruch).
RichText htmlToRich(XmlElement html) {
  final buf = StringBuffer();
  final runs = <(int, int, FontSpec)>[];
  var pendingSpace = false;
  var spaceFont = FontSpec();

  void newline() {
    pendingSpace = false;
    final s = buf.toString();
    if (s.isNotEmpty && !s.endsWith('\n')) buf.write('\n');
  }

  void text(String raw, FontSpec font) {
    final collapsed = raw.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
    for (final ch in collapsed.split('')) {
      if (ch == ' ') {
        // Das Leerzeichen gehört zum Text davor (wie im Browser).
        if (!pendingSpace) spaceFont = font;
        pendingSpace = true;
        continue;
      }
      final cur = buf.toString();
      if (pendingSpace && cur.isNotEmpty && !cur.endsWith('\n')) {
        _addRun(runs, buf.length, spaceFont);
        buf.write(' ');
      }
      pendingSpace = false;
      _addRun(runs, buf.length, font);
      buf.write(ch == '\u00a0' ? ' ' : ch);
    }
  }

  void walk(XmlNode n, FontSpec font) {
    if (n is XmlText || n is XmlCDATA) {
      text(n.value!, font);
      return;
    }
    if (n is! XmlElement) return;
    final name = n.name.local.toLowerCase();
    if (name == 'head' || name == 'style' || name == 'script') return;
    if (name == 'br') {
      buf.write('\n');
      pendingSpace = false;
      return;
    }
    final block = _blocks.contains(name);
    if (block) newline();
    final f = _inlineFont(n, font);
    for (final c in n.children) {
      walk(c, f);
    }
    if (block) newline();
  }

  walk(html, FontSpec());
  var s = buf.toString();
  // Abschließende Zeilenumbrüche (letzter Absatz) gehören nicht zum Text.
  while (s.endsWith('\n')) {
    s = s.substring(0, s.length - 1);
  }
  final ranges = <FontRange>[];
  for (final (from, to, f) in runs) {
    if (from >= s.length) continue;
    if (_specEmpty(f)) continue;
    ranges.add(FontRange(from: from, to: to.clamp(from, s.length - 1), font: f));
  }
  return RichText(s, ranges);
}

/// Fügt das Zeichen an [pos] dem letzten Lauf hinzu oder beginnt einen neuen.
void _addRun(List<(int, int, FontSpec)> runs, int pos, FontSpec f) {
  if (runs.isNotEmpty) {
    final (from, to, last) = runs.last;
    if (to == pos - 1 && _specEq(last, f)) {
      runs[runs.length - 1] = (from, pos, last);
      return;
    }
  }
  runs.add((pos, pos, f));
}

bool _specEmpty(FontSpec f) =>
    f.family == null &&
    f.size == null &&
    f.bold == null &&
    f.italic == null &&
    f.underline == null &&
    f.strikethrough == null &&
    f.color == null;

bool _specEq(FontSpec a, FontSpec b) =>
    a.family == b.family &&
    a.size == b.size &&
    a.bold == b.bold &&
    a.italic == b.italic &&
    a.underline == b.underline &&
    a.strikethrough == b.strikethrough &&
    a.color == b.color;

FontSpec _inlineFont(XmlElement e, FontSpec base) {
  final f = base.copy();
  switch (e.name.local.toLowerCase()) {
    case 'b' || 'strong':
      f.bold = true;
    case 'i' || 'em':
      f.italic = true;
    case 'u' || 'ins':
      f.underline = true;
    case 's' || 'strike' || 'del':
      f.strikethrough = true;
    case 'font':
      final face = e.getAttribute('face');
      if (face != null && face.isNotEmpty) f.family = face;
      final color = parseFpColor(e.getAttribute('color'));
      if (color != null) f.color = color;
  }
  final style = e.getAttribute('style');
  if (style != null) {
    for (final decl in style.split(';')) {
      final i = decl.indexOf(':');
      if (i < 0) continue;
      final k = decl.substring(0, i).trim().toLowerCase();
      final v = decl.substring(i + 1).trim();
      final lv = v.toLowerCase();
      switch (k) {
        case 'font-weight':
          f.bold = lv == 'bold' || (int.tryParse(lv) ?? 400) >= 600;
        case 'font-style':
          f.italic = lv == 'italic' || lv == 'oblique';
        case 'text-decoration':
          if (lv.contains('none')) {
            f.underline = false;
            f.strikethrough = false;
          }
          if (lv.contains('underline')) f.underline = true;
          if (lv.contains('line-through')) f.strikethrough = true;
        case 'color':
          f.color = parseFpColor(v) ?? f.color;
        case 'font-family':
          f.family = v.replaceAll(RegExp('''^['"]|['"]\$'''), '');
        case 'font-size':
          final m = RegExp(r'^([0-9.]+)\s*(pt)?$').firstMatch(lv);
          if (m != null) f.size = double.tryParse(m.group(1)!);
      }
    }
  }
  return f;
}

// ---------------------------------------------------------------- Text → HTML

/// Text mit Formatläufen → `<html>` wie Freeplane (eine Zeile = ein Absatz).
XmlElement richToHtml(String text, List<FontRange> ranges) {
  final body = XmlElement(XmlName.qualified('body'));
  final lines = text.split('\n');
  var offset = 0;
  for (final line in lines) {
    final p = XmlElement(XmlName.qualified('p'));
    _appendRuns(p, line, offset, ranges);
    body.children
      ..add(XmlText('\n'))
      ..add(p);
    offset += line.length + 1;
  }
  body.children.add(XmlText('\n'));
  return XmlElement(XmlName.qualified('html'), [], [
    XmlText('\n'),
    XmlElement(XmlName.qualified('head')),
    XmlText('\n'),
    body,
    XmlText('\n'),
  ]);
}

/// Leerzeichen so schützen, dass das Zusammenfassen beim Lesen sie erhält.
String _protectSpaces(String s, {required bool atStart, required bool atEnd}) {
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == ' ' &&
        ((atStart && i == 0) ||
            (atEnd && i == s.length - 1) ||
            (i > 0 && (s[i - 1] == ' ' || s[i - 1] == '\u00a0')))) {
      b.write('\u00a0');
    } else if (c == '\t') {
      b.write('\u00a0');
    } else {
      b.write(c);
    }
  }
  return b.toString();
}

void _appendRuns(XmlElement p, String line, int offset, List<FontRange> ranges) {
  if (line.isEmpty) return;
  // Format je Zeichen (spätere Läufe überschreiben frühere).
  final specs = List<FontSpec>.generate(line.length, (_) => FontSpec());
  for (final r in ranges) {
    for (var i = r.from; i <= r.to; i++) {
      final j = i - offset;
      if (j < 0 || j >= line.length) continue;
      specs[j] = _merge(specs[j], r.font);
    }
  }
  var start = 0;
  for (var i = 1; i <= line.length; i++) {
    if (i < line.length && _specEq(specs[i], specs[start])) continue;
    final seg = _protectSpaces(line.substring(start, i),
        atStart: start == 0, atEnd: i == line.length);
    p.children.add(_wrap(XmlText(seg), specs[start]));
    start = i;
  }
}

FontSpec _merge(FontSpec base, FontSpec over) => FontSpec(
      family: over.family ?? base.family,
      size: over.size ?? base.size,
      bold: over.bold ?? base.bold,
      italic: over.italic ?? base.italic,
      underline: over.underline ?? base.underline,
      strikethrough: over.strikethrough ?? base.strikethrough,
      color: over.color ?? base.color,
    );

XmlNode _wrap(XmlNode inner, FontSpec f) {
  var n = inner;
  XmlNode tag(String name) => XmlElement(XmlName.qualified(name), [], [n]);
  if (f.strikethrough == true) n = tag('strike');
  if (f.underline == true) n = tag('u');
  if (f.italic == true) n = tag('i');
  if (f.bold == true) n = tag('b');
  final css = [
    if (f.bold == false) 'font-weight: normal',
    if (f.italic == false) 'font-style: normal',
    if (f.underline == false || f.strikethrough == false) 'text-decoration: none',
    if (f.family != null) 'font-family: ${f.family}',
    if (f.size != null) 'font-size: ${trimNum(f.size!)}pt',
    if (f.color != null) 'color: ${fpOpaque(f.color!)}',
  ];
  if (css.isNotEmpty) {
    n = XmlElement(XmlName.qualified('span'), [XmlAttribute(XmlName.qualified('style'), css.join('; '))], [n]);
  }
  return n;
}

// ---------------------------------------------------------------- Notizen

/// `richcontent` (HTML oder Text) → Areole-Notiz (XHTML), null = leer.
String? richcontentToNote(XmlElement rc) {
  final html = htmlOf(rc);
  if (html == null) {
    final text = plainOf(rc);
    return text.isEmpty ? null : notesFromPlainText(text);
  }
  final body = html.descendantElements
          .where((e) => e.name.local.toLowerCase() == 'body')
          .firstOrNull ??
      html;
  final inner = StringBuffer();
  for (final c in _tidy(_stripNs(body) as XmlElement).children) {
    inner.write(_xhtml(c));
  }
  final s = inner.toString().trim();
  if (s.isEmpty) return null;
  return '<html xmlns="$_xhtmlNs">$s</html>';
}

final _space = RegExp('[ \\t\\r\\n]+');

const _inlineBlocks = {
  'p', 'li', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'td', 'th', 'pre', //
  'blockquote', 'dt', 'dd',
};

/// Leerraum der HTML-Einrückung entfernen: Leerraum zwischen Blöcken fällt
/// weg, im Text wird er zu einem Leerzeichen, an Blockgrenzen gekürzt.
XmlElement _tidy(XmlElement e) {
  final name = e.name.local.toLowerCase();
  if (name == 'pre') return e;
  final out = <XmlNode>[];
  final kids = e.children.toList();
  bool isBlock(XmlNode? n) =>
      n is XmlElement && (_blocks.contains(n.name.local.toLowerCase()) ||
          _inlineBlocks.contains(n.name.local.toLowerCase()) ||
          n.name.local.toLowerCase() == 'br');
  for (var i = 0; i < kids.length; i++) {
    final k = kids[i];
    if (k is XmlText) {
      var v = k.value.replaceAll(_space, ' ');
      final prev = i > 0 ? kids[i - 1] : null;
      final next = i + 1 < kids.length ? kids[i + 1] : null;
      if (prev == null || isBlock(prev)) v = v.trimLeft();
      if (next == null || isBlock(next)) v = v.trimRight();
      if (v.isNotEmpty) out.add(XmlText(v));
    } else if (k is XmlElement) {
      out.add(_tidy(k));
    }
  }
  return XmlElement(e.name, [for (final a in e.attributes) a.copy()], out, out.isEmpty);
}

/// Knoten als XHTML-Text ohne Namensraum-Präfixe.
String _xhtml(XmlNode n) {
  final c = _stripNs(n);
  return c is XmlElement || c is XmlText ? c.toXmlString() : '';
}

/// Areole-Notiz (XHTML) → `<html>` für Freeplane.
XmlElement noteToHtml(String xhtml) {
  final body = XmlElement(XmlName.qualified('body'));
  XmlDocumentFragment? frag;
  try {
    frag = XmlDocumentFragment.parse(xhtml);
  } on XmlException {
    frag = null;
  }
  final root = frag?.childElements
      .where((e) => e.name.local.toLowerCase() == 'html')
      .firstOrNull;
  final source = root?.childElements
          .where((e) => e.name.local.toLowerCase() == 'body')
          .firstOrNull ??
      root;
  if (source == null) {
    for (final line in notesToPlainText(xhtml).split('\n')) {
      body.children
        ..add(XmlText('\n'))
        ..add(XmlElement(XmlName.qualified('p'), [], [XmlText(line)]));
    }
  } else {
    for (final c in source.children) {
      body.children.add(_stripNs(c));
    }
  }
  body.children.add(XmlText('\n'));
  return XmlElement(XmlName.qualified('html'), [], [
    XmlText('\n'),
    XmlElement(XmlName.qualified('head')),
    XmlText('\n'),
    body,
    XmlText('\n'),
  ]);
}

XmlNode _stripNs(XmlNode n) {
  if (n is XmlElement) {
    return XmlElement(
      XmlName.qualified(n.name.local),
      [
        for (final a in n.attributes)
          if (a.name.prefix != 'xmlns' && a.name.qualified != 'xmlns')
            XmlAttribute(XmlName.qualified(a.name.local), a.value),
      ],
      [for (final c in n.children) _stripNs(c)],
      n.children.isEmpty,
    );
  }
  if (n is XmlText || n is XmlCDATA) return XmlText(n.value!);
  return XmlText('');
}

/// Neues `richcontent`-Element mit [html].
XmlElement richcontent(String type, XmlElement html) => XmlElement(
      XmlName.qualified('richcontent'),
      [XmlAttribute(XmlName.qualified('TYPE'), type)],
      [XmlText('\n'), html, XmlText('\n')],
    );
