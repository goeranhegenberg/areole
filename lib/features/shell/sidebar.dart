// Rechte Seitenleiste: ein-/ausklappbarer Rahmen mit Registern aus der
// [SidebarRegistry]. Auf dem Handy wird derselbe Inhalt als Bottom-Sheet gezeigt.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/mac_chrome.dart';
import '../../design/tokens.dart';
import 'commands.dart';
import 'sidebar_panels.dart';

class SidebarFrame extends StatelessWidget {
  const SidebarFrame({super.key, required this.ctx, this.width = 312});
  final CommandContext ctx;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      key: const Key('sidebar'),
      width: width,
      decoration: BoxDecoration(
        color: chromeFill(p),
        border: Border(left: BorderSide(color: p.chromeLine)),
      ),
      child: SidebarContent(ctx: ctx),
    );
  }
}

class SidebarContent extends StatelessWidget {
  const SidebarContent({super.key, required this.ctx, this.onClose});
  final CommandContext ctx;

  /// Schließen-Knopf in der Kopfzeile (Handy: Sheet schließen), sonst
  /// klappt er die Seitenleiste ein.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ws = ctx.workspace;
    return ListenableBuilder(
      listenable: Listenable.merge([ws.panels, ws]),
      builder: (context, _) {
        final panels = ws.panels.panels;
        if (panels.isEmpty) return const SizedBox.shrink();
        final active = panels.firstWhere(
          (x) => x.id == ws.sidebarPanel,
          orElse: () => panels.first,
        );
        // Wie die Referenz-Aufgabenbereiche: Register als Symbolleiste (Name
        // im Tooltip), darunter der Titel des aktiven Bereichs. So passen
        // beliebig viele Register, ohne Beschriftungen zu quetschen.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: _PanelRail(
                panels: panels,
                activeId: active.id,
                onSelect: (id) => ws.sidebarPanel = id,
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.chromeLine)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      active.title ?? active.label,
                      key: const Key('sidebar-title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: p.text,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: onClose == null
                        ? keysText('Seitenleiste ausblenden (Strg+Umschalt+F1)')
                        : 'Schließen',
                    child: InkResponse(
                      key: const Key('sidebar-close'),
                      radius: 16,
                      onTap: onClose ?? () => ws.sidebarOpen = false,
                      child: SizedBox.square(
                        dimension: 28,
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
            Expanded(
              child: KeyedSubtree(
                key: ValueKey('panel-${active.id}'),
                child: active.builder(context, ctx),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Register als Symbolleiste: gleich breite Felder, das aktive als Polster
/// in Hellblau (INTSODE), Name und Titel im Tooltip.
class _PanelRail extends StatelessWidget {
  const _PanelRail({
    required this.panels,
    required this.activeId,
    required this.onSelect,
  });
  final List<SidebarPanel> panels;
  final String activeId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.isDark ? p.canvas : AreoleColors.surface,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
      ),
      child: Row(
        children: [
          for (final panel in panels)
            Expanded(
              child: _PanelTab(
                panel: panel,
                active: panel.id == activeId,
                onTap: () => onSelect(panel.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _PanelTab extends StatelessWidget {
  const _PanelTab({
    required this.panel,
    required this.active,
    required this.onTap,
  });
  final SidebarPanel panel;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final title = panel.title ?? panel.label;
    return Semantics(
      selected: active,
      button: true,
      label: title,
      child: Tooltip(
        message: title,
        waitDuration: const Duration(milliseconds: 350),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: Key('panel-tab-${panel.id}'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            child: AnimatedContainer(
              duration: AreoleMotion.fast,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: active ? p.chrome : Colors.transparent,
                borderRadius: BorderRadius.circular(AreoleRadius.m),
                boxShadow: active && !p.isDark
                    ? const [
                        BoxShadow(
                          color: Color(0x14101820),
                          blurRadius: 3,
                          offset: Offset(0, 1),
                        ),
                      ]
                    : null,
                border: active && p.isDark
                    ? Border.all(color: p.chromeLine)
                    : null,
              ),
              alignment: Alignment.center,
              child: Icon(
                panel.icon,
                size: 19,
                color: active ? p.accent : p.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
