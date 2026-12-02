// Hauptfenster nach Konzept §2.
//
// Desktop (≥ 600 px): Befehlsleiste oben · Tabs · Fläche + rechte Seitenleiste
// (ein-/ausklappbar) · Statusleiste.
// Handy (< 600 px): kompakte Kopfzeile · Fläche · Befehlsleiste unten
// (Menüs als Bottom-Sheets) · Seitenleiste als Bottom-Sheet.

import 'package:flutter/material.dart';

import '../../canvas/canvas_obstacle.dart';
import '../../canvas/map_canvas.dart';
import '../../canvas/zoom_bar.dart';
import '../../design/areole_menu.dart';
import '../../design/areole_sheet.dart';
import '../../design/areole_theme.dart';
import '../../design/brand_mark.dart';
import '../../design/mac_chrome.dart';
import '../../design/tokens.dart';
import '../../layout/map_layout.dart';
import '../mobile/mobile_context_sheet.dart';
import 'command_bar.dart';
import 'command_palette.dart';
import 'commands.dart';
import 'mobile_command_sheet.dart';
import 'sidebar.dart';
import 'start_screen.dart';
import 'status_bar.dart';
import 'tab_strip.dart';
import 'workspace.dart';

export '../../design/areole_menu.dart' show kMobileBreakpoint, useMobileLayout;

class AreoleShell extends StatefulWidget {
  const AreoleShell({super.key, required this.workspace});
  final Workspace workspace;

  @override
  State<AreoleShell> createState() => _AreoleShellState();
}

class _AreoleShellState extends State<AreoleShell> {
  final Map<OpenMap, GlobalKey<MapCanvasState>> _canvasKeys = {};
  final FocusNode _shellFocus = FocusNode(debugLabel: 'Shell');

  /// Bildschirmtastatur offen (Handy): untere Befehlsleiste ausblenden.
  bool _keyboardOpen = false;

  Workspace get ws => widget.workspace;

  @override
  void initState() {
    super.initState();
    ws.showContextMenuAtSelection = _contextMenuAtSelection;
  }

  /// Umschalt+F10 / Menütaste: Kontextmenü am gewählten Zweig (sonst mitten
  /// auf der Fläche).
  void _contextMenuAtSelection(BuildContext context) {
    final tab = ws.current;
    if (tab == null) return;
    final render =
        _canvasKeys[tab]?.currentContext?.findRenderObject() as RenderBox?;
    if (render == null || !render.attached) return;
    final id = tab.document.primaryId;
    final box = id == null ? null : tab.canvas.layout[id];
    final local = box == null
        ? render.size.center(Offset.zero)
        : tab.canvas.viewport.toScreen(box.shapeRect.bottomCenter) +
            const Offset(0, 4);
    _contextMenu(context, render.localToGlobal(local), box);
  }

  @override
  void dispose() {
    _shellFocus.dispose();
    super.dispose();
  }

  CommandContext _ctx(BuildContext context) => CommandContext(ws, context);

  KeyEventResult _onCanvasKey(BuildContext context, KeyEvent e) =>
      ws.commands.handleKey(e, _ctx(context), canvasFocused: true);

  KeyEventResult _onShellKey(BuildContext context, KeyEvent e) =>
      ws.commands.handleKey(e, _ctx(context), canvasFocused: false);

  Future<void> _contextMenu(
    BuildContext context,
    Offset global,
    TopicBox? box,
  ) async {
    final ctx = _ctx(context);
    final cmds = ws.commands.contextMenu.where(
      (c) => box != null || c.menu != CommandMenu.edit || c.id == 'edit.paste',
    );
    // Handy (Langdruck): Bottom-Sheet mit großen Schnellaktionen.
    if (useMobileLayout(MediaQuery.sizeOf(context))) {
      await showMobileContextSheet(
        context,
        ctx,
        cmds.toList(),
        title: box?.topic.text,
      );
      return;
    }
    final chosen = await showAreoleMenu<AreoleCommand>(
      context,
      at: global,
      items: [
        for (final c in cmds)
          AreoleMenuItem(
            value: c,
            label: c.label,
            icon: c.icon ?? c.menu.icon,
            enabled: c.enabled(ctx),
            shortcut: c.shortcutLabel,
          ),
      ],
    );
    if (chosen != null) await chosen.run(ctx);
  }

  Widget _canvas(BuildContext context, OpenMap tab, {required bool mobile}) {
    final key = _canvasKeys.putIfAbsent(tab, () => GlobalKey<MapCanvasState>());
    _canvasKeys.removeWhere((k, _) => !ws.tabs.contains(k));
    final banners = [
      for (final b in ws.canvasBanners) ?b(context, tab),
    ];
    return Stack(
      children: [
        Positioned.fill(
          child: MapCanvas(
            key: key,
            controller: tab.canvas,
            imageResolver: ws.imageResolverFor?.call(tab),
            onKeyEvent: (e) => _onCanvasKey(context, e),
            onContextMenu: (g, b) => _contextMenu(context, g, b),
          ),
        ),
        Positioned(
          right: mobile ? null : 16,
          left: mobile ? 12 : null,
          bottom: mobile ? 12 : 16,
          child: CanvasObstacle(
            controller: tab.canvas,
            child: ZoomBar(controller: tab.canvas, compact: mobile),
          ),
        ),
        // Im Abhak-Modus fügt man nichts ein – dann kein „+".
        if (mobile &&
            !(ws.commands['packing.toggle']?.isChecked?.call(_ctx(context)) ??
                false))
          Positioned(
            right: 14,
            bottom: 12,
            child: CanvasObstacle(
              controller: tab.canvas,
              child: _AddFab(ctx: _ctx(context)),
            ),
          ),
        // Ebenen der Features (z. B. Abhak-Modus) über allem.
        for (final overlay in ws.canvasOverlays)
          overlay(context, _ctx(context), tab, mobile),
        if (banners.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: CanvasObstacle(
              controller: tab.canvas,
              child: Column(mainAxisSize: MainAxisSize.min, children: banners),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([ws, ws.commands, ws.views]),
      builder: (context, _) {
        final mobile = useMobileLayout(MediaQuery.sizeOf(context));
        // Außerhalb des Scaffolds lesen – im Body sind die Insets entfernt.
        _keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
        return Focus(
          focusNode: _shellFocus,
          onKeyEvent: (_, e) => _onShellKey(context, e),
          child: Scaffold(
            // Mac: Leisten durchscheinend über der Vibrancy des Fensters
            // (mac_chrome.dart); der Inhalt bekommt seine Fläche selbst.
            backgroundColor: macChrome ? const Color(0x00000000) : null,
            body: SafeArea(
              child: Builder(
                builder: (context) => mobile
                    ? _opaque(context, _mobile(context))
                    : _desktop(context),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, {required bool mobile}) {
    final tab = ws.current;
    if (ws.showingStart || tab == null) return StartScreen(ctx: _ctx(context));
    return KeyedSubtree(
      key: ObjectKey(tab),
      // Aktive Ansicht (Map, Gliederung …) samt Leisten aus der Registry.
      child: ws.views.buildBody(
        context,
        _ctx(context),
        tab,
        mapView: _canvas(context, tab, mobile: mobile),
      ),
    );
  }

  /// Mac: deckende Fläche unter Inhalten, deren Hintergrund sonst der
  /// (dort durchsichtige) Scaffold liefert.
  Widget _opaque(BuildContext context, Widget child) => macChrome
      ? ColoredBox(color: context.palette.chrome, child: child)
      : child;

  Widget _desktop(BuildContext context) {
    final ctx = _ctx(context);
    final showSidebar = ws.sidebarOpen && !ws.showingStart;
    return Column(
      children: [
        CommandBar(ctx: ctx),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _opaque(context, _body(context, mobile: false)),
              ),
              AnimatedSize(
                duration: AreoleMotion.normal,
                curve: Curves.easeOutCubic,
                alignment: Alignment.centerLeft,
                child: showSidebar
                    ? SidebarFrame(ctx: ctx)
                    : const SizedBox(width: 0),
              ),
            ],
          ),
        ),
        TabStrip(ctx: ctx),
        StatusBar(ctx: ctx),
      ],
    );
  }

  Widget _mobile(BuildContext context) {
    final ctx = _ctx(context);
    final p = context.palette;
    final tab = ws.current;
    return Column(
      children: [
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: p.chrome,
            border: Border(bottom: BorderSide(color: p.chromeLine)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Startseite',
                onPressed: ws.showStart,
                icon: const AreoleMark(size: 24),
              ),
              Expanded(
                child: InkWell(
                  key: const Key('mobile-maps'),
                  borderRadius: BorderRadius.circular(AreoleRadius.m),
                  onTap: () => _showMapsSheet(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            ws.showingStart || tab == null
                                ? 'Areole'
                                : tab.document.title,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: kAreoleFont,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: p.text,
                            ),
                          ),
                        ),
                        if (tab != null &&
                            tab.document.dirty &&
                            !ws.showingStart)
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(left: 6),
                            decoration: BoxDecoration(
                              color: p.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 18,
                          color: p.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (ws.commands['packing.toggle'] case final packing?
                  when !ws.showingStart)
                IconButton(
                  key: const Key('mobile-packing'),
                  tooltip: packing.label,
                  isSelected: packing.isChecked?.call(ctx) ?? false,
                  onPressed: () => packing.run(ctx),
                  icon: Icon(packing.icon, color: p.textBody),
                  selectedIcon: Icon(packing.icon, color: p.accent),
                ),
              IconButton(
                tooltip: 'Befehle suchen',
                onPressed: () => showCommandPalette(ctx),
                icon: Icon(Icons.search_rounded, color: p.textBody),
              ),
              IconButton(
                key: const Key('mobile-properties'),
                tooltip: 'Eigenschaften',
                onPressed: ws.showingStart
                    ? null
                    : () => _showSidebarSheet(context),
                icon: Icon(Icons.tune_rounded, color: p.textBody),
              ),
            ],
          ),
        ),
        // Handy quer: Menüs als schmale Leiste links (Höhe ist knapp).
        if (MediaQuery.sizeOf(context).width >= kMobileBreakpoint)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_keyboardOpen) _MobileCommandBar(ctx: ctx, vertical: true),
                Expanded(child: _body(context, mobile: true)),
              ],
            ),
          )
        else ...[
          Expanded(child: _body(context, mobile: true)),
          // Bei offener Bildschirmtastatur Platz für die Map (Editor bleibt sichtbar).
          if (!_keyboardOpen) _MobileCommandBar(ctx: ctx),
        ],
      ],
    );
  }

  void _showSidebarSheet(BuildContext context) {
    showAreoleSheet<void>(
      context: context,
      heightFactor: 0.6,
      builder: (sheetContext) => SidebarContent(
        ctx: CommandContext(ws, context),
        onClose: () => Navigator.pop(sheetContext),
      ),
    );
  }

  void _showMapsSheet(BuildContext context) {
    final p = context.palette;
    showAreoleSheet<void>(
      context: context,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          for (var i = 0; i < ws.tabs.length; i++)
            ListTile(
              leading: const AreoleMark(size: 22),
              title: Text(ws.tabs[i].document.title),
              trailing: i == ws.activeIndex && !ws.showingStart
                  ? Icon(Icons.check_rounded, color: p.accent)
                  : null,
              onTap: () {
                Navigator.pop(sheetContext);
                ws.activate(i);
              },
            ),
          ListTile(
            leading: Icon(Icons.add_rounded, color: p.accent),
            title: const Text('Neue Map'),
            onTap: () {
              Navigator.pop(sheetContext);
                ws.newMap();
            },
          ),
        ],
      ),
    );
  }
}

class _AddFab extends StatelessWidget {
  const _AddFab({required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final cmd = ctx.workspace.commands['insert.subtopic'];
    return Material(
      color: AreoleColors.signal,
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        key: const Key('fab-subtopic'),
        customBorder: const CircleBorder(),
        onTap: cmd == null ? null : () => cmd.run(ctx),
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AreoleColors.signal.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: const Icon(
            Icons.add_rounded,
            color: AreoleColors.white,
            size: 26,
          ),
        ),
      ),
    );
  }
}

/// Untere Befehlsleiste (Handy): sechs Menüs, je ein Bottom-Sheet.
class _MobileCommandBar extends StatelessWidget {
  const _MobileCommandBar({required this.ctx, this.vertical = false});
  final CommandContext ctx;

  /// Senkrecht links (Handy quer) statt unten.
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: vertical ? null : 60,
      width: vertical ? 76 : null,
      decoration: BoxDecoration(
        color: p.chrome,
        border: vertical
            ? Border(right: BorderSide(color: p.chromeLine))
            : Border(top: BorderSide(color: p.chromeLine)),
      ),
      child: Flex(
        direction: vertical ? Axis.vertical : Axis.horizontal,
        children: [
          for (final m in CommandMenu.bar)
            Expanded(
              child: InkWell(
                key: Key('mobile-menu-${m.name}'),
                onTap: () => _open(context, m),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(m.icon, size: 21, color: p.textBody),
                    const SizedBox(height: 3),
                    Text(
                      m.label,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: p.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _open(BuildContext context, CommandMenu m) =>
      showMobileCommandSheet(context, ctx, m);
}
