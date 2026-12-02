// Baum aus einem freien Graphen ableiten (JSON Canvas, später draw.io,
// Excalidraw …). Reines Dart, kennt kein Dateiformat und kein Modell.
//
// Eingabe: Knoten mit Rechteck (Position bestimmt Wurzel und Reihenfolge)
// und Kanten von → nach (die Richtung legt der Aufrufer fest, z. B. aus den
// Pfeilspitzen). Ausgabe: ein Hauptbaum, weitere Bäume (freie Zweige), die
// vorgegebenen losgelösten Bäume (z. B. Anmerkungen) und die Kanten, die
// keine Baumkanten wurden (Querverbindungen → Beziehungen).
//
// Regeln:
// - Wurzel = [preferredRoot], sonst ein Knoten ohne eingehende Baumkante;
//   von mehreren der, der am meisten erreicht, dann der größte, dann der
//   zentralste (Abstand zum Schwerpunkt aller Knoten), dann der erste.
// - Der Baum wächst in Breitensuche über ausgehende Kanten in
//   Datei-Reihenfolge: die erste Kante, die einen Knoten erreicht, wird seine
//   Elternkante. Kanten mit `tree: false` werden nie Baumkanten.
// - Übrige Knoten werden nach denselben Regeln weitere Wurzeln; sie stehen in
//   [GraphForest.floatingRoots] in Datei-Reihenfolge.
// - Reihenfolge der Kinder: [ChildOrder.edges] = Reihenfolge der Baumkanten,
//   [ChildOrder.geometry] = an der Wurzel im Uhrzeigersinn ab 12 Uhr (wie die
//   Hauptzweige einer Mindmap), sonst von oben nach unten bzw. von links nach
//   rechts, je nachdem, ob die Kinder neben oder unter dem Elternknoten liegen.

import 'dart:collection';
import 'dart:math' as math;

/// Ein Knoten mit Rechteck (beliebige Einheit, y wächst nach unten).
class GraphNode {
  const GraphNode(this.id,
      {this.x = 0, this.y = 0, this.width = 0, this.height = 0});

  final String id;
  final double x;
  final double y;
  final double width;
  final double height;

  double get cx => x + width / 2;
  double get cy => y + height / 2;
  double get area => width * height;
}

/// Eine gerichtete Kante [from] → [to] (Eltern → Kind, wenn sie Baumkante
/// wird). [tree] = false: nur Querverbindung.
class GraphEdge {
  const GraphEdge(this.id, this.from, this.to, {this.tree = true});

  final String id;
  final String from;
  final String to;
  final bool tree;
}

/// Wie die Kinder eines Knotens sortiert werden.
enum ChildOrder { edges, geometry }

/// Ergebnis von [treeFromGraph].
class GraphForest {
  GraphForest({
    required this.root,
    required this.floatingRoots,
    required this.detachedRoots,
    required this.children,
    required this.treeEdgeOf,
    required this.crossEdges,
  });

  /// Wurzel des Hauptbaums, null = keine Knoten.
  final String? root;

  /// Wurzeln weiterer Bäume (Datei-Reihenfolge).
  final List<String> floatingRoots;

  /// Die vorgegebenen losgelösten Wurzeln, die es gibt (Reihenfolge wie
  /// vorgegeben).
  final List<String> detachedRoots;

  /// Kinder je Knoten (sortiert); Blätter fehlen.
  final Map<String, List<String>> children;

  /// Kante, die ein Knoten mit seinem Elternknoten verbindet.
  final Map<String, String> treeEdgeOf;

  /// Kanten, die keine Baumkanten sind (Datei-Reihenfolge), ohne Kanten zu
  /// unbekannten Knoten.
  final List<String> crossEdges;

  /// Elternknoten je Knoten (aus [children]).
  late final Map<String, String> parentOf = {
    for (final e in children.entries)
      for (final c in e.value) c: e.key,
  };

  List<String> childrenOf(String id) => children[id] ?? const [];
}

/// Leitet aus [nodes] und [edges] Bäume ab (Regeln siehe Dateikopf).
/// [detachedRoots] werden immer eigene Wurzeln (nach dem Hauptbaum, vor den
/// freien Zweigen), z. B. Anmerkungen, die der Aufrufer selbst anhängt.
GraphForest treeFromGraph(
  List<GraphNode> nodes,
  List<GraphEdge> edges, {
  String? preferredRoot,
  List<String> detachedRoots = const [],
  ChildOrder order = ChildOrder.geometry,
}) {
  final byId = <String, GraphNode>{};
  final index = <String, int>{};
  for (final n in nodes) {
    if (byId.containsKey(n.id)) continue;
    byId[n.id] = n;
    index[n.id] = index.length;
  }
  final valid = [
    for (final e in edges)
      if (byId.containsKey(e.from) && byId.containsKey(e.to)) e,
  ];
  final out = <String, List<GraphEdge>>{};
  for (final e in valid) {
    if (e.tree && e.from != e.to) (out[e.from] ??= []).add(e);
  }

  final visited = <String>{};
  final children = <String, List<String>>{};
  final treeEdgeOf = <String, String>{};
  final edgeRank = <String, int>{
    for (var i = 0; i < valid.length; i++) valid[i].id: i,
  };

  void grow(String start) {
    visited.add(start);
    final queue = Queue<String>()..add(start);
    while (queue.isNotEmpty) {
      final id = queue.removeFirst();
      for (final e in out[id] ?? const <GraphEdge>[]) {
        if (visited.contains(e.to)) continue;
        visited.add(e.to);
        (children[id] ??= []).add(e.to);
        treeEdgeOf[e.to] = e.id;
        queue.add(e.to);
      }
    }
  }

  int reach(String start) {
    final seen = <String>{start};
    final queue = Queue<String>()..add(start);
    while (queue.isNotEmpty) {
      for (final e in out[queue.removeFirst()] ?? const <GraphEdge>[]) {
        if (!visited.contains(e.to) && seen.add(e.to)) queue.add(e.to);
      }
    }
    return seen.length;
  }

  // Schwerpunkt aller Knoten (für „zentral").
  var sx = 0.0, sy = 0.0;
  for (final n in byId.values) {
    sx += n.cx;
    sy += n.cy;
  }
  final count = math.max(1, byId.length);
  final cx = sx / count, cy = sy / count;

  String? pickRoot() {
    final open = [for (final id in byId.keys) if (!visited.contains(id)) id];
    if (open.isEmpty) return null;
    final incoming = <String>{
      for (final e in valid)
        if (e.tree &&
            e.from != e.to &&
            !visited.contains(e.from) &&
            !visited.contains(e.to))
          e.to,
    };
    var candidates = [for (final id in open) if (!incoming.contains(id)) id];
    if (candidates.isEmpty) candidates = open; // nur Kreise übrig
    String? best;
    late int bestReach;
    late double bestArea, bestDist;
    for (final id in candidates) {
      final n = byId[id]!;
      final r = reach(id);
      final a = n.area;
      final d = math.pow(n.cx - cx, 2) + math.pow(n.cy - cy, 2) + 0.0;
      final better = best == null ||
          r > bestReach ||
          (r == bestReach && a > bestArea + 1e-9) ||
          (r == bestReach && (a - bestArea).abs() <= 1e-9 && d < bestDist - 1e-9);
      if (better) {
        best = id;
        bestReach = r;
        bestArea = a;
        bestDist = d;
      }
    }
    return best;
  }

  // Losgelöste Wurzeln zuerst sperren, damit der Hauptbaum sie nicht schluckt.
  final detached = [
    for (final id in detachedRoots)
      if (byId.containsKey(id)) id,
  ];
  visited.addAll(detached);

  String? root;
  if (preferredRoot != null &&
      byId.containsKey(preferredRoot) &&
      !visited.contains(preferredRoot)) {
    root = preferredRoot;
  } else {
    root = pickRoot();
  }
  if (root != null) grow(root);
  for (final id in detached) {
    visited.remove(id);
    grow(id);
  }
  final floating = <String>[];
  while (true) {
    final next = pickRoot();
    if (next == null) break;
    floating.add(next);
    grow(next);
  }
  floating.sort((a, b) => index[a]!.compareTo(index[b]!));

  // Kinder sortieren.
  for (final e in children.entries) {
    final parent = byId[e.key]!;
    final kids = e.value;
    if (order == ChildOrder.edges) {
      kids.sort((a, b) =>
          edgeRank[treeEdgeOf[a]]!.compareTo(edgeRank[treeEdgeOf[b]]!));
    } else {
      sortByGeometry(parent, [for (final k in kids) byId[k]!],
              clockwise: e.key == root)
          .asMap()
          .forEach((i, n) => kids[i] = n.id);
    }
  }

  final tree = treeEdgeOf.values.toSet();
  return GraphForest(
    root: root,
    floatingRoots: floating,
    detachedRoots: detached,
    children: children,
    treeEdgeOf: treeEdgeOf,
    crossEdges: [
      for (final e in valid)
        if (!tree.contains(e.id)) e.id,
    ],
  );
}

/// Kinder von [parent] in Lese-Reihenfolge: [clockwise] = im Uhrzeigersinn
/// ab 12 Uhr (Hauptzweige einer Mindmap: rechts von oben nach unten, dann
/// links von unten nach oben), sonst von oben nach unten (Kinder liegen
/// eher daneben) bzw. von links nach rechts (Kinder liegen eher darunter).
/// Gleichstände behalten die Eingabe-Reihenfolge.
List<GraphNode> sortByGeometry(GraphNode parent, List<GraphNode> kids,
    {bool clockwise = false}) {
  final indexed = [for (var i = 0; i < kids.length; i++) (i, kids[i])];
  int tie(int c, int a, int b) => c != 0 ? c : a.compareTo(b);
  if (clockwise) {
    double angle(GraphNode n) {
      final a = math.atan2(n.cx - parent.cx, -(n.cy - parent.cy));
      return a < 0 ? a + 2 * math.pi : a;
    }

    indexed.sort((a, b) => tie(angle(a.$2).compareTo(angle(b.$2)), a.$1, b.$1));
  } else {
    var dx = 0.0, dy = 0.0;
    for (final k in kids) {
      dx += (k.cx - parent.cx).abs();
      dy += (k.cy - parent.cy).abs();
    }
    final horizontal = dx >= dy;
    indexed.sort((a, b) => tie(
        horizontal ? a.$2.cy.compareTo(b.$2.cy) : a.$2.cx.compareTo(b.$2.cx),
        a.$1,
        b.$1));
  }
  return [for (final e in indexed) e.$2];
}
