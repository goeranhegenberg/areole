// SimpleMind lesen (.smmx = ZIP mit `document/mindmap.xml` und `images/`;
// reines XML wird ebenfalls angenommen). Reines Dart.
//
// Abbildung (Begründung in docs/formats/simplemind.md):
// - flache Themenliste mit `parent` → Baum; Wurzel = `main-centraltheme`,
//   weitere Themen mit `parent="-1"` → freie Zweige.
// - Positionen: In der freien Anordnung werden die Hauptzweige zu Offsets
//   relativ zur Wurzel (ohne Pin – sie geben die Seite vor, Areoles Layout
//   ordnet den Rest) und innerhalb jeder Seite nach ihrer Höhe sortiert, so
//   wie SimpleMind sie zeigt. Freie Zweige und Labels behalten ihren Offset.
//   Alle übrigen Positionen bleiben in der Quelle (der Writer übernimmt sie).
// - Labels (`<children><text>`) → Anmerkungen, `<hull>` → Umrandung,
//   Querverweise → Verbindungen, Gruppenränder bleiben in der Map-Quelle.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../codec/sniff.dart';
import '../mmap/mmap_ids.dart';
import 'smmx_model.dart';
import 'smmx_text.dart';
import 'smmx_util.dart';

class SmmxReader {
  SmmxReader._();

  /// Liest .smmx-Bytes (oder reines `mindmap.xml`).
  static MindMap read(Uint8List bytes, {String? title}) {
    final entries = <String, Uint8List>{};
    String xmlText;
    if (SniffInfo.of(bytes).isZip) {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes);
      } on Object catch (e) {
        throw FormatException(
          'Die SimpleMind-Datei ist beschädigt ($e). In SimpleMind öffnen und neu speichern.',
        );
      }
      for (final f in archive.files) {
        if (f.isFile) entries[f.name] = f.readBytes() ?? Uint8List(0);
      }
      final doc = entries['document/mindmap.xml'];
      if (doc == null) {
        throw const FormatException(
          'Keine SimpleMind-Map: document/mindmap.xml fehlt im Archiv.',
        );
      }
      xmlText = decodeText(doc);
    } else {
      xmlText = decodeText(bytes);
    }
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(xmlText);
    } on XmlException catch (e) {
      throw FormatException(
        'Die SimpleMind-Map ist kein gültiges XML (${e.message}). In SimpleMind öffnen und neu speichern.',
      );
    }
    if (doc.rootElement.name.local != 'simplemind-mindmaps') {
      throw FormatException(
        'Keine SimpleMind-Map: Wurzel ist <${doc.rootElement.name.local}>.',
      );
    }
    final mm = doc.rootElement.getElement('mindmap');
    if (mm == null) {
      throw const FormatException(
        'Die SimpleMind-Datei enthält keine Map (<mindmap> fehlt).',
      );
    }
    return _Reader(doc, mm, entries, title).build();
  }
}

class _Reader {
  _Reader(this.doc, this.mm, this.entries, this.title);

  final XmlDocument doc;
  final XmlElement mm;
  final Map<String, Uint8List> entries;
  final String? title;

  final media = SmmxMedia();
  final idByFileId = <String, String>{};
  final usedIds = <String>{};
  final topicById = <String, Topic>{};
  final boundaries = <Boundary>[];

  MindMap build() {
    final meta = mm.getElement('meta');
    final elements =
        mm.getElement('topics')?.findElements('topic').toList() ?? [];
    final byFileId = <String, XmlElement>{};
    final kids = <String, List<XmlElement>>{};
    for (final e in elements) {
      final id = e.getAttribute('id');
      if (id == null || byFileId.containsKey(id)) continue;
      byFileId[id] = e;
      (kids[e.getAttribute('parent') ?? '-1'] ??= []).add(e);
    }
    // Topics ohne gültiges Elternthema hängen wie in SimpleMind frei.
    final roots = <XmlElement>[
      for (final e in elements)
        if (byFileId[e.getAttribute('id')] == e &&
            !byFileId.containsKey(e.getAttribute('parent') ?? '-1'))
          e,
    ];
    for (final e in elements) {
      final p = e.getAttribute('parent') ?? '-1';
      if (!byFileId.containsKey(p)) kids[p]?.remove(e);
    }
    // IDs vorab vergeben (Querverweise, Gruppen).
    for (final e in byFileId.values) {
      final guid = e.getAttribute('guid');
      var id = guid != null && guid.isNotEmpty && !usedIds.contains(guid)
          ? guid
          : newMmapId();
      while (usedIds.contains(id)) {
        id = newMmapId();
      }
      usedIds.add(id);
      idByFileId[e.getAttribute('id')!] = id;
    }
    for (final name in entries.keys) {
      if (!name.startsWith('images/')) continue;
      final base = name.substring(7);
      final dot = base.lastIndexOf('.');
      final id = dot > 0 ? base.substring(0, dot) : base;
      if (isSafeMediaId(id)) media.add(entries[name]!, id: id);
    }

    final mainId = meta?.getElement('main-centraltheme')?.getAttribute('id');
    XmlElement? rootEl = mainId == null ? null : byFileId[mainId];
    if (rootEl == null || !roots.contains(rootEl)) {
      rootEl = roots.isEmpty ? null : roots.first;
    }
    final Topic root;
    final freeRoot = rootEl == null || smmxIsFree(rootEl);
    final rx = parseNum(rootEl?.getAttribute('x')) ?? 0;
    final ry = parseNum(rootEl?.getAttribute('y')) ?? 0;
    if (rootEl == null) {
      root = Topic(id: newMmapId(), text: title ?? 'SimpleMind');
    } else {
      root = _topic(
        rootEl,
        kids,
        null,
        level: 0,
        rootX: rx,
        rootY: ry,
        free: freeRoot,
      );
    }
    final floating = <Topic>[
      for (final e in roots)
        if (e != rootEl)
          _topic(e, kids, null, level: -1, rootX: rx, rootY: ry, free: true),
    ];
    if (freeRoot) _sortMainBranches(root);

    final map =
        MindMap(
            root: root,
            source: ForeignSource(smmxFormatId, SmmxMapSource(doc, idByFileId)),
          )
          ..floatingTopics = floating
          ..boundaries = boundaries
          ..package = media;
    map.relationships = [
      for (final r
          in mm.getElement('relations')?.findElements('relation') ??
              const <XmlElement>[])
        ?_relation(r),
    ];
    final t = meta?.getElement('title');
    final titleText = t?.getAttribute('text');
    if (titleText != null && smTrue(t?.getAttribute('customized'))) {
      map.metadata.title = smmxUnescape(titleText);
    }
    return map;
  }

  Topic _topic(
    XmlElement e,
    Map<String, List<XmlElement>> kids,
    String? parentId, {
    required int level,
    required double rootX,
    required double rootY,
    required bool free,
  }) {
    final fileId = e.getAttribute('id')!;
    final id = idByFileId[fileId]!;
    final t = smmxTopicFields(e, id, root: level == 0, media: media);
    double? ox, oy;
    var pinned = false;
    final marker = e.getAttribute(smmxAutoAttribute);
    final mark = smmxMarkerOffset(marker);
    // Hauptzweige (frei angeordnete Wurzel) und freie Zweige bekommen Offsets.
    if (mark != null) {
      ox = mark.x;
      oy = mark.y;
      pinned = mark.pinned;
    } else if (marker == null && ((level == 1 && free) || level == -1)) {
      final x = parseNum(e.getAttribute('x')),
          y = parseNum(e.getAttribute('y'));
      if (x != null && y != null) {
        ox = roundTo((x - rootX) / smmxPxPerMm);
        oy = roundTo((y - rootY) / smmxPxPerMm);
      }
    }
    t
      ..offsetX = ox
      ..offsetY = oy
      ..offsetPinned = pinned;
    t.source = ForeignSource(
      smmxFormatId,
      SmmxTopicSource(
        e,
        parentId: parentId,
        offsetX: ox,
        offsetY: oy,
        pinned: pinned,
      ),
    );
    topicById[fileId] = t;

    final hull = e.getElement('hull');
    if (hull != null && smTrue(hull.getAttribute('visible'))) {
      boundaries.add(
        Boundary(
          topicId: id,
          fillColor: readRgb(hull.getElement('fillcolor')),
          source: ForeignSource(smmxFormatId, hull),
        ),
      );
    }
    for (final text
        in e.getElement('children')?.findElements('text') ??
            const <XmlElement>[]) {
      t.callouts.add(_label(text, '$id-label${t.callouts.length}'));
    }
    final seen = <XmlElement>{};
    for (final c in kids[fileId] ?? const <XmlElement>[]) {
      if (!seen.add(c) || topicById.containsKey(c.getAttribute('id'))) continue;
      t.children.add(
        _topic(
          c,
          kids,
          id,
          level: level < 0 ? 2 : level + 1,
          rootX: rootX,
          rootY: rootY,
          free: free,
        ),
      );
    }
    return t;
  }

  /// Label → Anmerkung. Labels ohne `guid` (so legt SimpleMind sie an)
  /// bekommen eine feste ID aus Thema und Platz, damit Areole sie nach dem
  /// Speichern wiederfindet.
  Topic _label(XmlElement text, String fallbackId) {
    final guid = text.getAttribute('guid');
    var id = guid != null && guid.isNotEmpty && !usedIds.contains(guid)
        ? guid
        : fallbackId;
    while (usedIds.contains(id)) {
      id = newMmapId();
    }
    usedIds.add(id);
    final note = text.getElement('note');
    final t = Topic(id: id);
    if (note != null) {
      final content = smmxNoteContent(note.innerText);
      final st = note.getAttribute('textfmt') == 'rtf1'
          ? smmxParseMarkup(content)
          : SmmxText(content, const []);
      t
        ..text = st.text
        ..fontRanges = st.ranges;
    }
    double? ox, oy;
    final marker = text.getAttribute(smmxAutoAttribute);
    final mark = smmxMarkerOffset(marker);
    if (mark != null) {
      ox = mark.x;
      oy = mark.y;
    } else if (marker == null) {
      final x = parseNum(text.getAttribute('x')),
          y = parseNum(text.getAttribute('y'));
      if (x != null && y != null) {
        ox = roundTo(x / smmxPxPerMm);
        oy = roundTo(y / smmxPxPerMm);
      }
    }
    t
      ..offsetX = ox
      ..offsetY = oy;
    t.source = ForeignSource(
      smmxFormatId,
      SmmxLabelSource(text, offsetX: ox, offsetY: oy),
    );
    return t;
  }

  /// Wie SimpleMind sie zeigt: rechts von oben nach unten, links von unten
  /// nach oben – nur innerhalb der Plätze jeder Seite (die Verteilung der
  /// Seiten in der Liste bleibt).
  void _sortMainBranches(Topic root) {
    final kids = root.children;
    for (final right in [true, false]) {
      final slots = <int>[
        for (var i = 0; i < kids.length; i++)
          if (_sortable(kids[i]) && (kids[i].offsetX! >= 0) == right) i,
      ];
      final items = [for (final i in slots) kids[i]];
      final order = List.of(items);
      // stabil sortieren
      final indexed = [for (var i = 0; i < order.length; i++) (i, order[i])];
      indexed.sort((a, b) {
        final c = right
            ? a.$2.offsetY!.compareTo(b.$2.offsetY!)
            : b.$2.offsetY!.compareTo(a.$2.offsetY!);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
      for (var j = 0; j < slots.length; j++) {
        kids[slots[j]] = indexed[j].$2;
      }
    }
  }

  /// Nur Positionen aus SimpleMind (ohne Areole-Merker) bestimmen die Folge.
  static bool _sortable(Topic t) {
    final s = sourceOf(t.source, smmxFormatId);
    return t.offsetX != null && s is SmmxTopicSource && s.marker == null;
  }

  Relationship? _relation(XmlElement r) {
    final from = idByFileId[r.getAttribute('source')];
    final to = idByFileId[r.getAttribute('target')];
    if (from == null || to == null) return null;
    final guid = r.getAttribute('guid');
    var id = guid != null && guid.isNotEmpty && !usedIds.contains(guid)
        ? guid
        : newMmapId();
    usedIds.add(id);
    final f = smmxRelationFields(r);
    return Relationship(
      id: id,
      fromId: from,
      toId: to,
      label: f.label,
      color: f.color,
      lineShape: f.lineShape,
      startArrow: f.startArrow,
      endArrow: f.endArrow,
      lineWidth: f.lineWidth,
      source: ForeignSource(smmxFormatId, r),
    );
  }
}

// ---------------------------------------------------------------- Verbindungen

const smmxPathStyles = {
  RelationshipLineShape.bezier: 'bezier',
  RelationshipLineShape.straight: 'straight',
  RelationshipLineShape.rightAngle: 'ortho',
};

const smmxArrows = {
  ArrowHead.none: 'none',
  ArrowHead.arrow: 'filledArrow',
  ArrowHead.openArrow: 'openArrow',
  ArrowHead.diamond: 'filledDiamond',
  ArrowHead.oval: 'filledCircle',
};

K? _keyOf<K>(Map<K, String> m, String? v) {
  if (v == null) return null;
  for (final e in m.entries) {
    if (e.value == v) return e.key;
  }
  return null;
}

/// Werte eines Querverweises, die Areole kennt.
Relationship smmxRelationFields(XmlElement r) {
  final style = r.getElement('style');
  final label = r.getElement('children')?.findElements('text').firstOrNull;
  return Relationship(
    id: '',
    fromId: '',
    toId: '',
    label: label == null ? '' : smmxLabelText(label),
    color: readRgb(style?.getElement('color')),
    lineShape: _keyOf(smmxPathStyles, style?.getAttribute('path-style')),
    startArrow: _keyOf(smmxArrows, style?.getAttribute('source-arrow')),
    endArrow: _keyOf(smmxArrows, style?.getAttribute('target-arrow')),
    lineWidth: parseNum(style?.getAttribute('line-width')),
  );
}

/// Kurztext zum Prüfen (Tests).
String smmxDebugXml(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  return utf8.decode(
    archive.find('document/mindmap.xml')!.readBytes()!,
    allowMalformed: true,
  );
}
