// Tabs für mehrere offene Maps (Referenz: Arbeitsmappen-Register).
//
// Klick aktiviert, Mittelklick schließt, Ziehen sortiert um (Einfügestrich in
// Signalblau), Rechtsklick öffnet das Kontextmenü wie in der Referenz:
// Speichern · Drucken · Schließen · Alle anderen schließen · Als Link
// kopieren (Pfad) · Im Explorer anzeigen · Filter entfernen.

import 'dart:io' show Platform, Process;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_menu.dart';
import '../../design/areole_theme.dart';
import '../../design/mac_chrome.dart';
import '../../design/tokens.dart';
import 'commands.dart';
import 'core_commands.dart';
import 'workspace.dart';

/// Einträge des Tab-Kontextmenüs.
enum TabMenuAction {
  save('Speichern', Icons.save_outlined),
  saveAs('Speichern unter …', Icons.save_as_outlined),
  print('Drucken …', Icons.print_outlined),
  close('Schließen', Icons.close_rounded),
  closeOthers('Alle anderen schließen', Icons.tab_unselected_rounded),
  copyPath('Als Link kopieren (Pfad)', Icons.link_rounded),
  reveal('Im Explorer anzeigen', Icons.folder_open_outlined),
  clearFilter('Filter entfernen', Icons.filter_alt_off_outlined);

  const TabMenuAction(this._label, this.icon);
  final String _label;
  final IconData icon;

  /// Menütext; auf dem Mac heißt der Dateimanager Finder.
  String get label => this == reveal && !kIsWeb && Platform.isMacOS
      ? 'Im Finder zeigen'
      : _label;
}

/// Ordner der Map im Dateimanager zeigen (Windows: Datei markiert).
Future<void> revealInFileManager(String path) async {
  if (kIsWeb) return;
  if (Platform.isWindows) {
    await Process.run('explorer.exe', ['/select,', path]);
  } else if (Platform.isMacOS) {
    await Process.run('open', ['-R', path]);
  } else if (Platform.isLinux) {
    final slash = path.lastIndexOf('/');
    await Process.run('xdg-open', [
      slash > 0 ? path.substring(0, slash) : path,
    ]);
  }
}

/// Kann dieses Gerät Dateien im Dateimanager zeigen?
bool get canRevealFiles =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

/// Führt [a] für den Tab [index] aus (Befehle wirken auf die aktive Map,
/// deshalb wird der Tab vorher aktiviert).
Future<void> runTabAction(
  CommandContext ctx,
  int index,
  TabMenuAction a,
) async {
  final ws = ctx.workspace;
  if (index < 0 || index >= ws.tabs.length) return;
  final doc = ws.tabs[index].document;
  Future<void> command(String id) async {
    ws.activate(ws.tabs.indexWhere((t) => t.document == doc));
    await ws.commands[id]?.run(ctx);
  }

  switch (a) {
    case TabMenuAction.save:
      await command('file.save');
    case TabMenuAction.saveAs:
      await command('file.saveAs');
    case TabMenuAction.print:
      await command('file.print');
    case TabMenuAction.close:
      await closeTabWithConfirm(ctx, index);
    case TabMenuAction.closeOthers:
      final others = [
        for (final t in ws.tabs)
          if (t.document != doc) t,
      ];
      for (final other in others) {
        final i = ws.tabs.indexOf(other);
        if (i < 0) continue;
        await closeTabWithConfirm(ctx, i);
        // Abgebrochen: die übrigen bleiben offen.
        if (ws.tabs.contains(other)) break;
      }
      final i = ws.tabs.indexWhere((t) => t.document == doc);
      if (i >= 0) ws.activate(i);
    case TabMenuAction.copyPath:
      final path = doc.path;
      if (path == null) return;
      await Clipboard.setData(ClipboardData(text: path));
      ctx.toast('Pfad kopiert: $path');
    case TabMenuAction.reveal:
      final path = doc.path;
      if (path != null) await revealInFileManager(path);
    case TabMenuAction.clearFilter:
      await command('filter.clear');
  }
}

/// Welche Einträge für den Tab [index] gelten.
Set<TabMenuAction> tabMenuEnabled(Workspace ws, int index) {
  final doc = ws.tabs[index].document;
  final hasPath = doc.path != null;
  return {
    TabMenuAction.save,
    TabMenuAction.saveAs,
    TabMenuAction.print,
    TabMenuAction.close,
    if (ws.tabs.length > 1) TabMenuAction.closeOthers,
    if (hasPath) TabMenuAction.copyPath,
    if (hasPath && canRevealFiles) TabMenuAction.reveal,
    if (doc.map.allTopics.any((t) => t.hidden || t.faded))
      TabMenuAction.clearFilter,
  };
}

Future<void> _tabMenu(CommandContext ctx, int index, Offset global) async {
  final enabled = tabMenuEnabled(ctx.workspace, index);
  final chosen = await showAreoleMenu<TabMenuAction>(
    ctx.context,
    at: global,
    items: [
      for (final a in TabMenuAction.values)
        AreoleMenuItem(
          key: Key('tab-menu-${a.name}'),
          value: a,
          label: a.label,
          icon: a.icon,
          enabled: enabled.contains(a),
          dividerBefore: a == TabMenuAction.close ||
              a == TabMenuAction.copyPath ||
              a == TabMenuAction.clearFilter,
        ),
    ],
  );
  if (chosen != null) await runTabAction(ctx, index, chosen);
}

class TabStrip extends StatelessWidget {
  const TabStrip({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ws = ctx.workspace;
    // Wie in der Referenz („Arbeitsmappen-Register") unter der Map-Fläche;
    // Doppelklick auf freie Fläche der Leiste = neue Map.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: ws.newMap,
      child: Container(
        height: 38,
        decoration: BoxDecoration(
          color: macChrome ? chromeFill(p) : p.chromeRaised,
          border: Border(top: BorderSide(color: p.chromeLine)),
        ),
        padding: const EdgeInsets.only(left: 8, bottom: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StartTab(active: ws.showingStart, onTap: ws.showStart),
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: ws.tabs.length + 1,
                itemBuilder: (context, i) {
                  if (i == ws.tabs.length) {
                    return Padding(
                      padding: const EdgeInsets.only(left: 4, top: 4),
                      child: Tooltip(
                        message: keysText('Neue Map (Strg+N)'),
                        child: InkResponse(
                          key: const Key('tab-new'),
                          radius: 16,
                          onTap: ws.newMap,
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: Icon(
                              Icons.add_rounded,
                              size: 18,
                              color: p.textMuted,
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                  final tab = ws.tabs[i];
                  return _ReorderableTab(
                    index: i,
                    onMove: ws.moveTab,
                    child: _MapTab(
                      key: Key('tab-$i'),
                      title: tab.document.title,
                      format: tab.document.fileExtension,
                      dirty: tab.document.dirty,
                      active: !ws.showingStart && i == ws.activeIndex,
                      onTap: () => ws.activate(i),
                      onClose: () => closeTabWithConfirm(ctx, i),
                      onMenu: (g) => _tabMenu(ctx, i, g),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartTab extends StatelessWidget {
  const _StartTab({required this.active, required this.onTap});
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: 'Startseite',
      child: GestureDetector(
        key: const Key('tab-start'),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 33,
          margin: const EdgeInsets.only(right: 2),
          decoration: BoxDecoration(
            color: active ? p.chrome : Colors.transparent,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(8),
            ),
          ),
          child: Icon(
            Icons.home_outlined,
            size: 17,
            color: active ? p.accent : p.textMuted,
          ),
        ),
      ),
    );
  }
}

class _MapTab extends StatefulWidget {
  const _MapTab({
    super.key,
    required this.title,
    this.format = '',
    required this.dirty,
    required this.active,
    required this.onTap,
    required this.onClose,
    this.onMenu,
  });

  final String title;

  /// Endung der Datei (zeigt das Format, z. B. „xmind"); leer = neue Map.
  final String format;
  final bool dirty;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onClose;

  /// Rechtsklick (bzw. Langdruck): Kontextmenü an der Stelle (global).
  final ValueChanged<Offset>? onMenu;

  @override
  State<_MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<_MapTab> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final active = widget.active;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onTertiaryTapUp: (_) => widget.onClose(),
        onSecondaryTapUp: (d) => widget.onMenu?.call(d.globalPosition),
        child: Container(
          constraints: const BoxConstraints(minWidth: 120, maxWidth: 230),
          height: 33,
          margin: const EdgeInsets.only(right: 2),
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: BoxDecoration(
            color: active
                ? p.chrome
                : (_hover
                      ? p.chrome.withValues(alpha: 0.5)
                      : Colors.transparent),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(8),
            ),
            // Aktiver Tab: Signalblau-Kante oben (als Schatten, da Border +
            // Radius einheitliche Seiten verlangt).
            boxShadow: active
                ? [
                    BoxShadow(
                      color: p.accent,
                      offset: const Offset(0, 2),
                      spreadRadius: 0,
                      blurRadius: 0,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  widget.title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? p.text : p.textMuted,
                  ),
                ),
              ),
              if (widget.format.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Text(
                    '.${widget.format}',
                    key: Key('tab-format-${widget.format}'),
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 11,
                      color: p.textMuted,
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              SizedBox(
                width: 20,
                height: 20,
                child: (_hover || (!widget.dirty && active))
                    ? InkResponse(
                        radius: 12,
                        onTap: widget.onClose,
                        child: Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: p.textMuted,
                        ),
                      )
                    : widget.dirty
                    ? Center(
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tab zum Umsortieren: ziehen und auf einem anderen Tab loslassen; der
/// signalblaue Strich zeigt, wo er landet (vor bzw. nach dem Ziel).
class _ReorderableTab extends StatefulWidget {
  const _ReorderableTab({
    required this.index,
    required this.onMove,
    required this.child,
  });

  final int index;
  final void Function(int from, int to) onMove;
  final Widget child;

  @override
  State<_ReorderableTab> createState() => _ReorderableTabState();
}

class _ReorderableTabState extends State<_ReorderableTab> {
  /// Einfügestrich vor (true) bzw. nach (false) diesem Tab, null = keiner.
  bool? _before;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tab = Draggable<int>(
      data: widget.index,
      axis: Axis.horizontal,
      // Position = Zeiger: der Einfügestrich folgt der Maus, nicht der Kante.
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Transform.translate(
        offset: const Offset(-40, -16),
        child: Opacity(
          opacity: 0.85,
          child: Material(color: Colors.transparent, child: widget.child),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: widget.child),
      child: widget.child,
    );
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != widget.index,
      onMove: (d) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null) return;
        // d.offset = Zeigerposition (pointerDragAnchorStrategy).
        final local = box.globalToLocal(d.offset);
        final before = local.dx < box.size.width / 2;
        if (before != _before) setState(() => _before = before);
      },
      onLeave: (_) => setState(() => _before = null),
      onAcceptWithDetails: (d) {
        final before = _before ?? true;
        setState(() => _before = null);
        var to = before ? widget.index : widget.index + 1;
        if (d.data < to) to--;
        widget.onMove(d.data, to);
      },
      builder: (context, candidates, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          tab,
          if (candidates.isNotEmpty && _before != null)
            Positioned(
              top: 4,
              bottom: 6,
              left: _before! ? -2 : null,
              right: _before! ? null : 0,
              child: Container(
                key: const Key('tab-drop-marker'),
                width: 3,
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
