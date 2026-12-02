// Kanban-Ansicht (Referenz: „Tag-Ansicht"/Kanban, Prioritäts-Ansicht):
// Spalten nach Fortschritt (0/25/50/75/100 %), Priorität, Ressource oder
// Tags; jede Karte ist ein Zweig der Map. Karte in eine andere Spalte
// ziehen setzt den Wert in der Map (ein Undo-Schritt). Zweige mit mehreren
// Ressourcen/Tags stehen in mehreren Spalten – gezogen wird der Wert der
// Quellspalte gegen den der Zielspalte getauscht.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/map_view_state.dart';
import 'plan_actions.dart';
import 'plan_model.dart';
import 'plan_widgets.dart';
import 'planning_state.dart';

/// Daten, die beim Ziehen einer Karte mitreisen.
class KanbanDrag {
  const KanbanDrag(this.topicId, this.from);
  final String topicId;
  final KanbanColumn from;
}

class KanbanView extends StatelessWidget {
  const KanbanView({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  MapDocument get doc => tab.document;

  @override
  Widget build(BuildContext context) {
    final st = PlanningState.of(tab);
    return ListenableBuilder(
      listenable: planningListenable(tab),
      builder: (context, _) => LayoutBuilder(
        builder: (context, c) {
          final mobile = c.maxWidth < 600;
          final map = MapViewState.of(tab).projected;
          final topics = planTopics(map, leavesOnly: !st.withParents);
          final tagCols = st.tagColumns?.where(allTags(map).contains).toList();
          final cols = kanbanColumns(
            map,
            topics,
            st.grouping,
            tagColumns: tagCols,
          );
          // „Ohne"-Spalte nur zeigen, wenn sie etwas enthält oder Ziel sein
          // kann (sonst ist sie bei Fortschritt in Packlisten nur Rauschen).
          final shown = [
            for (final col in cols)
              if (!col.isNone || col.topics.isNotEmpty || st.grouping != KanbanGrouping.progress)
                col,
          ];
          final colW = mobile ? c.maxWidth * 0.82 : 284.0;
          return Column(
            children: [
              _toolbar(context, st, map, mobile),
              Expanded(
                child: Container(
                  color: context.palette.canvas,
                  child: ListView(
                    key: const Key('kanban-board'),
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    children: [
                      for (final col in shown)
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: SizedBox(
                            width: colW,
                            child: _column(context, st, map, col, mobile),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    PlanningState st,
    MindMap map,
    bool mobile,
  ) {
    return PlanToolbar(
      icon: Icons.view_kanban_outlined,
      title: 'Kanban',
      actions: [
        PlanSegmented<KanbanGrouping>(
          keyPrefix: 'kanban-group',
          values: KanbanGrouping.values,
          selected: st.grouping,
          label: (g) => g.label,
          onChanged: (g) => st.grouping = g,
        ),
      ],
      trailing: [
        if (st.grouping == KanbanGrouping.tag)
          Builder(
            builder: (context) => PlanToolButton(
              key: const Key('kanban-tag-columns'),
              icon: Icons.view_column_outlined,
              label: mobile ? null : 'Spalten',
              tooltip: 'Welche Tags als Spalten?',
              onTap: () => _pickTags(context, st, map),
            ),
          ),
        PlanToolButton(
          key: const Key('kanban-parents'),
          icon: Icons.account_tree_outlined,
          label: mobile ? null : 'Oberzweige',
          tooltip: 'Auch Zweige mit Unterzweigen als Karten zeigen',
          selected: st.withParents,
          onTap: () => st.withParents = !st.withParents,
        ),
      ],
    );
  }

  Future<void> _pickTags(
    BuildContext context,
    PlanningState st,
    MindMap map,
  ) async {
    final all = allTags(map);
    if (all.isEmpty) {
      ctx.toast('Die Map hat noch keine Tags.');
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    final pos = box?.localToGlobal(box.size.bottomLeft(Offset.zero)) ?? Offset.zero;
    final chosen = (st.tagColumns ?? all).toSet();
    final pick = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: [
        for (final t in all)
          CheckedPopupMenuItem(value: t, checked: chosen.contains(t), child: Text(t)),
        const PopupMenuDivider(),
        const PopupMenuItem(value: '', child: Text('Alle Tags')),
      ],
    );
    if (pick == null) return;
    if (pick.isEmpty) {
      st.tagColumns = null;
      return;
    }
    if (!chosen.remove(pick)) chosen.add(pick);
    st.tagColumns = [for (final t in all) if (chosen.contains(t)) t];
  }

  Color _columnColor(BuildContext context, KanbanGrouping g, KanbanColumn col) {
    final p = context.palette;
    if (col.isNone) return p.textMuted;
    switch (g) {
      case KanbanGrouping.progress:
        final v = col.value as int;
        if (v >= 100) return p.done;
        if (v == 0) return p.textMuted;
        return Color.lerp(AreoleColors.branchShades[2], p.accent, v / 75)!;
      case KanbanGrouping.priority:
        return TaskMarkers.priorityFill(col.value as int, dark: p.isDark);
      case KanbanGrouping.resource:
      case KanbanGrouping.tag:
        return p.accent;
    }
  }

  Widget _column(
    BuildContext context,
    PlanningState st,
    MindMap map,
    KanbanColumn col,
    bool mobile,
  ) {
    final p = context.palette;
    final color = _columnColor(context, st.grouping, col);
    return DragTarget<KanbanDrag>(
      key: Key('kanban-col-${col.key}'),
      onWillAcceptWithDetails: (d) => d.data.from.key != col.key,
      onAcceptWithDetails: (d) {
        moveKanbanCard(doc, d.data.topicId, st.grouping, d.data.from, col);
        doc.select(d.data.topicId);
      },
      builder: (context, cand, _) {
        final active = cand.isNotEmpty;
        return AnimatedContainer(
          duration: AreoleMotion.fast,
          decoration: BoxDecoration(
            color: active
                ? p.accentSoft
                : (p.isDark ? p.chrome : p.chromeRaised.withValues(alpha: 0.7)),
            borderRadius: BorderRadius.circular(AreoleRadius.xl),
            border: Border.all(
              color: active ? p.accent : p.chromeLine,
              width: active ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 3, color: color),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 12, 9),
                child: Row(
                  children: [
                    if (st.grouping == KanbanGrouping.progress && !col.isNone) ...[
                      ProgressMarkerView(col.value as int, size: 16),
                      const SizedBox(width: 7),
                    ],
                    if (st.grouping == KanbanGrouping.priority && !col.isNone) ...[
                      PriorityMarkerView(col.value as int, size: 16),
                      const SizedBox(width: 7),
                    ],
                    if (st.grouping == KanbanGrouping.resource && !col.isNone) ...[
                      Icon(Icons.person_rounded, size: 16, color: p.accent),
                      const SizedBox(width: 6),
                    ],
                    if (st.grouping == KanbanGrouping.tag && !col.isNone) ...[
                      Icon(Icons.sell_outlined, size: 15, color: p.accent),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        col.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: planText(
                          context,
                          size: 13,
                          weight: FontWeight.w700,
                          color: col.isNone ? p.textMuted : p.text,
                        ),
                      ),
                    ),
                    PlanCount(col.topics.length, color: col.isNone ? null : color),
                  ],
                ),
              ),
              Expanded(
                child: col.topics.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Karten hierher ziehen',
                            style: planText(context, size: 12, color: p.textMuted),
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                        children: [
                          for (final t in col.topics)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _card(context, map, t, col, mobile),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _card(
    BuildContext context,
    MindMap map,
    Topic t,
    KanbanColumn col,
    bool mobile,
  ) {
    final p = context.palette;
    int? branch;
    Topic? cur = t;
    var parent = map.parentOf(t);
    while (parent != null && !identical(parent, map.root)) {
      cur = parent;
      parent = map.parentOf(parent);
    }
    if (parent != null) branch = map.root.children.indexOf(cur!);
    final card = PlanTaskCard(
      key: Key('kanban-card-${col.key}-${t.id}'),
      topic: t,
      path: topicPath(map, t),
      selected: doc.isSelected(t.id),
      accent: branch == null || branch < 0 ? null : p.branch(branch),
      onTap: () => selectFromView(doc, t.id),
      onDoubleTap: () => showInMap(ctx.workspace, tab, t.id),
    );
    final data = KanbanDrag(t.id, col);
    final feedback = Material(
      color: Colors.transparent,
      child: SizedBox(
        width: 260,
        child: Transform.rotate(angle: -0.02, child: card),
      ),
    );
    final ghost = Opacity(opacity: 0.3, child: card);
    if (mobile) {
      return LongPressDraggable<KanbanDrag>(
        data: data,
        feedback: feedback,
        childWhenDragging: ghost,
        onDragStarted: () => doc.select(t.id),
        child: card,
      );
    }
    return Draggable<KanbanDrag>(
      data: data,
      feedback: feedback,
      childWhenDragging: ghost,
      onDragStarted: () => doc.select(t.id),
      child: card,
    );
  }
}
