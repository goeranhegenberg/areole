// Aufgabenliste mit Ressourcen-Auslastung (Referenz-Aufgabenbereich
// „Ressourcen" + Gantt-Tabelle als eigene Ansicht): alle Zweige mit
// Aufgabeninfo als Tabelle, sortierbar per Spaltenkopf, Suche und
// Schnellfilter (offen, überfällig, diese Woche, erledigt, Ressource).
// Rechts (Handy: darunter) die Auslastung je Ressource: offene Aufgaben,
// Werktage und belegte Werktage je Woche (über 5 = überbucht, Orange).
// Klick auf das Fortschrittssymbol schaltet weiter wie auf der Map.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../layout/task_card.dart' show formatTaskMinutes;
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/map_view_state.dart';
import 'plan_dates.dart';
import 'plan_model.dart';
import 'plan_widgets.dart';
import 'planning_state.dart';
import 'resource_dialog.dart';
import 'resource_model.dart';

/// Gefilterte und sortierte Aufgaben (für Ansicht und Tests).
List<Topic> taskListTopics(MindMap map, PlanningState st, {DateTime? today}) {
  final now = dayOf(today ?? PlanningClock.today());
  final mon = startOfWeek(now), sun = shiftDays(mon, 6);
  final order = <String, int>{};
  var n = 0;
  for (final t in map.allTopics) {
    order[t.id] = n++;
  }
  final query = st.text.trim().toLowerCase();
  final list = [
    for (final t in map.allTopics)
      if (!identical(t, map.root) || hasTaskData(t))
        if (st.allTopics ? !identical(t, map.root) : hasTaskData(t)) t,
  ].where((t) {
    final span = taskSpan(t.task, map.workCalendar);
    final ok = switch (st.quick) {
      TaskQuickFilter.all => true,
      TaskQuickFilter.open => !isDone(t.task),
      TaskQuickFilter.overdue => isOverdueSpan(t.task, span, now),
      TaskQuickFilter.thisWeek =>
        span != null && !span.end.isBefore(mon) && !span.start.isAfter(sun),
      TaskQuickFilter.done => isDone(t.task),
    };
    if (!ok) return false;
    if (st.resource != null && !t.task.resources.contains(st.resource)) {
      return false;
    }
    if (query.isNotEmpty &&
        !t.text.toLowerCase().contains(query) &&
        !t.task.resources.any((r) => r.toLowerCase().contains(query)) &&
        !t.tags.any((x) => x.toLowerCase().contains(query))) {
      return false;
    }
    return true;
  }).toList();

  int cmpNull<T extends Comparable<Object>>(T? a, T? b) {
    // Leere Werte immer ans Ende, unabhängig von der Richtung.
    if (a == null && b == null) return 0;
    if (a == null) return st.ascending ? 1 : -1;
    if (b == null) return st.ascending ? -1 : 1;
    return a.compareTo(b);
  }

  int cmp(Topic a, Topic b) {
    final sa = taskSpan(a.task, map.workCalendar), sb = taskSpan(b.task, map.workCalendar);
    final r = switch (st.sort) {
      TaskSortKey.map => order[a.id]!.compareTo(order[b.id]!),
      TaskSortKey.name => a.text.toLowerCase().compareTo(b.text.toLowerCase()),
      TaskSortKey.priority => cmpNull(a.task.priority, b.task.priority),
      TaskSortKey.progress => cmpNull(a.task.percentage, b.task.percentage),
      TaskSortKey.start => cmpNull(sa?.start, sb?.start),
      TaskSortKey.due => cmpNull(sa?.end, sb?.end),
      TaskSortKey.duration => cmpNull(sa?.workdays, sb?.workdays),
      TaskSortKey.resources => cmpNull(
        a.task.resources.isEmpty ? null : a.task.resources.join(', '),
        b.task.resources.isEmpty ? null : b.task.resources.join(', '),
      ),
    };
    if (r != 0) return st.ascending ? r : -r;
    return order[a.id]!.compareTo(order[b.id]!);
  }

  return list..sort(cmp);
}

class TaskListView extends StatefulWidget {
  const TaskListView({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  State<TaskListView> createState() => _TaskListViewState();
}

class _TaskListViewState extends State<TaskListView> {
  late final TextEditingController _search = TextEditingController(
    text: PlanningState.of(widget.tab).text,
  );

  MapDocument get doc => widget.tab.document;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = PlanningState.of(widget.tab);
    return ListenableBuilder(
      listenable: planningListenable(widget.tab),
      builder: (context, _) => LayoutBuilder(
        builder: (context, c) {
          final mobile = c.maxWidth < 700;
          final map = MapViewState.of(widget.tab).projected;
          final tasks = taskListTopics(map, st);
          final loads = resourceLoads(
            doc.map,
            from: PlanningClock.today(),
            weeks: 6,
          )..removeWhere((l) => l.tasks.isEmpty);
          _usage = {for (final u in resourceUsage(doc.map)) u.name: u};
          final p = context.palette;
          final list = mobile
              ? _mobileList(context, map, tasks, loads, st)
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _table(context, map, tasks, st)),
                    Container(width: 1, color: p.chromeLine),
                    SizedBox(
                      width: math.min(360, c.maxWidth * 0.3),
                      child: _resources(context, loads, st),
                    ),
                  ],
                );
          return Column(
            children: [
              _toolbar(context, st, map, mobile),
              Expanded(
                child: Container(color: p.canvas, child: list),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    PlanningState st,
    MindMap map,
    bool mobile,
  ) {
    final p = context.palette;
    return PlanToolbar(
      icon: Icons.checklist_rounded,
      title: 'Aufgaben',
      actions: [
        SizedBox(
          width: mobile ? 150 : 220,
          height: 32,
          child: TextField(
            key: const Key('tasks-search'),
            controller: _search,
            onChanged: (v) => st.text = v,
            style: planText(context, size: 12.5, color: p.text),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Aufgabe, Ressource, Tag …',
              hintStyle: planText(context, size: 12.5, color: p.textMuted),
              prefixIcon: Icon(Icons.search_rounded, size: 17, color: p.textMuted),
              prefixIconConstraints: const BoxConstraints(minWidth: 32),
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              filled: true,
              fillColor: p.chromeRaised,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AreoleRadius.m),
                borderSide: BorderSide(color: p.chromeLine),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AreoleRadius.m),
                borderSide: BorderSide(color: p.chromeLine),
              ),
            ),
          ),
        ),
        PlanSegmented<TaskQuickFilter>(
          keyPrefix: 'tasks-quick',
          values: TaskQuickFilter.values,
          selected: st.quick,
          label: (q) => q.label,
          onChanged: (q) => st.quick = q,
        ),
      ],
      trailing: [
        if (st.resource != null)
          InputChip(
            key: const Key('tasks-resource-chip'),
            avatar: Icon(Icons.person_rounded, size: 15, color: p.accent),
            label: Text(st.resource!, style: planText(context, size: 12, color: p.text)),
            onDeleted: () => st.resource = null,
            visualDensity: VisualDensity.compact,
          ),
        PlanToolButton(
          key: const Key('tasks-all'),
          icon: Icons.account_tree_outlined,
          label: mobile ? null : 'Alle Zweige',
          tooltip: 'Auch Zweige ohne Aufgabeninfo zeigen',
          selected: st.allTopics,
          onTap: () => st.allTopics = !st.allTopics,
        ),
      ],
    );
  }

  // ------------------------------------------------------------ Tabelle

  static const _cols = <(TaskSortKey, String, double)>[
    (TaskSortKey.priority, 'Prio.', 62),
    (TaskSortKey.progress, 'Fortschritt', 118),
    (TaskSortKey.start, 'Start', 76),
    (TaskSortKey.due, 'Fällig', 76),
    (TaskSortKey.duration, 'Dauer', 82),
    (TaskSortKey.resources, 'Ressourcen', 150),
  ];

  Widget _table(
    BuildContext context,
    MindMap map,
    List<Topic> tasks,
    PlanningState st,
  ) {
    final p = context.palette;
    Widget head(TaskSortKey k, String label, {double? width, bool expand = false}) {
      final active = st.sort == k;
      final w = InkWell(
        key: Key('tasks-sort-${k.name}'),
        onTap: () => st.sortBy(k),
        child: SizedBox(
          height: 38,
          width: width,
          child: Row(
            children: [
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: planText(
                    context,
                    size: 11.5,
                    weight: FontWeight.w600,
                    color: active ? p.accent : p.textMuted,
                  ),
                ),
              ),
              if (active)
                Icon(
                  st.ascending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                  size: 13,
                  color: p.accent,
                ),
            ],
          ),
        ),
      );
      return expand ? Expanded(child: w) : w;
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: p.chrome,
            border: Border(bottom: BorderSide(color: p.chromeLine)),
          ),
          child: Row(
            children: [
              head(TaskSortKey.name, 'Aufgabe', expand: true),
              for (final (k, label, w) in _cols) head(k, label, width: w),
            ],
          ),
        ),
        Expanded(
          child: tasks.isEmpty
              ? PlanEmptyHint(
                  icon: Icons.checklist_rounded,
                  title: 'Keine Aufgaben',
                  text: st.quick != TaskQuickFilter.all || st.text.isNotEmpty || st.resource != null
                      ? 'Kein Zweig passt zu Suche und Filter.'
                      : 'Zweige mit Priorität, Fortschritt, Terminen oder '
                            'Ressourcen erscheinen hier.',
                )
              : ListView.builder(
                  key: const Key('tasks-list'),
                  itemCount: tasks.length,
                  itemExtent: 46,
                  itemBuilder: (context, i) => _row(context, map, tasks[i]),
                ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, MindMap map, Topic t) {
    final p = context.palette;
    final k = t.task;
    final span = taskSpan(k, map.workCalendar);
    final today = PlanningClock.today();
    final overdue = isOverdueSpan(k, span, today);
    final sel = doc.isSelected(t.id);
    final path = topicPath(map, t);
    final style = planText(context, size: 12.5, tabular: true);
    Widget cell(double w, Widget child) => SizedBox(width: w, child: child);
    final text = t.text.replaceAll('\n', ' ').trim();
    return GestureDetector(
      key: Key('tasks-row-${t.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => selectFromView(doc, t.id),
      onDoubleTap: () => showInMap(widget.ctx.workspace, widget.tab, t.id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: sel ? p.accentSoft.withValues(alpha: p.isDark ? 0.55 : 0.65) : p.chrome,
          border: Border(
            bottom: BorderSide(color: p.chromeLine.withValues(alpha: 0.8)),
            left: BorderSide(color: sel ? p.accent : Colors.transparent, width: 3),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (k.milestone) ...[
                        MilestoneGlyph(size: 12, color: p.text),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          text.isEmpty ? 'Ohne Titel' : text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: planText(
                            context,
                            size: 13,
                            weight: FontWeight.w600,
                            color: isDone(k) ? p.textMuted : p.text,
                          ).copyWith(
                            decoration: isDone(k) ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (path.isNotEmpty)
                    Text(
                      path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: planText(context, size: 10.5, color: p.textMuted),
                    ),
                ],
              ),
            ),
            cell(
              62,
              Align(
                alignment: Alignment.centerLeft,
                child: k.priority == null
                    ? Text('–', style: style.copyWith(color: p.textMuted))
                    : PriorityMarkerView(k.priority!, size: 17),
              ),
            ),
            cell(118, _progress(context, t)),
            cell(76, Text(span == null ? '–' : formatDay(span.start), style: style)),
            cell(
              76,
              Text(
                span == null ? '–' : formatDay(span.end),
                style: overdue
                    ? style.copyWith(color: p.warning, fontWeight: FontWeight.w600)
                    : style,
              ),
            ),
            cell(
              82,
              Text(
                span != null
                    ? (span.workdays == 1 ? '1 Werktag' : '${span.workdays} Werkt.')
                    : k.durationMinutes != null
                    ? formatTaskMinutes(k.durationMinutes!)
                    : '–',
                style: style,
              ),
            ),
            cell(
              150,
              k.resources.isEmpty
                  ? Text('–', style: style.copyWith(color: p.textMuted))
                  : Text(
                      k.resources.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _progress(BuildContext context, Topic t) {
    final p = context.palette;
    final v = t.task.percentage;
    return Row(
      children: [
        InkResponse(
          key: Key('tasks-progress-${t.id}'),
          radius: 14,
          onTap: () => doc.cycleMarker(t.id, MarkerKind.progress),
          child: v == null
              ? Icon(Icons.radio_button_unchecked_rounded, size: 17, color: p.chromeLine)
              : ProgressMarkerView(v, size: 17),
        ),
        const SizedBox(width: 8),
        if (v != null)
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$v %', style: planText(context, size: 11, color: p.textMuted)),
                const SizedBox(height: 2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: v / 100,
                    minHeight: 4,
                    backgroundColor: p.chromeLine,
                    color: v >= 100 ? p.done : p.accent,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(width: 14),
      ],
    );
  }

  // ------------------------------------------------------------ Handy

  Widget _mobileList(
    BuildContext context,
    MindMap map,
    List<Topic> tasks,
    List<ResourceLoad> loads,
    PlanningState st,
  ) {
    final p = context.palette;
    return ListView(
      key: const Key('tasks-list'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        if (tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Keine Aufgaben passen zu Suche und Filter.',
              textAlign: TextAlign.center,
              style: planText(context, color: p.textMuted),
            ),
          ),
        for (final t in tasks)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PlanTaskCard(
              key: Key('tasks-row-${t.id}'),
              topic: t,
              path: topicPath(map, t),
              selected: doc.isSelected(t.id),
              onTap: () => selectFromView(doc, t.id),
              onDoubleTap: () => showInMap(widget.ctx.workspace, widget.tab, t.id),
            ),
          ),
        if (loads.isNotEmpty) ...[
          const SizedBox(height: 12),
          _resourcesHeader(context),
          for (final l in loads) _resourceTile(context, l, st),
        ],
      ],
    );
  }

  // ------------------------------------------------------------ Ressourcen

  /// Auslastung je Ressource (Stunden/Verfügbarkeit), beim Bauen berechnet.
  Map<String, ResourceUsage> _usage = const {};

  Widget _resourcesHeader(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 0, 10),
      child: Row(
        children: [
          Icon(Icons.groups_2_outlined, size: 18, color: p.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Ressourcen-Auslastung',
              style: planText(context, size: 13.5, weight: FontWeight.w700, color: p.text),
            ),
          ),
          PlanToolButton(
            key: const Key('tasks-manage-resources'),
            icon: Icons.manage_accounts_outlined,
            tooltip: 'Ressourcen verwalten (Verfügbarkeit, Umbenennen, Zusammenführen)',
            onTap: () => showResourceDialog(context, doc),
          ),
        ],
      ),
    );
  }

  Widget _resources(
    BuildContext context,
    List<ResourceLoad> loads,
    PlanningState st,
  ) {
    final p = context.palette;
    return Container(
      color: p.chrome,
      child: ListView(
        key: const Key('tasks-resources'),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
        children: [
          _resourcesHeader(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Text(
              'Auslastung je Woche (Arbeitsbedarf / Verfügbarkeit, ab dieser '
              'Woche, über 100 % orange). Klick filtert die Liste.',
              style: planText(context, size: 11.5, color: p.textMuted),
            ),
          ),
          if (loads.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Noch keine Ressourcen vergeben. Ressourcen setzt du im Register '
                '„Aufgabe" oder per Kanban nach Ressource.',
                style: planText(context, size: 12, color: p.textMuted),
              ),
            ),
          for (final l in loads) _resourceTile(context, l, st),
        ],
      ),
    );
  }

  Widget _resourceTile(BuildContext context, ResourceLoad l, PlanningState st) {
    final p = context.palette;
    final active = st.resource == l.name;
    final weeks = [
      for (var w = 0; w < 6; w++) shiftDays(startOfWeek(PlanningClock.today()), w * 7),
    ];
    final initials = l.name
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        key: Key('tasks-resource-${l.name}'),
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        onTap: () => st.resource = active ? null : l.name,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: active ? p.accentSoft : (p.isDark ? p.chromeRaised : p.chrome),
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            border: Border.all(color: active ? p.accent : p.chromeLine),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: p.accent,
                    child: Text(
                      initials,
                      style: planText(
                        context,
                        size: 11,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.name,
                          style: planText(
                            context,
                            size: 13,
                            weight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                        Text(
                          '${l.open} offen · ${l.tasks.length} gesamt'
                          '${l.overdue > 0 ? ' · ${l.overdue} überfällig' : ''}',
                          style: planText(
                            context,
                            size: 11,
                            color: l.overdue > 0 ? p.warning : p.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${l.workdays}',
                        style: planText(
                          context,
                          size: 15,
                          weight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                      Text('Werktage', style: planText(context, size: 10, color: p.textMuted)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 44,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final w in weeks)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: _weekBar(context, _usage[l.name], w),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _weekBar(BuildContext context, ResourceUsage? u, DateTime week) {
    final p = context.palette;
    final pct = u?.weekPercent(week) ?? 0;
    final days = pct == 0 ? 0 : 1;
    final over = pct > 100.5;
    final frac = (pct / 100).clamp(0.0, 1.0);
    final hours = (u?.hoursIn(week) ?? 0).toStringAsFixed(1).replaceAll('.', ',');
    return Tooltip(
      message: 'KW ${isoWeek(week)}: $hours h von ${u?.availability ?? defaultAvailability} h '
          '(${pct.round()} %)',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: math.max(frac, 0.06),
                child: Container(
                  decoration: BoxDecoration(
                    color: days == 0
                        ? p.chromeLine
                        : over
                        ? p.warning
                        : p.accent.withValues(alpha: 0.35 + 0.65 * frac),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${isoWeek(week)}',
            style: planText(context, size: 9.5, color: p.textMuted),
          ),
        ],
      ),
    );
  }
}
