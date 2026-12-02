// Schmale Befehlsleiste (Desktop): Marke · Menüs · Schnellaktionen · Suche.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/brand_mark.dart';
import '../../design/mac_chrome.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import 'command_palette.dart';
import 'commands.dart';
import 'core_commands.dart';

/// Baut Menüeinträge (mit Gruppen-Überschriften) aus Befehlen.
List<Widget> buildCommandMenuItems(
  BuildContext context,
  List<AreoleCommand> cmds,
  CommandContext ctx,
) {
  final p = context.palette;
  final items = <Widget>[];
  String? group;
  var first = true;
  for (final c in cmds) {
    if (c.group != group || first) {
      if (!first) {
        items.add(
          Divider(
            height: 9,
            thickness: 1,
            color: p.chromeLine,
            indent: 8,
            endIndent: 8,
          ),
        );
      }
      if (c.group != null) {
        items.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: Text(
              c.group!.toUpperCase(),
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: p.textMuted,
              ),
            ),
          ),
        );
      }
      group = c.group;
      first = false;
    }
    final enabled = c.enabled(ctx);
    final checked = c.isChecked?.call(ctx);
    items.add(
      MenuItemButton(
        key: Key('cmd-${c.id}'),
        leadingIcon: SizedBox(
          width: 18,
          child: checked != null
              ? (checked
                    ? Icon(Icons.check_rounded, size: 17, color: p.accent)
                    : null)
              : (c.icon != null
                    ? Icon(
                        c.icon,
                        size: 17,
                        color: enabled
                            ? p.textBody
                            : p.textMuted.withValues(alpha: 0.5),
                      )
                    : null),
        ),
        trailingIcon: c.shortcutLabel == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(left: 24),
                child: Text(
                  c.shortcutLabel!,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 11.5,
                    color: p.textMuted,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ),
        onPressed: enabled ? () => c.run(ctx) : null,
        child: Text(c.label),
      ),
    );
  }
  return items;
}

class CommandBar extends StatelessWidget {
  const CommandBar({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ws = ctx.workspace;
    final doc = ctx.doc;
    final hasDoc = doc != null && !ws.showingStart;
    AreoleCommand? cmd(String id) => ws.commands[id];

    Widget quick(String id, {String? tooltip}) {
      final c = cmd(id);
      if (c == null) return const SizedBox.shrink();
      final enabled = c.enabled(ctx);
      return _BarIcon(
        key: Key('quick-$id'),
        icon: c.icon ?? Icons.circle_outlined,
        tooltip:
            '${tooltip ?? c.label}${c.shortcutLabel != null ? '  (${c.shortcutLabel})' : ''}',
        onTap: enabled ? () => c.run(ctx) : null,
      );
    }

    /// Schalter-Befehl als Symbol mit Aktiv-Zustand (z. B. Abhak-Modus).
    Widget toggle(String id) {
      final c = cmd(id);
      if (c == null) return const SizedBox.shrink();
      return _BarIcon(
        key: Key('quick-$id'),
        icon: c.icon ?? Icons.circle_outlined,
        tooltip:
            '${c.label}${c.shortcutLabel != null ? '  (${c.shortcutLabel})' : ''}',
        active: c.isChecked?.call(ctx) ?? false,
        onTap: c.enabled(ctx) ? () => c.run(ctx) : null,
      );
    }

    final currentLayout = () {
      if (!hasDoc) return TopicLayout.map;
      final t = doc.primary ?? doc.map.root;
      final l = t.layout;
      return l == TopicLayout.inherit ? TopicLayout.map : l;
    }();

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: chromeFill(p),
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      // Mac: Leiste = Titelleiste (Ampelknöpfe, Fenster ziehen).
      child: MacTitleBarArea(
        child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: ws.showStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                children: [
                  const AreoleMark(size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'Areole',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: p.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          for (final m in CommandMenu.bar) _MenuButton(menu: m, ctx: ctx),
          _divider(p),
          quick('edit.undo'),
          quick('edit.redo'),
          _divider(p),
          quick('insert.subtopic', tooltip: 'Unterzweig einfügen'),
          quick('insert.sibling', tooltip: 'Zweig einfügen'),
          const SizedBox(width: 4),
          _LayoutButton(ctx: ctx, current: currentLayout, enabled: hasDoc),
          const SizedBox(width: 4),
          toggle('packing.toggle'),
          // Suchfeld nimmt den freien Platz (höchstens 290), wird in schmalen
          // Fenstern kürzer und zuletzt zum Lupen-Knopf – die Leiste ragt nie
          // aus dem Fenster (Mac: 80 pt für die Ampelknöpfe).
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 290),
                child: _SearchPill(onTap: () => showCommandPalette(ctx)),
              ),
            ),
          ),
          const SizedBox(width: 6),
          quick('view.dark', tooltip: 'Hell/Dunkel umschalten'),
          _BarIcon(
            key: const Key('toggle-sidebar'),
            icon: ws.sidebarOpen
                ? Icons.view_sidebar_rounded
                : Icons.view_sidebar_outlined,
            tooltip: keysText('Seitenleiste (Strg+Umschalt+F1)'),
            active: ws.sidebarOpen,
            onTap: () => ws.sidebarOpen = !ws.sidebarOpen,
          ),
        ],
      ))),
    );
  }

  Widget _divider(AreolePalette p) => Container(
    width: 1,
    height: 20,
    margin: const EdgeInsets.symmetric(horizontal: 8),
    color: p.chromeLine,
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.menu, required this.ctx});
  final CommandMenu menu;
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      menuChildren: buildCommandMenuItems(
        context,
        ctx.workspace.commands.forMenu(menu),
        ctx,
      ),
      builder: (context, controller, _) => _HoverPill(
        key: Key('menu-${menu.name}'),
        active: controller.isOpen,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        child: Text(
          menu.label,
          style: TextStyle(
            fontFamily: kAreoleFont,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: controller.isOpen ? p.accent : p.textBody,
          ),
        ),
      ),
    );
  }
}

class _LayoutButton extends StatelessWidget {
  const _LayoutButton({
    required this.ctx,
    required this.current,
    required this.enabled,
  });
  final CommandContext ctx;
  final TopicLayout current;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cmds = ctx.workspace.commands
        .forMenu(CommandMenu.format)
        .where((c) => c.group == 'Layout')
        .toList();
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      menuChildren: buildCommandMenuItems(context, cmds, ctx),
      builder: (context, controller, _) => Tooltip(
        message: 'Layout der Unterthemen',
        child: _HoverPill(
          key: const Key('layout-button'),
          active: controller.isOpen,
          onTap: enabled
              ? () => controller.isOpen ? controller.close() : controller.open()
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                layoutIcons[current],
                size: 17,
                color: enabled ? p.textBody : p.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                layoutLabels[current] ?? '',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: enabled ? p.textBody : p.textMuted,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.expand_more_rounded, size: 16, color: p.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoverPill extends StatefulWidget {
  const _HoverPill({
    super.key,
    required this.child,
    this.onTap,
    this.active = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final bool active;

  @override
  State<_HoverPill> createState() => _HoverPillState();
}

class _HoverPillState extends State<_HoverPill> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AreoleMotion.fast,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.active
                ? p.accentSoft
                : (_hover && widget.onTap != null
                      ? p.chromeRaised
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(AreoleRadius.m),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.active = false,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: _HoverPill(
        onTap: onTap,
        active: active,
        child: Icon(
          icon,
          size: 18,
          color: onTap == null
              ? p.textMuted.withValues(alpha: 0.45)
              : (active ? p.accent : p.textBody),
        ),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < 150
          ? _BarIcon(
              key: const Key('search-pill'),
              icon: Icons.search_rounded,
              tooltip: keysText('Befehle suchen (Strg+Umschalt+P)'),
              onTap: onTap,
            )
          : _pill(p),
    );
  }

  Widget _pill(AreolePalette p) {
    return Material(
      color: p.chromeRaised,
      borderRadius: BorderRadius.circular(AreoleRadius.m),
      child: InkWell(
        key: const Key('search-pill'),
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            border: Border.all(color: p.chromeLine),
          ),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 16, color: p.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Befehle suchen …',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 12.5,
                    color: p.textMuted,
                  ),
                ),
              ),
              KeyCap(keysText('Strg+Umschalt+P')),
            ],
          ),
        ),
      ),
    );
  }
}
