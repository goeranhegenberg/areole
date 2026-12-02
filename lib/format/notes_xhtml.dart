// Umwandlung zwischen Notiz-XHTML (wie die Referenz es speichert) und Text.
//
// Die Referenz legt Notizen als XHTML ab:
// `<html xmlns="http://www.w3.org/1999/xhtml"><p>Absatz</p>…</html>`.
// Die Vorschau (`PreviewPlainText`) trennt Zeilen mit einem wörtlichen
// `<br>`.

import 'package:xml/xml.dart';

import 'mmap/mmap_xml.dart';

const _blockElements = {
  'p',
  'div',
  'li',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'tr',
  'blockquote',
  'pre',
  'ul',
  'ol',
  'table',
};

/// Klartext einer XHTML-Notiz (Absätze durch Zeilenumbruch getrennt).
String notesToPlainText(String xhtml) {
  final XmlDocumentFragment fragment;
  try {
    fragment = XmlDocumentFragment.parse(xhtml);
  } on XmlException {
    // Kein XML - als Text behandeln.
    return xhtml;
  }
  final buf = StringBuffer();
  void newline() {
    final s = buf.toString();
    if (s.isNotEmpty && !s.endsWith('\n')) buf.write('\n');
  }

  void walk(XmlNode n) {
    if (n is XmlText || n is XmlCDATA) {
      buf.write(n.value!.replaceAll(RegExp(r'\s+'), ' '));
      return;
    }
    if (n is XmlElement) {
      final name = n.name.local.toLowerCase();
      if (name == 'br') {
        buf.write('\n');
        return;
      }
      final block = _blockElements.contains(name);
      if (block) newline();
      for (final c in n.children) {
        walk(c);
      }
      if (block) newline();
      return;
    }
    for (final c in n.children) {
      walk(c);
    }
  }

  for (final c in fragment.children) {
    walk(c);
  }
  return buf
      .toString()
      .split('\n')
      .map((l) => l.trim())
      .join('\n')
      .trim();
}

/// XHTML-Notiz aus Klartext (eine Zeile = ein Absatz).
String notesFromPlainText(String text) {
  String esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  final paragraphs = text
      .replaceAll('\r\n', '\n')
      .split('\n')
      .map((l) => '<p>${esc(l)}</p>')
      .join();
  return '<html xmlns="$xhtmlNs">$paragraphs</html>';
}

/// Vorschautext wie die Referenz ihn in `PreviewPlainText` schreibt.
String notesPreviewText(String xhtml) =>
    notesToPlainText(xhtml).split('\n').join('<br>');
