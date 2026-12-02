// Filterleiste über der Ansicht (Konzept §11.6: „Filter sichtbar machen"):
// sobald die Map gefiltert ist – auch durch einen in der Referenz gespeicherten
// Filter –, zeigt sie Chips der Kriterien, den Modus und „Filter aufheben".

import 'package:flutter/material.dart';

import '../../design/areole_sheet.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/tokens.dart';
import '../input/input_actions.dart' show DateTimeStyle, formatDateTime;
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'filter_controller.dart';
import '../../model/mind_map.dart';
import 'topic_filter.dart';

/// ID des Filter-Registers der Seitenleiste.
const kFilterPanelId = 'filter';

class FilterBar extends StatelessWidget {
  const FilterBar({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final f = FilterController.of(tab);
    return ListenableBuilder(
      listenable: Listenable.merge([f, tab.document]),
      builder: (context, _) {
        if (!f.isFiltered && f.criteria.isEmpty) return const SizedBox.shrink();
        final p = context.palette;
        final c = f.criteria;
        final chips = <Widget>[
          for (final pr in c.priorities.toList()..sort())
            _Chip(
              label: pr == 0 ? 'Ohne Priorität' : 'Priorität $pr',
              onRemove: () => f.update((x) => x.priorities.remove(pr)),
            ),
          for (final g in c.progress.toList()..sort())
            _Chip(
              label: g < 0 ? 'Ohne Fortschritt' : '$g %',
              onRemove: () => f.update((x) => x.progress.remove(g)),
            ),
          for (final d in c.due)
            _Chip(
              label: d.label,
              onRemove: () => f.update((x) => x.due.remove(d)),
            ),
          for (final u in c.icons)
            _Chip(
              icon: StockIconView(u, size: 14),
              label: StockIcons.info(u)?.label ?? 'Symbol',
              onRemove: () => f.update((x) => x.icons.remove(u)),
            ),
          for (final t in c.tags)
            _Chip(
              label: '# $t',
              onRemove: () => f.update((x) => x.tags.remove(t)),
            ),
          for (final r in c.resources)
            _Chip(
              label: r,
              icon: Icon(
                Icons.person_outline_rounded,
                size: 14,
                color: p.textMuted,
              ),
              onRemove: () => f.update((x) => x.resources.remove(r)),
            ),
          for (final q in c.properties)
            _Chip(
              label: 'Hat ${q.label}',
              onRemove: () => f.update((x) => x.properties.remove(q)),
            ),
          if (c.start != QueryDate.notUsed)
            _Chip(
              label: 'Start: ${_dateLabel(c.start, c.startFrom, c.startTo)}',
              onRemove: () => f.update((x) => x.start = QueryDate.notUsed),
            ),
          if (c.end != QueryDate.notUsed)
            _Chip(
              label: 'Ende: ${_dateLabel(c.end, c.endFrom, c.endTo)}',
              onRemove: () => f.update((x) => x.end = QueryDate.notUsed),
            ),
          if (c.durationCompare != null)
            _Chip(
              label:
                  'Dauer ${_compareSign(c.durationCompare!)} '
                  '${c.duration} ${c.durationUnit.label}',
              onRemove: () => f.update((x) => x.durationCompare = null),
            ),
          if (c.milestone)
            _Chip(
              label: 'Meilenstein',
              onRemove: () => f.update((x) => x.milestone = false),
            ),
          if (c.pastDue)
            _Chip(
              label: 'Überfällig',
              onRemove: () => f.update((x) => x.pastDue = false),
            ),
          if (c.text.trim().isNotEmpty)
            _Chip(
              label: '„${c.text.trim()}"',
              onRemove: () => f.update((x) => x.text = ''),
            ),
        ];
        final hidden = f.hiddenCount;
        final faded = f.fadedCount;
        final stats = [
          if (!c.isEmpty) '${f.matchCount} Treffer',
          if (hidden > 0) '$hidden ausgeblendet',
          if (faded > 0) '$faded abgeblendet',
        ].join(' · ');
        final style = TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 12.5,
          color: p.textBody,
          fontFeatures: kTabularFigures,
        );
        return Container(
          key: const Key('filter-bar'),
          constraints: const BoxConstraints(maxWidth: 760),
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
          decoration: BoxDecoration(
            color: p.chrome,
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            border: Border.all(color: p.accent.withValues(alpha: 0.55)),
            boxShadow: AreoleShadows.float(p.brightness),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(AreoleRadius.m),
                  onTap: () => ctx.workspace.sidebarPanel = kFilterPanelId,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.filter_alt_rounded,
                          size: 17,
                          color: p.accent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          c.isEmpty ? 'Map ist gefiltert' : 'Filter',
                          style: style.copyWith(
                            fontWeight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ...chips,
                if (!c.isEmpty)
                  _ModeSwitch(mode: f.mode, onChanged: (m) => f.mode = m),
                if (stats.isNotEmpty)
                  Text(
                    stats,
                    key: const Key('filter-stats'),
                    style: style.copyWith(color: p.textMuted),
                  ),
                TextButton.icon(
                  key: const Key('filter-clear'),
                  onPressed: f.clear,
                  style: TextButton.styleFrom(
                    foregroundColor: p.accent,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                  label: const Text('Filter aufheben'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onRemove, this.icon});
  final String label;
  final Widget? icon;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 26,
      padding: const EdgeInsets.only(left: 9, right: 3),
      decoration: BoxDecoration(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: 5)],
          Text(
            label,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: p.text,
            ),
          ),
          InkResponse(
            onTap: onRemove,
            radius: 12,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Icon(Icons.close_rounded, size: 14, color: p.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// Modus-Umschalter: Nur Treffer · Abblenden · Treffer ausblenden.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});
  final FilterMode mode;
  final ValueChanged<FilterMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 28,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
        border: Border.all(color: p.chromeLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final m in FilterMode.values)
            GestureDetector(
              key: Key('filter-mode-${m.name}'),
              onTap: () => onChanged(m),
              child: AnimatedContainer(
                duration: AreoleMotion.fast,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: m == mode ? p.accent : null,
                  borderRadius: BorderRadius.circular(AreoleRadius.pill),
                ),
                child: Text(
                  m.short,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: m == mode ? AreoleColors.white : p.textBody,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Öffnet das Filter-Register der Seitenleiste (Handy: Bottom-Sheet).
void openFilterPanel(CommandContext c) {
  c.workspace.sidebarPanel = kFilterPanelId;
  if (MediaQuery.sizeOf(c.context).width < 600) {
    final panel = c.workspace.panels[kFilterPanelId];
    if (panel == null) return;
    showAreoleSheet<void>(
      context: c.context,
      heightFactor: 0.7,
      builder: (sheet) => panel.builder(sheet, c),
    );
  }
}

String _compareSign(QueryCompare c) => switch (c) {
  QueryCompare.greaterThan => '>',
  QueryCompare.lessThan => '<',
  QueryCompare.equalTo => '=',
};

String _dateLabel(QueryDate c, DateTime? from, DateTime? to) {
  if (c != QueryDate.custom) return c.label;
  String d(DateTime? x) =>
      x == null ? '…' : formatDateTime(x, DateTimeStyle.date);
  return '${d(from)} – ${d(to)}';
}
