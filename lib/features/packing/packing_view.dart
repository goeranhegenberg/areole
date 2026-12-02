// Oberfläche des Abhak-Modus: Kopfzeile über der Map (gesamt + je
// Hauptzweig, „nur Offenes", Map/Liste, Zurücksetzen, Fertig) und die
// Checklisten-Ansicht für das Handy (große Zeilen, ein Tipp = ein Haken).

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../canvas/canvas_obstacle.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../../model/task_rollup.dart';
import '../markers/panel_kit.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'packing_mode.dart';

/// Ebene über der Fläche (registriert als `CanvasOverlayBuilder`).
Widget packingOverlay(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  bool mobile,
) => Positioned.fill(
  child: _PackingOverlay(
    key: ObjectKey(tab),
    ctx: ctx,
    tab: tab,
    mobile: mobile,
  ),
);

class _PackingOverlay extends StatefulWidget {
  const _PackingOverlay({
    super.key,
    required this.ctx,
    required this.tab,
    required this.mobile,
  });
  final CommandContext ctx;
  final OpenMap tab;
  final bool mobile;

  @override
  State<_PackingOverlay> createState() => _PackingOverlayState();
}

class _PackingOverlayState extends State<_PackingOverlay> {
  final _listKey = GlobalKey<PackingListState>();

  @override
  Widget build(BuildContext context) {
    final mode = PackingMode.of(widget.tab);
    return ListenableBuilder(
      listenable: Listenable.merge([mode, widget.tab.document]),
      builder: (context, _) {
        if (!mode.active) return const SizedBox.shrink();
        final header = PackingHeader(
          mode: mode,
          ctx: widget.ctx,
          mobile: widget.mobile,
          onBranch: (id) {
            if (mode.listView) {
              _listKey.currentState?.scrollTo(id);
            } else {
              widget.tab.canvas.centerOnTopic(id);
            }
          },
        );
        final column = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.mobile)
              CanvasObstacle(controller: widget.tab.canvas, child: header)
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    // Einpassen hält die Kopfzeile frei.
                    child: CanvasObstacle(
                      controller: widget.tab.canvas,
                      child: header,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: mode.listView
                  ? PackingList(
                      key: _listKey,
                      mode: mode,
                      mobile: widget.mobile,
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
        // Als Liste deckt die Ebene die Map ganz ab.
        return mode.listView
            ? ColoredBox(color: context.palette.canvas, child: column)
            : column;
      },
    );
  }
}

// ---------------------------------------------------------------- Ringe

/// Fortschrittsring mit optionaler Prozentzahl in der Mitte.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.percent,
    this.size = 34,
    this.stroke,
    this.showText = true,
  });
  final int percent;
  final double size;
  final double? stroke;
  final bool showText;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = percent >= 100;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(
          percent: percent,
          track: p.isDark ? AreoleColors.inkLine : AreoleColors.line,
          accent: p.accent,
          done: p.done,
          stroke: stroke ?? math.max(2.6, size * 0.11),
        ),
        child: showText && !done
            ? Center(
                child: Text.rich(
                  TextSpan(
                    text: '$percent',
                    children: [
                      // Prozentzeichen kleiner, damit „33 %" in den Ring
                      // passt.
                      TextSpan(
                        text: '%',
                        style: TextStyle(
                          fontSize: size * 0.2,
                          fontWeight: FontWeight.w600,
                          color: p.textMuted,
                        ),
                      ),
                    ],
                  ),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: size * 0.28,
                    fontWeight: FontWeight.w700,
                    fontFeatures: kTabularFigures,
                    color: p.text,
                    height: 1,
                    letterSpacing: -0.2,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.percent,
    required this.track,
    required this.accent,
    required this.done,
    required this.stroke,
  });
  final int percent;
  final Color track;
  final Color accent;
  final Color done;
  final double stroke;

  @override
  void paint(Canvas c, Size size) {
    final center = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;
    if (percent >= 100) {
      c.drawCircle(center, r, Paint()..color = done);
      final check = Path()
        ..moveTo(center.dx - r * 0.42, center.dy + r * 0.02)
        ..lineTo(center.dx - r * 0.1, center.dy + r * 0.34)
        ..lineTo(center.dx + r * 0.46, center.dy - r * 0.32);
      c.drawPath(
        check,
        Paint()
          ..color = AreoleColors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, r * 0.18)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      return;
    }
    final ringR = r - stroke / 2;
    c.drawCircle(
      center,
      ringR,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (percent > 0) {
      c.drawArc(
        Rect.fromCircle(center: center, radius: ringR),
        -math.pi / 2,
        2 * math.pi * percent / 100,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.percent != percent ||
      o.track != track ||
      o.accent != accent ||
      o.done != done;
}

// ---------------------------------------------------------------- Kopfzeile

class PackingHeader extends StatelessWidget {
  const PackingHeader({
    super.key,
    required this.mode,
    required this.ctx,
    required this.mobile,
    required this.onBranch,
  });
  final PackingMode mode;
  final CommandContext ctx;
  final bool mobile;
  final void Function(String topicId) onBranch;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (done, total, percent) = mode.overall;
    final allDone = total > 0 && done == total;
    final summary = Row(
      children: [
        ProgressRing(
          key: const Key('packing-total-ring'),
          percent: percent,
          size: 38,
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PanelCaption('Packen', color: allDone ? p.done : p.accent),
              const SizedBox(height: 1),
              Text(
                allDone
                    ? 'Alles gepackt'
                    : total == 0
                    ? 'Noch nichts zum Abhaken'
                    : '$done von $total gepackt',
                key: const Key('packing-summary'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: kTabularFigures,
                  color: p.text,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final chips = _BranchChips(mode: mode, onBranch: onBranch);
    final viewSwitch = _ViewSwitch(mode: mode);
    final more = MoreButton(
      tooltip: 'Mehr',
      items: (mc) => [
        menuItem(
          mc,
          Icons.restart_alt_rounded,
          'Alle Haken zurücksetzen…',
          () => confirmResetAll(context, ctx, mode),
          danger: true,
        ),
      ],
    );
    final close = mobile
        ? IconButton(
            key: const Key('packing-close'),
            tooltip: 'Abhak-Modus beenden',
            onPressed: () => _exit(),
            icon: Icon(Icons.close_rounded, color: p.textBody),
          )
        : FilledButton(
            key: const Key('packing-close'),
            onPressed: _exit,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: const Text('Fertig'),
          );

    // Handy quer (breit, aber niedrig): eine Zeile, damit die Liste Platz hat.
    if (mobile && MediaQuery.sizeOf(context).width >= 600) {
      return Container(
        key: const Key('packing-header'),
        height: 60,
        padding: const EdgeInsets.fromLTRB(14, 0, 4, 0),
        decoration: BoxDecoration(
          color: p.chrome,
          border: Border(bottom: BorderSide(color: p.chromeLine)),
        ),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: summary,
            ),
            const SizedBox(width: 10),
            Expanded(child: chips),
            const SizedBox(width: 6),
            viewSwitch,
            more,
            close,
          ],
        ),
      );
    }
    if (mobile) {
      return Container(
        key: const Key('packing-header'),
        decoration: BoxDecoration(
          color: p.chrome,
          border: Border(bottom: BorderSide(color: p.chromeLine)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
              child: Row(
                children: [
                  Expanded(child: summary),
                  viewSwitch,
                  more,
                  close,
                ],
              ),
            ),
            SizedBox(height: 44, child: chips),
            const SizedBox(height: 6),
          ],
        ),
      );
    }
    return Material(
      key: const Key('packing-header'),
      type: MaterialType.transparency,
      child: Container(
        height: 60,
        padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
        decoration: BoxDecoration(
          color: p.chrome,
          borderRadius: BorderRadius.circular(AreoleRadius.xl),
          border: Border.all(color: p.chromeLine),
          boxShadow: AreoleShadows.float(p.brightness),
        ),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 210),
              child: summary,
            ),
            Container(
              width: 1,
              height: 30,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: p.chromeLine,
            ),
            Expanded(child: chips),
            const SizedBox(width: 8),
            viewSwitch,
            more,
            const SizedBox(width: 4),
            close,
          ],
        ),
      ),
    );
  }

  void _exit() => setPackingActive(ctx, mode, false);
}

class _BranchChips extends StatelessWidget {
  const _BranchChips({required this.mode, required this.onBranch});
  final PackingMode mode;
  final void Function(String id) onBranch;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final branches = mode.branches;
    final list = ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
          child: _OnlyOpenChip(mode: mode),
        ),
        for (final b in branches)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
            child: Material(
              color: b.done == b.total
                  ? p.done.withValues(alpha: p.isDark ? 0.22 : 0.1)
                  : p.chromeRaised,
              borderRadius: BorderRadius.circular(AreoleRadius.pill),
              child: InkWell(
                key: Key('packing-branch-${b.topic.id}'),
                borderRadius: BorderRadius.circular(AreoleRadius.pill),
                onTap: () => onBranch(b.topic.id),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ProgressRing(
                        percent: b.percent,
                        size: 20,
                        stroke: 2.6,
                        showText: false,
                      ),
                      const SizedBox(width: 7),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          b.topic.text.replaceAll('\n', ' '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: p.textBody,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${b.done}/${b.total}',
                        style: TextStyle(
                          fontFamily: kAreoleFont,
                          fontSize: 11.5,
                          fontFeatures: kTabularFigures,
                          color: p.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    // Weicher Ausblendrand rechts: zeigt, dass weitere Zweige folgen.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
        stops: [0, 0.93, 1],
      ).createShader(r),
      child: list,
    );
  }
}

class _OnlyOpenChip extends StatelessWidget {
  const _OnlyOpenChip({required this.mode});
  final PackingMode mode;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = mode.onlyOpen;
    return Material(
      color: on ? p.accentSoft : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: on ? p.accent : p.chromeLine),
      ),
      child: InkWell(
        key: const Key('packing-only-open'),
        customBorder: const StadiumBorder(),
        onTap: () => mode.onlyOpen = !on,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 12, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                on ? Icons.filter_alt_rounded : Icons.filter_alt_outlined,
                size: 16,
                color: on ? p.accent : p.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                'Nur Offenes',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: on ? p.accent : p.textBody,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.mode});
  final PackingMode mode;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget seg(bool list, IconData icon, String tip) {
      final on = mode.listView == list;
      return Tooltip(
        message: tip,
        child: InkWell(
          key: Key(list ? 'packing-view-list' : 'packing-view-map'),
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          onTap: () => mode.listView = list,
          child: Container(
            width: 36,
            height: 30,
            decoration: BoxDecoration(
              color: on ? p.chrome : Colors.transparent,
              borderRadius: BorderRadius.circular(AreoleRadius.m - 1),
              boxShadow: on ? AreoleShadows.topic(p.brightness) : null,
            ),
            child: Icon(icon, size: 17, color: on ? p.accent : p.textMuted),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(false, Icons.hub_outlined, 'Als Map'),
          seg(true, Icons.checklist_rounded, 'Als Liste'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Liste

/// Checklisten-Ansicht: Abschnitte je Hauptzweig, Einträge als große Zeilen.
class PackingList extends StatefulWidget {
  const PackingList({super.key, required this.mode, required this.mobile});
  final PackingMode mode;
  final bool mobile;

  @override
  State<PackingList> createState() => PackingListState();
}

class PackingListState extends State<PackingList> {
  final _scroll = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {};
  final Set<String> _collapsed = {};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Springt zum Abschnitt eines Hauptzweigs.
  void scrollTo(String id) {
    _collapsed.remove(id);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _sectionKeys[id]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: AreoleMotion.normal,
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final mode = widget.mode;
    final doc = mode.doc;
    final r = mode.rollup;
    final rows = <Widget>[];
    final roots = [
      ...doc.map.root.children,
      ...doc.map.floatingTopics.where((f) => r.totalCount(f.id) > 0),
    ];
    for (final m in roots) {
      if (r.totalCount(m.id) == 0 && m.task.percentage == null) continue;
      if (mode.onlyOpen && r.isDone(m.id)) continue;
      if (m.children.isEmpty) {
        rows.add(_ItemRow(topic: m, depth: 0, mode: mode));
        continue;
      }
      final key = _sectionKeys.putIfAbsent(m.id, GlobalKey.new);
      final collapsed = _collapsed.contains(m.id);
      rows.add(
        _SectionHeader(
          key: key,
          // Handy: oberster Abschnitt ohne Abstand unter der Kopfzeile.
          first: widget.mobile && rows.isEmpty,
          topic: m,
          rollup: r,
          collapsed: collapsed,
          onToggleCollapse: () => setState(
            () => collapsed ? _collapsed.remove(m.id) : _collapsed.add(m.id),
          ),
          onToggleAll: () => _toggle(context, m.id),
        ),
      );
      if (!collapsed) _addChildren(rows, m, 0, r);
    }
    if (rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ProgressRing(percent: mode.overall.$2 == 0 ? 0 : 100, size: 56),
              const SizedBox(height: 14),
              Text(
                mode.overall.$2 == 0
                    ? 'Diese Map hat keine abhakbaren Einträge.'
                    : 'Alles gepackt – nichts mehr offen.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 15,
                  color: p.textBody,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ColoredBox(
      color: p.canvas,
      child: SingleChildScrollView(
        key: const Key('packing-list'),
        controller: _scroll,
        // Handy: erster Abschnitt schließt direkt an die Kopfzeile an.
        padding: EdgeInsets.fromLTRB(
          widget.mobile ? 0 : 16,
          widget.mobile ? 0 : 8,
          widget.mobile ? 0 : 16,
          96 + (widget.mobile ? MediaQuery.paddingOf(context).bottom : 0),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
        ),
      ),
    );
  }

  void _addChildren(List<Widget> rows, Topic parent, int depth, TaskRollup r) {
    final mode = widget.mode;
    for (final c in parent.children) {
      final hasItems = r.totalCount(c.id) > 0 || c.task.percentage != null;
      if (!hasItems) continue;
      if (mode.onlyOpen && r.isDone(c.id)) continue;
      if (c.children.isNotEmpty && r.computed(c.id) != null) {
        rows.add(
          _GroupRow(
            topic: c,
            depth: depth + 1,
            rollup: r,
            onToggle: () => _toggle(context, c.id),
          ),
        );
        _addChildren(rows, c, depth + 1, r);
      } else {
        rows.add(_ItemRow(topic: c, depth: depth + 1, mode: mode));
      }
    }
  }

  void _toggle(BuildContext context, String id) {
    final msg = widget.mode.toggle(id);
    HapticFeedback.selectionClick();
    if (msg != null) widget.mode.onToggled?.call(msg);
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    super.key,
    this.first = false,
    required this.topic,
    required this.rollup,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.onToggleAll,
  });
  final bool first;
  final Topic topic;
  final TaskRollup rollup;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final VoidCallback onToggleAll;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = rollup.doneCount(topic.id);
    final total = rollup.totalCount(topic.id);
    final pct = total == 0 ? 0 : (done * 100 / total).round();
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 14),
      child: Material(
        color: p.chrome,
        child: InkWell(
          key: Key('packing-section-${topic.id}'),
          onTap: onToggleCollapse,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
            decoration: BoxDecoration(
              border: Border(
                top: first ? BorderSide.none : BorderSide(color: p.chromeLine),
                bottom: BorderSide(color: p.chromeLine),
              ),
            ),
            child: Row(
              children: [
                _TapTarget(
                  key: Key('packing-section-ring-${topic.id}'),
                  tooltip: done == total
                      ? 'Ganzen Zweig zurücksetzen'
                      : 'Ganzen Zweig abhaken',
                  onTap: onToggleAll,
                  child: ProgressRing(percent: pct, size: 32, showText: false),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    topic.text.replaceAll('\n', ' '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                    ),
                  ),
                ),
                Text(
                  '$done/$total',
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: kTabularFigures,
                    color: done == total ? p.done : p.textMuted,
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: collapsed ? -0.25 : 0,
                  duration: AreoleMotion.fast,
                  child: Icon(
                    Icons.expand_more_rounded,
                    color: p.textMuted,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.topic,
    required this.depth,
    required this.rollup,
    required this.onToggle,
  });
  final Topic topic;
  final int depth;
  final TaskRollup rollup;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = rollup.doneCount(topic.id);
    final total = rollup.totalCount(topic.id);
    return Padding(
      padding: EdgeInsets.only(left: 8.0 + (depth - 1) * 22, top: 6),
      child: Row(
        children: [
          _TapTarget(
            key: Key('packing-group-ring-${topic.id}'),
            tooltip: 'Ganze Gruppe abhaken',
            onTap: onToggle,
            child: ProgressRing(
              percent: total == 0 ? 0 : (done * 100 / total).round(),
              size: 24,
              showText: false,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              topic.text.replaceAll('\n', ' '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.textBody,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text(
              '$done/$total',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                fontFeatures: kTabularFigures,
                color: p.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mindestens 48 × 48 Trefferfläche um ein kleines Element.
class _TapTarget extends StatelessWidget {
  const _TapTarget({
    super.key,
    required this.child,
    required this.onTap,
    required this.tooltip,
  });
  final Widget child;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkResponse(
      onTap: onTap,
      radius: 26,
      child: SizedBox.square(dimension: 48, child: Center(child: child)),
    ),
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.topic,
    required this.depth,
    required this.mode,
  });
  final Topic topic;
  final int depth;
  final PackingMode mode;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pct = topic.task.percentage ?? 0;
    final done = pct >= 100;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('packing-item-${topic.id}'),
        onTap: () {
          final msg = mode.toggle(topic.id);
          HapticFeedback.selectionClick();
          if (msg != null) mode.onToggled?.call(msg);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: EdgeInsets.only(left: 8.0 + depth * 22, right: 16),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 48,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: AreoleMotion.fast,
                    transitionBuilder: (c, a) =>
                        ScaleTransition(scale: a, child: c),
                    child: _CheckCircle(key: ValueKey(pct), percent: pct),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: AreoleMotion.normal,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 15.5,
                    height: 1.3,
                    color: done ? p.textMuted : p.text,
                    decoration: done
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                    decorationColor: p.textMuted.withValues(alpha: 0.6),
                  ),
                  child: Text(topic.text.isEmpty ? '(ohne Text)' : topic.text),
                ),
              ),
              for (final u in topic.icons.take(3))
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Opacity(
                    opacity: done ? 0.45 : 1,
                    child: StockIconView(u, size: 17),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Großer Haken-Kreis: leer, Teil-Fortschritt oder grünes Polster.
class _CheckCircle extends StatelessWidget {
  const _CheckCircle({super.key, required this.percent});
  final int percent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (percent >= 100) {
      return Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(color: p.done, shape: BoxShape.circle),
        child: const Icon(
          Icons.check_rounded,
          size: 19,
          color: AreoleColors.white,
        ),
      );
    }
    if (percent > 0) {
      return ProgressRing(percent: percent, size: 26, showText: false);
    }
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: p.isDark ? AreoleColors.inkMutedText : const Color(0xFFB7C0C6),
          width: 2,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Aktionen

/// Schaltet den Abhak-Modus für den aktuellen Tab (Handy: Liste zuerst).
void setPackingActive(CommandContext ctx, PackingMode mode, bool active) {
  final ws = ctx.workspace;
  if (active) {
    mode.onToggled = (msg) => _toast(ws, mode, msg);
    final mobile = MediaQuery.maybeSizeOf(ctx.context)?.width ?? 1000;
    mode.setActive(true, listView: mode.listView || mobile < 600);
  } else {
    mode.setActive(false);
  }
  ws.refresh();
}

void _toast(Workspace ws, PackingMode mode, String message) {
  final m = ws.messengerKey.currentState;
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        width: 520,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(label: 'Rückgängig', onPressed: mode.doc.undo),
      ),
    );
}

/// „Alle Haken zurücksetzen" mit Rückfrage.
Future<void> confirmResetAll(
  BuildContext context,
  CommandContext ctx,
  PackingMode mode,
) async {
  final n = mode.checkedCount;
  final ok = await showConfirm(
    context,
    title: 'Alle Haken zurücksetzen?',
    message: n == 0
        ? 'Es ist nichts abgehakt.'
        : '$n ${n == 1 ? 'Haken wird' : 'Haken werden'} auf 0 % gesetzt '
              '(Fortschritt). Mit ${keysText('Strg+Z')} rückgängig.',
    confirm: 'Zurücksetzen',
    danger: true,
  );
  if (!ok) return;
  final changed = mode.resetAll();
  if (changed > 0) _toast(ctx.workspace, mode, '$changed Haken zurückgesetzt');
}
