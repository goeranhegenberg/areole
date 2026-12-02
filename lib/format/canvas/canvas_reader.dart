// JSON Canvas → MindMap. Reines Dart.
//
// - Textknoten: erste Zeile = Zweigtext, Rest = Notiz (canvas_text.dart).
//   `link`-Knoten werden Zweige mit Link, `file`-Knoten Bilder bzw. Anhänge,
//   wenn ein Auflöser die Datei liefert (`withCanvasFiles`), sonst Links.
// - Baum aus den Kanten (tree_from_graph.dart): Wurzel ohne eingehende
//   Kante bzw. die größte/zentrale, weitere Wurzeln = freie Zweige, übrige
//   Kanten = Verbindungen. Gruppen, die genau einen Teilbaum umschließen,
//   werden Umrandungen; andere bleiben roh erhalten.
// - Areole-Zusatzfelder (`"areole"`) gelten, solange der sichtbare Inhalt
//   noch dem entspricht, was Areole geschrieben hat; wurde er in Obsidian
//   geändert, gewinnt das Sichtbare.

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../areole/areole_json.dart';
import '../codec/map_format.dart' show MindMapDeepTopics;
import '../mmap/mmap_ids.dart';
import 'canvas_colors.dart';
import 'canvas_layout.dart';
import 'canvas_source.dart';
import 'canvas_text.dart';
import 'tree_from_graph.dart';

const _imageExtensions = {
  'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', //
  'gif': 'image/gif', 'webp': 'image/webp', 'bmp': 'image/bmp',
  'svg': 'image/svg+xml', 'avif': 'image/avif',
};

/// Liest eine Canvas-Datei.
MindMap readCanvas(Uint8List bytes, {String? title, CanvasFileResolver? files}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
  } on FormatException catch (e) {
    throw FormatException(
        'Die Canvas-Datei ist kein gültiges JSON (${e.message}). '
        'In Obsidian öffnen und neu speichern, dann erneut versuchen.');
  }
  if (decoded is! Map) {
    throw const FormatException(
        'Die Datei ist keine JSON-Canvas-Datei (oberste Ebene ist kein Objekt).');
  }
  return _CanvasReader(Json.from(decoded), title, files).read();
}

class _CanvasReader {
  _CanvasReader(this.doc, this.title, this.files);

  final Json doc;
  final String? title;
  final CanvasFileResolver? files;

  final media = MemoryMedia();
  final ids = <String>{};

  MindMap read() {
    final ax = _obj(doc[canvasExtraKey]);
    final marked = ax != null;
    _loadMedia(ax);

    final rawNodes = _objs(doc['nodes']);
    final rawEdges = _objs(doc['edges']);
    final topicNodes = <String, (int, Json)>{};
    final groups = <(int, Json)>[];
    final otherNodes = <(int, Json)>[];
    final nodeIds = <String>{};
    for (var i = 0; i < rawNodes.length; i++) {
      final n = rawNodes[i];
      final id = n['id'];
      if (id is! String || !nodeIds.add(id)) {
        otherNodes.add((i, n));
        continue;
      }
      switch (n['type']) {
        case 'text' || 'file' || 'link':
          topicNodes[id] = (i, n);
        case 'group':
          groups.add((i, n));
        default:
          otherNodes.add((i, n));
      }
    }

    // Kanten einteilen.
    final graphEdges = <GraphEdge>[];
    final calloutEdges = <(int, Json)>[];
    final edgeById = <String, (int, Json)>{};
    final otherEdges = <(int, Json)>[];
    final edgeIds = <String>{};
    for (var i = 0; i < rawEdges.length; i++) {
      final e = rawEdges[i];
      final id = e['id'], from = e['fromNode'], to = e['toNode'];
      if (id is! String ||
          from is! String ||
          to is! String ||
          !edgeIds.add(id) ||
          !topicNodes.containsKey(from) ||
          !topicNodes.containsKey(to)) {
        otherEdges.add((i, e));
        continue;
      }
      edgeById[id] = (i, e);
      final kind = _obj(e[canvasExtraKey])?['kind'];
      if (kind == 'callout' && from != to) {
        calloutEdges.add((i, e));
        continue;
      }
      // Pfeil nur am Anfang = umgekehrte Richtung.
      final reversed = e['fromEnd'] == 'arrow' && e['toEnd'] == 'none';
      graphEdges.add(GraphEdge(id, reversed ? to : from, reversed ? from : to,
          tree: kind != 'relationship'));
    }

    String? preferredRoot;
    for (final e in topicNodes.entries) {
      if (_obj(e.value.$2[canvasExtraKey])?['kind'] == 'root') {
        preferredRoot = e.key;
        break;
      }
    }
    final calloutIds = <String>[];
    final calloutOwner = <String, String>{};
    for (final (_, e) in calloutEdges) {
      final to = e['toNode'] as String;
      if (calloutOwner.containsKey(to) || to == preferredRoot) continue;
      calloutOwner[to] = e['fromNode'] as String;
      calloutIds.add(to);
    }

    final forest = treeFromGraph(
      [
        for (final e in topicNodes.entries)
          () {
            final r = nodeRect(e.value.$2);
            return GraphNode(e.key, x: r.x, y: r.y, width: r.width, height: r.height);
          }(),
      ],
      graphEdges,
      preferredRoot: preferredRoot,
      detachedRoots: calloutIds,
      order: marked ? ChildOrder.edges : ChildOrder.geometry,
    );

    // Zweige bauen (Wurzel zuerst, damit sie als Hauptthema gerendert wird).
    final topics = <String, Topic>{};
    Topic build(String id) => topics[id] ??= _topic(
        topicNodes[id]!.$2, topicNodes[id]!.$1,
        isRoot: id == forest.root);
    final Topic root;
    if (forest.root == null) {
      root = Topic(id: newMmapId(), text: title ?? 'Hauptthema');
    } else {
      root = build(forest.root!);
    }
    void wire(String id) {
      final t = build(id);
      for (final c in forest.childrenOf(id)) {
        final child = build(c);
        t.children.add(child);
        final edgeId = forest.treeEdgeOf[c];
        final src = _src(child);
        if (edgeId != null && src != null) {
          src
            ..edge = edgeById[edgeId]!.$2
            ..edgeIndex = edgeById[edgeId]!.$1;
        }
        wire(c);
      }
    }

    if (forest.root != null) wire(forest.root!);
    for (final id in forest.detachedRoots) {
      wire(id);
    }
    for (final id in forest.floatingRoots) {
      wire(id);
    }
    // Anmerkungen an ihre Besitzer (Reihenfolge der Kanten); was sich nicht
    // anhängen lässt (Kreis), wird freier Zweig.
    final attached = <String>{};
    for (final (i, e) in calloutEdges) {
      final to = e['toNode'] as String;
      if (calloutOwner[to] != e['fromNode'] || !forest.detachedRoots.contains(to)) {
        continue;
      }
      final owner = topics[e['fromNode']];
      final callout = topics[to];
      if (owner == null || callout == null || _within(callout, owner)) continue;
      owner.callouts.add(callout);
      attached.add(to);
      _src(callout)
        ?..edge = e
        ..edgeIndex = i;
    }
    final floatingIds = [
      ...forest.floatingRoots,
      for (final id in forest.detachedRoots)
        if (!attached.contains(id)) id,
    ]..sort((a, b) => topicNodes[a]!.$1.compareTo(topicNodes[b]!.$1));

    final map = MindMap(root: root)
      ..floatingTopics = [for (final id in floatingIds) topics[id]!];

    // Offsets aus der Lage, wo Areole den Knoten nicht selbst angeordnet hat
    // (fremde Datei oder in Obsidian verschoben).
    final rootRect = forest.root == null ? null : nodeRect(topicNodes[forest.root!]!.$2);
    void placeFrom(Topic t, CanvasRect? ref) {
      final src = _src(t);
      if (ref == null || src == null || nodeIsManaged(src.node)) return;
      final (x, y) = offsetBetween(ref, nodeRect(src.node));
      t
        ..offsetX = x
        ..offsetY = y;
    }

    for (final c in root.children) {
      placeFrom(c, rootRect);
    }
    for (final f in map.floatingTopics) {
      placeFrom(f, rootRect);
    }
    for (final t in map.allTopicsDeep) {
      final ownerRect = _src(t) == null ? null : nodeRect(_src(t)!.node);
      for (final c in t.callouts) {
        placeFrom(c, ownerRect);
      }
    }

    // Verbindungen.
    for (final id in forest.crossEdges) {
      final (i, e) = edgeById[id]!;
      final r = _relationship(e, i, topics);
      if (r != null) map.relationships.add(r);
    }

    // Gruppen → Umrandungen (sonst roh behalten).
    final withBoundary = <String>{};
    for (final (i, g) in groups) {
      final b = _boundary(g, i, map, topics, topicNodes, withBoundary);
      if (b == null) {
        otherNodes.add((i, g));
      } else {
        map.boundaries.add(b);
        withBoundary.add(b.topicId);
      }
    }
    otherNodes.sort((a, b) => a.$1.compareTo(b.$1));

    _applyMapExtras(map, ax);
    map
      ..package = media
      ..source = ForeignSource(
        canvasFormatId,
        CanvasDocSource(
          top: {
            for (final e in doc.entries)
              if (e.key != 'nodes' && e.key != 'edges' && e.key != canvasExtraKey)
                e.key: e.value,
          },
          otherNodes: otherNodes,
          otherEdges: otherEdges,
          marked: marked,
        ),
      );
    return map;
  }

  CanvasTopicSource? _src(Topic t) {
    final s = sourceOf(t.source, canvasFormatId);
    return s is CanvasTopicSource ? s : null;
  }

  // ---------------------------------------------------------------- Zweig

  Topic _topic(Json n, int index, {required bool isRoot}) {
    final nodeId = n['id'] as String;
    final ex = _obj(n[canvasExtraKey]);
    final exTopic = _obj(ex?['topic']);
    final id = ex?['id'] is String ? ex!['id'] as String : nodeId;
    final Topic t;
    if (exTopic != null) {
      t = topicFromJson({...exTopic, 'id': id, 'children': null, 'callouts': null}, ids);
    } else {
      final tid = id.isEmpty || ids.contains(id) ? newMmapId() : id;
      ids.add(tid);
      t = Topic(id: tid);
    }

    switch (n['type']) {
      case 'link':
        final url = n['url'] is String ? n['url'] as String : '';
        t
          ..text = url
          ..hyperlink = Hyperlink(url: url);
      case 'file':
        _fileContent(t, n, exTopic);
      default:
        _textContent(t, n, exTopic, isRoot: isRoot);
    }
    _color(t, n, exTopic);
    t.source = ForeignSource(
      canvasFormatId,
      CanvasTopicSource(
        node: n,
        index: index,
        contentKey: topicContentKey(t, media),
        colorKey: topicColorKey(t),
      ),
    );
    return t;
  }

  void _textContent(Topic t, Json n, Json? exTopic, {required bool isRoot}) {
    final text = n['text'] is String ? n['text'] as String : '';
    final visible = parseTopicText(text, iconPrefix: canvasIconPrefix(t));
    if (exTopic != null) {
      if (!exTopic.containsKey('text')) t.text = visible.text;
      if (!exTopic.containsKey('notes')) t.notesXhtml = visible.notesXhtml;
      if (!exTopic.containsKey('link')) t.hyperlink = visible.link;
      final img = t.image;
      if (img != null && visible.imageBytes != null && media.read(img.binId) == null) {
        media.add(visible.imageBytes!, mimeType: visible.imageMime, id: img.binId);
      }
      if (renderTopicText(t, isRoot: isRoot, media: media) == text) return;
      // In Obsidian geändert: das Sichtbare gewinnt.
      if (t.text != visible.text) t.fontRanges = [];
      t
        ..text = visible.text
        ..notesXhtml = visible.notesXhtml
        ..hyperlink = visible.link;
      final bytes = img == null ? null : media.read(img.binId);
      if (visible.imageBytes == null) {
        t.image = null;
      } else if (bytes == null || !_sameBytes(bytes, visible.imageBytes!)) {
        t.image = _newImage(visible);
      }
      return;
    }
    t
      ..text = visible.text
      ..notesXhtml = visible.notesXhtml
      ..hyperlink = visible.link;
    if (visible.imageBytes != null) t.image = _newImage(visible);
  }

  TopicImage _newImage(CanvasVisible v) {
    final id = media.add(v.imageBytes!, mimeType: v.imageMime);
    final w = v.imageWidthPx;
    return TopicImage(binId: id, width: w == null ? null : w / canvasMmToPx);
  }

  void _fileContent(Topic t, Json n, Json? exTopic) {
    final path = n['file'] is String ? n['file'] as String : '';
    final sub = n['subpath'] is String ? n['subpath'] as String : '';
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    final ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final bytes = path.isEmpty ? null : files?.call(path);
    t
      ..hyperlink = null
      ..image = exTopic?['image'] == null ? null : t.image
      ..attachments = exTopic?['attachments'] == null ? [] : t.attachments;
    final mime = _imageExtensions[ext];
    if (bytes != null && mime != null) {
      t.text = stem;
      final img = t.image;
      final id = media.add(bytes, mimeType: mime, id: img?.binId);
      t.image = TopicImage(binId: id, width: img?.width, height: img?.height);
    } else if (bytes != null && ext != 'md') {
      t.text = name;
      final a = t.attachments.isEmpty ? null : t.attachments.first;
      final id = media.add(bytes, name: name, id: a?.binId);
      t.attachments = [Attachment(name: name, binId: id)];
    } else {
      t
        ..text = ext == 'md' ? stem : name
        ..hyperlink = Hyperlink(url: '$path$sub', absolute: false);
    }
  }

  void _color(Topic t, Json n, Json? exTopic) {
    final c = canvasColorToArgb(n['color']);
    final fromExtras =
        exTopic != null && (exTopic.containsKey('fill') || exTopic.containsKey('line'));
    if (fromExtras) {
      final shown = t.lineColor ?? t.fillColor;
      if ((shown == null && c == null) ||
          (shown != null && c != null && shown & 0xffffff == c & 0xffffff)) {
        return;
      }
    }
    t
      ..lineColor = c
      ..fillColor = c == null ? null : canvasTint(c);
  }

  // ---------------------------------------------------------------- Verbindung

  Relationship? _relationship(Json e, int index, Map<String, Topic> topics) {
    final from = topics[e['fromNode']], to = topics[e['toNode']];
    if (from == null || to == null) return null;
    final ex = _obj(e[canvasExtraKey]);
    final rel = _obj(ex?['rel']);
    final r = rel == null
        ? Relationship(id: e['id'] as String, fromId: from.id, toId: to.id)
        : relationshipFromJson({...rel, 'id': e['id'], 'from': from.id, 'to': to.id});
    final label = e['label'] is String ? e['label'] as String : '';
    final color = canvasColorToArgb(e['color']);
    final start = e['fromEnd'] == 'arrow';
    final end = e['toEnd'] != 'none';
    r.label = label; // immer sichtbar, steht nie in den Zusatzfeldern
    final shown = r.color;
    if (rel == null ||
        !rel.containsKey('color') ||
        (shown == null) != (color == null) ||
        (shown != null && shown & 0xffffff != color! & 0xffffff)) {
      r.color = color;
    }
    final rStart = r.startArrow != null && r.startArrow != ArrowHead.none;
    final rEnd = r.endArrow != ArrowHead.none;
    if (rel == null || !rel.containsKey('startArrow') || rStart != start) {
      r.startArrow = start ? ArrowHead.arrow : null;
    }
    if (rel == null || !rel.containsKey('endArrow') || rEnd != end) {
      r.endArrow = end ? null : ArrowHead.none;
    }
    r.source = ForeignSource(
        canvasFormatId, CanvasItemSource(e, index, relationshipKey(r)));
    return r;
  }

  // ---------------------------------------------------------------- Umrandung

  Boundary? _boundary(Json g, int index, MindMap map, Map<String, Topic> topics,
      Map<String, (int, Json)> topicNodes, Set<String> taken) {
    final ex = _obj(g[canvasExtraKey]);
    final c = canvasColorToArgb(g['color']);
    Boundary? b;
    if (ex?['kind'] == 'boundary') {
      final bj = _obj(ex!['boundary']) ?? const {};
      final topicId = ex['topic'];
      final owner = topicId is String ? map.findById(topicId) : null;
      if (owner != null && !taken.contains(owner.id)) {
        b = boundaryFromJson({...bj, 'topic': owner.id});
        final shown = b.lineColor ?? b.fillColor;
        final fromExtras = bj.containsKey('fill') || bj.containsKey('line');
        final same = (shown == null && c == null) ||
            (shown != null && c != null && shown & 0xffffff == c & 0xffffff);
        if (!fromExtras || !same) {
          b
            ..lineColor = c
            ..fillColor = c == null ? null : canvasGroupFill(c);
        }
      }
    }
    if (b == null) {
      // Fremde Gruppe: umschließt sie genau einen Teilbaum?
      final rect = nodeRect(g);
      final inside = <Topic>{
        for (final e in topicNodes.entries)
          if (_contains(rect, nodeRect(e.value.$2)) && topics[e.key] != null)
            topics[e.key]!,
      };
      if (inside.isEmpty) return null;
      final parents = <Topic, Topic>{};
      for (final t in map.allTopicsDeep) {
        for (final ch in t.children) {
          parents[ch] = t;
        }
      }
      Topic? top;
      for (final t in inside) {
        final p = parents[t];
        if (p == null || !inside.contains(p)) {
          if (top != null) return null; // mehrere Teilbäume
          top = t;
        }
      }
      if (top == null || taken.contains(top.id)) return null;
      final subtree = {top, ...top.descendants};
      if (subtree.length != inside.length || !subtree.containsAll(inside)) return null;
      b = Boundary(
        topicId: top.id,
        lineColor: c,
        fillColor: c == null ? null : canvasGroupFill(c),
      );
    }
    b.source = ForeignSource(canvasFormatId, CanvasItemSource(g, index, boundaryKey(b)));
    return b;
  }

  bool _contains(CanvasRect outer, CanvasRect r) =>
      r.cx >= outer.x && r.cx <= outer.right && r.cy >= outer.y && r.cy <= outer.bottom;

  // ---------------------------------------------------------------- Map

  void _loadMedia(Json? ax) {
    final m = _obj(ax?['media']);
    if (m == null) return;
    for (final e in m.entries) {
      final item = _obj(e.value);
      final data = item?['data'];
      if (data is! String || !isSafeMediaId(e.key)) continue;
      try {
        media.add(base64.decode(data),
            mimeType: item!['mime'] is String ? item['mime'] as String : null,
            name: item['name'] is String ? item['name'] as String : null,
            id: e.key);
      } on FormatException {
        continue;
      }
    }
  }

  void _applyMapExtras(MindMap map, Json? ax) {
    final mj = _obj(ax?['map']);
    if (mj == null) return;
    final m = mapFromJson({...mj, 'root': null}, fallbackTitle: map.root.text);
    map
      ..metadata = m.metadata
      ..backgroundColor = m.backgroundColor
      ..designId = m.designId
      ..style = m.style
      ..markerList = m.markerList
      ..tagColors = m.tagColors
      ..taskHighlights = m.taskHighlights
      ..taskHighlightColors = m.taskHighlightColors
      ..calendar = m.calendar
      ..views = m.views;
  }
}

/// Liegt [o] im Teilbaum von [x] (Unterzweige und Anmerkungen) oder ist es [x]?
bool _within(Topic x, Topic o) {
  if (identical(x, o)) return true;
  for (final c in [...x.children, ...x.callouts]) {
    if (_within(c, o)) return true;
  }
  return false;
}

bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Json? _obj(Object? v) => v is Map ? Json.from(v) : null;

List<Json> _objs(Object? v) =>
    v is List ? [for (final e in v) if (e is Map) Json.from(e)] : const [];
