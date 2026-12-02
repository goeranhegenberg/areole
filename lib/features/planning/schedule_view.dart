// Zeitplan-Ansicht (Referenz: „Schedule"): Kalender mit den Zweigen am Tag
// ihrer Fälligkeit (umschaltbar: am Start). Woche = Spalten Mo–So, Monat =
// Raster; links „Ohne Termin" wie „UNSCHEDULED" der Referenz. Karte auf einen
// Tag ziehen verschiebt die Aufgabe (Dauer bleibt), aus „Ohne Termin" gezogen
// bekommt sie diesen Tag, zurück nach „Ohne Termin" entfernt den Termin.
// Handy: Woche als Tagesliste, Monat als Raster mit Liste des gewählten Tags.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/map_view_state.dart';
import 'plan_actions.dart';
import 'plan_dates.dart';
import 'plan_model.dart';
import 'plan_widgets.dart';
import 'planning_state.dart';

class ScheduleView extends StatelessWidget {
  const ScheduleView({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  MapDocument get doc => tab.document;

  @override
  Widget build(BuildContext context) {
    final st = PlanningState.of(tab);
    return ListenableBuilder(
      listenable: planningListenable(tab),
      builder: (context, _) => LayoutBuilder(
        builder: (context, c) {
          final mobile = c.maxWidth < 600;
          final map = MapViewState.of(tab).projected;
          final topics = planTopics(map);
          return Column(
            children: [
              _toolbar(context, st, mobile),
              Expanded(
                child: Container(
                  color: context.palette.canvas,
                  child: st.range == ScheduleRange.week
                      ? (mobile
                            ? _weekList(context, st, map, topics)
                            : _weekColumns(context, st, map, topics))
                      : _month(context, st, map, topics, mobile),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  (DateTime, DateTime) _bounds(PlanningState st) {
    final a = st.anchor;
    if (st.range == ScheduleRange.week) {
      final mon = startOfWeek(a);
      return (mon, shiftDays(mon, 6));
    }
    final first = startOfWeek(startOfMonth(a));
    final lastOfMonth = DateTime(a.year, a.month + 1, 0);
    final end = shiftDays(startOfWeek(lastOfMonth), 6);
    return (first, end);
  }

  Widget _toolbar(BuildContext context, PlanningState st, bool mobile) {
    final p = context.palette;
    final (a, b) = _bounds(st);
    final label = st.range == ScheduleRange.week
        ? (mobile ? 'KW ${isoWeek(a)}' : 'KW ${isoWeek(a)} · ${formatRange(a, b)}')
        : mobile
        ? '${germanMonthsShort[st.anchor.month - 1]} ${st.anchor.year}'
        : '${germanMonths[st.anchor.month - 1]} ${st.anchor.year}';
    return PlanToolbar(
      icon: Icons.calendar_month_outlined,
      title: 'Zeitplan',
      actions: [
        PlanSegmented<ScheduleRange>(
          keyPrefix: 'schedule-range',
          values: ScheduleRange.values,
          selected: st.range,
          label: (r) => r.label,
          onChanged: (r) => st.range = r,
        ),
        PlanToolButton(
          key: const Key('schedule-prev'),
          icon: Icons.chevron_left_rounded,
          tooltip: st.range == ScheduleRange.week ? 'Vorige Woche' : 'Voriger Monat',
          onTap: () => st.step(-1),
        ),
        PlanToolButton(
          key: const Key('schedule-today'),
          icon: Icons.today_rounded,
          label: mobile ? null : 'Heute',
          tooltip: 'Heute',
          onTap: () => st.anchor = PlanningClock.today(),
        ),
        PlanToolButton(
          key: const Key('schedule-next'),
          icon: Icons.chevron_right_rounded,
          tooltip: st.range == ScheduleRange.week ? 'Nächste Woche' : 'Nächster Monat',
          onTap: () => st.step(1),
        ),
        Text(
          label,
          key: const Key('schedule-label'),
          style: planText(context, size: 13, weight: FontWeight.w600, color: p.text),
        ),
      ],
      trailing: [
        if (!mobile)
          Text('Zweige am', style: planText(context, size: 12, color: p.textMuted)),
        PlanSegmented<bool>(
          keyPrefix: 'schedule-by',
          values: const [false, true],
          selected: st.byStart,
          label: (v) => v ? 'Start' : 'Fällig',
          onChanged: (v) => st.byStart = v,
        ),
      ],
    );
  }

  // ------------------------------------------------------------ Karten

  Widget _card(
    BuildContext context,
    MindMap map,
    Topic t, {
    bool compact = false,
    double width = 220,
    bool mobile = false,
  }) {
    final card = PlanTaskCard(
      key: Key('schedule-card-${t.id}'),
      topic: t,
      path: topicPath(map, t, max: 1),
      selected: doc.isSelected(t.id),
      compact: compact,
      showDates: !compact,
      accent: _branchColor(context, map, t),
      onTap: () => selectFromView(doc, t.id),
      onDoubleTap: () => showInMap(ctx.workspace, tab, t.id),
    );
    final feedback = Material(
      color: Colors.transparent,
      child: SizedBox(
        width: width,
        child: Opacity(opacity: 0.92, child: card),
      ),
    );
    final ghost = Opacity(opacity: 0.35, child: card);
    if (mobile) {
      return LongPressDraggable<String>(
        data: t.id,
        feedback: feedback,
        childWhenDragging: ghost,
        onDragStarted: () => doc.select(t.id),
        child: card,
      );
    }
    return Draggable<String>(
      data: t.id,
      feedback: feedback,
      childWhenDragging: ghost,
      onDragStarted: () => doc.select(t.id),
      child: card,
    );
  }

  Color? _branchColor(BuildContext context, MindMap map, Topic t) {
    Topic? cur = t;
    Topic? parent = map.parentOf(t);
    while (parent != null && !identical(parent, map.root)) {
      cur = parent;
      parent = map.parentOf(parent);
    }
    if (parent == null) return null;
    final i = map.root.children.indexOf(cur!);
    return i < 0 ? null : context.palette.branch(i);
  }

  Widget _drop(
    BuildContext context, {
    required Key key,
    required DateTime? day,
    required Widget Function(bool active) builder,
  }) {
    final st = PlanningState.of(tab);
    return DragTarget<String>(
      key: key,
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) {
        if (day == null) {
          clearSchedule(doc, d.data);
        } else {
          scheduleOnDay(doc, d.data, day, byStart: st.byStart);
        }
        doc.select(d.data);
      },
      builder: (context, cand, _) => builder(cand.isNotEmpty),
    );
  }

  // ------------------------------------------------------------ Woche

  Widget _unscheduledColumn(
    BuildContext context,
    MindMap map,
    List<Topic> topics,
  ) {
    final p = context.palette;
    return SizedBox(
      width: 232,
      child: _drop(
        context,
        key: const Key('schedule-day-none'),
        day: null,
        builder: (active) => Container(
          decoration: BoxDecoration(
            color: active ? p.accentSoft : p.chrome,
            border: Border(right: BorderSide(color: p.chromeLine)),
          ),
          child: Column(
            children: [
              _columnHead(
                context,
                title: 'Ohne Termin',
                count: topics.length,
                muted: true,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 16),
                  children: [
                    for (final t in topics)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _card(context, map, t, compact: true, width: 212),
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

  Widget _columnHead(
    BuildContext context, {
    required String title,
    String? sub,
    required int count,
    bool today = false,
    bool muted = false,
  }) {
    final p = context.palette;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: today ? p.accent : p.chromeLine,
            width: today ? 2 : 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: planText(
                    context,
                    size: 10.5,
                    weight: FontWeight.w700,
                    color: today ? p.accent : p.textMuted,
                  ).copyWith(letterSpacing: 0.6),
                ),
                if (sub != null)
                  Text(
                    sub,
                    style: planText(
                      context,
                      size: 15,
                      weight: FontWeight.w600,
                      color: today ? p.accent : (muted ? p.textMuted : p.text),
                    ),
                  ),
              ],
            ),
          ),
          if (count > 0) PlanCount(count, color: today ? p.accent : null),
        ],
      ),
    );
  }

  Widget _weekColumns(
    BuildContext context,
    PlanningState st,
    MindMap map,
    List<Topic> topics,
  ) {
    final p = context.palette;
    final (a, b) = _bounds(st);
    final buckets = scheduleBuckets(topics, a, b, byStart: st.byStart, cal: map.workCalendar);
    final today = PlanningClock.today();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _unscheduledColumn(context, map, buckets.unscheduled),
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final day = shiftDays(a, i);
                final list = buckets.on(day);
                final isToday = sameDay(day, today);
                return _drop(
                  context,
                  key: Key('schedule-day-${formatDay(day, year: true)}'),
                  day: day,
                  builder: (active) => Container(
                    decoration: BoxDecoration(
                      color: active
                          ? p.accentSoft
                          : !map.workCalendar.isWorkingDay(day)
                          ? (p.isDark ? const Color(0xFF111A20) : const Color(0xFFF3F6F8))
                          : p.canvas,
                      border: Border(right: BorderSide(color: p.chromeLine)),
                    ),
                    child: Column(
                      children: [
                        _columnHead(
                          context,
                          title: germanWeekdaysShort[day.weekday - 1],
                          sub: formatDay(day),
                          count: list.length,
                          today: isToday,
                          muted: !map.workCalendar.isWorkingDay(day),
                        ),
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
                            children: [
                              for (final t in list)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _card(context, map, t, width: 200),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _weekList(
    BuildContext context,
    PlanningState st,
    MindMap map,
    List<Topic> topics,
  ) {
    final p = context.palette;
    final (a, b) = _bounds(st);
    final buckets = scheduleBuckets(topics, a, b, byStart: st.byStart, cal: map.workCalendar);
    final today = PlanningClock.today();
    Widget section(DateTime? day, List<Topic> list) {
      final isToday = day != null && sameDay(day, today);
      return _drop(
        context,
        key: Key(day == null ? 'schedule-day-none' : 'schedule-day-${formatDay(day, year: true)}'),
        day: day,
        builder: (active) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: active ? p.accentSoft : p.chrome,
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            border: Border.all(color: isToday ? p.accent : p.chromeLine),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    day == null ? 'Ohne Termin' : formatWeekday(day),
                    style: planText(
                      context,
                      size: 13,
                      weight: FontWeight.w700,
                      color: isToday ? p.accent : p.text,
                    ),
                  ),
                  if (isToday) ...[
                    const SizedBox(width: 6),
                    Text('heute', style: planText(context, size: 12, color: p.accent)),
                  ],
                  const Spacer(),
                  if (list.isEmpty)
                    Text(
                      'frei',
                      style: planText(context, size: 12, color: p.textMuted),
                    )
                  else
                    PlanCount(list.length),
                ],
              ),
              for (final t in list) ...[
                const SizedBox(height: 8),
                _card(context, map, t, width: 300, mobile: true),
              ],
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        for (var i = 0; i < 7; i++)
          section(shiftDays(a, i), buckets.on(shiftDays(a, i))),
        section(null, buckets.unscheduled.take(40).toList()),
      ],
    );
  }

  // ------------------------------------------------------------ Monat

  Widget _month(
    BuildContext context,
    PlanningState st,
    MindMap map,
    List<Topic> topics,
    bool mobile,
  ) {
    final p = context.palette;
    final (a, b) = _bounds(st);
    final buckets = scheduleBuckets(topics, a, b, byStart: st.byStart, cal: map.workCalendar);
    final weeks = daysBetween(a, b) ~/ 7 + 1;
    final today = PlanningClock.today();
    final month = st.anchor.month;

    Widget cell(DateTime day) {
      final list = buckets.on(day);
      final inMonth = day.month == month;
      final isToday = sameDay(day, today);
      final chosen = mobile && sameDay(day, st.anchor);
      return _drop(
        context,
        key: Key('schedule-day-${formatDay(day, year: true)}'),
        day: day,
        builder: (active) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: mobile ? () => st.anchor = day : null,
          child: Container(
            decoration: BoxDecoration(
              color: active || chosen
                  ? p.accentSoft
                  : !inMonth
                  ? (p.isDark ? const Color(0xFF0F171D) : const Color(0xFFF4F6F8))
                  : !map.workCalendar.isWorkingDay(day)
                  ? (p.isDark ? const Color(0xFF111A20) : const Color(0xFFF8FAFB))
                  : p.chrome,
              border: Border(
                right: BorderSide(color: p.chromeLine),
                bottom: BorderSide(color: p.chromeLine),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(5, 4, 5, 4),
            child: LayoutBuilder(
              builder: (context, c) {
                final head = Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: isToday
                          ? BoxDecoration(
                              color: p.accent,
                              borderRadius: BorderRadius.circular(AreoleRadius.pill),
                            )
                          : null,
                      child: Text(
                        '${day.day}',
                        style: planText(
                          context,
                          size: 12,
                          weight: isToday || inMonth ? FontWeight.w600 : FontWeight.w400,
                          color: isToday
                              ? Colors.white
                              : inMonth
                              ? p.text
                              : p.textMuted.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (mobile && list.isNotEmpty)
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                      ),
                  ],
                );
                if (mobile) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      head,
                      if (list.isNotEmpty)
                        Text(
                          '${list.length}',
                          style: planText(context, size: 10.5, color: p.textMuted),
                        ),
                    ],
                  );
                }
                const chipH = 22.0;
                final room = ((c.maxHeight - 24) / (chipH + 3)).floor().clamp(0, 99);
                final shown = list.length <= room ? list.length : (room - 1).clamp(0, 99);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    head,
                    const SizedBox(height: 3),
                    for (final t in list.take(shown))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: _chip(context, map, t),
                      ),
                    if (shown < list.length)
                      Text(
                        '+${list.length - shown} weitere',
                        style: planText(context, size: 10.5, color: p.textMuted),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    }

    final header = Row(
      children: [
        for (final d in germanWeekdaysShort)
          Expanded(
            child: Container(
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.chrome,
                border: Border(bottom: BorderSide(color: p.chromeLine)),
              ),
              child: Text(
                d.toUpperCase(),
                style: planText(
                  context,
                  size: 10.5,
                  weight: FontWeight.w700,
                  color: p.textMuted,
                ).copyWith(letterSpacing: 0.6),
              ),
            ),
          ),
      ],
    );
    final grid = Column(
      children: [
        header,
        for (var w = 0; w < weeks; w++)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(child: cell(shiftDays(a, w * 7 + i))),
              ],
            ),
          ),
      ],
    );
    if (mobile) {
      final day = st.anchor;
      final list = buckets.on(day);
      return Column(
        children: [
          SizedBox(height: 28 + weeks * 52.0, child: grid),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                Text(
                  formatWeekday(day),
                  style: planText(context, size: 13, weight: FontWeight.w700, color: p.text),
                ),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Nichts geplant',
                      style: planText(context, size: 12, color: p.textMuted),
                    ),
                  ),
                for (final t in list) ...[
                  const SizedBox(height: 8),
                  _card(context, map, t, width: 300, mobile: true),
                ],
              ],
            ),
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _unscheduledColumn(context, map, buckets.unscheduled),
        Expanded(child: grid),
      ],
    );
  }

  Widget _chip(BuildContext context, MindMap map, Topic t) {
    final p = context.palette;
    final selected = doc.isSelected(t.id);
    final span = taskSpan(t.task, map.workCalendar);
    final overdue = isOverdueSpan(t.task, span, PlanningClock.today());
    final color = isDone(t.task)
        ? p.done
        : overdue
        ? p.warning
        : (_branchColor(context, map, t) ?? p.accent);
    final chip = GestureDetector(
      key: Key('schedule-card-${t.id}'),
      onTap: () => selectFromView(doc, t.id),
      onDoubleTap: () => showInMap(ctx.workspace, tab, t.id),
      // Rahmen mit Rundung muss einfarbig sein – der Farbstreifen links ist
      // deshalb ein eigenes Kind.
      child: Container(
        height: 22,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: color.withValues(alpha: p.isDark ? 0.25 : 0.13),
          borderRadius: BorderRadius.circular(AreoleRadius.s),
          border: Border.all(
            color: selected ? p.selection : Colors.transparent,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(width: 3, color: color),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                t.text.replaceAll('\n', ' '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: planText(
                  context,
                  size: 11,
                  weight: FontWeight.w500,
                  color: isDone(t.task) ? p.textMuted : p.text,
                ).copyWith(
                  decoration: isDone(t.task) ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Draggable<String>(
      data: t.id,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 160, child: chip),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: chip),
      onDragStarted: () => doc.select(t.id),
      child: chip,
    );
  }
}
