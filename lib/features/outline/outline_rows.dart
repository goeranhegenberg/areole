// Zeilen der Gliederungsansicht (reines Dart): der sichtbare Baum als flache
// Liste mit Einrückung – Hauptthema, Anmerkungen (Callouts), Unterzweige,
// danach freie Anmerkungen. Eingeklappte Zweige zeigen ihre Unterzweige
// nicht, gefilterte (ausgeblendete) fehlen ganz (siehe `projectMap`).

import '../../model/mind_map.dart';

enum OutlineKind { central, main, sub, callout, floating }

class OutlineRow {
  const OutlineRow({
    required this.topic,
    required this.depth,
    required this.kind,
    required this.branchIndex,
    this.parentId,
  });

  /// Thema der projizierten Map (teilt alle Werte mit dem echten Thema).
  final Topic topic;
  String get id => topic.id;

  /// Einrückungsebene (Hauptthema 0).
  final int depth;
  final OutlineKind kind;

  /// Index des Hauptzweigs (Astfarbe), -1 = Hauptthema/frei.
  final int branchIndex;
  final String? parentId;

  bool get hasChildren => topic.children.isNotEmpty;
  bool get collapsed => topic.collapsed && hasChildren;
}

/// Flacht [map] (bereits projiziert) zu Gliederungszeilen ab.
List<OutlineRow> outlineRows(MindMap map) {
  final rows = <OutlineRow>[];
  void walk(Topic t, int depth, OutlineKind kind, int branch, String? parent) {
    rows.add(
      OutlineRow(
        topic: t,
        depth: depth,
        kind: kind,
        branchIndex: branch,
        parentId: parent,
      ),
    );
    for (final c in t.callouts) {
      walk(c, depth + 1, OutlineKind.callout, branch, t.id);
    }
    if (t.collapsed) return;
    for (var i = 0; i < t.children.length; i++) {
      final childKind = kind == OutlineKind.central
          ? OutlineKind.main
          : OutlineKind.sub;
      walk(
        t.children[i],
        depth + 1,
        childKind,
        kind == OutlineKind.central ? i : branch,
        t.id,
      );
    }
  }

  walk(map.root, 0, OutlineKind.central, -1, null);
  for (final f in map.floatingTopics) {
    walk(f, 1, OutlineKind.floating, -1, null);
  }
  return rows;
}
