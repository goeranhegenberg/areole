// MindMap → JSON Canvas. Reines Dart.
//
// - Jeder Zweig wird ein Knoten (Textknoten mit Markdown, siehe
//   canvas_text.dart; unveränderte `file`-/`link`-Knoten bleiben, was sie
//   waren), Eltern → Kind eine Kante ohne Pfeil, Anmerkungen eine Kante
//   `areole.kind = callout`, Verbindungen Kanten mit Beschriftung und
//   Pfeilen, Umrandungen Gruppen um den Teilbaum.
// - Lage: Areole-Anordnung (canvas_layout.dart). Knoten, die jemand in
//   Obsidian verschoben hat (oder die aus einer fremden Datei stammen),
//   bleiben stehen; neue Zweige folgen der Anordnung relativ zum nächsten
//   stehenden Vorfahren.
// - Was Obsidian nicht zeigt, steht in `"areole"`-Feldern (Spezifikation
//   erlaubt zusätzliche Schlüssel; Obsidian 1.15 behält sie beim Speichern).
//   Fremde Dateien bekommen nur Zusatzfelder, wo es etwas zu erhalten gibt.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../areole/areole_json.dart';
import '../codec/map_format.dart' show MindMapDeepTopics;
import 'canvas_colors.dart';
import 'canvas_layout.dart';
import 'canvas_reader.dart';
import 'canvas_source.dart';
import 'canvas_text.dart';

/// Schreibt [map] als Canvas-Datei (UTF-8, mit Tabs eingerückt wie Obsidian).
Uint8List writeCanvas(MindMap map) {
  final doc = sourceOf(map.source, canvasFormatId);
  final source = doc is CanvasDocSource ? doc : null;
  var w = _CanvasWriter(map, source, marked: true);
  if (source != null && !source.marked && !w.needsExtras) {
    // Fremde Datei: ohne Datei-Marker schreiben, wenn das Lesen den Baum
    // auch so wieder ergibt (dann bleibt die Datei, wie sie war).
    final plain = _CanvasWriter(map, source, marked: false);
    final bytes = _encode(plain.build());
    if (_sameStructure(map, readCanvas(bytes))) return bytes;
  }
  w = _CanvasWriter(map, source, marked: true);
  return _encode(w.build());
}

/// Wie Obsidian: je Knoten bzw. Kante eine Zeile, mit Tabs eingerückt.
Uint8List _encode(Json doc) {
  final b = StringBuffer('{\n');
  final entries = doc.entries.toList();
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    b.write('\t${jsonEncode(e.key)}:');
    final v = e.value;
    if (v is List) {
      b.write('[');
      for (var j = 0; j < v.length; j++) {
        b
          ..write(j == 0 ? '\n' : ',\n')
          ..write('\t\t${jsonEncode(v[j])}');
      }
      b.write(v.isEmpty ? ']' : '\n\t]');
    } else {
      b.write(jsonEncode(v));
    }
    b.write(i == entries.length - 1 ? '\n' : ',\n');
  }
  b.write('}');
  return Uint8List.fromList(utf8.encode(b.toString()));
}

/// Gleicher Baum, gleiche Anmerkungen, freie Zweige, Verbindungen und
/// Umrandungen (über IDs)?
bool _sameStructure(MindMap a, MindMap b) {
  String tree(Topic t) => '${t.id}<${t.callouts.map(tree).join(',')}>'
      '(${t.children.map(tree).join(',')})';
  String sig(MindMap m) => [
        tree(m.root),
        m.floatingTopics.map(tree).join(';'),
        (m.relationships.map((r) => '${r.fromId}>${r.toId}').toList()..sort()).join(';'),
        (m.boundaries.map((x) => x.topicId).toList()..sort()).join(';'),
      ].join('|');
  return sig(a) == sig(b);
}

enum _Role { root, main, child, floating, callout }

class _Info {
  _Info(this.topic, this.role, this.up);
  final Topic topic;
  final _Role role;

  /// Elternzweig, bzw. Hauptthema (freie Zweige) bzw. Besitzer (Anmerkung).
  final Topic? up;
  CanvasTopicSource? src;
  late String nodeId;
  late bool keepContent;
  late bool placed;
  CanvasRect? _rect;
  CanvasRect get rect => _rect!;
  set rect(CanvasRect r) => _rect = r;
  bool get hasRect => _rect != null;
  late Json node;
}

class _CanvasWriter {
  _CanvasWriter(this.map, this.doc, {required this.marked});

  final MindMap map;
  final CanvasDocSource? doc;
  final bool marked;

  late final MapMedia? media = map.media;
  final infos = <_Info>[];
  final byTopic = Map<Topic, _Info>.identity();
  final used = <String>{};
  var _layoutSides = <Topic, (String, String)>{};

  /// Braucht die Map Zusatzdaten auf Datei-Ebene (Design, Dokument-
  /// eigenschaften, Anhänge …)?
  bool get needsExtras => _mapExtras().isNotEmpty || _attachmentMedia().isNotEmpty;

  Json build() {
    _collect();
    for (final (_, n) in [...?doc?.otherNodes, ...?doc?.otherEdges]) {
      if (n['id'] is String) used.add(n['id'] as String);
    }
    for (final i in infos) {
      i.nodeId = _uniqueId(i.topic.id.isEmpty ? 'n' : i.topic.id);
    }
    for (final i in infos) {
      i.keepContent = i.src != null &&
          i.src!.contentKey == topicContentKey(i.topic, media);
    }
    final layout = layoutForCanvas(map, (t) => _sizeOf(byTopic[t]!));
    _layoutSides = layout.sides;
    for (final i in infos) {
      i.placed = _isPlaced(i);
    }
    for (final i in infos) {
      if (i.placed) i.rect = _placedRect(i);
    }
    for (final i in infos) {
      if (!i.placed) i.rect = _managedRect(i, layout.rects);
    }
    for (final i in infos) {
      i.node = _node(i);
    }

    // Reihenfolge: mit Marker Gruppen (unten), übrige Knoten, Zweige in
    // Baum-Reihenfolge; ohne Marker bleibt die Stelle in der Datei, Neues
    // kommt ans Ende (neue Gruppen an den Anfang).
    final nodes = <(double, int, Json)>[];
    var seq = 0;
    (double, int, Json) at(double key, Json n) => (key, seq++, n);
    double inFile(int? index) => index == null ? 1e9 : index.toDouble();
    for (final b in map.boundaries) {
      final g = _group(b);
      if (g == null) continue;
      final index = _itemSource(b.source)?.index;
      nodes.add(at(marked || index == null ? -1e9 : index.toDouble(), g));
    }
    for (final (index, n) in doc?.otherNodes ?? const <(int, Json)>[]) {
      nodes.add(at(marked ? -1e8 + index : index.toDouble(), n));
    }
    for (final i in infos) {
      nodes.add(at(marked ? 0 : inFile(i.src?.index), i.node));
    }
    nodes.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));

    // Kanten: Baum (Kinder-Reihenfolge), Anmerkungen, Verbindungen, Rest.
    final edges = <(double, int, Json)>[];
    for (final i in infos) {
      for (final c in i.topic.children) {
        final ci = byTopic[c]!;
        edges.add(at(marked ? 0 : inFile(ci.src?.edgeIndex), _treeEdge(i, ci)));
      }
    }
    for (final i in infos) {
      for (final c in i.topic.callouts) {
        final ci = byTopic[c]!;
        edges.add(at(marked ? 1 : inFile(ci.src?.edgeIndex), _calloutEdge(i, ci)));
      }
    }
    final ids = <String, _Info>{};
    for (final i in infos) {
      ids.putIfAbsent(i.topic.id, () => i);
    }
    for (final r in map.relationships) {
      final e = _relationEdge(r, ids);
      if (e == null) continue;
      edges.add(at(marked ? 2 : inFile(_itemSource(r.source)?.index), e));
    }
    final nodeIds = {for (final (_, _, n) in nodes) n['id']};
    for (final (index, e) in doc?.otherEdges ?? const <(int, Json)>[]) {
      if (!nodeIds.contains(e['fromNode']) || !nodeIds.contains(e['toNode'])) continue;
      edges.add(at(marked ? 3 : index.toDouble(), e));
    }
    edges.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));

    final out = <String, Object?>{
      'nodes': [for (final (_, _, n) in nodes) n],
      'edges': [for (final (_, _, e) in edges) e],
      ...?doc?.top,
    };
    if (marked) {
      final ex = <String, Object?>{'version': canvasExtraVersion};
      final m = _mapExtras();
      if (m.isNotEmpty) ex['map'] = m;
      final media = _attachmentMedia();
      if (media.isNotEmpty) ex['media'] = media;
      out[canvasExtraKey] = ex;
    }
    return out;
  }

  // ---------------------------------------------------------------- Zweige

  void _collect() {
    // Kopierte Zweige teilen sich die Quelle: nur der erste behält sie.
    final claimed = Set<CanvasTopicSource>.identity();
    void visit(Topic t, _Role role, Topic? up) {
      final info = _Info(t, role, up);
      final s = sourceOf(t.source, canvasFormatId);
      info.src = s is CanvasTopicSource && claimed.add(s) ? s : null;
      infos.add(info);
      byTopic[t] = info;
      for (final c in t.callouts) {
        visit(c, _Role.callout, t);
      }
      for (final c in t.children) {
        visit(c, role == _Role.root ? _Role.main : _Role.child, t);
      }
    }

    visit(map.root, _Role.root, null);
    for (final f in map.floatingTopics) {
      visit(f, _Role.floating, map.root);
    }
  }

  String _uniqueId(String base) {
    var id = base;
    var n = 2;
    while (!used.add(id)) {
      id = '$base-${n++}';
    }
    return id;
  }

  bool _rawIsText(_Info i) => i.src!.node['type'] == 'text';

  /// Sichtbarer Text (neu erzeugt oder roh behalten).
  String _text(_Info i) {
    if (i.keepContent && _rawIsText(i)) {
      final t = i.src!.node['text'];
      return t is String ? t : '';
    }
    return renderTopicText(i.topic, isRoot: i.role == _Role.root, media: media);
  }

  late final _texts = <_Info, String>{};
  String _textOf(_Info i) => _texts[i] ??= _text(i);

  (double, double) _sizeOf(_Info i, {double? width}) {
    if (i.keepContent && !_rawIsText(i)) {
      final r = nodeRect(i.src!.node);
      return (math.max(r.width, 50), math.max(r.height, 30));
    }
    final img = i.topic.image;
    final hasImage = img != null && media?.read(img.binId) != null;
    final wPx = img?.width == null ? null : img!.width! * canvasMmToPx;
    final hPx = img?.height == null
        ? (wPx ?? 100)
        : img!.height! * canvasMmToPx;
    return estimateNodeSize(_textOf(i),
        isRoot: i.role == _Role.root,
        width: width,
        imageWidthPx: hasImage ? (wPx ?? 100) : null,
        imageHeightPx: hasImage ? hPx : null);
  }

  /// Steht der Knoten, wo ihn jemand hingestellt hat (nicht Areole)?
  bool _isPlaced(_Info i) {
    final src = i.src;
    if (src == null || nodeIsManaged(src.node)) return false;
    final t = i.topic;
    if (i.role case _Role.main || _Role.floating || _Role.callout) {
      // Offset in Areole geändert → neu anordnen.
      final upSrc = byTopic[i.up]?.src;
      if (upSrc == null) return false;
      final (x, y) = offsetBetween(nodeRect(upSrc.node), nodeRect(src.node));
      if (t.offsetX != x || t.offsetY != y) return false;
    }
    return true;
  }

  /// Stehender Knoten: bleibt, wächst nur in der Höhe, wenn sein Text neu ist.
  CanvasRect _placedRect(_Info i) {
    final r = nodeRect(i.src!.node);
    if (!i.keepContent) {
      // Um die Mitte wachsen: der Offset (Mitte zu Mitte) bleibt gleich.
      final (_, h) = _sizeOf(i, width: r.width);
      final grow = 2 * ((h - r.height) / 2).ceil();
      if (grow > 0) {
        r
          ..y -= grow / 2
          ..height += grow;
      }
    }
    return r;
  }

  /// Von Areole angeordneter Knoten: Lage aus dem Layout, verschoben wie sein
  /// Elternzweig (bzw. Besitzer, Hauptthema). Steht der irgendwo anders (in
  /// Obsidian verschoben, fremde Datei), rückt der Knoten notfalls nach
  /// unten, bis er nichts verdeckt.
  CanvasRect _managedRect(_Info i, Map<Topic, CanvasRect> layout) {
    final own = layout[i.topic] ?? CanvasRect(0, 0, 200, 60);
    final up = i.up == null ? null : byTopic[i.up];
    final lu = up == null ? null : layout[up.topic];
    final dx = lu == null ? 0.0 : up!.rect.cx - lu.cx;
    final dy = lu == null ? 0.0 : up!.rect.cy - lu.cy;
    final r = CanvasRect((own.x + dx).roundToDouble(), (own.y + dy).roundToDouble(),
        own.width.roundToDouble(), own.height.roundToDouble());
    if (dx.abs() < 0.5 && dy.abs() < 0.5) return r;
    bool hit() => infos.any((o) =>
        !identical(o, i) &&
        o.hasRect &&
        r.x < o.rect.right + 10 &&
        o.rect.x < r.right + 10 &&
        r.y < o.rect.bottom + 10 &&
        o.rect.y < r.bottom + 10);
    for (var n = 0; n < 300 && hit(); n++) {
      r.y += 12;
    }
    return r;
  }

  Json _node(_Info i) {
    final t = i.topic;
    final raw = i.src?.node;
    final n = <String, Object?>{...?raw};
    n['id'] = i.nodeId;
    if (!(i.keepContent && raw != null && !_rawIsText(i))) {
      n
        ..remove('file')
        ..remove('subpath')
        ..remove('url')
        ..['type'] = 'text'
        ..['text'] = _textOf(i);
    }
    final r = i.rect;
    n
      ..['x'] = r.x.round()
      ..['y'] = r.y.round()
      ..['width'] = r.width.round()
      ..['height'] = r.height.round();
    final keepColor = i.src != null && i.src!.colorKey == topicColorKey(t);
    if (!keepColor) {
      final c = t.lineColor ?? t.fillColor;
      if (c == null) {
        n.remove('color');
      } else {
        n['color'] = argbToCanvasColor(c);
      }
    }

    final ex = <String, Object?>{...?_obj(raw?[canvasExtraKey])}
      ..remove('kind')
      ..remove('topic')
      ..remove('at')
      ..remove('id');
    if (i.role == _Role.root && marked) ex['kind'] = 'root';
    if (i.role == _Role.callout) ex['kind'] = 'callout';
    final topic = _topicExtras(i, n);
    if (topic.isNotEmpty) ex['topic'] = topic;
    if (!i.placed) ex['at'] = [n['x'], n['y'], n['width'], n['height']];
    if (i.nodeId != t.id) ex['id'] = t.id;
    if (ex.isEmpty) {
      n.remove(canvasExtraKey);
    } else {
      n[canvasExtraKey] = ex;
    }
    return n;
  }

  /// Zweigdaten, die der sichtbare Knoten nicht genau wiedergibt.
  Json _topicExtras(_Info i, Json n) {
    final t = i.topic;
    final j = topicToJson(t)
      ..remove('children')
      ..remove('callouts')
      ..remove('id');
    if (n['type'] == 'text') {
      final v = parseTopicText(n['text'] as String, iconPrefix: canvasIconPrefix(t));
      // Fehlender Schlüssel = aus dem Text lesen; null = gibt es nicht.
      if (v.text == t.text) j.remove('text');
      if (v.notesXhtml == t.notesXhtml) {
        j.remove('notes');
      } else if (t.notesXhtml == null) {
        j['notes'] = null;
      }
      final l = t.hyperlink;
      if ((l == null && v.link == null) ||
          (l != null && v.link != null && l.url == v.link!.url && l.absolute == v.link!.absolute)) {
        j.remove('link');
      } else if (l == null) {
        j['link'] = null;
      }
    } else {
      // file/link-Knoten: Text und Link liest der Reader aus dem Knoten.
      j
        ..remove('text')
        ..remove('link');
    }
    final c = canvasColorToArgb(n['color']);
    if (t.lineColor == c && t.fillColor == (c == null ? null : canvasTint(c))) {
      j
        ..remove('fill')
        ..remove('line');
    }
    final o = j['offset'];
    if (i.placed && o is Map && i.role != _Role.child && i.role != _Role.root) {
      // Die Lage liefert den Offset beim Lesen.
      if (t.offsetPinned) {
        j['offset'] = {'pinned': true};
      } else {
        j.remove('offset');
      }
    }
    return j;
  }

  // ---------------------------------------------------------------- Kanten

  Json _treeEdge(_Info parent, _Info child) {
    final raw = child.src?.edge;
    final e = <String, Object?>{...?raw};
    e.remove(canvasExtraKey);
    e['id'] = raw?['id'] is String && used.add(raw!['id'] as String)
        ? raw['id']
        : _uniqueId('e-${child.nodeId}');
    final reversed = raw != null && raw['fromEnd'] == 'arrow' && raw['toEnd'] == 'none';
    final from = reversed ? child : parent, to = reversed ? parent : child;
    e
      ..['fromNode'] = from.nodeId
      ..['toNode'] = to.nodeId;
    final side = _layoutSides[child.topic];
    if (!reversed && side != null && !parent.placed && !child.placed) {
      e
        ..['fromSide'] = side.$1
        ..['toSide'] = side.$2;
    } else {
      _sides(e, from, to, keep: raw != null && from.placed && to.placed);
    }
    if (raw == null) {
      e['toEnd'] = 'none';
      final c = child.topic.lineColor;
      if (c != null) e['color'] = argbToCanvasColor(c);
    }
    return _ordered(e);
  }

  Json _calloutEdge(_Info owner, _Info callout) {
    final raw = callout.src?.edge;
    final e = <String, Object?>{...?raw};
    e['id'] = raw?['id'] is String && used.add(raw!['id'] as String)
        ? raw['id']
        : _uniqueId('c-${callout.nodeId}');
    e
      ..['fromNode'] = owner.nodeId
      ..['toNode'] = callout.nodeId;
    _sides(e, owner, callout, keep: raw != null && owner.placed && callout.placed);
    if (raw == null) e['toEnd'] = 'none';
    e[canvasExtraKey] = {...?_obj(raw?[canvasExtraKey]), 'kind': 'callout'};
    return _ordered(e);
  }

  Json? _relationEdge(Relationship r, Map<String, _Info> ids) {
    final from = ids[r.fromId], to = ids[r.toId];
    if (from == null || to == null) return null;
    final src = _itemSource(r.source);
    final raw = src?.json;
    final e = <String, Object?>{...?raw};
    final id = raw?['id'] is String ? raw!['id'] as String : r.id;
    e['id'] = used.add(id) ? id : _uniqueId(id.isEmpty ? 'r' : id);
    e
      ..['fromNode'] = from.nodeId
      ..['toNode'] = to.nodeId;
    _sides(e, from, to, keep: raw != null && from.placed && to.placed);
    final start = r.startArrow != null && r.startArrow != ArrowHead.none;
    final end = r.endArrow != ArrowHead.none;
    if (src == null || src.key != relationshipKey(r)) {
      if (r.label.isEmpty) {
        e.remove('label');
      } else {
        e['label'] = r.label;
      }
      if (r.color == null) {
        e.remove('color');
      } else {
        e['color'] = argbToCanvasColor(r.color!);
      }
      if (start) {
        e['fromEnd'] = 'arrow';
      } else {
        e.remove('fromEnd');
      }
      if (end) {
        e.remove('toEnd');
      } else {
        e['toEnd'] = 'none';
      }
    }
    final rel = relationshipToJson(r)
      ..remove('id')
      ..remove('from')
      ..remove('to')
      ..remove('label');
    if (r.color == null || (r.color! >> 24) == 0xff) rel.remove('color');
    if (r.startArrow == null || r.startArrow == ArrowHead.arrow) rel.remove('startArrow');
    if (r.endArrow == null || r.endArrow == ArrowHead.none) rel.remove('endArrow');
    final hadKind = _obj(raw?[canvasExtraKey])?['kind'] != null;
    final ex = <String, Object?>{...?_obj(raw?[canvasExtraKey])}..remove('rel');
    if (marked || raw == null || hadKind) ex['kind'] = 'relationship';
    if (rel.isNotEmpty) ex['rel'] = rel;
    if (ex.isEmpty) {
      e.remove(canvasExtraKey);
    } else {
      e[canvasExtraKey] = ex;
    }
    return _ordered(e);
  }

  void _sides(Json e, _Info from, _Info to, {required bool keep}) {
    if (keep && e['fromSide'] is String && e['toSide'] is String) return;
    final a = from.rect, b = to.rect;
    final dx = b.cx - a.cx, dy = b.cy - a.cy;
    final gapX = dx.abs() - (a.width + b.width) / 2;
    final gapY = dy.abs() - (a.height + b.height) / 2;
    if (gapX >= gapY) {
      e['fromSide'] = dx >= 0 ? 'right' : 'left';
      e['toSide'] = dx >= 0 ? 'left' : 'right';
    } else {
      e['fromSide'] = dy >= 0 ? 'bottom' : 'top';
      e['toSide'] = dy >= 0 ? 'top' : 'bottom';
    }
  }

  /// Schlüssel in der Reihenfolge, die Obsidian schreibt.
  Json _ordered(Json e) {
    const order = ['id', 'fromNode', 'fromSide', 'fromEnd', 'toNode', 'toSide', 'toEnd', 'color', 'label'];
    return {
      for (final k in order)
        if (e.containsKey(k)) k: e[k],
      for (final x in e.entries)
        if (!order.contains(x.key)) x.key: x.value,
    };
  }

  // ---------------------------------------------------------------- Gruppen

  Json? _group(Boundary b) {
    final owner = map.findById(b.topicId) ??
        map.allTopicsDeep.where((t) => t.id == b.topicId).firstOrNull;
    final oi = owner == null ? null : byTopic[owner];
    if (owner == null || oi == null) return null;
    final members = [oi, for (final d in owner.descendants) byTopic[d]!];
    final src = _itemSource(b.source);
    final raw = src?.json;
    final g = <String, Object?>{...?raw};
    final rawId = raw?['id'];
    g['id'] = rawId is String && used.add(rawId) ? rawId : _uniqueId('g-${oi.nodeId}');
    g['type'] = 'group';
    final keep = raw != null && src!.key == boundaryKey(b);
    if (!(keep && members.every((m) => m.placed))) {
      const pad = 20.0;
      final x0 = members.map((m) => m.rect.x).reduce(math.min) - pad;
      final y0 = members.map((m) => m.rect.y).reduce(math.min) - pad;
      final x1 = members.map((m) => m.rect.right).reduce(math.max) + pad;
      final y1 = members.map((m) => m.rect.bottom).reduce(math.max) + pad;
      g
        ..['x'] = x0.round()
        ..['y'] = y0.round()
        ..['width'] = (x1 - x0).round()
        ..['height'] = (y1 - y0).round();
    }
    if (!keep) {
      final c = b.lineColor ?? b.fillColor;
      if (c == null) {
        g.remove('color');
      } else {
        g['color'] = argbToCanvasColor(c);
      }
    }
    final bj = boundaryToJson(b)..remove('topic');
    final c = canvasColorToArgb(g['color']);
    if (b.lineColor == c && b.fillColor == (c == null ? null : canvasGroupFill(c))) {
      bj
        ..remove('fill')
        ..remove('line');
    }
    final hadKind = _obj(raw?[canvasExtraKey])?['kind'] != null;
    final ex = <String, Object?>{...?_obj(raw?[canvasExtraKey])}
      ..remove('boundary')
      ..remove('topic');
    if (marked || raw == null || hadKind) {
      ex
        ..['kind'] = 'boundary'
        ..['topic'] = owner.id;
      if (bj.isNotEmpty) ex['boundary'] = bj;
    }
    if (ex.isEmpty) {
      g.remove(canvasExtraKey);
    } else {
      g[canvasExtraKey] = ex;
    }
    return g;
  }

  // ---------------------------------------------------------------- Map

  Json _mapExtras() {
    final m = mapToJson(map)
      ..remove('root')
      ..remove('floating')
      ..remove('relationships')
      ..remove('boundaries')
      // Bilddaten trägt JSON Canvas nicht (Verlust-Dialog nennt sie).
      ..remove('backgroundImage');
    return m;
  }

  /// Anhänge (Bytes) für das Medienverzeichnis der Datei.
  Json _attachmentMedia() {
    final out = <String, Object?>{};
    final m = media;
    if (m == null) return out;
    for (final t in map.allTopicsDeep) {
      final s = sourceOf(t.source, canvasFormatId);
      final rawFile = s is CanvasTopicSource &&
          s.node['type'] == 'file' &&
          s.contentKey == topicContentKey(t, m);
      if (rawFile) continue;
      for (final a in t.attachments) {
        final bytes = m.read(a.binId);
        if (bytes == null || out.containsKey(a.binId)) continue;
        out[a.binId] = {
          'data': base64.encode(bytes),
          'mime': ?m.mimeTypeOf(a.binId),
          if (a.name.isNotEmpty) 'name': a.name,
        };
      }
    }
    return out;
  }
}

CanvasItemSource? _itemSource(Object? source) {
  final s = sourceOf(source, canvasFormatId);
  return s is CanvasItemSource ? s : null;
}

Json? _obj(Object? v) => v is Map ? Json.from(v) : null;
