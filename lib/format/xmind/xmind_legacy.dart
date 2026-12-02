// Altes XMind-Format (XMind 3 bis 8): ZIP mit `content.xml`
// (`urn:xmind:xmap:xmlns:content:2.0`), `styles.xml`, `meta.xml`,
// `attachments/`. Nur lesen: Die Blätter werden in das JSON-Modell des neuen
// Formats übersetzt (so wie XMind selbst importiert), danach liest der normale
// Reader. Gespeichert wird im neuen Format. Reines Dart.

import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../codec/sniff.dart';
import 'xmind_json.dart';
import 'xmind_package.dart';

/// Paket aus einer XMind-8-Datei (Blätter als JSON, Anhänge als Medien).
XmindPackage legacyPackage(Map<String, Uint8List> entries) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(decodeText(entries['content.xml']!));
  } on XmlException catch (e) {
    throw FormatException('content.xml der XMind-Datei ist beschädigt: ${e.message}');
  }
  if (doc.rootElement.name.local != 'xmap-content') {
    throw const FormatException(
        'content.xml ist keine XMind-Map (Wurzel „xmap-content" fehlt).');
  }
  final styles = _styles(entries['styles.xml']);
  final sheets = [
    for (final s in doc.rootElement.childElements)
      if (s.name.local == 'sheet') _sheet(s, styles),
  ];
  // Anhänge und Bilder: `attachments/x` → `resources/x`.
  final resources = <String, Uint8List>{
    for (final e in entries.entries)
      if (e.key.startsWith('attachments/') && e.key.length > 12)
        'resources/${e.key.substring(12)}': e.value,
  };
  final pkg = XmindPackage(sheets: sheets, legacy: true);
  registerResources(pkg, resources);
  final meta = entries['meta.xml'];
  if (meta != null) {
    try {
      final m = XmlDocument.parse(decodeText(meta)).rootElement;
      String? text(String a, String b) {
        final x = _child(_child(m, a), b)?.innerText.trim();
        return x == null || x.isEmpty ? null : x;
      }

      final author = text('Author', 'Name');
      if (author != null) pkg.legacyMeta['author'] = author;
    } on XmlException {
      // meta.xml ist nur Beiwerk.
    }
  }
  return pkg;
}

XmlElement? _child(XmlElement? e, String local) {
  if (e == null) return null;
  for (final c in e.childElements) {
    if (c.name.local == local) return c;
  }
  return null;
}

Iterable<XmlElement> _children(XmlElement? e, String local) =>
    e == null ? const [] : e.childElements.where((c) => c.name.local == local);

String? _attr(XmlElement e, String local) {
  for (final a in e.attributes) {
    if (a.name.local == local) return a.value;
  }
  return null;
}

/// `styles.xml`: Stil-ID → Eigenschaften (`svg:fill` …).
Map<String, Map<String, Object?>> _styles(Uint8List? bytes) {
  final out = <String, Map<String, Object?>>{};
  if (bytes == null) return out;
  try {
    final doc = XmlDocument.parse(decodeText(bytes));
    for (final s in doc.findAllElements('style', namespaceUri: '*')) {
      final id = s.getAttribute('id');
      if (id == null) continue;
      final props = <String, Object?>{};
      for (final p in s.childElements) {
        for (final a in p.attributes) {
          props[a.name.qualified] = a.value;
        }
      }
      out[id] = props;
    }
  } on XmlException {
    // Ohne Stile geht es auch.
  }
  return out;
}

Map<String, Object?>? _style(XmlElement e, Map<String, Map<String, Object?>> styles) {
  final id = _attr(e, 'style-id');
  final props = id == null ? null : styles[id];
  if (props == null || props.isEmpty) return null;
  return {'id': id, 'properties': props};
}

String _xap(String href) => href.startsWith('xap:attachments/')
    ? 'xap:resources/${href.substring(16)}'
    : href;

Map<String, Object?> _sheet(XmlElement s, Map<String, Map<String, Object?>> styles) {
  final root = _child(s, 'topic');
  return {
    'id': s.getAttribute('id') ?? newXmindId(),
    'class': 'sheet',
    'title': _child(s, 'title')?.innerText ?? '',
    'rootTopic': root == null
        ? {'id': newXmindId(), 'class': 'topic', 'title': ''}
        : (_topic(root, styles)..['class'] = 'topic'),
    'relationships': [
      for (final r in _children(_child(s, 'relationships'), 'relationship'))
        {
          'id': r.getAttribute('id') ?? newXmindId(),
          'end1Id': r.getAttribute('end1') ?? '',
          'end2Id': r.getAttribute('end2') ?? '',
          if (_child(r, 'title') case final t?) 'title': t.innerText,
          'style': ?_style(r, styles),
        },
    ],
  };
}

Map<String, Object?> _topic(XmlElement e, Map<String, Map<String, Object?>> styles) {
  final m = <String, Object?>{'id': e.getAttribute('id') ?? newXmindId()};
  final title = _child(e, 'title');
  if (title != null) m['title'] = title.innerText;
  final sc = e.getAttribute('structure-class');
  if (sc != null) m['structureClass'] = sc;
  if (e.getAttribute('branch') == 'folded') m['branch'] = 'folded';
  final href = _attr(e, 'href');
  if (href != null) m['href'] = _xap(href);
  final style = _style(e, styles);
  if (style != null) m['style'] = style;

  final labels = [for (final l in _children(_child(e, 'labels'), 'label')) l.innerText];
  if (labels.isNotEmpty) m['labels'] = labels;
  final markers = [
    for (final r in _children(_child(e, 'marker-refs'), 'marker-ref'))
      if (r.getAttribute('marker-id') case final id?) {'markerId': id},
  ];
  if (markers.isNotEmpty) m['markers'] = markers;

  final notes = _child(e, 'notes');
  if (notes != null) {
    final n = <String, Object?>{};
    final plain = _child(notes, 'plain');
    if (plain != null) n['plain'] = {'content': plain.innerText.replaceAll('\r', '')};
    final html = _child(notes, 'html');
    if (html != null) {
      final inner = html.children.map((c) => c.toXmlString()).join()
          .replaceAllMapped(RegExp(r'<(/?)xhtml:'), (x) => '<${x.group(1)}')
          .replaceAll(RegExp(r'\s(xmlns(:\w+)?|style-id)="[^"]*"'), '')
          .replaceAll(RegExp(r'\sxhtml:'), ' ');
      n['realHTML'] = {'content': inner};
    }
    if (n.isNotEmpty) m['notes'] = n;
  }

  final img = _child(e, 'img');
  final src = img == null ? null : _attr(img, 'src');
  if (img != null && src != null) {
    m['image'] = {
      'src': _xap(src),
      if (jNum(_attr(img, 'width')) case final w?) 'width': jsonNum(w),
      if (jNum(_attr(img, 'height')) case final h?) 'height': jsonNum(h),
    };
  }

  final pos = _child(e, 'position');
  if (pos != null) {
    final x = jNum(_attr(pos, 'x')), y = jNum(_attr(pos, 'y'));
    if (x != null && y != null) m['position'] = {'x': jsonNum(x), 'y': jsonNum(y)};
  }

  final children = <String, Object?>{};
  for (final group in _children(_child(e, 'children'), 'topics')) {
    final type = group.getAttribute('type') ?? 'attached';
    final list = [for (final t in _children(group, 'topic')) _topic(t, styles)];
    if (list.isNotEmpty) {
      children[type] = [...(children[type] as List? ?? const []), ...list];
    }
  }
  if (children.isNotEmpty) m['children'] = children;

  final boundaries = [
    for (final b in _children(_child(e, 'boundaries'), 'boundary'))
      {
        'id': b.getAttribute('id') ?? newXmindId(),
        'range': b.getAttribute('range') ?? 'master',
        if (_child(b, 'title') case final t?) 'title': t.innerText,
        'style': ?_style(b, styles),
      },
  ];
  if (boundaries.isNotEmpty) m['boundaries'] = boundaries;
  final summaries = [
    for (final s in _children(_child(e, 'summaries'), 'summary'))
      {
        'id': s.getAttribute('id') ?? newXmindId(),
        'range': s.getAttribute('range') ?? '',
        'topicId': s.getAttribute('topic-id') ?? '',
      },
  ];
  if (summaries.isNotEmpty) m['summaries'] = summaries;
  return m;
}
