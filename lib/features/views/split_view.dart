// „Fenster teilen" wie Referenz 17 (Ansicht → Fenster → Aufteilen bzw.
// Rechtsklick auf das Map-Register → Map aufteilen): zwei Ansichten derselben
// Map übereinander oder nebeneinander, mit verschiebbarem Trennbalken. Der
// zweite Bereich zeigt eine eigene Map-Fläche (eigener Zoom und Ausschnitt)
// oder eine andere Dokumentansicht (z. B. Gliederung). Beide bleiben synchron,
// weil sie dasselbe Dokument zeigen. Sitzungszustand je Map (die Referenz
// speichert die Teilung nicht mit der Map).

import 'package:flutter/material.dart';

import '../../canvas/canvas_controller.dart';
import '../../canvas/map_canvas.dart';
import '../../canvas/zoom_bar.dart';
import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'map_view_state.dart';
import 'projection.dart';
import 'view_registry.dart';

/// Ausrichtung der Teilung: [horizontal] = Trennbalken waagerecht
/// (Bereiche übereinander), [vertical] = nebeneinander.
enum SplitMode { none, horizontal, vertical }

class SplitViewState extends ChangeNotifier {
  SplitViewState._(this.tab);

  static final Expando<SplitViewState> _all = Expando('SplitViewState');
  static SplitViewState of(OpenMap tab) => _all[tab] ??= SplitViewState._(tab);

  /// Ist [tab] geteilt? (ohne einen Zustand anzulegen)
  static bool isSplit(OpenMap tab) =>
      (_all[tab]?.mode ?? SplitMode.none) != SplitMode.none;

  final OpenMap tab;

  SplitMode _mode = SplitMode.none;
  SplitMode get mode => _mode;

  /// Anteil des ersten Bereichs (0,15 … 0,85).
  double ratio = 0.5;

  /// Ansicht des zweiten Bereichs (Standard: Map).
  String secondViewId = ViewRegistry.mapId;

  /// 0 = erster, 1 = zweiter Bereich zuletzt benutzt (dort der Editor).
  int _active = 0;
  int get activePane => _active;

  MapCanvasController? _second;

  /// Map-Fläche des zweiten Bereichs (eigener Zoom/Ausschnitt).
  MapCanvasController get secondCanvas {
    final c = _second;
    if (c != null) return c;
    final view = MapViewState.of(tab);
    return _second = MapCanvasController(document: tab.document)
      ..projection = ((m) => projectMap(m, elements: m.views.visibility))
      ..opacityOf = view.opacityOf
      ..showsEditor = false;
  }

  void split(SplitMode m) {
    if (m == _mode) return;
    _mode = m;
    if (m == SplitMode.none) {
      _setActive(0);
      final old = _second;
      _second = null;
      // Erst nach dem Abbau der Fläche freigeben.
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    }
    notifyListeners();
  }

  void setRatio(double r) {
    ratio = r.clamp(0.15, 0.85);
    notifyListeners();
  }

  void showInSecond(String viewId) {
    if (viewId == secondViewId) return;
    secondViewId = viewId;
    notifyListeners();
  }

  void _setActive(int pane) {
    _active = pane;
    tab.canvas.showsEditor = pane == 0;
    _second?.showsEditor = pane == 1;
  }

  /// Ein Bereich wurde angeklickt: dort erscheint der Inline-Editor.
  void activate(int pane) {
    if (pane == _active) return;
    final editing = tab.document.editingId != null;
    if (editing) tab.document.commitEdit();
    _setActive(pane);
    notifyListeners();
  }
}

/// Hüllt den Rumpf der Map in die Teilung (Anschluss in [ViewRegistry]).
Widget splitBody(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  Widget body,
) {
  final s = SplitViewState.of(tab);
  return ListenableBuilder(
    listenable: s,
    builder: (context, _) {
      if (s.mode == SplitMode.none) return body;
      return LayoutBuilder(
        builder: (context, c) {
          // Schmal (Handy): immer übereinander.
          final vertical =
              s.mode == SplitMode.vertical && c.maxWidth >= 640;
          final total = vertical ? c.maxWidth : c.maxHeight;
          const bar = 7.0;
          final first = (total - bar) * s.ratio;
          final p = context.palette;
          final divider = MouseRegion(
            cursor: vertical
                ? SystemMouseCursors.resizeColumn
                : SystemMouseCursors.resizeRow,
            child: GestureDetector(
              key: const Key('split-divider'),
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => s.setRatio(
                (first + (vertical ? d.delta.dx : d.delta.dy)) /
                    (total - bar),
              ),
              child: Container(
                width: vertical ? bar : null,
                height: vertical ? null : bar,
                color: p.chrome,
                alignment: Alignment.center,
                child: Container(
                  width: vertical ? 1 : 28,
                  height: vertical ? 28 : 1,
                  decoration: BoxDecoration(
                    color: p.textMuted.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
          );
          final line = Container(
            width: vertical ? 1 : null,
            height: vertical ? null : 1,
            color: p.chromeLine,
          );
          Widget pane(int i, Widget child) => Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => s.activate(i),
            child: child,
          );
          final children = [
            SizedBox(
              width: vertical ? first : null,
              height: vertical ? null : first,
              child: pane(0, body),
            ),
            line,
            divider,
            line,
            Expanded(
              child: pane(1, _SecondPane(ctx: ctx, tab: tab, state: s)),
            ),
          ];
          return vertical
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                );
        },
      );
    },
  );
}

class _SecondPane extends StatelessWidget {
  const _SecondPane({required this.ctx, required this.tab, required this.state});
  final CommandContext ctx;
  final OpenMap tab;
  final SplitViewState state;

  @override
  Widget build(BuildContext context) {
    final ws = ctx.workspace;
    final views = [
      for (final v in ws.views.views)
        if (v.id == ViewRegistry.mapId || v.builder != null) v,
    ];
    final current = views.any((v) => v.id == state.secondViewId)
        ? state.secondViewId
        : ViewRegistry.mapId;
    final Widget content;
    if (current == ViewRegistry.mapId) {
      final c = state.secondCanvas;
      content = Stack(
        children: [
          Positioned.fill(
            child: MapCanvas(
              key: ObjectKey(c),
              controller: c,
              autofocus: false,
              imageResolver: ws.imageResolverFor?.call(tab),
              onKeyEvent: (e) =>
                  ws.commands.handleKey(e, ctx, canvasFocused: true),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: ZoomBar(controller: c, compact: true),
          ),
        ],
      );
    } else {
      content = KeyedSubtree(
        key: ValueKey('split-$current'),
        child: ws.views[current]!.builder!(context, ctx, tab),
      );
    }
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 30,
          padding: const EdgeInsets.only(left: 10, right: 4),
          decoration: BoxDecoration(
            color: p.chrome,
            border: Border(bottom: BorderSide(color: p.chromeLine)),
          ),
          child: Row(
            children: [
              Icon(Icons.splitscreen_outlined, size: 14, color: p.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final v in views)
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: _PaneTab(
                            key: Key('split-view-${v.id}'),
                            label: v.label,
                            icon: v.icon,
                            on: v.id == current,
                            onTap: () => state.showInSecond(v.id),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: const Key('split-close'),
                tooltip: 'Teilung aufheben',
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                onPressed: () => state.split(SplitMode.none),
                icon: Icon(Icons.close_rounded, color: p.textMuted),
              ),
            ],
          ),
        ),
        Expanded(child: content),
      ],
    );
  }
}

class _PaneTab extends StatelessWidget {
  const _PaneTab({
    super.key,
    required this.label,
    required this.icon,
    required this.on,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AreoleRadius.s),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: on ? p.accentSoft : null,
          borderRadius: BorderRadius.circular(AreoleRadius.s),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: on ? p.accent : p.textMuted),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11.5,
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                color: on ? p.text : p.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
