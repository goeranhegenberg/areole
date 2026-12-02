// Baum aus einem freien Graphen (wiederverwendbar für draw.io, Excalidraw …).

import 'package:areole/format/canvas/tree_from_graph.dart';
import 'package:flutter_test/flutter_test.dart';

GraphNode n(String id, double x, double y, {double w = 100, double h = 50}) =>
    GraphNode(id, x: x, y: y, width: w, height: h);

void main() {
  test('Wurzel = ohne eingehende Kante, erreicht am meisten', () {
    final f = treeFromGraph([
      n('a', 300, 0),
      n('r', 0, 0),
      n('b', 600, 0),
      n('x', 0, 300), // zeigt nur auf b
    ], const [
      GraphEdge('1', 'r', 'a'),
      GraphEdge('2', 'a', 'b'),
      GraphEdge('3', 'x', 'b'),
    ]);
    expect(f.root, 'r');
    expect(f.childrenOf('r'), ['a']);
    expect(f.childrenOf('a'), ['b']);
    expect(f.floatingRoots, ['x']);
    expect(f.crossEdges, ['3']);
    expect(f.parentOf['b'], 'a');
    expect(f.treeEdgeOf['b'], '2');
  });

  test('ohne Kanten: größter, dann zentralster Knoten', () {
    var f = treeFromGraph([n('a', 0, 0), n('b', 500, 0, w: 300, h: 200)], const []);
    expect(f.root, 'b');
    expect(f.floatingRoots, ['a']);
    f = treeFromGraph([n('a', -500, 0), n('m', 0, 0), n('c', 500, 0)], const []);
    expect(f.root, 'm');
    expect(f.floatingRoots, ['a', 'c']);
  });

  test('vorgegebene Wurzel, Kreise, Kanten nur als Querverbindung', () {
    final f = treeFromGraph([n('a', 0, 0), n('b', 200, 0), n('c', 400, 0)], const [
      GraphEdge('1', 'a', 'b'),
      GraphEdge('2', 'b', 'c'),
      GraphEdge('3', 'c', 'a'),
      GraphEdge('4', 'b', 'a', tree: false),
    ], preferredRoot: 'b');
    expect(f.root, 'b');
    expect(f.childrenOf('b'), ['c']);
    expect(f.childrenOf('c'), ['a']);
    expect(f.crossEdges, ['1', '4']);
  });

  test('Hauptzweige im Uhrzeigersinn ab 12 Uhr, sonst nach Lage', () {
    final f = treeFromGraph([
      n('r', 0, 0),
      n('lu', -300, 200),
      n('ro', 300, -200),
      n('lo', -300, -200),
      n('ru', 300, 200),
      n('k2', 600, 260),
      n('k1', 600, 140),
    ], const [
      GraphEdge('1', 'r', 'lu'),
      GraphEdge('2', 'r', 'ro'),
      GraphEdge('3', 'r', 'lo'),
      GraphEdge('4', 'r', 'ru'),
      GraphEdge('5', 'ru', 'k2'),
      GraphEdge('6', 'ru', 'k1'),
    ]);
    expect(f.childrenOf('r'), ['ro', 'ru', 'lu', 'lo']);
    expect(f.childrenOf('ru'), ['k1', 'k2']);
  });

  test('Reihenfolge der Kanten, Organigramm nach x', () {
    final nodes = [n('r', 0, 0), n('b', -200, 200), n('a', 200, 200)];
    const edges = [GraphEdge('1', 'r', 'a'), GraphEdge('2', 'r', 'b')];
    expect(treeFromGraph(nodes, edges, order: ChildOrder.edges).childrenOf('r'), ['a', 'b']);
    final org = treeFromGraph([n('p', 0, 0), ...nodes.skip(1)],
        const [GraphEdge('1', 'p', 'a'), GraphEdge('2', 'p', 'b')], preferredRoot: 'p');
    expect(org.childrenOf('p'), ['a', 'b'], reason: 'Wurzel: Uhrzeigersinn');
    expect(sortByGeometry(n('p', 0, 0), [n('a', 200, 400), n('b', -200, 400)]).map((e) => e.id),
        ['b', 'a']);
  });

  test('losgelöste Wurzeln (Anmerkungen) werden nicht geschluckt', () {
    final f = treeFromGraph([n('r', 0, 0), n('c', 0, -200), n('cc', 200, -200)], const [
      GraphEdge('1', 'r', 'c'),
      GraphEdge('2', 'c', 'cc'),
    ], detachedRoots: ['c']);
    expect(f.root, 'r');
    expect(f.detachedRoots, ['c']);
    expect(f.childrenOf('c'), ['cc']);
    expect(f.crossEdges, ['1']);
  });

  test('Kanten zu unbekannten Knoten und Schleifen fallen weg', () {
    final f = treeFromGraph([n('a', 0, 0)], const [
      GraphEdge('1', 'a', 'zz'),
      GraphEdge('2', 'a', 'a'),
    ]);
    expect(f.root, 'a');
    expect(f.crossEdges, ['2']);
    expect(treeFromGraph(const [], const []).root, isNull);
  });
}
