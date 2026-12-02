// Positionen für SimpleMind. Reines Dart, ohne Flutter (die Layout-Engine
// der App braucht dart:ui und lässt sich hier nicht aufrufen).
//
// SimpleMind speichert für jedes Thema die Mitte (x/y in px bei 100 %). In
// der freien Anordnung (Standard einer Mindmap) zeichnet es die Themen genau
// dort; fehlen Positionen, liegt alles übereinander. Für Themen ohne
// bekannte Position rechnet [SmmxAutoLayout] eine Anordnung wie Areoles
// Map-Layout: Hauptzweige rechts von oben nach unten, links von unten nach
// oben (Uhrzeigersinn), Seite nach dem Vorzeichen des Offsets, sonst
// Ausgleich nach Teilbaumhöhe; Unterzweige gestapelt neben dem Elternthema.
// Textbreiten werden geschätzt (SimpleMind-Standardschrift ≈ 7 px je
// Zeichen) – es geht um eine ordentliche Ausgangslage, nicht um Pixel.

import 'dart:math' as math;

import '../../model/mind_map.dart';
import 'smmx_util.dart';

/// Punkt in SimpleMind-Koordinaten (px).
class SmPoint {
  const SmPoint(this.x, this.y);
  final double x;
  final double y;

  SmPoint operator +(SmPoint o) => SmPoint(x + o.x, y + o.y);
  SmPoint operator -(SmPoint o) => SmPoint(x - o.x, y - o.y);

  @override
  String toString() => '($x, $y)';
}

class SmBox {
  SmBox(this.w, this.h);
  final double w;
  final double h;
}

class SmmxAutoLayout {
  SmmxAutoLayout(this.map, {this.root = const SmPoint(500, 500)}) {
    _run();
  }

  final MindMap map;
  final SmPoint root;

  /// Absolute Position je Thema (Zweige, freie Zweige).
  final Map<Topic, SmPoint> positions = Map.identity();

  /// Position je Anmerkung relativ zu ihrem Thema.
  final Map<Topic, SmPoint> calloutOffsets = Map.identity();

  final Map<Topic, SmBox> _boxes = Map.identity();
  final Map<Topic, double> _heights = Map.identity();

  static const _mainGap = 70.0, _subGap = 36.0, _vGap = 18.0;

  SmBox box(Topic t, int level) =>
      _boxes[t] ??= _withExtras(t, _estimate(t, level));

  /// Platz für Labels über dem Thema und eine Umrandung.
  SmBox _withExtras(Topic t, SmBox b) {
    var h = b.h, w = b.w;
    for (final c in t.callouts) {
      final cb = _estimate(c, 3);
      h += 2 * (cb.h + 12);
      w = math.max(w, cb.w);
    }
    if (map.boundaries.any((x) => x.topicId == t.id)) {
      h += 20;
      w += 20;
    }
    return SmBox(w, h);
  }

  static SmBox _estimate(Topic t, int level) {
    final scale =
        (t.font.size ?? 10) /
        10 *
        switch (level) {
          0 => 1.45,
          1 => 1.15,
          _ => 1.0,
        };
    final lines = t.text.replaceAll('\r', '').split('\n');
    final chars = lines.fold<int>(0, (m, l) => math.max(m, l.runes.length));
    var w = chars * 7.0 * scale + 24;
    var h = lines.length * 17.0 * scale + 14;
    if (t.icons.isNotEmpty || t.task.percentage != null) w += 26;
    final img = t.image;
    if (img != null) {
      final iw = (img.width ?? 20) * smmxPxPerMm,
          ih = (img.height ?? 20) * smmxPxPerMm;
      w = math.max(w, iw + 16);
      h += ih + 6;
    }
    return SmBox(w, h);
  }

  double _subtreeHeight(Topic t, int level) {
    final cached = _heights[t];
    if (cached != null) return cached;
    final own = box(t, level).h;
    if (t.collapsed || t.children.isEmpty) return _heights[t] = own;
    // Organigramm und Zeitleiste legt SimpleMind selbst unter bzw. um das
    // Thema – Platz in der Höhe freihalten.
    if (t.layout == TopicLayout.orgChartDown ||
        t.layout == TopicLayout.orgChartUp) {
      final deepest = t.children
          .map((c) => _subtreeHeight(c, level + 1))
          .reduce(math.max);
      return _heights[t] = own + 30 + deepest;
    }
    if (t.layout == TopicLayout.timeline) {
      final deepest = t.children
          .map((c) => _subtreeHeight(c, level + 1))
          .reduce(math.max);
      return _heights[t] = own + 2 * (deepest + 20);
    }
    var kids = 0.0;
    for (final c in t.children) {
      kids += _subtreeHeight(c, level + 1) + _vGap;
    }
    kids -= _vGap;
    return _heights[t] = math.max(own, kids);
  }

  void _run() {
    positions[map.root] = root;
    _callouts(map.root, 0);
    final kids = map.root.children;
    final heights = [for (final k in kids) _subtreeHeight(k, 1)];
    final right = <int>{};
    final placed = [
      for (var i = 0; i < kids.length; i++)
        if (kids[i].offsetX != null) i,
    ];
    if (placed.isEmpty) {
      final total = heights.fold<double>(0, (a, b) => a + b);
      var best = kids.length, bestDiff = double.infinity, acc = 0.0;
      for (var k = 1; k <= kids.length; k++) {
        acc += heights[k - 1];
        final diff = (acc - (total - acc)).abs();
        if (diff < bestDiff) {
          bestDiff = diff;
          best = k;
        }
      }
      if (kids.length >= 2 && best == kids.length) best = kids.length - 1;
      for (var j = 0; j < best; j++) {
        right.add(j);
      }
    } else {
      var hr = 0.0, hl = 0.0;
      for (final i in placed) {
        if (kids[i].offsetX! >= 0) {
          right.add(i);
          hr += heights[i];
        } else {
          hl += heights[i];
        }
      }
      for (var i = 0; i < kids.length; i++) {
        if (kids[i].offsetX != null) continue;
        if (hr <= hl) {
          right.add(i);
          hr += heights[i];
        } else {
          hl += heights[i];
        }
      }
    }
    final rootBox = box(map.root, 0);
    final rights = [
      for (var i = 0; i < kids.length; i++)
        if (right.contains(i)) kids[i],
    ];
    final lefts = [
      for (var i = kids.length - 1; i >= 0; i--)
        if (!right.contains(i)) kids[i],
    ];
    _stack(rights, root, rootBox, 1, 1, _mainGap);
    _stack(lefts, root, rootBox, -1, 1, _mainGap);

    // Freie Zweige unter die Map.
    var bottom = root.y + rootBox.h / 2;
    for (final p in positions.entries) {
      bottom = math.max(bottom, p.value.y + box(p.key, 2).h / 2);
    }
    for (final f in map.floatingTopics) {
      final h = _subtreeHeight(f, 1);
      final at = SmPoint(root.x, bottom + 60 + h / 2);
      positions[f] = at;
      _callouts(f, 1);
      _stack(f.children, at, box(f, 1), 1, 2, _subGap);
      bottom = at.y + h / 2;
    }
  }

  /// Stapelt [kids] neben [parent] (Mitte [at]) auf Seite [side].
  void _stack(
    List<Topic> kids,
    SmPoint at,
    SmBox parent,
    int side,
    int level,
    double gap,
  ) {
    if (kids.isEmpty) return;
    final hs = [for (final k in kids) _subtreeHeight(k, level)];
    final total =
        hs.fold<double>(0, (a, b) => a + b) + _vGap * (kids.length - 1);
    var y = at.y - total / 2;
    for (var i = 0; i < kids.length; i++) {
      final k = kids[i];
      final b = box(k, level);
      final p = SmPoint(
        at.x + side * (parent.w / 2 + gap + b.w / 2),
        y + hs[i] / 2,
      );
      positions[k] = p;
      _callouts(k, level);
      _stack(k.children, p, b, side, level + 1, _subGap);
      y += hs[i] + _vGap;
    }
  }

  void _callouts(Topic t, int level) {
    final b = _estimate(t, level);
    for (var i = 0; i < t.callouts.length; i++) {
      final c = t.callouts[i];
      final cb = box(c, 3);
      calloutOffsets[c] = SmPoint(
        i * 40.0,
        -(b.h / 2 + cb.h / 2 + 12 + i * (cb.h + 6)),
      );
    }
  }
}
