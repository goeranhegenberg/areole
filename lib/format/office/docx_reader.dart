// Word-Import (.docx) wie „Importieren → Microsoft Word" der Referenz: die
// Überschriften-Gliederung wird zum Zweigbaum (Überschrift 1 = Hauptzweig,
// 2 = Unterzweig …), der Fließtext darunter wird Notiz des Zweigs, ein Titel
// am Anfang wird Hauptthema. Erkennt Überschriften an der Gliederungsebene
// (`w:outlineLvl`, auch geerbt) und an den Formatvorlagen „heading n" /
// „Überschrift n". Den eigenen Word-Export versteht er zurück (Nummern,
// ☐/☑, „Link: …"). Reines Dart, ohne Office.

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../codec/sniff.dart' show decodeText;
import '../mmap/mmap_ids.dart';
import '../notes_xhtml.dart';

const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _noText = '(ohne Text)';
const _r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

class DocxReader {
  DocxReader._();

  /// Ist [names] (ZIP-Einträge) ein Word-Dokument?
  static bool looksLike(Set<String> names) =>
      names.contains('word/document.xml') && names.contains('[Content_Types].xml');

  static MindMap read(Uint8List bytes, {String? title, String Function()? newIds}) {
    final id = newIds ?? newMmapId;
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bytes);
    } on Object {
      throw const FormatException('Die Word-Datei ist beschädigt (kein gültiges ZIP).');
    }
    String? part(String name) {
      final f = zip.find(name);
      return f == null || !f.isFile ? null : decodeText(f.readBytes()!);
    }

    final docXml = part('word/document.xml');
    if (docXml == null) {
      throw const FormatException('Keine Word-Datei: word/document.xml fehlt.');
    }
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(docXml);
    } on XmlException catch (e) {
      throw FormatException('Word-Dokument nicht lesbar: ${e.message}');
    }
    final styles = _Styles(part('word/styles.xml'));
    final links = _relationships(part('word/_rels/document.xml.rels'));
    final coreTitle = _coreTitle(part('docProps/core.xml'));

    final root = Topic(id: id(), text: '');
    final map = MindMap(root: root);
    final stack = <(int, Topic)>[(0, root)];
    final notes = <Topic, List<String>>{};
    var rootFromTitle = false;

    void note(String line) => notes.putIfAbsent(stack.last.$2, () => []).add(line);

    final body = doc.rootElement.findElements('body', namespaceUri: _w).firstOrNull;
    if (body == null) throw const FormatException('Word-Dokument ohne Inhalt.');
    for (final el in body.childElements) {
      if (el.name.local == 'tbl' && el.namespaceUri == _w) {
        for (final row in el.findAllElements('tr', namespaceUri: _w)) {
          final cells = row
              .findElements('tc', namespaceUri: _w)
              .map((c) => c.findAllElements('p', namespaceUri: _w).map((p) => _text(p).text).join(' ').trim())
              .toList();
          if (cells.any((c) => c.isNotEmpty)) note(cells.join(' | '));
        }
        continue;
      }
      if (el.name.local != 'p' || el.namespaceUri != _w) continue;
      final para = _text(el, links: links);
      final pPr = el.getElement('pPr', namespaceUri: _w);
      final styleId = pPr?.getElement('pStyle', namespaceUri: _w)?.getAttribute('val', namespaceUri: _w);
      final direct = pPr?.getElement('outlineLvl', namespaceUri: _w)?.getAttribute('val', namespaceUri: _w);
      var level = direct == null ? styles.levelOf(styleId) : (int.tryParse(direct) ?? 9) + 1;
      if (level != null && level > 9) level = null;
      final text = para.text.trim();
      if (styles.isTitle(styleId)) {
        if (!rootFromTitle && text.isNotEmpty && stack.length == 1 && root.children.isEmpty) {
          root.text = text == _noText ? '' : text;
          rootFromTitle = true;
          continue;
        }
        level ??= 1;
      }
      if (level == null) {
        // Fließtext: Notiz des zuletzt geöffneten Zweigs. Eigene Exporte
        // haben eine Zeile „Link: …" (Formatvorlage „Markierungen").
        final isMarkers = styleId == 'Markers';
        if (isMarkers) {
          if (text.startsWith('Link: ') && stack.length > 1) {
            stack.last.$2.hyperlink = Hyperlink(url: text.substring(6).trim());
          }
          continue;
        }
        final numbered = pPr?.getElement('numPr', namespaceUri: _w) != null || styles.isList(styleId);
        note(numbered && text.isNotEmpty ? '• ${para.text}' : para.text);
        continue;
      }
      if (text.isEmpty) continue;
      final topic = Topic(id: id(), text: '');
      _applyExportMarks(topic, text);
      if (para.link != null) topic.hyperlink = Hyperlink(url: para.link!);
      while (stack.length > 1 && stack.last.$1 >= level) {
        stack.removeLast();
      }
      stack.last.$2.children.add(topic);
      stack.add((level, topic));
    }

    if (!rootFromTitle && root.text.trim().isEmpty) {
      root.text = coreTitle ?? title ?? 'Word-Dokument';
    }
    for (final e in notes.entries) {
      final lines = e.value;
      // Leere Zeilen am Rand weg, mehrere Leerzeilen zu einer.
      while (lines.isNotEmpty && lines.first.trim().isEmpty) {
        lines.removeAt(0);
      }
      while (lines.isNotEmpty && lines.last.trim().isEmpty) {
        lines.removeLast();
      }
      if (lines.isEmpty) continue;
      final text = lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n');
      e.key.notesXhtml = notesFromPlainText(text);
    }
    return map;
  }

  /// Nummern „1.2  " und Kästchen ☐/☑/◐ aus dem eigenen Export.
  static void _applyExportMarks(Topic t, String text) {
    var s = text;
    final num = RegExp(r'^\d+(?:\.\d+)*\s{2,}').firstMatch(s);
    if (num != null) s = s.substring(num.end);
    if (s.startsWith('☐ ')) {
      t.task.percentage = 0;
      s = s.substring(2);
    } else if (s.startsWith('☑ ')) {
      t.task.percentage = 100;
      s = s.substring(2);
    } else {
      final part = RegExp(r'^◐ (\d{1,3}) % ').firstMatch(s);
      if (part != null) {
        t.task.percentage = int.parse(part.group(1)!).clamp(0, 100);
        s = s.substring(part.end);
      }
    }
    t.text = s == _noText ? '' : s;
  }

  static ({String text, String? link}) _text(XmlElement p, {Map<String, String> links = const {}}) {
    final sb = StringBuffer();
    String? link;
    void walk(XmlElement e) {
      for (final c in e.childElements) {
        if (c.namespaceUri != _w) continue;
        switch (c.name.local) {
          case 't':
            sb.write(c.innerText);
          case 'tab':
            if (e.name.local == 'r') sb.write('\t');
          case 'br' || 'cr':
            sb.write('\n');
          case 'noBreakHyphen':
            sb.write('-');
          case 'sym':
            final ch = int.tryParse(c.getAttribute('char', namespaceUri: _w) ?? '', radix: 16);
            if (ch != null) sb.writeCharCode(ch >= 0xF000 ? ch - 0xF000 : ch);
          case 'del' || 'delText' || 'pPr' || 'rPr' || 'instrText' || 'fldChar':
            break;
          case 'hyperlink':
            final rid = c.getAttribute('id', namespaceUri: _r);
            if (rid != null && links[rid] != null) link ??= links[rid];
            walk(c);
          default:
            walk(c);
        }
      }
    }

    walk(p);
    return (text: sb.toString(), link: link);
  }

  static Map<String, String> _relationships(String? xml) {
    if (xml == null) return const {};
    try {
      final doc = XmlDocument.parse(xml);
      return {
        for (final r in doc.rootElement.childElements)
          if ((r.getAttribute('Type') ?? '').endsWith('/hyperlink') && r.getAttribute('Id') != null)
            r.getAttribute('Id')!: r.getAttribute('Target') ?? '',
      };
    } on XmlException {
      return const {};
    }
  }

  static String? _coreTitle(String? xml) {
    if (xml == null) return null;
    try {
      final t = XmlDocument.parse(xml)
          .rootElement
          .childElements
          .where((e) => e.name.local == 'title')
          .firstOrNull
          ?.innerText
          .trim();
      return t == null || t.isEmpty ? null : t;
    } on XmlException {
      return null;
    }
  }
}

/// Formatvorlagen: Gliederungsebene je Vorlage (auch über `basedOn` geerbt).
class _Styles {
  _Styles(String? xml) {
    if (xml == null) return;
    try {
      final doc = XmlDocument.parse(xml);
      for (final s in doc.rootElement.findElements('style', namespaceUri: _w)) {
        if (s.getAttribute('type', namespaceUri: _w) != 'paragraph') continue;
        final id = s.getAttribute('styleId', namespaceUri: _w);
        if (id == null) continue;
        final name = s.getElement('name', namespaceUri: _w)?.getAttribute('val', namespaceUri: _w) ?? '';
        final based = s.getElement('basedOn', namespaceUri: _w)?.getAttribute('val', namespaceUri: _w);
        final lvl = s
            .getElement('pPr', namespaceUri: _w)
            ?.getElement('outlineLvl', namespaceUri: _w)
            ?.getAttribute('val', namespaceUri: _w);
        _info[id] = (name.toLowerCase(), based, lvl == null ? null : int.tryParse(lvl));
        if (s.getElement('pPr', namespaceUri: _w)?.getElement('numPr', namespaceUri: _w) != null ||
            name.toLowerCase().startsWith('list bullet') ||
            name.toLowerCase().startsWith('list number')) {
          _lists.add(id);
        }
      }
    } on XmlException {
      // Ohne Formatvorlagen nur die eingebauten Namen.
    }
  }

  final _info = <String, (String name, String? basedOn, int? outline)>{};
  final _lists = <String>{};

  /// Aufzählung/Nummerierung über die Formatvorlage (z. B. „List Bullet").
  bool isList(String? styleId) => styleId != null && _lists.contains(styleId);

  static final _headingName = RegExp(r'^(?:heading|überschrift|titre|titolo|kop)\s*(\d)$');

  /// 1 = Überschrift 1 … 9, null = Fließtext.
  int? levelOf(String? styleId) {
    var id = styleId;
    for (var guard = 0; id != null && guard < 20; guard++) {
      final info = _info[id];
      final m = _headingName.firstMatch(info?.$1 ?? '') ?? _headingName.firstMatch(id.toLowerCase()) ??
          RegExp(r'^(?:heading|berschrift)(\d)$').firstMatch(id.toLowerCase());
      if (info?.$3 != null) return info!.$3! >= 9 ? null : info.$3! + 1;
      if (m != null) return int.parse(m.group(1)!);
      id = info?.$2;
    }
    return null;
  }

  bool isTitle(String? styleId) {
    if (styleId == null) return false;
    final name = _info[styleId]?.$1 ?? styleId.toLowerCase();
    return name == 'title' || name == 'titel' || styleId == 'Title' || styleId == 'Titel';
  }
}
