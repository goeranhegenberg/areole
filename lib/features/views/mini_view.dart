// Mini-Ansicht wie Referenz 17 (Ansicht → Zoom → Mini-Ansicht): kleines
// Übersichtsfenster mit einer vereinfachten Version der Map und einem
// Rahmen um den sichtbaren Bereich. Klicken oder Ziehen im Fenster
// verschiebt die Map-Fläche dorthin; das Fenster lässt sich zuklappen.
// Optik INTSODE (schwebende Karte unten links, Rahmen Signalblau).

import 'package:flutter/material.dart';

import '../../canvas/canvas_controller.dart';
import '../../canvas/canvas_obstacle.dart';
import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/workspace.dart';
import 'map_thumbnail.dart';

/// Zustand der Mini-Ansicht je Map (eingeblendet, zugeklappt).
class MiniViewState extends ChangeNotifier {
  MiniViewState._();

  static final Expando<MiniViewState> _all = Expando('MiniViewState');
  static MiniViewState of(OpenMap tab) => _all[tab] ??= MiniViewState._();

  bool _visible = false;
  bool get visible => _visible;
  set visible(bool v) {
    if (v == _visible) return;
    _visible = v;
    notifyListeners();
  }

  bool _collapsed = false;
  bool get collapsed => _collapsed;
  set collapsed(bool v) {
    if (v == _collapsed) return;
    _collapsed = v;
    notifyListeners();
  }
}

/// Schwebendes Fenster „Mini-Ansicht" über der Map-Fläche von [tab].
class MiniView extends StatelessWidget {
  const MiniView({super.key, required this.tab, this.compact = false});
  final OpenMap tab;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = MiniViewState.of(tab);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        if (!s.visible) return const SizedBox.shrink();
        final p = context.palette;
        final w = compact ? 168.0 : 232.0;
        final h = compact ? 112.0 : 150.0;
        return CanvasObstacle(
          controller: tab.canvas,
          child: Material(
            key: const Key('mini-view'),
            color: p.chrome,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AreoleRadius.l),
              side: BorderSide(color: p.chromeLine),
            ),
            shadowColor: Colors.black26,
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: w,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 26,
                    padding: const EdgeInsets.only(left: 10),
                    decoration: BoxDecoration(
                      border: s.collapsed
                          ? null
                          : Border(bottom: BorderSide(color: p.chromeLine)),
                    ),
                    child: Row(
                      children: [
                        Text(
                          'Mini-Ansicht',
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: p.textBody,
                          ),
                        ),
                        const Spacer(),
                        _HeadButton(
                          key: const Key('mini-view-collapse'),
                          icon: s.collapsed
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          tip: s.collapsed ? 'Erweitern' : 'Reduzieren',
                          onTap: () => s.collapsed = !s.collapsed,
                        ),
                        _HeadButton(
                          key: const Key('mini-view-close'),
                          icon: Icons.close_rounded,
                          tip: 'Mini-Ansicht ausblenden',
                          onTap: () => s.visible = false,
                        ),
                      ],
                    ),
                  ),
                  if (!s.collapsed)
                    SizedBox(
                      height: h,
                      child: _MiniMap(controller: tab.canvas),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HeadButton extends StatelessWidget {
  const _HeadButton({
    super.key,
    required this.icon,
    required this.tip,
    required this.onTap,
  });
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tip,
    child: InkResponse(
      onTap: onTap,
      radius: 13,
      child: SizedBox(
        width: 26,
        height: 26,
        child: Icon(icon, size: 16, color: context.palette.textMuted),
      ),
    ),
  );
}

class _MiniMap extends StatelessWidget {
  const _MiniMap({required this.controller});
  final MapCanvasController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    // Zwei Ebenen: die Map-Miniatur hängt nur am Controller (neues Layout)
    // und zeichnet beim Verschieben nicht neu, der Sichtrahmen samt Bedienung
    // folgt der Ansicht.
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        return Stack(
          children: [
            RepaintBoundary(
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) => CustomPaint(
                  size: size,
                  isComplex: true,
                  painter: MapThumbnailPainter(
                    layout: c.layout,
                    palette: context.palette,
                  ),
                ),
              ),
            ),
            ListenableBuilder(
              listenable: Listenable.merge([c, c.viewport]),
              builder: (context, _) {
                final t = ThumbnailTransform.of(c.layout, size);
                void jump(Offset local) {
                  if (t == null) return;
                  c.viewport.centerOn(t.toMap(local));
                }

                return GestureDetector(
                  key: const Key('mini-view-map'),
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => jump(d.localPosition),
                  onPanStart: (d) => jump(d.localPosition),
                  onPanUpdate: (d) => jump(d.localPosition),
                  child: CustomPaint(
                    size: size,
                    painter: t == null
                        ? null
                        : ThumbnailFramePainter(
                            transform: t,
                            visible: c.viewport.visibleMapRect,
                          ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
