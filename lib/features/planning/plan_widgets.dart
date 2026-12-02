// Gemeinsame Bausteine der Planungsansichten: Werkzeugleiste, Segmente,
// Aufgabenkarte (Kanban, Zeitplan), Ressourcen-Chips und Auswahl-Helfer.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../filter/filter_controller.dart';
import '../shell/workspace.dart';
import '../views/map_view_state.dart';
import '../views/view_registry.dart';
import 'plan_dates.dart';
import 'plan_model.dart';
import 'planning_state.dart';

/// Alles, worauf eine Planungsansicht hören muss: Dokument (Werte, Auswahl,
/// Undo), Ansichtszustand (Drill-down), Filter und eigener Zustand.
Listenable planningListenable(OpenMap tab) => Listenable.merge([
  tab.document,
  MapViewState.of(tab),
  FilterController.of(tab),
  PlanningState.of(tab),
]);

/// Auswahl wie auf der Map: Strg = umschalten, Umschalt = hinzufügen.
void selectFromView(MapDocument doc, String id) {
  final hw = HardwareKeyboard.instance;
  final mode = hw.isControlPressed || hw.isMetaPressed
      ? SelectMode.toggle
      : hw.isShiftPressed
      ? SelectMode.add
      : SelectMode.replace;
  doc.select(id, mode: mode);
}

/// Zur Map wechseln und den Zweig zeigen (Referenz: „Gehe zu").
void showInMap(Workspace ws, OpenMap tab, String id) {
  tab.document.select(id);
  ws.views.activate(tab, ViewRegistry.mapId);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (tab.canvas.layout[id] != null) tab.canvas.centerOnTopic(id);
  });
}

TextStyle planText(
  BuildContext context, {
  double size = 12.5,
  FontWeight weight = FontWeight.w400,
  Color? color,
  bool tabular = false,
}) => TextStyle(
  fontFamily: kAreoleFont,
  fontSize: size,
  fontWeight: weight,
  color: color ?? context.palette.textBody,
  // Nur für Zahlenspalten: Inter setzt mit `tnum` auch Bindestriche breit.
  fontFeatures: tabular ? kTabularFigures : null,
  height: 1.25,
);

/// Meilenstein-Raute (wie im Gantt), nicht das Edelstein-Symbol.
class MilestoneGlyph extends StatelessWidget {
  const MilestoneGlyph({super.key, this.size = 12, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Center(
      child: Transform.rotate(
        angle: 0.7853981633974483,
        child: Container(
          width: size * 0.66,
          height: size * 0.66,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
      ),
    ),
  );
}

/// Werkzeugleiste oben in einer Planungsansicht (rollt waagerecht, wenn sie
/// nicht passt – auf dem Handy).
class PlanToolbar extends StatelessWidget {
  const PlanToolbar({
    super.key,
    required this.icon,
    required this.title,
    required this.actions,
    this.trailing = const [],
  });

  final IconData icon;
  final String title;
  final List<Widget> actions;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: p.chrome,
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final narrow = c.maxWidth < 600;
          final row = Row(
            children: [
              const SizedBox(width: 14),
              Icon(icon, size: 18, color: p.accent),
              if (!narrow) ...[
                const SizedBox(width: 8),
                Text(
                  title,
                  style: planText(
                    context,
                    size: 14,
                    weight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
              ],
              const SizedBox(width: 14),
              for (final w in actions) ...[w, const SizedBox(width: 8)],
              const Spacer(),
              for (final w in trailing) ...[w, const SizedBox(width: 6)],
              const SizedBox(width: 8),
            ],
          );
          // Passt die Leiste nicht (schmale Ansicht, Gantt neben der Map),
          // rollt sie waagerecht; sonst füllt der Abstand die Breite.
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: c.maxWidth),
              child: IntrinsicWidth(child: row),
            ),
          );
        },
      ),
    );
  }
}

/// Kompakte Segment-Auswahl (Tag | Woche | Monat …).
class PlanSegmented<T> extends StatelessWidget {
  const PlanSegmented({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    this.keyPrefix,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(color: p.chromeLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final v in values)
            GestureDetector(
              key: keyPrefix == null ? null : Key('$keyPrefix-${label(v)}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(v),
              child: AnimatedContainer(
                duration: AreoleMotion.fast,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: v == selected ? p.chrome : Colors.transparent,
                  borderRadius: BorderRadius.circular(AreoleRadius.m - 2),
                  boxShadow: v == selected
                      ? AreoleShadows.topic(p.brightness)
                      : null,
                ),
                child: Text(
                  label(v),
                  style: planText(
                    context,
                    size: 12,
                    weight: v == selected ? FontWeight.w600 : FontWeight.w500,
                    color: v == selected ? p.accent : p.textBody,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kleiner Knopf der Werkzeugleiste (Symbol, optional Text, umschaltbar).
class PlanToolButton extends StatelessWidget {
  const PlanToolButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.label,
    this.selected = false,
  });

  final IconData icon;
  final String tooltip;
  final String? label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = onTap == null
        ? p.textMuted.withValues(alpha: 0.5)
        : selected
        ? p.accent
        : p.textBody;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        child: Container(
          height: 30,
          padding: EdgeInsets.symmetric(horizontal: label == null ? 6 : 9),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : null,
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            border: Border.all(
              color: selected ? p.accent.withValues(alpha: 0.35) : p.chromeLine,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: fg),
              if (label != null) ...[
                const SizedBox(width: 6),
                Text(
                  label!,
                  style: planText(
                    context,
                    size: 12,
                    weight: FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Zähler in Spaltenköpfen.
class PlanCount extends StatelessWidget {
  const PlanCount(this.count, {super.key, this.color});
  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
      decoration: BoxDecoration(
        color: (color ?? p.textMuted).withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
      ),
      child: Text(
        '$count',
        style: planText(
          context,
          tabular: true,
          size: 11,
          weight: FontWeight.w600,
          color: color ?? p.textMuted,
        ),
      ),
    );
  }
}

/// Ressource als Pille mit Personen-Symbol.
class ResourceChip extends StatelessWidget {
  const ResourceChip(this.name, {super.key, this.dense = false});
  final String name;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: dense ? 1 : 2),
      decoration: BoxDecoration(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_rounded, size: dense ? 11 : 12, color: p.accent),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: planText(
                context,
                size: dense ? 10.5 : 11,
                weight: FontWeight.w500,
                color: p.isDark ? p.text : AreoleColors.body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Zeitraum-Zeile einer Aufgabe: „02.11. – 04.11. · 3 Werktage".
String spanText(TaskInfo t, {bool withDays = true}) {
  final s = taskSpan(t);
  if (s == null) return 'Ohne Termin';
  if (t.milestone) return 'Meilenstein ${formatDay(s.start)}';
  if (s.start == s.end) return formatDay(s.start);
  if (!withDays) return '${formatDay(s.start)}–${formatDay(s.end)}';
  final d = s.workdays;
  return '${formatDay(s.start)} – ${formatDay(s.end)} · '
      '${d == 1 ? '1 Werktag' : '$d Werktage'}';
}

/// Karte einer Aufgabe (Kanban, Zeitplan): Priorität, Status, Text, Termin,
/// Ressourcen, Tags. Auswahl = Signalblau-Rahmen, überfällig = Orange.
class PlanTaskCard extends StatelessWidget {
  const PlanTaskCard({
    super.key,
    required this.topic,
    required this.selected,
    this.path,
    this.showDates = true,
    this.compact = false,
    this.accent,
    this.onTap,
    this.onDoubleTap,
  });

  final Topic topic;
  final bool selected;
  final String? path;
  final bool showDates;
  final bool compact;

  /// Farbe des Streifens links (Hauptast), null = keiner.
  final Color? accent;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => _build(context, c.maxWidth < 170),
    );
  }

  Widget _build(BuildContext context, bool narrow) {
    final p = context.palette;
    final t = topic.task;
    final span = taskSpan(t);
    final overdue = isOverdueSpan(t, span, PlanningClock.today());
    final done = isDone(t);
    final text = topic.text.replaceAll('\n', ' ').trim();
    final title = Text(
      text.isEmpty ? 'Ohne Titel' : text,
      maxLines: compact ? 1 : (narrow ? 3 : 2),
      overflow: TextOverflow.ellipsis,
      style: planText(
        context,
        size: compact ? 12 : 13,
        weight: FontWeight.w600,
        color: done ? p.textMuted : p.text,
      ).copyWith(decoration: done ? TextDecoration.lineThrough : null),
    );
    final markers = [
      if (t.priority != null) PriorityMarkerView(t.priority!, size: 15),
      if (t.percentage != null) ProgressMarkerView(t.percentage!, size: 15),
      if (t.milestone)
        MilestoneGlyph(size: 14, color: p.text),
    ];
    final meta = <Widget>[
      if (showDates && span != null)
        _MetaLine(
          icon: Icons.event_rounded,
          text: spanText(t, withDays: !narrow),
          color: overdue ? p.warning : null,
        ),
      if (t.resources.isNotEmpty || topic.tags.isNotEmpty)
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final r in t.resources) ResourceChip(r, dense: compact),
            for (final tag in topic.tags) _TagChip(tag),
          ],
        ),
    ];
    return GestureDetector(
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: AnimatedContainer(
        duration: AreoleMotion.fast,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.isDark ? p.chromeRaised : p.chrome,
          borderRadius: BorderRadius.circular(AreoleRadius.l),
          border: Border.all(
            color: selected
                ? p.selection
                : overdue
                ? p.warning.withValues(alpha: 0.55)
                : p.chromeLine,
            width: selected ? 1.6 : 1,
          ),
          boxShadow: selected ? AreoleShadows.topic(p.brightness) : null,
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (accent != null) Container(width: 3, color: accent),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    compact ? 6 : 9,
                    10,
                    compact ? 6 : 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (path != null && path!.isNotEmpty && !compact)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            path!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: planText(
                              context,
                              size: 10.5,
                              color: p.textMuted,
                            ),
                          ),
                        ),
                      if (narrow && markers.isNotEmpty) ...[
                        Row(
                          children: [
                            for (final m in markers) ...[
                              m,
                              const SizedBox(width: 4),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        title,
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final m in markers) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: m,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(child: title),
                          ],
                        ),
                      for (final m in meta) ...[
                        SizedBox(height: compact ? 4 : 6),
                        m,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text, this.color});
  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = color ?? p.textMuted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: c),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: planText(
              context,
              tabular: true,
              size: 11,
              weight: color == null ? FontWeight.w400 : FontWeight.w600,
              color: c,
            ),
          ),
        ),
      ],
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip(this.tag);
  final String tag;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        border: Border.all(color: p.chromeLine),
        borderRadius: BorderRadius.circular(AreoleRadius.s),
      ),
      child: Text(
        tag,
        style: planText(
          context,
          size: 10.5,
          weight: FontWeight.w500,
          color: p.textBody,
        ),
      ),
    );
  }
}

/// Hinweis, wenn eine Ansicht nichts zu zeigen hat.
class PlanEmptyHint extends StatelessWidget {
  const PlanEmptyHint({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: p.accent, size: 24),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: planText(
                  context,
                  size: 15,
                  weight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                text,
                textAlign: TextAlign.center,
                style: planText(context, size: 12.5, color: p.textMuted),
              ),
              if (action != null) ...[const SizedBox(height: 14), action!],
            ],
          ),
        ),
      ),
    );
  }
}
