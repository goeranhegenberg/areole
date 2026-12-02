// Kleine Ansichts-Leisten: Brotkrumen beim „Zweig allein einblenden",
// Ansichts-Umschalter und Filteranzeige in der Statusleiste.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'map_view_state.dart';

/// Brotkrumen „Hauptthema › Kleidung › Socken" mit „Eine Ebene höher" und
/// „Andere Zweige einblenden" (F4).
class DrillBreadcrumb extends StatelessWidget {
  const DrillBreadcrumb({super.key, required this.tab});
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final view = MapViewState.of(tab);
    final p = context.palette;
    final path = view.breadcrumb;
    if (path.isEmpty) return const SizedBox.shrink();
    final style = TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      color: p.textBody,
    );
    String label(String t) {
      final s = t.replaceAll('\n', ' ').trim();
      if (s.isEmpty) return 'Ohne Titel';
      return s.length > 28 ? '${s.substring(0, 27)}…' : s;
    }

    return Container(
      key: const Key('drill-breadcrumb'),
      height: 38,
      padding: const EdgeInsets.only(left: 4, right: 4),
      decoration: BoxDecoration(
        color: p.chrome,
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
        border: Border.all(color: p.chromeLine),
        boxShadow: AreoleShadows.float(p.brightness),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: 'Eine Ebene höher einblenden',
              child: InkResponse(
                key: const Key('drill-up'),
                radius: 16,
                onTap: view.showLevelUp,
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    size: 17,
                    color: p.textBody,
                  ),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  children: [
                    for (var i = 0; i < path.length; i++) ...[
                      if (i > 0)
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: p.textMuted,
                        ),
                      InkWell(
                        key: Key('drill-crumb-$i'),
                        borderRadius: BorderRadius.circular(AreoleRadius.s),
                        onTap: i == path.length - 1
                            ? null
                            : () => view.drillTo(path[i].id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Text(
                            label(path[i].text),
                            style: i == path.length - 1
                                ? style.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: p.text,
                                  )
                                : style,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 2),
            Tooltip(
              message: 'Andere Zweige einblenden (F4)',
              child: InkResponse(
                key: const Key('drill-close'),
                radius: 16,
                onTap: view.showOtherBranches,
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: p.textMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Map ↔ Gliederung in der Statusleiste (wie die Statusleisten-
/// Knöpfe „Mapansicht" / „Gliederungsansicht" der Referenz).
bool _labelled(String id, String active) =>
    id == active || id == 'map' || id == 'outline';

class ViewSwitch extends StatelessWidget {
  const ViewSwitch({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reg = ctx.workspace.views;
    final active = reg.activeId(tab);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final v in reg.views)
          Tooltip(
            message: v.shortcut == null
                ? '${v.label}ansicht'
                : '${v.label}ansicht (${v.shortcut})',
            child: InkWell(
              key: Key('view-switch-${v.id}'),
              borderRadius: BorderRadius.circular(AreoleRadius.s),
              onTap: () => reg.activate(tab, v.id),
              child: Container(
                height: 22,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: v.id == active ? p.accentSoft : null,
                  borderRadius: BorderRadius.circular(AreoleRadius.s),
                ),
                child: Row(
                  children: [
                    Icon(
                      v.icon,
                      size: 14,
                      color: v.id == active ? p.accent : p.textMuted,
                    ),
                    // Platz sparen: Text nur bei Map, Gliederung (wie die
                    // Statusleiste der Referenz) und der aktiven Ansicht.
                    if (_labelled(v.id, active)) ...[
                      const SizedBox(width: 4),
                      Text(
                        v.label,
                        style: TextStyle(
                          fontFamily: kAreoleFont,
                          fontSize: 11.5,
                          fontWeight: v.id == active
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: v.id == active ? p.accent : p.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
