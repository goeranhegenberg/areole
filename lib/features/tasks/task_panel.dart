// Seitenleisten-Register „Aufgabe" – Referenz-Aufgabenbereich
// „Aufgabeninfo": Status, Priorität, Start, Fällig, Dauer, Aufwand,
// Ressourcen, Meilenstein. Gilt für alle ausgewählten Zweige; gemischte Werte
// zeigen „—". Überfällige Termine in Hinweis-Orange.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../layout/task_card.dart';
import '../../model/mind_map.dart';
import '../../model/task_rollup.dart';
import '../markers/marker_actions.dart';
import '../markers/panel_kit.dart';
import '../planning/resource_actions.dart';
import '../shell/commands.dart';
import 'german_date_picker.dart';
import 'task_actions.dart';

class TaskPanel extends StatelessWidget {
  const TaskPanel({super.key, required this.ctx, this.today});
  final CommandContext ctx;

  /// Für Tests/Screenshots: festes „heute".
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final ws = ctx.workspace;
    final doc = ctx.doc;
    return ListenableBuilder(
      listenable: doc ?? ws,
      builder: (context, _) {
        if (doc == null || ws.showingStart) {
          return Padding(
            padding: const EdgeInsets.all(18),
            child: Text(
              'Keine Map geöffnet',
              style: TextStyle(color: context.palette.textMuted),
            ),
          );
        }
        return _TaskBody(doc: doc, today: today ?? DateTime.now());
      },
    );
  }
}

class _TaskBody extends StatelessWidget {
  const _TaskBody({required this.doc, required this.today});
  final MapDocument doc;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final sel = doc.selectedTopics;
    final enabled = sel.isNotEmpty;
    final p = context.palette;
    final selKey = sel.map((t) => t.id).join(',');
    final overdue = enabled && sel.any((t) => isTaskOverdue(t.task, today));
    // Aufgerollte Werte (Referenz: grau, schreibgeschützt).
    final computed = enabled && sel.any((t) => t.task.computed);
    final editable = enabled && !computed;
    return ListView(
      key: const Key('task-panel'),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        SelectionHeader(
          doc: doc,
          emptyHint:
              'Zweig wählen, um Termine, Ressourcen und Status zu '
              'pflegen.',
        ),
        if (overdue)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 4),
            child: _OverdueBanner(today: today),
          ),
        _Label('Status'),
        _ProgressPicker(doc: doc, enabled: editable),
        _RollupInfo(doc: doc),
        _Label(
          'Priorität',
          trailing: enabled && sel.any((t) => t.task.priority != null)
              ? _LinkButton('entfernen', () => doc.setPriority(null))
              : null,
        ),
        _PriorityPicker(doc: doc, enabled: enabled),
        _PriorityMeaning(doc: doc),
        const _Divider(),
        _Label(
          'Termine',
          trailing: TaskPanelHooks.openCalendar == null
              ? null
              : _LinkButton(
                  'Map-Kalender …',
                  () => TaskPanelHooks.openCalendar!(context, doc),
                ),
        ),
        if (computed) _ComputedHint(doc: doc),
        _DateRow(
          key: Key('start-$selKey'),
          label: 'Start',
          value: commonValue(doc, (t) => t.startDate),
          mixed: _mixed(doc, (t) => t.startDate),
          enabled: editable,
          today: today,
          onPick: (d) => setStartDate(doc, d),
        ),
        _DateRow(
          key: Key('due-$selKey'),
          label: 'Fällig',
          value: commonValue(doc, (t) => t.dueDate),
          mixed: _mixed(doc, (t) => t.dueDate),
          enabled: editable,
          today: today,
          overdue: overdue,
          onPick: (d) => setDueDate(doc, d),
        ),
        _MinutesRow(
          key: Key('duration-$selKey'),
          doc: doc,
          label: 'Dauer',
          value: commonValue(doc, (t) => t.durationMinutes),
          enabled: editable,
          onChanged: (m) => setDuration(doc, m),
          hint: _durationHint(doc),
        ),
        _MinutesRow(
          key: Key('effort-$selKey'),
          doc: doc,
          label: 'Aufwand',
          value: commonValue(doc, (t) => t.effortMinutes),
          enabled: editable,
          onChanged: (m) => setEffort(doc, m),
        ),
        const _Divider(),
        _Label('Ressourcen'),
        _ResourcesEditor(key: Key('res-$selKey'), doc: doc, enabled: enabled),
        const _Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const Key('milestone-switch'),
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              title: Row(
                children: [
                  Transform.rotate(
                    angle: 0.785398,
                    child: Container(width: 9, height: 9, color: p.textBody),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Meilenstein',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13,
                      color: enabled ? p.text : p.textMuted,
                    ),
                  ),
                ],
              ),
              value: enabled && sel.every((t) => t.task.milestone),
              onChanged: editable ? (v) => setMilestone(doc, v) : null,
            ),
          ),
        ),
        _RollupSwitch(doc: doc),
        if (enabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => clearTaskInfo(doc),
                icon: Icon(
                  Icons.event_busy_outlined,
                  size: 18,
                  color: p.textMuted,
                ),
                label: Text(
                  'Termine & Ressourcen entfernen',
                  style: TextStyle(color: p.textBody),
                ),
              ),
            ),
          ),
      ],
    );
  }

  bool _mixed(MapDocument doc, Object? Function(TaskInfo t) read) {
    final sel = doc.selectedTopics;
    if (sel.length < 2) return false;
    final first = read(sel.first.task);
    return sel.any((t) => read(t.task) != first);
  }

  String? _durationHint(MapDocument doc) {
    final s = commonValue(doc, (t) => t.startDate);
    final d = commonValue(doc, (t) => t.dueDate);
    if (s == null || d == null) return null;
    final n = doc.map.workCalendar.workdaysBetween(s, d);
    return 'Termine: ${n == 1 ? '1 Werktag' : '$n Werktage'}';
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 14, 14, 6),
    child: Row(
      children: [
        Expanded(child: PanelCaption(text)),
        ?trailing,
      ],
    ),
  );
}

class _LinkButton extends StatelessWidget {
  const _LinkButton(this.text, this.onTap);
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(AreoleRadius.s),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 11.5,
          color: context.palette.accent,
        ),
      ),
    ),
  );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Divider(
      height: 1,
      thickness: 1,
      indent: 18,
      endIndent: 18,
      color: context.palette.chromeLine,
    ),
  );
}

class _OverdueBanner extends StatelessWidget {
  const _OverdueBanner({required this.today});
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      key: const Key('overdue-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: p.warning.withValues(alpha: p.isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(color: p.warning.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 17, color: p.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Überfällig – Fälligkeit liegt vor heute '
              '(${formatTaskDate(today)}).',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: p.warning,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Status

class _ProgressPicker extends StatelessWidget {
  const _ProgressPicker({required this.doc, required this.enabled});
  final MapDocument doc;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cur = commonValue(doc, (t) => t.percentage);
    final has = doc.selectedTopics.any((t) => t.task.percentage != null);
    final list = markerListOf(doc);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final v in const [0, 25, 50, 75, 100])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Tooltip(
                  message: markerDisplayName(list.progressLabel(v) ?? '$v %'),
                  child: Material(
                    color: enabled && cur == v && has
                        ? p.accentSoft
                        : p.chromeRaised,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AreoleRadius.m),
                      side: BorderSide(
                        color: enabled && cur == v && has
                            ? p.accent
                            : Colors.transparent,
                        width: 1.4,
                      ),
                    ),
                    child: InkWell(
                      key: Key('task-progress-$v'),
                      borderRadius: BorderRadius.circular(AreoleRadius.m),
                      onTap: enabled
                          ? () => doc.setProgress(cur == v && has ? null : v)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Column(
                          children: [
                            Opacity(
                              opacity: enabled ? 1 : 0.5,
                              child: ProgressMarkerView(v, size: 18),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '$v %',
                              style: TextStyle(
                                fontFamily: kAreoleFont,
                                fontSize: 10.5,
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
              ),
            ),
        ],
      ),
    );
  }
}

class _RollupInfo extends StatelessWidget {
  const _RollupInfo({required this.doc});
  final MapDocument doc;

  @override
  Widget build(BuildContext context) {
    final t = doc.primary;
    if (t == null || doc.selectedTopics.length != 1) {
      return const SizedBox.shrink();
    }
    final r = TaskRollup.of(doc.map);
    final v = r.computed(t.id);
    if (v == null) return const SizedBox.shrink();
    final p = context.palette;
    final stored = t.task.percentage;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      child: Container(
        key: const Key('rollup-info'),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          color: p.chromeRaised,
          borderRadius: BorderRadius.circular(AreoleRadius.m),
        ),
        child: Row(
          children: [
            ProgressMarkerView(v, size: 22, computed: true),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Berechnet: $v %',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: kTabularFigures,
                      color: p.text,
                    ),
                  ),
                  Text(
                    '${r.doneCount(t.id)} von ${r.totalCount(t.id)} erledigt'
                    '${stored != null && stored != v ? ' · in Datei $stored %' : ''}',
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
            if (stored != v)
              Tooltip(
                message:
                    'Fortschritt berechnen: Werte der Oberzweige in die '
                    'Datei schreiben (andere Programme sehen sie dann auch)',
                child: TextButton(
                  key: const Key('rollup-write'),
                  onPressed: () => writeRollupToFile(doc),
                  child: const Text('Übernehmen'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Priorität

class _PriorityPicker extends StatelessWidget {
  const _PriorityPicker({required this.doc, required this.enabled});
  final MapDocument doc;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cur = commonValue(doc, (t) => t.priority);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var v = 1; v <= 9; v++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Material(
                  color: cur == v ? p.accentSoft : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AreoleRadius.m),
                    side: BorderSide(
                      color: cur == v ? p.accent : Colors.transparent,
                      width: 1.4,
                    ),
                  ),
                  child: InkWell(
                    key: Key('task-prio-$v'),
                    borderRadius: BorderRadius.circular(AreoleRadius.m),
                    onTap: enabled
                        ? () => doc.setPriority(cur == v ? null : v)
                        : null,
                    child: SizedBox(
                      height: 34,
                      child: Center(
                        child: Opacity(
                          opacity: enabled ? 1 : 0.5,
                          child: PriorityMarkerView(v, size: 20),
                        ),
                      ),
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

/// Bedeutung der gewählten Priorität laut Markierungsliste.
class _PriorityMeaning extends StatelessWidget {
  const _PriorityMeaning({required this.doc});
  final MapDocument doc;

  @override
  Widget build(BuildContext context) {
    final v = commonValue(doc, (t) => t.priority);
    if (v == null) return const SizedBox(height: 4);
    final name = markerDisplayName(
      markerListOf(doc).priorityLabel(v) ?? 'Priorität $v',
    );
    final base = 'Priorität $v';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
      child: Text(
        name == base ? base : '$base – $name',
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 12,
          color: context.palette.textMuted,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Termine

class _FieldShell extends StatelessWidget {
  const _FieldShell({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 3, 16, 3),
    child: Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 13,
              color: context.palette.textBody,
            ),
          ),
        ),
        Expanded(child: child),
      ],
    ),
  );
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    super.key,
    required this.label,
    required this.value,
    required this.mixed,
    required this.enabled,
    required this.today,
    required this.onPick,
    this.overdue = false,
  });
  final String label;
  final DateTime? value;
  final bool mixed;
  final bool enabled;
  final bool overdue;
  final DateTime today;
  final void Function(DateTime? date) onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = mixed
        ? '— gemischt —'
        : value == null
        ? 'kein Datum'
        : formatGermanDate(value!);
    final color = overdue && value != null
        ? p.warning
        : value == null || mixed
        ? p.textMuted
        : p.text;
    return _FieldShell(
      label: label,
      child: Material(
        color: p.chromeRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          side: BorderSide(
            color: overdue && value != null
                ? p.warning.withValues(alpha: 0.7)
                : p.chromeLine,
          ),
        ),
        child: InkWell(
          key: Key('date-$label'),
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          onTap: enabled ? () => _pick(context) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            child: Row(
              children: [
                Icon(
                  overdue && value != null
                      ? Icons.event_busy_rounded
                      : Icons.calendar_today_rounded,
                  size: 15,
                  color: overdue && value != null ? p.warning : p.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13,
                      fontFeatures: kTabularFigures,
                      fontWeight: overdue && value != null
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: color,
                    ),
                  ),
                ),
                if (value != null && enabled)
                  InkWell(
                    borderRadius: BorderRadius.circular(AreoleRadius.pill),
                    onTap: () => onPick(null),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: p.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pick(BuildContext context) async {
    final r = await showGermanDatePicker(
      context,
      initial: value,
      title: label == 'Start' ? 'Startdatum' : 'Fälligkeitsdatum',
      today: today,
    );
    if (r == null) return;
    onPick(r.cleared ? null : r.date);
  }
}

/// Einheiten für Dauer/Aufwand nach dem Map-Kalender (Werktag =
/// Arbeitsstunden, Woche = Werktage je Woche; Standard 8 h bzw. 5 Tage).
enum _Unit {
  minutes('Min.'),
  hours('Std.'),
  days('Werktage'),
  weeks('Wochen');

  const _Unit(this.label);
  final String label;

  int factorIn(MapCalendar cal) => switch (this) {
    minutes => 1,
    hours => 60,
    days => cal.minutesPerDay,
    weeks => cal.minutesPerDay * cal.workdaysPerWeek,
  };

  static _Unit best(int minutes, MapCalendar cal) {
    for (final u in [weeks, days, hours]) {
      if (minutes % u.factorIn(cal) == 0) return u;
    }
    return minutes >= 60 ? hours : _Unit.minutes;
  }
}

class _MinutesRow extends StatefulWidget {
  const _MinutesRow({
    super.key,
    required this.doc,
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
    this.hint,
  });
  final MapDocument doc;
  final String label;
  final int? value;
  final bool enabled;
  final void Function(int? minutes) onChanged;
  final String? hint;

  @override
  State<_MinutesRow> createState() => _MinutesRowState();
}

class _MinutesRowState extends State<_MinutesRow> {
  late final TextEditingController _ctrl;
  late _Unit _unit;
  final _focus = FocusNode();

  MapCalendar get _cal => widget.doc.map.workCalendar;

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    _unit = v == null ? _Unit.hours : _Unit.best(v, _cal);
    _ctrl = TextEditingController(
      text: v == null ? '' : _fmt(v / _unit.factorIn(_cal)),
    );
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
    widget.doc.addPendingEditor(_flush);
  }

  /// Speichern/Schließen übernimmt den getippten Wert.
  void _flush() {
    if (_focus.hasFocus) _commit();
  }

  @override
  void didUpdateWidget(_MinutesRow old) {
    super.didUpdateWidget(old);
    if (old.doc != widget.doc) {
      old.doc.removePendingEditor(_flush);
      widget.doc.addPendingEditor(_flush);
    }
    if (old.value != widget.value && !_focus.hasFocus) {
      final v = widget.value;
      if (v != null) _unit = _Unit.best(v, _cal);
      _ctrl.text = v == null ? '' : _fmt(v / _unit.factorIn(_cal));
    }
  }

  @override
  void dispose() {
    widget.doc.removePendingEditor(_flush);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  static String _fmt(double v) => v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(1).replaceAll('.', ',');

  void _commit() {
    final t = _ctrl.text.trim().replaceAll(',', '.');
    final n = t.isEmpty ? null : double.tryParse(t);
    final minutes = n == null ? null : (n * _unit.factorIn(_cal)).round();
    if (minutes != widget.value) widget.onChanged(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _FieldShell(
      label: widget.label,
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: TextField(
              key: Key('minutes-${widget.label}'),
              controller: _ctrl,
              focusNode: _focus,
              enabled: widget.enabled,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 13,
                fontFeatures: kTabularFigures,
                color: p.text,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: '–',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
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
              onSubmitted: (_) => _commit(),
            ),
          ),
          const SizedBox(width: 6),
          PopupMenuButton<_Unit>(
            key: Key('unit-${widget.label}'),
            enabled: widget.enabled,
            initialValue: _unit,
            tooltip: 'Einheit',
            onSelected: (u) {
              setState(() => _unit = u);
              _commit();
            },
            itemBuilder: (_) => [
              for (final u in _Unit.values)
                PopupMenuItem(value: u, height: 34, child: Text(u.label)),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _unit.label,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13,
                      color: p.textBody,
                    ),
                  ),
                  Icon(Icons.expand_more_rounded, size: 16, color: p.textMuted),
                ],
              ),
            ),
          ),
          if (widget.hint != null && widget.value == null)
            Expanded(
              child: Text(
                widget.hint!,
                maxLines: 2,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 11,
                  height: 1.25,
                  color: p.textMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Ressourcen

class _ResourcesEditor extends StatefulWidget {
  const _ResourcesEditor({super.key, required this.doc, required this.enabled});
  final MapDocument doc;
  final bool enabled;

  @override
  State<_ResourcesEditor> createState() => _ResourcesEditorState();
}

class _ResourcesEditorState extends State<_ResourcesEditor> {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = widget.doc;
    final sel = doc.selectedTopics;
    final assigned = <String>{for (final t in sel) ...t.task.resources};
    final known = knownResources(doc).where((r) => !assigned.contains(r));
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in assigned)
                InputChip(
                  key: Key('res-chip-$r'),
                  label: Text(markerDisplayName(r)),
                  avatar: Icon(Icons.person_rounded, size: 16, color: p.accent),
                  onDeleted: widget.enabled
                      ? () => removeResourceFromSelection(doc, r)
                      : null,
                  visualDensity: VisualDensity.compact,
                ),
              if (widget.enabled)
                ActionChip(
                  key: const Key('res-add'),
                  avatar: Icon(Icons.add_rounded, size: 16, color: p.textMuted),
                  label: const Text('Ressource'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    final n = await showTextPrompt(
                      context,
                      title: 'Ressource zuweisen',
                      hint: 'Name',
                      confirm: 'Zuweisen',
                    );
                    if (n != null) assignResourceToSelection(doc, n);
                  },
                ),
            ],
          ),
          if (widget.enabled && known.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Schnell zuweisen',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11,
                color: p.textMuted,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in known.take(12))
                  ActionChip(
                    label: Text(markerDisplayName(r)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => toggleResource(doc, r),
                  ),
              ],
            ),
          ],
          if (!widget.enabled && assigned.isEmpty)
            Text(
              'Keine',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 13,
                color: p.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

/// Anschlüsse des Registers an andere Features (ohne Import-Kreis):
/// die Planung setzt [openCalendar] auf den Dialog „Map-Kalender".
abstract final class TaskPanelHooks {
  static void Function(BuildContext context, MapDocument doc)? openCalendar;
}

/// Hinweis bei aufgerollten Werten (Referenz: grau und schreibgeschützt).
class _ComputedHint extends StatelessWidget {
  const _ComputedHint({required this.doc});
  final MapDocument doc;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
      child: Row(
        key: const Key('computed-hint'),
        children: [
          Icon(Icons.functions_rounded, size: 15, color: p.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Aus den Unterzweigen aufgerollt – Termine, Dauer, Aufwand und '
              'Status werden berechnet.',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11.5,
                height: 1.3,
                color: p.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// „Aufgabeninfo bis hierhin aufrollen" (Referenz: Register Aufgabe).
class _RollupSwitch extends StatelessWidget {
  const _RollupSwitch({required this.doc});
  final MapDocument doc;

  /// Elternthemen von [t] über den Index des Dokuments statt Suche über die
  /// Map. Wie [MindMap.parentOf], der nur die Bäume von Hauptthema, freien
  /// Themen und Zusammenfassungen kennt: unter einem Callout gibt es keinen
  /// Weg nach oben.
  Topic? Function(Topic) _treeParents(Topic t) {
    var top = t;
    for (var p = doc.parentOf(t); p != null; p = doc.parentOf(p)) {
      top = p;
    }
    final inTrees =
        doc.isRoot(top) || doc.isFloating(top) || doc.isSummary(top);
    return inTrees ? doc.parentOf : (_) => null;
  }

  @override
  Widget build(BuildContext context) {
    final t = doc.primary;
    if (t == null || doc.selectedTopics.length != 1) {
      return const SizedBox.shrink();
    }
    final p = context.palette;
    final possible = t.children.isNotEmpty;
    final inherited =
        !t.task.rollup &&
        isInRollupBranch(doc.map, t, parentOf: _treeParents(t));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          key: const Key('rollup-switch'),
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
          title: Text(
            'Aufgabeninfo bis hierhin aufrollen',
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 13,
              color: possible ? p.text : p.textMuted,
            ),
          ),
          subtitle: inherited
              ? Text(
                  'Liegt in einem aufgerollten Zweig.',
                  style: TextStyle(fontSize: 11.5, color: p.textMuted),
                )
              : null,
          value: t.task.rollup,
          onChanged: possible ? (v) => setRollup(doc, t.id, v) : null,
        ),
      ),
    );
  }
}
