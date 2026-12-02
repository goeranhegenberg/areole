// Ziehen von außen auf die Map-Fläche (Ideen-Leiste, Map-Teile-Bibliothek).
//
// Eine unsichtbare Ebene über der Fläche nimmt [CanvasDrop]-Daten an und
// nutzt dieselbe Ablage-Logik wie das Ziehen auf der Map (Rand = davor/
// danach, Mitte = Unterzweig, frei = freie Anmerkung) samt Vorschau.
// Draggables müssen `pointerDragAnchorStrategy` nutzen, damit die Position
// der Zeiger ist.

import 'package:flutter/material.dart';

import '../../canvas/drag_drop.dart';
import '../../document/map_document.dart';
import '../shell/workspace.dart';

/// Was auf die Map gezogen wird: vorhandene Zweige ([topicIds], werden
/// verschoben) oder neue Inhalte ([insert] legt sie am Ziel an).
class CanvasDrop {
  const CanvasDrop.topics(this.topicIds) : insert = null;
  const CanvasDrop.insert(this.insert) : topicIds = null;

  final List<String>? topicIds;
  final void Function(MapDocument doc, DropPreview target)? insert;
}

/// Unsichtbare Ablage-Ebene über der Fläche von [tab].
class CanvasDropTarget extends StatelessWidget {
  const CanvasDropTarget({super.key, required this.tab});
  final OpenMap tab;

  Offset _mapPoint(BuildContext context, Offset global) {
    final box = context.findRenderObject()! as RenderBox;
    return tab.canvas.viewport.toMap(box.globalToLocal(global));
  }

  void _move(BuildContext context, CanvasDrop data, Offset global) {
    final c = tab.canvas;
    final p = _mapPoint(context, global);
    final ids = data.topicIds;
    if (ids != null) {
      if (c.dragging.isEmpty) c.startDrag(ids);
      c.updateDrag(p);
    } else {
      c.drop = computeDrop(c.layout, tab.document, p, const []);
      c.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DragTarget<CanvasDrop>(
      onWillAcceptWithDetails: (_) => true,
      onMove: (d) => _move(context, d.data, d.offset),
      onLeave: (data) {
        final c = tab.canvas;
        if (data?.topicIds != null) {
          c.finishDrag(apply: false);
        } else {
          c.drop = null;
          c.refresh();
        }
      },
      onAcceptWithDetails: (d) {
        _move(context, d.data, d.offset);
        final c = tab.canvas;
        if (d.data.topicIds != null) {
          c.finishDrag();
        } else {
          final target = c.drop;
          c.drop = null;
          if (target != null) d.data.insert!(tab.document, target);
          c.refresh();
        }
      },
      // Leeres Kind: Klicks und Gesten gehen weiter an die Fläche darunter.
      builder: (context, candidates, rejected) => const SizedBox.expand(),
    );
  }
}
