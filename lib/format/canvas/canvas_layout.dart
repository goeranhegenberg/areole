// Anordnung einer Map für JSON Canvas (Pixel, y nach unten), angelehnt an
// die Layout-Engine von Areole (`lib/layout`, die Flutter braucht und hier
// nicht nutzbar ist). Reines Dart.
//
// - Hauptthema in der Mitte (Mitte = 0/0). Map-Anordnung: Hauptzweige im
//   Uhrzeigersinn – rechts von oben nach unten, links von unten nach oben.
//   Das Vorzeichen von `offsetX` legt die Seite fest, Zweige ohne Offset
//   füllen die leichtere Seite auf; feste Hauptzweige (`offsetPinned`)
//   stehen genau an ihrem Offset.
// - Rechts/links: Unterzweige gestapelt neben dem Elternzweig, mittig.
//   Organigramm: in einer Reihe darunter (bzw. darüber), Zeitleiste ebenso.
//   Baum: eingerückt untereinander.
// - Freie Zweige und Anmerkungen an ihrem Offset (mm, relativ zur Mitte des
//   Hauptthemas bzw. des Besitzers), ohne Offset unter der Map bzw. rechts
//   über dem Besitzer.

import 'dart:math' as math;

import '../../model/mind_map.dart';

/// Pixel je mm (wie `LayoutConfig.mmToPx`), für Bildgrößen.
const canvasMmToPx = 96 / 25.4;

/// Pixel je mm für Offsets (freie Zweige, Anmerkungen, feste Hauptzweige):
/// Obsidian zeigt Text etwa 1,6-mal so groß wie Areole, die Abstände
/// wachsen mit, damit nichts übereinander liegt.
const canvasOffsetPx = canvasMmToPx * 1.6;

/// Rechteck in Canvas-Pixeln.
class CanvasRect {
  CanvasRect(this.x, this.y, this.width, this.height);

  double x;
  double y;
  double width;
  double height;

  double get cx => x + width / 2;
  double get cy => y + height / 2;
  double get right => x + width;
  double get bottom => y + height;

  CanvasRect shifted(double dx, double dy) =>
      CanvasRect(x + dx, y + dy, width, height);

  @override
  String toString() => 'CanvasRect($x, $y, $width, $height)';
}

/// Größe eines Knotens (Breite, Höhe) in Pixeln.
typedef CanvasSizeOf = (double, double) Function(Topic topic);

enum _Dir { right, left, down, up, treeRight, treeLeft }

class _Item {
  _Item(this.topic, this.rect);
  final Topic topic;
  CanvasRect rect;

  /// Richtung, in die der Zweig an seinem Elternzweig hängt.
  _Dir? dir;
}

/// Ergebnis von [layoutForCanvas]: Rechtecke und für jeden Unterzweig die
/// Seiten der Kante (Elternzweig, Zweig), z. B. `('right', 'left')`.
class CanvasLayout {
  CanvasLayout(this.rects, this.sides);
  final Map<Topic, CanvasRect> rects;
  final Map<Topic, (String, String)> sides;
}

/// Teilbaum mit Rechtecken relativ zum eigenen Zweig (dessen Ecke = 0/0).
class _Sub {
  _Sub(this.items);
  final List<_Item> items;

  CanvasRect get own => items.first.rect;

  double get minX => items.map((i) => i.rect.x).reduce(math.min);
  double get minY => items.map((i) => i.rect.y).reduce(math.min);
  double get maxX => items.map((i) => i.rect.right).reduce(math.max);
  double get maxY => items.map((i) => i.rect.bottom).reduce(math.max);
  double get width => maxX - minX;
  double get height => maxY - minY;

  void shift(double dx, double dy) {
    for (final i in items) {
      i.rect = i.rect.shifted(dx, dy);
    }
  }
}

/// Anordnung aller Zweige (Hauptbaum, freie Zweige, Anmerkungen) von [map].
CanvasLayout layoutForCanvas(MindMap map, CanvasSizeOf sizeOf) {
  final out = Map<Topic, CanvasRect>.identity();
  final sides = Map<Topic, (String, String)>.identity();
  final root = map.root;
  final rootLayout = root.layout == TopicLayout.inherit ? TopicLayout.map : root.layout;

  _Sub main;
  if (rootLayout == TopicLayout.map) {
    main = _mapRoot(root, sizeOf);
  } else {
    main = _layout(root, _dirOf(rootLayout, _Dir.right), 0, sizeOf);
  }
  // Mitte des Hauptthemas auf 0/0.
  main.shift(-main.own.cx, -main.own.cy);
  void take(_Sub sub) {
    for (final i in sub.items) {
      out[i.topic] = i.rect;
      final side = switch (i.dir) {
        _Dir.right => ('right', 'left'),
        _Dir.left => ('left', 'right'),
        _Dir.down => ('bottom', 'top'),
        _Dir.up => ('top', 'bottom'),
        _Dir.treeRight => ('bottom', 'left'),
        _Dir.treeLeft => ('bottom', 'right'),
        null => null,
      };
      if (side != null) sides[i.topic] = side;
    }
  }

  take(main);

  List<_Item> placed() => [for (final e in out.entries) _Item(e.key, e.value)];

  var bottom = main.maxY;
  var left = main.minX;
  for (final f in map.floatingTopics) {
    final dir = _dirOf(f.layout, _Dir.right);
    final sub = _layout(f, dir, 1, sizeOf);
    if (f.offsetX != null || f.offsetY != null) {
      final cx = (f.offsetX ?? 0) * canvasOffsetPx;
      final cy = (f.offsetY ?? 0) * canvasOffsetPx;
      sub.shift(cx - sub.own.cx, cy - sub.own.cy);
      _pushFree(sub, placed(), cx, cy);
    } else {
      sub.shift(left - sub.minX, bottom + 80 - sub.minY);
      bottom = sub.maxY;
    }
    take(sub);
  }

  // Anmerkungen (auch an Anmerkungen) an ihre Besitzer hängen: ohne Offset
  // schräg über dem Besitzer, nach außen, und so weit nach oben, dass sie
  // nichts verdecken.
  void callouts(Topic owner) {
    final o = out[owner];
    for (final c in owner.callouts) {
      final sub = _layout(c, _Dir.right, 2, sizeOf);
      if (o != null) {
        if (c.offsetX != null || c.offsetY != null) {
          final ox = (c.offsetX ?? 0) * canvasOffsetPx, oy = (c.offsetY ?? 0) * canvasOffsetPx;
          sub.shift(o.cx + ox - sub.own.cx, o.cy + oy - sub.own.cy);
          _pushFree(sub, placed(), ox, oy);
        } else {
          final leftSide = o.cx < 0;
          sub.shift(leftSide ? o.x - 30 - sub.maxX : o.right + 30 - sub.minX,
              o.y - 30 - sub.maxY);
          _pushFree(sub, placed(), 0, 0);
        }
      }
      take(sub);
    }
  }

  void walk(Topic t) {
    callouts(t);
    t.callouts.forEach(walk);
    t.children.forEach(walk);
  }

  walk(root);
  map.floatingTopics.forEach(walk);
  return CanvasLayout(out, sides);
}

/// Liegt ein Knoten von [sub] auf (oder dichter als 10 px an) einem aus [others]?
bool _overlapsAny(_Sub sub, List<_Item> others) {
  for (final i in sub.items) {
    final a = i.rect;
    for (final o in others) {
      final b = o.rect;
      if (a.x < b.right + 10 && b.x < a.right + 10 && a.y < b.bottom + 10 && b.y < a.bottom + 10) {
        return true;
      }
    }
  }
  return false;
}

/// Knoten stehen in Obsidian größer als in Areole: [sub] notfalls in
/// Richtung seines Offsets ([ox]/[oy], ohne Offset nach oben) weiterschieben,
/// bis es nichts aus [others] verdeckt.
void _pushFree(_Sub sub, List<_Item> others, double ox, double oy) {
  final len = math.sqrt(ox * ox + oy * oy);
  final (ux, uy) = len < 1 ? (0.0, -1.0) : (ox / len, oy / len);
  for (var n = 0; n < 400 && _overlapsAny(sub, others); n++) {
    sub.shift(ux * 12, uy * 12);
  }
}

_Dir _dirOf(TopicLayout l, _Dir inherited) => switch (l) {
      TopicLayout.right => _Dir.right,
      TopicLayout.left => _Dir.left,
      TopicLayout.treeRight => _Dir.treeRight,
      TopicLayout.treeLeft => _Dir.treeLeft,
      TopicLayout.orgChartDown || TopicLayout.timeline => _Dir.down,
      TopicLayout.orgChartUp => _Dir.up,
      TopicLayout.map || TopicLayout.inherit => inherited,
    };

_Sub _single(Topic t, CanvasSizeOf sizeOf) {
  final (w, h) = sizeOf(t);
  return _Sub([_Item(t, CanvasRect(0, 0, w, h))]);
}

/// Teilbaum von [t] in Richtung [dir].
_Sub _layout(Topic t, _Dir dir, int depth, CanvasSizeOf sizeOf) {
  final self = _single(t, sizeOf);
  if (t.children.isEmpty) return self;
  final kids = [
    for (final c in t.children) _layout(c, _dirOf(c.layout, dir), depth + 1, sizeOf),
  ];
  _attach(self, kids, dir, depth);
  return self;
}

/// Hängt [kids] an [parent] (dessen Zweig liegt bei 0/0) in Richtung [dir].
void _attach(_Sub parent, List<_Sub> kids, _Dir dir, int depth) {
  if (kids.isEmpty) return;
  final own = parent.own;
  final gapX = depth == 0 ? 110.0 : 70.0;
  final gapY = depth == 0 ? 36.0 : (depth == 1 ? 22.0 : 14.0);
  switch (dir) {
    case _Dir.right || _Dir.left:
      final total =
          kids.fold(0.0, (s, k) => s + k.height) + gapY * (kids.length - 1);
      var cursor = own.cy - total / 2;
      for (final k in kids) {
        final dx = dir == _Dir.right
            ? own.right + gapX - k.minX
            : own.x - gapX - k.maxX;
        k.shift(dx, cursor - k.minY);
        cursor += k.height + gapY;
      }
    case _Dir.down || _Dir.up:
      const gapV = 60.0;
      final total =
          kids.fold(0.0, (s, k) => s + k.width) + 30.0 * (kids.length - 1);
      var cursor = own.cx - total / 2;
      for (final k in kids) {
        final dy = dir == _Dir.down
            ? own.bottom + gapV - k.minY
            : own.y - gapV - k.maxY;
        k.shift(cursor - k.minX, dy);
        cursor += k.width + 30;
      }
    case _Dir.treeRight || _Dir.treeLeft:
      var cursor = own.bottom + 14;
      for (final k in kids) {
        final dx = dir == _Dir.treeRight
            ? own.x + 40 - k.own.x
            : own.right - 40 - k.own.right;
        k.shift(dx, cursor - k.minY);
        cursor += k.height + 14;
      }
  }
  for (final k in kids) {
    k.items.first.dir = dir;
    parent.items.addAll(k.items);
  }
}

/// Hauptthema mit Hauptzweigen links und rechts.
_Sub _mapRoot(Topic root, CanvasSizeOf sizeOf) {
  final self = _single(root, sizeOf);
  final rightKids = <_Sub>[], leftKids = <_Sub>[], pinned = <(Topic, _Sub)>[];
  final subs = <Topic, (_Sub, _Sub)>{};
  for (final c in root.children) {
    subs[c] = (
      _layout(c, _dirOf(c.layout, _Dir.right), 1, sizeOf),
      _layout(c, _dirOf(c.layout, _Dir.left), 1, sizeOf),
    );
  }
  var rightH = 0.0, leftH = 0.0;
  final leftOrder = <_Sub>[];
  for (final c in root.children) {
    final (r, l) = subs[c]!;
    if (c.offsetPinned && (c.offsetX != null || c.offsetY != null)) {
      final s = (c.offsetX ?? 0) < 0 ? l : r;
      pinned.add((c, s));
      continue;
    }
    final bool toLeft;
    if (c.offsetX != null) {
      toLeft = c.offsetX! < 0;
    } else {
      toLeft = leftH < rightH;
    }
    if (toLeft) {
      leftOrder.add(l);
      leftH += l.height;
    } else {
      rightKids.add(r);
      rightH += r.height;
    }
  }
  // Ohne Offsets: wie Areole nach Teilbaumhöhe ausgleichen (die ersten
  // Zweige rechts, der Rest links).
  if (root.children.every((c) => c.offsetX == null && !c.offsetPinned)) {
    rightKids.clear();
    leftOrder.clear();
    final total = root.children.fold(0.0, (s, c) => s + subs[c]!.$1.height);
    var acc = 0.0;
    for (final c in root.children) {
      final (r, l) = subs[c]!;
      if (acc < total / 2 || rightKids.isEmpty) {
        rightKids.add(r);
        acc += r.height;
      } else {
        leftOrder.add(l);
      }
    }
  }
  leftKids.addAll(leftOrder.reversed); // links von unten nach oben
  _attach(self, rightKids, _Dir.right, 0);
  _attach(self, leftKids, _Dir.left, 0);
  for (final (c, s) in pinned) {
    final ox = (c.offsetX ?? 0) * canvasOffsetPx, oy = (c.offsetY ?? 0) * canvasOffsetPx;
    s.shift(self.own.cx + ox - s.own.cx, self.own.cy + oy - s.own.cy);
    _pushFree(s, self.items, ox, oy);
    self.items.addAll(s.items);
  }
  return self;
}
