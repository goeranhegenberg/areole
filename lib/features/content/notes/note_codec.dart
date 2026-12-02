// Notizen: .mmap-XHTML ⇄ bearbeitbarer Text mit Formaten.
//
// Referenz 17 speichert Notizen als (Qt-)XHTML, z. B.
//   <html xmlns="http://www.w3.org/1999/xhtml"><p><font face="Calibri">
//   <span style=" font-size:11pt">Text <u>unterstrichen</u></span></font></p>
//   <ul style="…"><li style="…">Punkt</li></ul></html>
//
// Der Editor arbeitet zeilenweise: eine Zeile = ein Absatz bzw. Listenpunkt.
// Listenpunkte tragen ihr Zeichen sichtbar im Text („• " bzw. „1. "), so
// bleibt der Editor ein normales TextField. Absatz-/Listen-Attribute werden
// pro Zeile mitgeführt und unverändert zurückgeschrieben.
//
// Verlustfrei für Unbekanntes: Tabellen, verschachtelte Listen und alle
// anderen Elemente, die der Editor nicht kennt, werden zu geschützten
// Platzhaltern – je Objekt EIN Zeichen aus dem Unicode-Privatbereich im Text
// (Blöcke U+F000…, Inline-Objekte wie Bilder im Absatz U+E000…), das der
// Editor als Kästchen („▦ Tabelle", „▦ Bild") zeichnet. Beim Speichern wird
// jedes Zeichen wieder zum Original-XML; ein Platzhaltertext kann so nie als
// Text in der Datei landen. Löscht der Nutzer das Zeichen, ist das Objekt
// weg; unbekannte Zeichen des Bereichs werden nie geschrieben.

import 'package:xml/xml.dart';

import '../../../document/styled_text.dart';

const kXhtmlNs = 'http://www.w3.org/1999/xhtml';

/// Sichtbares Aufzählungszeichen im Editor.
const kBulletPrefix = '• ';
final RegExp kOrderedPrefix = RegExp(r'^(\d+)\. ');

/// Art einer Editorzeile (aus dem Text abgeleitet).
enum NoteLineKind { paragraph, bullet, ordered, block }

/// Absatz-Informationen einer Editorzeile.
class NoteLine {
  NoteLine({
    this.tag = 'p',
    Map<String, String>? attrs,
    Map<String, String>? listAttrs,
    this.joinWithPrevious = false,
  }) : attrs = attrs ?? {},
       listAttrs = listAttrs ?? {};

  /// Element des Absatzes (`p`, `div`, `h1` …; bei Listen das `li`).
  String tag;

  /// Attribute des Absatzes bzw. `li` (z. B. `style`).
  Map<String, String> attrs;

  /// Attribute des umgebenden `ul`/`ol`.
  Map<String, String> listAttrs;

  /// Fortsetzung des vorigen Absatzes nach `<br/>`.
  bool joinWithPrevious;

  NoteLine copy() => NoteLine(
    tag: tag,
    attrs: Map.of(attrs),
    listAttrs: Map.of(listAttrs),
    joinWithPrevious: joinWithPrevious,
  );

  /// Neue Zeile nach Enter: gleiche Absatzart, kein Block, kein `<br/>`.
  NoteLine next() => NoteLine(
    tag: tag == 'li' ? 'li' : (tag.startsWith('h') ? 'p' : tag),
    attrs: Map.of(attrs),
    listAttrs: Map.of(listAttrs),
  );
}

/// Bearbeitbarer Inhalt einer Notiz.
class NoteContent {
  NoteContent({
    required this.text,
    required this.spans,
    required this.lines,
    this.prelude = const [],
    Map<String, String>? rootAttrs,
    Map<String, NoteObject>? objects,
  }) : rootAttrs = rootAttrs ?? {},
       objects = objects ?? {};

  factory NoteContent.empty() =>
      NoteContent(text: '', spans: const [], lines: [NoteLine()]);

  String text;
  List<AttrSpan> spans;

  /// Genau eine Info je Zeile (`text.split('\n')`).
  List<NoteLine> lines;

  /// Unsichtbare Elemente vor dem Inhalt (`head`, `style` …), unverändert.
  final List<String> prelude;

  /// Attribute des `html`-Elements außer `xmlns`.
  final Map<String, String> rootAttrs;

  /// Geschützte Objekte: Platzhalterzeichen → Original-XML.
  final Map<String, NoteObject> objects;

  bool get isEmpty => text.trim().isEmpty;

  /// Text für Vorschauen und Suche: Objekte als ihre Beschriftung.
  String get plainText => text.replaceAllMapped(
        _objectChar,
        (m) => objects[m[0]!]?.label ?? '',
      );

  static NoteLineKind kindOf(String line, NoteLine info) {
    if (line.length == 1 && isNoteBlockChar(line.codeUnitAt(0))) {
      return NoteLineKind.block;
    }
    if (line.startsWith(kBulletPrefix)) return NoteLineKind.bullet;
    if (kOrderedPrefix.hasMatch(line)) return NoteLineKind.ordered;
    return NoteLineKind.paragraph;
  }

  /// Länge des Listenzeichens am Zeilenanfang.
  static int prefixLength(String line) {
    if (line.startsWith(kBulletPrefix)) return kBulletPrefix.length;
    final m = kOrderedPrefix.firstMatch(line);
    return m == null ? 0 : m.end;
  }
}

/// Ein geschütztes Objekt der Notiz (Element, das der Editor nicht kennt).
class NoteObject {
  const NoteObject({
    required this.xml,
    required this.label,
    required this.block,
  });

  /// Original-XML, das beim Speichern unverändert geschrieben wird.
  final String xml;

  /// Anzeige im Editor, z. B. „▦ Tabelle" oder „▦ Bild".
  final String label;

  /// Eigene Zeile (Tabelle, Liste …) statt Teil eines Absatzes (Bild …).
  final bool block;
}

const _inlineObjectBase = 0xE000;
const _blockObjectBase = 0xF000;
const _objectEnd = 0xF8FF;
final _objectChar = RegExp('[\uE000-\uF8FF]');

/// Ist [codeUnit] ein Platzhalter für ein Objekt (Privatbereich)?
bool isNoteObjectChar(int codeUnit) =>
    codeUnit >= _inlineObjectBase && codeUnit <= _objectEnd;

/// Ist [codeUnit] ein Platzhalter für einen Block (eigene Zeile)?
bool isNoteBlockChar(int codeUnit) =>
    codeUnit >= _blockObjectBase && codeUnit <= _objectEnd;

// ------------------------------------------------------------------ Lesen

const _inline = {
  'span',
  'font',
  'b',
  'strong',
  'i',
  'em',
  'u',
  's',
  'strike',
  'del',
  'a',
  'br',
};
const _paragraphs = {'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};

/// Elemente, die eine eigene Zeile brauchen (Rest = Inline-Objekt wie `img`).
const _blockLevel = {
  ..._paragraphs,
  'ul', 'ol', 'li', 'dl', 'dt', 'dd', 'table', 'thead', 'tbody', 'tfoot',
  'tr', 'td', 'th', 'caption', 'blockquote', 'pre', 'hr', 'center', 'form',
  'section', 'article', 'header', 'footer', 'nav', 'aside', 'figure',
  'address', 'fieldset', 'body', 'html',
};
const _invisible = {'head', 'style', 'script', 'title', 'meta'};

/// Liest eine .mmap-Notiz. Kein/ungültiges XML wird als Klartext
/// übernommen.
NoteContent parseNote(String? xhtml) {
  if (xhtml == null || xhtml.trim().isEmpty) return NoteContent.empty();
  final XmlDocumentFragment frag;
  try {
    frag = XmlDocumentFragment.parse(xhtml.trim());
  } on XmlException {
    return _plain(xhtml);
  }
  final html = frag.children
      .whereType<XmlElement>()
      .where((e) => e.name.local == 'html')
      .firstOrNull;
  final b = _Builder();
  final rootAttrs = <String, String>{};
  if (html == null) {
    b.blocks(frag.children);
  } else {
    for (final a in html.attributes) {
      if (a.name.qualified == 'xmlns') continue;
      rootAttrs[a.name.qualified] = a.value;
    }
    final children = <XmlNode>[];
    for (final c in html.children) {
      if (c is XmlElement && c.name.local == 'body') {
        children.addAll(c.children);
      } else if (c is XmlElement && _invisible.contains(c.name.local)) {
        b.prelude.add(c.toXmlString());
      } else {
        children.add(c);
      }
    }
    b.blocks(children);
  }
  return b.build(rootAttrs);
}

NoteContent _plain(String text) {
  final t = text.replaceAll('\r\n', '\n');
  return NoteContent(
    text: t,
    spans: const [],
    lines: [for (final _ in t.split('\n')) NoteLine()],
  );
}

class _Builder {
  final StringBuffer _text = StringBuffer();
  final List<AttrSpan> _spans = [];
  final List<NoteLine> _lines = [];
  final List<String> prelude = [];
  final Map<String, NoteObject> _objects = {};
  var _inlineCount = 0;
  var _blockCount = 0;

  /// Platzhalter für ein Zeichen aus dem Privatbereich, das im Original
  /// als Text steht.
  String _literal(String ch) {
    final code = _inlineObjectBase + _inlineCount++;
    if (code >= _blockObjectBase) return '';
    final c = String.fromCharCode(code);
    final hex = ch.codeUnitAt(0).toRadixString(16).toUpperCase();
    _objects[c] = NoteObject(xml: '&#x$hex;', label: 'U+$hex', block: false);
    return c;
  }

  /// Neues Platzhalterzeichen für [e].
  String _object(XmlElement e, {required bool block}) {
    final code = block
        ? _blockObjectBase + _blockCount++
        : _inlineObjectBase + _inlineCount++;
    // Mehr Objekte als Zeichen im Bereich: als Text unmöglich, also nur
    // den Inhalt übernehmen (kommt in echten Notizen nicht vor).
    if (code > (block ? _objectEnd : _blockObjectBase - 1)) return '';
    final c = String.fromCharCode(code);
    _objects[c] = NoteObject(
      xml: e.toXmlString(),
      label: _blockLabel(e),
      block: block,
    );
    return c;
  }

  /// Inline-Knoten außerhalb eines Absatzes (impliziter Absatz).
  final List<XmlNode> _loose = [];

  void blocks(Iterable<XmlNode> nodes) {
    for (final n in nodes) {
      if (n is XmlText || n is XmlCDATA) {
        if (n.value!.trim().isEmpty && _loose.isEmpty) continue;
        _loose.add(n);
        continue;
      }
      if (n is! XmlElement) continue;
      final name = n.name.local.toLowerCase();
      if (_invisible.contains(name)) {
        prelude.add(n.toXmlString());
        continue;
      }
      // Bekannte und unbekannte Inline-Elemente (Bild …) bilden zusammen
      // mit losem Text einen impliziten Absatz.
      if (name != 'br' && !_blockLevel.contains(name)) {
        _loose.add(n);
        continue;
      }
      _flushLoose();
      if (name == 'br') {
        _paragraph(NoteLine(), const []);
      } else if (_paragraphs.contains(name)) {
        if (_hasBlockLevel(n.children)) {
          if (_onlyParagraphs(n.children)) {
            // Absatz mit Unterabsätzen (z. B. div um p): Inhalt einzeln.
            blocks(n.children);
          } else {
            _block(n);
          }
        } else {
          _paragraph(
            NoteLine(tag: name, attrs: _attrs(n)),
            n.children.toList(),
          );
        }
      } else if (name == 'ul' || name == 'ol') {
        _list(n, ordered: name == 'ol');
      } else {
        _block(n);
      }
    }
    _flushLoose();
  }

  void _flushLoose() {
    if (_loose.isEmpty) return;
    final nodes = List.of(_loose);
    _loose.clear();
    if (nodes.every((n) => n is XmlText && n.value.trim().isEmpty)) return;
    if (_hasBlockLevel(nodes)) {
      for (final n in nodes) {
        if (n is XmlElement) _block(n);
      }
      return;
    }
    _paragraph(NoteLine(), nodes);
  }

  static Map<String, String> _attrs(XmlElement e) => {
    for (final a in e.attributes) a.name.qualified: a.value,
  };

  /// Enthalten [nodes] (auch verschachtelt) Elemente, die eine eigene Zeile
  /// brauchen? Unbekannte Inline-Elemente (Bild …) zählen nicht – sie werden
  /// Objekte im Absatz.
  bool _hasBlockLevel(Iterable<XmlNode> nodes) {
    for (final n in nodes) {
      if (n is! XmlElement) continue;
      final name = n.name.local.toLowerCase();
      if (_blockLevel.contains(name)) return true;
      if (_inline.contains(name) && _hasBlockLevel(n.children)) return true;
    }
    return false;
  }

  /// Besteht der Inhalt nur aus Absätzen (z. B. `div` um `p`)?
  bool _onlyParagraphs(Iterable<XmlNode> nodes) => nodes.every((n) {
        if (n is! XmlElement) return true;
        final name = n.name.local.toLowerCase();
        if (!_blockLevel.contains(name)) return !_hasBlockLevel([n]);
        return _paragraphs.contains(name) && !_hasBlockLevel(n.children);
      });

  void _list(XmlElement list, {required bool ordered}) {
    final items = list.children.whereType<XmlElement>().toList();
    final simple =
        items.every((li) => li.name.local == 'li') &&
        items.every(
          (li) =>
              !_hasBlockLevel(li.children) &&
              !li.descendants.any(
                (d) => d is XmlElement && d.name.local == 'br',
              ),
        );
    if (!simple || items.isEmpty) {
      _block(list);
      return;
    }
    var n = 1;
    for (final li in items) {
      final prefix = ordered ? '${n++}. ' : kBulletPrefix;
      _paragraph(
        NoteLine(tag: 'li', attrs: _attrs(li), listAttrs: _attrs(list)),
        li.children.toList(),
        prefix: prefix,
      );
    }
  }

  void _block(XmlElement e) {
    _startLine(NoteLine());
    _text.write(_object(e, block: true));
  }

  static String _blockLabel(XmlElement e) {
    final name = e.name.local.toLowerCase();
    final what = switch (name) {
      'table' => 'Tabelle',
      'img' => 'Bild',
      'hr' => 'Trennlinie',
      'ul' || 'ol' => 'Liste',
      'blockquote' => 'Zitat',
      'pre' => 'Vorformatiert',
      _ => 'Element <$name>',
    };
    var inner = e.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (inner.length > 48) inner = '${inner.substring(0, 48)}…';
    return inner.isEmpty ? '▦ $what' : '▦ $what: $inner';
  }

  void _startLine(NoteLine info) {
    if (_lines.isNotEmpty) _text.write('\n');
    _lines.add(info);
  }

  /// Ein Absatz; `<br/>` darin erzeugt Folgezeilen mit [joinWithPrevious].
  void _paragraph(NoteLine info, List<XmlNode> nodes, {String prefix = ''}) {
    _startLine(info);
    _text.write(prefix);
    var lineStart = _text.length;
    var lastSpace = true;
    // `<br/>` beginnt erst mit dem nächsten Text eine neue Zeile – ein
    // `<br/>` am Absatzende (Referenz: `<p><br/></p>`) zählt nicht.
    var pendingBreak = false;
    void breakLine() {
      _startLine(info.copy()..joinWithPrevious = true);
      lineStart = _text.length;
      lastSpace = true;
      pendingBreak = false;
    }

    void write(String s, TextAttrs a) {
      if (s.isEmpty) return;
      if (pendingBreak) breakLine();
      final start = _text.length;
      _text.write(s);
      if (!a.isEmpty) _spans.add(AttrSpan(start, _text.length, a));
      lastSpace = s.endsWith(' ');
    }

    void trimLineEnd() {
      // Leerzeichen am Zeilenende entfernen (HTML zeigt sie nicht).
      final s = _text.toString();
      var end = s.length;
      while (end > lineStart && s[end - 1] == ' ') {
        end--;
      }
      if (end < s.length) {
        _text
          ..clear()
          ..write(s.substring(0, end));
        for (var k = 0; k < _spans.length; k++) {
          final sp = _spans[k];
          if (sp.end > end) _spans[k] = AttrSpan(sp.start, end, sp.attrs);
        }
        _spans.removeWhere((sp) => sp.end <= sp.start);
      }
    }

    void walk(XmlNode n, TextAttrs a) {
      if (n is XmlText || n is XmlCDATA) {
        var s = n.value!.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
        if (lastSpace && s.startsWith(' ')) s = s.substring(1);
        // Zeichen aus dem Privatbereich im Original (Symbolschriften) sind
        // selbst Platzhalter-Kandidaten: als Objekt mit ihrem Zeichen
        // schützen, damit sie beim Speichern bleiben.
        write(s.replaceAllMapped(_objectChar, (m) => _literal(m[0]!)), a);
        return;
      }
      if (n is! XmlElement) return;
      final name = n.name.local.toLowerCase();
      if (!_inline.contains(name)) {
        // Bild & Co. im Absatz: geschütztes Objekt an seiner Stelle.
        write(_object(n, block: false), a);
        return;
      }
      if (name == 'br') {
        trimLineEnd();
        if (pendingBreak) breakLine();
        pendingBreak = true;
        lastSpace = true;
        return;
      }
      var b = a;
      switch (name) {
        case 'b' || 'strong':
          b = b.copyWith(bold: true);
        case 'i' || 'em':
          b = b.copyWith(italic: true);
        case 'u':
          b = b.copyWith(underline: true);
        case 's' || 'strike' || 'del':
          b = b.copyWith(strike: true);
        case 'a':
          final href = n.getAttribute('href');
          if (href != null) b = b.copyWith(link: href);
        case 'font':
          final face = n.getAttribute('face');
          if (face != null && face.isNotEmpty) {
            b = b.copyWith(family: face.split(',').first.trim());
          }
          final color = parseCssColor(n.getAttribute('color'));
          if (color != null) b = b.copyWith(color: color);
          final size = int.tryParse(n.getAttribute('size') ?? '');
          if (size != null && size >= 1 && size <= 7) {
            b = b.copyWith(
              sizePt: const <double>[8, 10, 12, 14, 18, 24, 36][size - 1],
            );
          }
      }
      final style = n.getAttribute('style');
      if (style != null) b = b.merge(parseCss(style));
      for (final c in n.children) {
        walk(c, b);
      }
    }

    for (final n in nodes) {
      walk(n, TextAttrs.empty);
    }
    trimLineEnd();
  }

  NoteContent build(Map<String, String> rootAttrs) {
    if (_lines.isEmpty) _lines.add(NoteLine());
    final text = _text.toString();
    return NoteContent(
      text: text,
      spans: StyledText.normalize(_spans, text.length),
      lines: _lines,
      prelude: prelude,
      rootAttrs: rootAttrs,
      objects: _objects,
    );
  }
}

/// Zeichenformat aus CSS (`font-size`, `color`, `font-family`,
/// `font-weight`, `font-style`, `text-decoration`).
TextAttrs parseCss(String css) {
  var a = TextAttrs.empty;
  for (final decl in css.split(';')) {
    final i = decl.indexOf(':');
    if (i < 0) continue;
    final key = decl.substring(0, i).trim().toLowerCase();
    final value = decl.substring(i + 1).trim();
    final v = value.toLowerCase();
    switch (key) {
      case 'font-size':
        final m = RegExp(r'^([\d.]+)\s*(pt|px)?$').firstMatch(v);
        if (m != null) {
          final n = double.parse(m.group(1)!);
          a = a.copyWith(sizePt: m.group(2) == 'px' ? n * 0.75 : n);
        }
      case 'color':
        final c = parseCssColor(value);
        if (c != null) a = a.copyWith(color: c);
      case 'font-family':
        final f = value.split(',').first.trim().replaceAll(RegExp('[\'"]'), '');
        if (f.isNotEmpty) a = a.copyWith(family: f);
      case 'font-weight':
        final n = int.tryParse(v);
        a = a.copyWith(bold: v == 'bold' || v == 'bolder' || (n ?? 0) >= 600);
      case 'font-style':
        a = a.copyWith(italic: v == 'italic' || v == 'oblique');
      case 'text-decoration':
      case 'text-decoration-line':
        if (v.contains('underline')) a = a.copyWith(underline: true);
        if (v.contains('line-through')) a = a.copyWith(strike: true);
    }
  }
  return a;
}

/// `#rgb`, `#rrggbb`, `rgb(r,g,b)` → ARGB.
int? parseCssColor(String? s) {
  if (s == null) return null;
  final v = s.trim().toLowerCase();
  final hex = RegExp(r'^#([0-9a-f]{3}|[0-9a-f]{6})$').firstMatch(v);
  if (hex != null) {
    var h = hex.group(1)!;
    if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
    return 0xFF000000 | int.parse(h, radix: 16);
  }
  final rgb = RegExp(r'^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)').firstMatch(v);
  if (rgb != null) {
    int c(int i) => int.parse(rgb.group(i)!).clamp(0, 255);
    return 0xFF000000 | (c(1) << 16) | (c(2) << 8) | c(3);
  }
  const named = {
    'black': 0xFF000000,
    'white': 0xFFFFFFFF,
    'red': 0xFFFF0000,
    'green': 0xFF008000,
    'blue': 0xFF0000FF,
    'gray': 0xFF808080,
    'grey': 0xFF808080,
    'orange': 0xFFFFA500,
  };
  return named[v];
}

// ------------------------------------------------------------------ Schreiben

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _escAttr(String s) => _esc(s).replaceAll('"', '&quot;');

String _attrString(Map<String, String> attrs) =>
    attrs.entries.map((e) => ' ${e.key}="${_escAttr(e.value)}"').join();

String _hex(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

String _fmtPt(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// Text mit Objekt-Platzhaltern: Text escaped, Platzhalter → Original-XML
/// (unbekannte Platzhalter fallen weg – nie als Text schreiben).
String _escWithObjects(String s, Map<String, NoteObject> objects) {
  if (!_objectChar.hasMatch(s)) return _esc(s);
  final buf = StringBuffer();
  var pos = 0;
  for (final m in _objectChar.allMatches(s)) {
    buf
      ..write(_esc(s.substring(pos, m.start)))
      ..write(objects[m[0]!]?.xml ?? '');
    pos = m.end;
  }
  buf.write(_esc(s.substring(pos)));
  return buf.toString();
}

/// Formatierter Text eines Bereichs als XHTML-Inline-Markup; Platzhalter
/// aus [objects] werden zu ihrem Original-XML.
String encodeRuns(
  String text,
  List<AttrSpan> spans, {
  Map<String, NoteObject> objects = const {},
}) {
  final buf = StringBuffer();
  var pos = 0;
  void plain(int end) {
    if (end > pos) buf.write(_escWithObjects(text.substring(pos, end), objects));
    pos = end;
  }

  for (final s in spans) {
    if (s.end <= pos) continue;
    plain(s.start);
    final a = s.attrs;
    final css = [
      if (a.sizePt != null) 'font-size:${_fmtPt(a.sizePt!)}pt',
      if (a.color != null) 'color:${_hex(a.color!)}',
      if (a.family != null) 'font-family:${a.family}',
      if (a.strike == true) 'text-decoration:line-through',
    ];
    final open = StringBuffer(), close = <String>[];
    if (css.isNotEmpty) {
      open.write('<span style="${_escAttr(css.join('; '))}">');
      close.add('</span>');
    }
    if (a.link != null) {
      open.write('<a href="${_escAttr(a.link!)}">');
      close.add('</a>');
    }
    if (a.bold == true) {
      open.write('<b>');
      close.add('</b>');
    }
    if (a.italic == true) {
      open.write('<i>');
      close.add('</i>');
    }
    if (a.underline == true) {
      open.write('<u>');
      close.add('</u>');
    }
    buf
      ..write(open)
      ..write(_escWithObjects(text.substring(s.start, s.end), objects))
      ..write(close.reversed.join());
    pos = s.end;
  }
  plain(text.length);
  return buf.toString();
}

/// Schreibt die Notiz als .mmap-XHTML; null bei leerer Notiz.
String? encodeNote(NoteContent c) {
  if (c.isEmpty) return null;
  final text = c.text;
  final rawLines = text.split('\n');
  final starts = <int>[];
  var off = 0;
  for (final l in rawLines) {
    starts.add(off);
    off += l.length + 1;
  }
  NoteLine info(int i) => i < c.lines.length ? c.lines[i] : NoteLine();
  String runs(int i, int skip) {
    final a = starts[i] + skip, b = starts[i] + rawLines[i].length;
    return encodeRuns(text.substring(a, b), StyledText.slice(c.spans, a, b),
        objects: c.objects);
  }

  final buf = StringBuffer(
    '<html xmlns="$kXhtmlNs"${_attrString(c.rootAttrs)}>',
  );
  c.prelude.forEach(buf.write);
  var i = 0;
  // Leere Zeilen am Ende schreibt die Referenz nicht.
  var last = rawLines.length - 1;
  while (last > 0 && rawLines[last].trim().isEmpty) {
    last--;
  }
  while (i <= last) {
    final line = rawLines[i];
    final li = info(i);
    final kind = NoteContent.kindOf(line, li);
    switch (kind) {
      case NoteLineKind.block:
        buf.write(c.objects[line]?.xml ?? '');
        i++;
      case NoteLineKind.bullet:
      case NoteLineKind.ordered:
        final tag = kind == NoteLineKind.bullet ? 'ul' : 'ol';
        buf.write('<$tag${_attrString(li.listAttrs)}>');
        while (i <= last && NoteContent.kindOf(rawLines[i], info(i)) == kind) {
          final item = info(i);
          final attrs = item.tag == 'li'
              ? item.attrs
              : const <String, String>{};
          buf.write(
            '<li${_attrString(attrs)}>'
            '${runs(i, NoteContent.prefixLength(rawLines[i]))}</li>',
          );
          i++;
        }
        buf.write('</$tag>');
      case NoteLineKind.paragraph:
        final tag = li.tag == 'li' ? 'p' : li.tag;
        final attrs = li.tag == 'li' ? const <String, String>{} : li.attrs;
        final parts = [runs(i, 0)];
        i++;
        while (i <= last &&
            info(i).joinWithPrevious &&
            NoteContent.kindOf(rawLines[i], info(i)) ==
                NoteLineKind.paragraph) {
          parts.add(runs(i, 0));
          i++;
        }
        final body = parts.join('<br/>');
        buf.write(
          '<$tag${_attrString(attrs)}>${body.isEmpty ? '<br/>' : body}</$tag>',
        );
    }
  }
  buf.write('</html>');
  return buf.toString();
}

/// Klartext der Notiz für Vorschauen (mit Listenzeichen, ohne leere Zeilen
/// am Ende).
String notePreviewText(String? xhtml) => parseNote(xhtml).plainText.trim();
