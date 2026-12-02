// Notizen: XMind speichert HTML (`notes.realHTML.content`, z. B.
// `<div>Hallo<br><br></div><ul><li>…</li></ul>`), Areole XHTML
// (`<html xmlns="http://www.w3.org/1999/xhtml"><p>…</p></html>`).
// Hier ein kleiner, nachsichtiger Umsetzer in beide Richtungen (ohne
// HTML-Paket): leere Elemente schließen, Attribute quoten, benannte Entities
// auflösen, offene Elemente am Ende schließen. XMind Zen (2019) legte Notizen
// noch als Absatz-Modell ab (`notes.html.content.paragraphs`) – auch das wird
// gelesen.

import 'package:xml/xml.dart';

import '../notes_xhtml.dart';

const _xhtmlNs = 'http://www.w3.org/1999/xhtml';

const _voidElements = {
  'br', 'img', 'hr', 'input', 'meta', 'link', 'col', 'area', 'base', 'wbr', //
  'source', 'embed', 'param', 'track',
};

/// Elemente, die ein offenes `p`/`li` beenden (einfache HTML-Regel).
const _blockStarters = {
  'p', 'div', 'ul', 'ol', 'li', 'table', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', //
  'blockquote', 'pre', 'hr',
};

const _entities = {
  'nbsp': '\u00a0', 'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', //
  'apos': "'", 'copy': '©', 'reg': '®', 'trade': '™', 'hellip': '…',
  'mdash': '—', 'ndash': '–', 'laquo': '«', 'raquo': '»', 'bdquo': '„',
  'ldquo': '“', 'rdquo': '”', 'lsquo': '‘', 'rsquo': '’', 'sbquo': '‚',
  'euro': '€', 'deg': '°', 'middot': '·', 'bull': '•', 'times': '×',
  'auml': 'ä', 'ouml': 'ö', 'uuml': 'ü', 'Auml': 'Ä', 'Ouml': 'Ö',
  'Uuml': 'Ü', 'szlig': 'ß', 'shy': '\u00ad', 'ensp': '\u2002',
  'emsp': '\u2003', 'thinsp': '\u2009', 'zwnj': '\u200c', 'zwj': '\u200d',
};

String _escText(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _escAttr(String s) => _escText(s).replaceAll('"', '&quot;');

/// Entities in [s] auflösen (benannt, dezimal, hex); unbekannte bleiben.
String _decodeEntities(String s) =>
    s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[A-Za-z][A-Za-z0-9]*);'), (m) {
      final e = m.group(1)!;
      if (e.startsWith('#x') || e.startsWith('#X')) {
        final c = int.tryParse(e.substring(2), radix: 16);
        return c == null ? m.group(0)! : String.fromCharCode(c);
      }
      if (e.startsWith('#')) {
        final c = int.tryParse(e.substring(1));
        return c == null ? m.group(0)! : String.fromCharCode(c);
      }
      return _entities[e] ?? m.group(0)!;
    });

final _token = RegExp(
  r'<!--[\s\S]*?-->|<!\[CDATA\[([\s\S]*?)\]\]>|<(/?)([A-Za-z][\w:.-]*)((?:\s+[^\s=>/]+(?:\s*=\s*(?:"[^"]*"|' "'[^']*'" r'|[^\s>]+))?)*)\s*(/?)>|<![^>]*>|<\?[^>]*\?>',
);
final _attr = RegExp(
    r'''([^\s=>/]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?''');

/// HTML-Fragment → wohlgeformtes XHTML-Fragment (ohne `<html>`-Hülle).
String htmlToXhtmlFragment(String html) {
  final out = StringBuffer();
  final open = <String>[];
  var pos = 0;
  void text(String t) {
    if (t.isEmpty) return;
    out.write(_escText(_decodeEntities(t)));
  }

  void close(String name) {
    final i = open.lastIndexOf(name);
    if (i < 0) return;
    while (open.length > i) {
      out.write('</${open.removeLast()}>');
    }
  }

  for (final m in _token.allMatches(html)) {
    text(html.substring(pos, m.start));
    pos = m.end;
    final whole = m.group(0)!;
    if (whole.startsWith('<!--') || whole.startsWith('<?') ||
        (whole.startsWith('<!') && m.group(1) == null)) {
      continue;
    }
    if (m.group(1) != null) {
      out.write(_escText(m.group(1)!));
      continue;
    }
    final closing = m.group(2) == '/';
    var name = m.group(3)!.toLowerCase();
    final colon = name.indexOf(':');
    if (colon >= 0) name = name.substring(colon + 1);
    if (closing) {
      if (!_voidElements.contains(name)) close(name);
      continue;
    }
    // `<p>`/`<li>` ohne Ende werden von einem folgenden Block beendet.
    if (_blockStarters.contains(name) && open.isNotEmpty) {
      final last = open.last;
      if (last == 'p' || (last == 'li' && name == 'li')) close(last);
    }
    final attrs = StringBuffer();
    final seen = <String>{};
    for (final a in _attr.allMatches(m.group(4) ?? '')) {
      var an = a.group(1)!.toLowerCase();
      if (an.startsWith('xmlns') || !RegExp(r'^[a-z_][\w.-]*$').hasMatch(an)) {
        continue;
      }
      if (!seen.add(an)) continue;
      final v = a.group(2) ?? a.group(3) ?? a.group(4) ?? an;
      attrs.write(' $an="${_escAttr(_decodeEntities(v))}"');
    }
    final selfClosing = m.group(5) == '/' || _voidElements.contains(name);
    if (selfClosing) {
      out.write('<$name$attrs/>');
    } else {
      out.write('<$name$attrs>');
      open.add(name);
    }
  }
  text(html.substring(pos));
  while (open.isNotEmpty) {
    out.write('</${open.removeLast()}>');
  }
  return out.toString();
}

/// XMind-HTML → Areole-Notiz (XHTML mit `<html>`-Hülle).
String xhtmlFromXmindHtml(String html) {
  var body = html.trim();
  // Ganze Dokumente: nur den Inhalt von <body> nehmen.
  final b = RegExp(r'<body[^>]*>([\s\S]*?)(</body>|$)', caseSensitive: false)
      .firstMatch(body);
  if (b != null) body = b.group(1)!;
  final frag = htmlToXhtmlFragment(body);
  try {
    final doc = XmlDocument.parse('<html xmlns="$_xhtmlNs">$frag</html>');
    // XMind schreibt Absätze als <div>, Areole als <p>.
    for (final e in doc.rootElement.childElements.toList()) {
      if (e.name.local == 'div' &&
          e.attributes.isEmpty &&
          !e.descendantElements.any((d) => _blockStarters.contains(d.name.local))) {
        e.replace(XmlElement(XmlName.parts('p'), const [], [
          for (final c in e.children) c.copy(),
        ]));
      }
    }
    return doc.toXmlString();
  } on XmlException {
    return notesFromPlainText(_decodeEntities(body.replaceAll(RegExp(r'<[^>]*>'), ' ')));
  }
}

/// Areole-Notiz (XHTML) → HTML, wie XMind es in `realHTML` ablegt
/// (Absätze als `<div>`, leere Elemente ohne Schrägstrich).
String xmindHtmlFromXhtml(String xhtml) {
  final XmlNode root;
  try {
    root = XmlDocumentFragment.parse(xhtml);
  } on XmlException {
    return _escText(xhtml);
  }
  final out = StringBuffer();
  void walk(XmlNode n) {
    if (n is XmlText || n is XmlCDATA) {
      out.write(_escText(n.value ?? ''));
      return;
    }
    if (n is XmlElement) {
      var name = n.name.local.toLowerCase();
      if (name == 'html' || name == 'body') {
        n.children.forEach(walk);
        return;
      }
      if (name == 'head' || name == 'style' || name == 'script') return;
      if (name == 'p') name = 'div';
      final attrs = StringBuffer();
      for (final a in n.attributes) {
        final an = a.name.local;
        if (a.name.prefix == 'xmlns' || an == 'xmlns') continue;
        attrs.write(' $an="${_escAttr(a.value)}"');
      }
      if (_voidElements.contains(name)) {
        out.write('<$name$attrs>');
        return;
      }
      out.write('<$name$attrs>');
      n.children.forEach(walk);
      out.write('</$name>');
      return;
    }
    n.children.forEach(walk);
  }

  root.children.forEach(walk);
  return out.toString();
}

/// Klartext wie XMind ihn in `notes.plain.content` ablegt (Zeilen mit `\n`,
/// am Ende ein Zeilenumbruch).
String xmindPlainFromXhtml(String xhtml) {
  final t = notesToPlainText(xhtml);
  return t.isEmpty ? '' : '$t\n';
}

/// Notiz aus XMind-Klartext (ein abschließender Umbruch fällt weg).
String xhtmlFromXmindPlain(String plain) {
  var t = plain.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (t.endsWith('\n')) t = t.substring(0, t.length - 1);
  return notesFromPlainText(t);
}

/// XMind Zen (2019): `{paragraphs: [{spans: [{text, style}]}]}` → XHTML.
String? xhtmlFromZenParagraphs(Object? content) {
  if (content is! Map || content['paragraphs'] is! List) return null;
  final out = StringBuffer('<html xmlns="$_xhtmlNs">');
  for (final p in content['paragraphs'] as List) {
    out.write('<p>');
    final spans = p is Map && p['spans'] is List ? p['spans'] as List : const [];
    for (final s in spans) {
      if (s is! Map) continue;
      final text = s['text'];
      if (text is! String) continue;
      final props = s['style'] is Map && (s['style'] as Map)['properties'] is Map
          ? (s['style'] as Map)['properties'] as Map
          : const {};
      final wraps = <String>[
        if ('${props['fo:font-weight']}' == 'bold') 'b',
        if ('${props['fo:font-style']}' == 'italic') 'i',
        if ('${props['fo:text-decoration']}'.contains('underline')) 'u',
        if ('${props['fo:text-decoration']}'.contains('line-through')) 's',
      ];
      for (final w in wraps) {
        out.write('<$w>');
      }
      out.write(_escText(text).replaceAll('\n', '<br/>'));
      for (final w in wraps.reversed) {
        out.write('</$w>');
      }
    }
    out.write('</p>');
  }
  out.write('</html>');
  return out.toString();
}
