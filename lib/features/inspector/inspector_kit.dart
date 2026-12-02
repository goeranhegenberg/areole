// Gemeinsame Bausteine der Seitenleisten-Register (Inhalte am Zweig):
// Rahmen mit Zweig-Kopf, Abschnitte, leere Zustände, kleine Knöpfe.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';

/// Baut ein Register für den Fokus-Zweig; folgt Auswahl und Änderungen.
class InspectorFrame extends StatelessWidget {
  const InspectorFrame({
    super.key,
    required this.ctx,
    required this.builder,
    this.scroll = true,
    this.emptyIcon = Icons.ads_click_rounded,
  });

  final CommandContext ctx;
  final Widget Function(BuildContext context, Topic topic) builder;

  /// false = Inhalt füllt die Höhe (Notiz-Editor).
  final bool scroll;
  final IconData emptyIcon;

  @override
  Widget build(BuildContext context) {
    final ws = ctx.workspace;
    return ListenableBuilder(
      listenable: Listenable.merge([ws, ?ctx.doc]),
      builder: (context, _) {
        final doc = ctx.doc;
        final topic = ws.showingStart ? null : doc?.primary;
        if (topic == null) {
          return EmptyHint(
            icon: emptyIcon,
            title: 'Kein Zweig ausgewählt',
            text: 'Zweig auf der Map anklicken, um seine Inhalte zu sehen.',
          );
        }
        final multi = doc!.selection.length > 1;
        final head = _TopicHead(
          topic: topic,
          multi: multi ? doc.selection.length : 0,
        );
        if (!scroll) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              head,
              Expanded(child: builder(context, topic)),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [head, builder(context, topic)],
        );
      },
    );
  }
}

class _TopicHead extends StatelessWidget {
  const _TopicHead({required this.topic, required this.multi});
  final Topic topic;
  final int multi;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            multi > 1 ? '$multi ZWEIGE AUSGEWÄHLT' : 'ZWEIG',
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 10.5,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w600,
              color: p.textMuted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            topic.text.isEmpty
                ? '(ohne Text)'
                : topic.text.replaceAll('\n', ' '),
            style: t.titleMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Abschnitt mit Überschrift (und optionaler Aktion rechts).
class InspectorSection extends StatelessWidget {
  const InspectorSection({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.trailing,
    this.count,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final int? count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.chromeLine)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 28,
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: p.accent),
                  const SizedBox(width: 8),
                ],
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
                if (count != null && count! > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(AreoleRadius.pill),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: p.accent,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                ?trailing,
              ],
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// Leerer Zustand mit Symbol, Titel, Text und optionaler Aktion.
class EmptyHint extends StatelessWidget {
  const EmptyHint({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: compact
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        if (!compact) ...[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: p.accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 21, color: p.accent),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          title,
          textAlign: compact ? TextAlign.start : TextAlign.center,
          style: compact
              ? t.bodyMedium?.copyWith(color: p.textMuted)
              : t.titleSmall,
        ),
        if (text != null) ...[
          const SizedBox(height: 4),
          Text(
            text!,
            textAlign: compact ? TextAlign.start : TextAlign.center,
            style: t.bodySmall,
          ),
        ],
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    );
    if (compact) return body;
    return Center(
      child: Padding(padding: const EdgeInsets.all(24), child: body),
    );
  }
}

/// Kleiner Text-Knopf mit Symbol (Aktionen in Abschnitten).
class PanelButton extends StatelessWidget {
  const PanelButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
      visualDensity: VisualDensity.compact,
      textStyle: const WidgetStatePropertyAll(
        TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      foregroundColor: WidgetStatePropertyAll(primary ? p.accent : p.textBody),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          side: BorderSide(
            color: primary ? p.accent.withValues(alpha: 0.45) : p.chromeLine,
          ),
        ),
      ),
    );
    return TextButton.icon(
      style: style,
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label),
    );
  }
}

/// SegmentedButton im INTSODE-Stil: gewähltes Segment hellblau mit
/// Signalblau statt der dunklen Material-Füllung.
ButtonStyle segmentedStyle(AreolePalette p) => ButtonStyle(
  visualDensity: VisualDensity.compact,
  backgroundColor: WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.selected) ? p.accentSoft : Colors.transparent,
  ),
  foregroundColor: WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.disabled)
        ? p.textMuted
        : s.contains(WidgetState.selected)
        ? p.accent
        : p.textBody,
  ),
  side: WidgetStatePropertyAll(BorderSide(color: p.chromeLine)),
  textStyle: const WidgetStatePropertyAll(
    TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
    ),
  ),
);

/// Runder Symbol-Knopf (z. B. Entfernen in einer Liste).
class MiniIconButton extends StatelessWidget {
  const MiniIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
        child: SizedBox(
          width: 28,
          height: 28,
          child: Icon(icon, size: 16, color: danger ? p.textMuted : p.textBody),
        ),
      ),
    );
  }
}
