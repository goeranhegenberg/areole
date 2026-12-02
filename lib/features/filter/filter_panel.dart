// Seitenleisten-Register „Filter" (Power-Filter wie Referenz 17, Optik
// INTSODE): Modus Einblenden/Abblenden/Ausblenden, gespeicherte Abfragen,
// Kriterien (`CriteriaEditor`). Darunter das manuelle Ein-/Ausblenden der
// Auswahl und „Filter ignorieren".

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../shell/commands.dart';
import 'criteria_editor.dart';
import 'filter_controller.dart';
import 'filter_engine.dart';
import 'saved_queries.dart';
import 'topic_filter.dart';

class FilterPanel extends StatefulWidget {
  const FilterPanel({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  State<FilterPanel> createState() => _FilterPanelState();
}

class _FilterPanelState extends State<FilterPanel> {
  @override
  Widget build(BuildContext context) {
    final tab = widget.ctx.workspace.current;
    final p = context.palette;
    if (tab == null) {
      return Center(
        child: Text('Keine Map geöffnet', style: TextStyle(color: p.textMuted)),
      );
    }
    final f = FilterController.of(tab);
    return ListenableBuilder(
      listenable: Listenable.merge([f, tab.document]),
      builder: (context, _) {
        final c = f.criteria;
        final ignorable = tab.document.selectedTopics
            .where((t) => !tab.document.isRoot(t))
            .toList();
        final ignoredCount = walkWithParents(
          tab.document.map,
        ).where((e) => e.$1.ignoreFilters).length;
        return ListView(
          key: const Key('filter-panel'),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          children: [
            SegmentSwitch(
              labels: [for (final m in FilterMode.values) m.short],
              index: f.mode.index,
              onTap: (i) => f.mode = FilterMode.values[i],
              expand: true,
              keyPrefix: 'filter-panel-mode',
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: SavedQueriesButton(
                doc: tab.document,
                current: c.toQuery,
                canSave: !c.isEmpty,
                onApply: (q) => f.loadQuery(q.query),
              ),
            ),
            const SizedBox(height: 10),
            CriteriaEditor(
              criteria: c,
              map: tab.document.map,
              now: f.now,
              onChange: f.update,
            ),
            const SizedBox(height: 10),
            Divider(color: p.chromeLine, height: 1),
            const SizedBox(height: 12),
            Text(
              'AUSWAHL',
              style: criteriaLabelStyle(p).copyWith(letterSpacing: 0.8),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('filter-hide-selection'),
                  onPressed: tab.document.selection.isEmpty
                      ? null
                      : f.hideSelected,
                  icon: const Icon(Icons.visibility_off_outlined, size: 16),
                  label: const Text('Ausblenden'),
                ),
                OutlinedButton.icon(
                  key: const Key('filter-show-selection'),
                  onPressed: tab.document.selection.isEmpty
                      ? null
                      : f.showOnlySelected,
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('Nur Auswahl zeigen'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            CriteriaCheck(
              key: const Key('filter-ignore'),
              label: 'Filter ignorieren (ausgewählte Zweige)',
              lead: Icon(
                Icons.filter_alt_off_outlined,
                size: 16,
                color: p.textMuted,
              ),
              enabled: ignorable.isNotEmpty,
              on: ignorable.isNotEmpty && ignorable.every((t) => t.ignoreFilters),
              onTap: () => toggleIgnoreFilters(tab.document),
            ),
            if (ignoredCount > 0)
              Padding(
                padding: const EdgeInsets.only(left: 32, top: 2),
                child: Text(
                  ignoredCount == 1
                      ? '1 Zweig ignoriert Filter'
                      : '$ignoredCount Zweige ignorieren Filter',
                  style: criteriaLabelStyle(p),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('filter-panel-clear'),
              onPressed: f.isFiltered || !c.isEmpty ? f.clear : null,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
              label: const Text('Filter aufheben'),
            ),
          ],
        );
      },
    );
  }
}
