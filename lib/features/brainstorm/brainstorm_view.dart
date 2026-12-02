// Oberfläche des Brainstorming-Modus: Eingabeleiste unten über der Map
// (Schritte, Impulsfrage, Timer, Gruppe) und darüber die Ideen-Leiste – jede
// Idee lässt sich auf einen Zweig ziehen (wird Unterzweig) oder antippen
// (springt zur Idee in der Wolke).

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../markers/panel_kit.dart' show showTextPrompt;
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'brainstorm_mode.dart';
import 'canvas_drop.dart';

Widget brainstormOverlay(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  bool mobile,
) => Positioned.fill(
  child: _BrainstormOverlay(
    key: ObjectKey(tab),
    ctx: ctx,
    tab: tab,
    mobile: mobile,
  ),
);

class _BrainstormOverlay extends StatelessWidget {
  const _BrainstormOverlay({
    super.key,
    required this.ctx,
    required this.tab,
    required this.mobile,
  });
  final CommandContext ctx;
  final OpenMap tab;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final mode = BrainstormMode.of(tab);
    return ListenableBuilder(
      listenable: Listenable.merge([mode, tab.document]),
      builder: (context, _) {
        if (!mode.active) return const SizedBox.shrink();
        return Stack(
          children: [
            Positioned.fill(child: CanvasDropTarget(tab: tab)),
            Positioned(
              left: mobile ? 8 : 16,
              right: mobile ? 8 : 16,
              bottom: mobile ? 70 : 64,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: BrainstormBar(ctx: ctx, mode: mode, mobile: mobile),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Eingabeleiste mit Ideen-Leiste.
class BrainstormBar extends StatefulWidget {
  const BrainstormBar({
    super.key,
    required this.ctx,
    required this.mode,
    required this.mobile,
  });
  final CommandContext ctx;
  final BrainstormMode mode;
  final bool mobile;

  @override
  State<BrainstormBar> createState() => _BrainstormBarState();
}

class _BrainstormBarState extends State<BrainstormBar> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  BrainstormMode get mode => widget.mode;

  @override
  void initState() {
    super.initState();
    mode.onTimeUp = () {
      final n = mode.ideaCount;
      widget.ctx.toast(
        'Zeit ist um – $n ${n == 1 ? 'Idee' : 'Ideen'} gesammelt. '
        'Jetzt einsortieren?',
      );
      mode.setStep(BrainstormStep.sort);
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!widget.mobile) _focus.requestFocus();
      final bar = context.findRenderObject() as RenderBox?;
      mode.fitView(bottom: (bar?.size.height ?? 160) + 100);
    });
  }

  @override
  void dispose() {
    if (mode.onTimeUp != null) mode.onTimeUp = null;
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final s = _text.text.trim();
    if (s.isEmpty) return;
    if (mode.step == BrainstormStep.challenge) {
      mode.setChallenge(s);
    } else {
      final idea = mode.addIdea(s);
      if (idea != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _revealAboveBar(idea.id),
        );
      }
    }
    _text.clear();
    _focus.requestFocus();
  }

  /// Neue Idee sichtbar machen – oberhalb der Leiste, nicht dahinter.
  void _revealAboveBar(String id) {
    if (!mounted) return;
    final c = mode.tab.canvas;
    final box = c.layout[id];
    if (box == null) return;
    final vp = c.viewport;
    final r = vp.toScreenRect(box.rect);
    final bar = context.findRenderObject() as RenderBox?;
    final limit = vp.size.height - (bar?.size.height ?? 160) -
        (widget.mobile ? 86 : 80);
    var dx = 0.0, dy = 0.0;
    if (r.bottom > limit) dy = limit - r.bottom;
    if (r.top + dy < 12) dy = 12 - r.top;
    if (r.right > vp.size.width - 12) dx = vp.size.width - 12 - r.right;
    if (r.left + dx < 12) dx = 12 - r.left;
    vp.panBy(Offset(dx, dy));
  }

  Future<void> _newGroup() async {
    final name = await showTextPrompt(
      context,
      title: 'Neue Ideengruppe',
      hint: 'z. B. Hygiene',
      confirm: 'Anlegen',
    );
    if (name == null) return;
    mode.addGroup(name);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final mobile = widget.mobile;
    final ideas = mode.cloudIdeas;
    final step = mode.step;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('brainstorm-bar'),
          decoration: BoxDecoration(
            color: p.chrome,
            borderRadius: BorderRadius.circular(AreoleRadius.xl),
            border: Border.all(color: p.chromeLine),
            boxShadow: AreoleShadows.float(p.brightness),
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.lightbulb_outline_rounded,
                      size: 18, color: p.accent),
                  const SizedBox(width: 6),
                  if (!mobile) ...[
                    Text(
                      'Brainstorming',
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(child: _Steps(mode: mode, compact: mobile)),
                  _TimerButton(mode: mode),
                  IconButton(
                    key: const Key('brainstorm-close'),
                    tooltip: 'Brainstorming beenden',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, size: 18, color: p.textMuted),
                    onPressed: mode.stop,
                  ),
                ],
              ),
              if (ideas.isNotEmpty && step != BrainstormStep.challenge)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 6),
                  child: _IdeaStrip(mode: mode, ideas: ideas),
                ),
              if (step == BrainstormStep.ideas)
                _Prompt(mode: mode)
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
                  child: Text(
                    step.hint,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 12,
                      color: p.textMuted,
                    ),
                  ),
                ),
              if (step == BrainstormStep.sort)
                _SortActions(ctx: widget.ctx, mode: mode)
              else
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('brainstorm-input'),
                        controller: _text,
                        focusNode: _focus,
                        textInputAction: TextInputAction.done,
                        style: const TextStyle(
                          fontFamily: kAreoleFont,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: step == BrainstormStep.challenge
                              ? 'Herausforderung, z. B. „Was brauche ich für Island?"'
                              : 'Idee eintippen und Enter …',
                        ),
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (step == BrainstormStep.ideas)
                      _GroupButton(
                        mode: mode,
                        onNew: _newGroup,
                        compact: mobile,
                      ),
                    const SizedBox(width: 4),
                    FilledButton(
                      key: const Key('brainstorm-add'),
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(40, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: Text(
                        step == BrainstormStep.challenge ? 'Weiter' : 'Idee',
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.mode, required this.compact});
  final BrainstormMode mode;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final s in BrainstormStep.values)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: InkWell(
                key: Key('brainstorm-step-${s.name}'),
                borderRadius: BorderRadius.circular(AreoleRadius.pill),
                onTap: () => mode.setStep(s),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: mode.step == s ? p.accentSoft : null,
                    borderRadius: BorderRadius.circular(AreoleRadius.pill),
                    border: Border.all(
                      color: mode.step == s
                          ? p.accent.withValues(alpha: 0.5)
                          : p.chromeLine,
                    ),
                  ),
                  child: Text(
                    compact
                        ? '${s.index + 1}'
                        : '${s.index + 1}  ${s.label}',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: mode.step == s ? p.accent : p.textMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Prompt extends StatelessWidget {
  const _Prompt({required this.mode});
  final BrainstormMode mode;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Impuls: ${ideaPrompts[mode.promptIndex]}',
              key: const Key('brainstorm-prompt'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: p.textMuted,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Nächster Impuls',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: Icon(Icons.refresh_rounded, color: p.textMuted),
            onPressed: mode.nextPrompt,
          ),
        ],
      ),
    );
  }
}

class _TimerButton extends StatelessWidget {
  const _TimerButton({required this.mode});
  final BrainstormMode mode;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final left = mode.timeLeft;
    if (left != null && mode.timerRunning) {
      final m = left.inMinutes.toString().padLeft(2, '0');
      final s = (left.inSeconds % 60).toString().padLeft(2, '0');
      final low = left.inSeconds <= 30;
      return Tooltip(
        message: 'Timer anhalten',
        child: InkWell(
          key: const Key('brainstorm-timer'),
          borderRadius: BorderRadius.circular(AreoleRadius.pill),
          onTap: mode.stopTimer,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: (low ? p.warning : p.accent).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AreoleRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timer_outlined,
                    size: 15, color: low ? p.warning : p.accent),
                const SizedBox(width: 4),
                Text(
                  '$m:$s',
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: kTabularFigures,
                    color: low ? p.warning : p.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return PopupMenuButton<int>(
      key: const Key('brainstorm-timer-menu'),
      tooltip: 'Timer (optional)',
      icon: Icon(Icons.timer_outlined, size: 18, color: p.textMuted),
      onSelected: (min) => mode.startTimer(Duration(minutes: min)),
      itemBuilder: (_) => [
        for (final m in const [3, 5, 10, 15])
          PopupMenuItem(value: m, child: Text('$m Minuten')),
      ],
    );
  }
}

class _GroupButton extends StatelessWidget {
  const _GroupButton({
    required this.mode,
    required this.onNew,
    this.compact = false,
  });
  final BrainstormMode mode;
  final VoidCallback onNew;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final current = mode.groupId == null ? null : mode.doc.findById(mode.groupId!);
    return PopupMenuButton<String>(
      key: const Key('brainstorm-group'),
      tooltip: 'Gruppe für neue Ideen',
      onSelected: (v) {
        if (v == '+') {
          onNew();
        } else {
          mode.groupId = v.isEmpty ? null : v;
          mode.setStep(mode.step);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: '', child: Text('Ohne Gruppe')),
        for (final g in mode.groups)
          PopupMenuItem(value: g.id, child: Text(g.text)),
        const PopupMenuDivider(),
        const PopupMenuItem(value: '+', child: Text('Neue Gruppe …')),
      ],
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          border: Border.all(color: p.chromeLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_outlined,
              size: 16,
              color: current == null ? p.textMuted : p.accent,
            ),
            if (!compact || current != null) const SizedBox(width: 6),
            if (!compact || current != null) ConstrainedBox(
              constraints: BoxConstraints(maxWidth: compact ? 70 : 110),
              child: Text(
                current?.text ?? 'Gruppe',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 12.5,
                  color: current == null ? p.textMuted : p.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SortActions extends StatelessWidget {
  const _SortActions({required this.ctx, required this.mode});
  final CommandContext ctx;
  final BrainstormMode mode;

  @override
  Widget build(BuildContext context) {
    final groups = mode.groups.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        OutlinedButton.icon(
          key: const Key('brainstorm-groups-to-main'),
          onPressed: groups == 0
              ? null
              : () {
                  final n = mode.groupsToMainTopics();
                  ctx.toast('$n ${n == 1 ? 'Gruppe' : 'Gruppen'} als '
                      'Hauptzweig übernommen.');
                },
          icon: const Icon(Icons.account_tree_outlined, size: 16),
          label: Text(groups == 0
              ? 'Keine Gruppen'
              : '$groups ${groups == 1 ? 'Gruppe' : 'Gruppen'} als Hauptzweige'),
        ),
        OutlinedButton.icon(
          key: const Key('brainstorm-clear-marks'),
          onPressed: mode.ideaCount == 0
              ? null
              : () {
                  final n = mode.clearIdeaMarks();
                  ctx.toast('Glühbirne an $n Zweigen entfernt.');
                },
          icon: const Icon(Icons.lightbulb_outline_rounded, size: 16),
          label: const Text('Ideen-Symbole entfernen'),
        ),
        TextButton(
          onPressed: () => mode.setStep(BrainstormStep.ideas),
          child: const Text('Weitere Ideen'),
        ),
      ],
    );
  }
}

/// Ideen in der Wolke als ziehbare Kärtchen.
class _IdeaStrip extends StatelessWidget {
  const _IdeaStrip({required this.mode, required this.ideas});
  final BrainstormMode mode;
  final List<Topic> ideas;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      child: ListView.separated(
        key: const Key('brainstorm-ideas'),
        scrollDirection: Axis.horizontal,
        itemCount: ideas.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final idea = ideas[i];
          final chip = _IdeaChip(text: idea.text);
          return Draggable<CanvasDrop>(
            key: ValueKey('idea-${idea.id}'),
            data: CanvasDrop.topics([idea.id]),
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: Material(
              color: Colors.transparent,
              child: Transform.translate(
                offset: const Offset(-20, -17),
                child: Opacity(opacity: 0.9, child: chip),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: chip),
            child: GestureDetector(
              onTap: () {
                mode.doc.select(idea.id);
                mode.tab.canvas.centerOnTopic(idea.id);
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Tooltip(
                  message: 'Auf einen Zweig ziehen, um einzusortieren',
                  waitDuration: const Duration(milliseconds: 600),
                  child: chip,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _IdeaChip extends StatelessWidget {
  const _IdeaChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
        border: Border.all(color: p.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CustomPaint(painter: _BulbPainter()),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: p.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Glühbirne wie am Zweig (eigener Vektor aus `StockIcons`).
class _BulbPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) =>
      StockIcons.paint(canvas, Offset.zero & size, ideaIcon);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
