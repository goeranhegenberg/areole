// Kriterien-Editor des Power-Filters bzw. der Power-Auswahl (Referenz 17:
// „Power-Übereinstimmungskriterien"), Optik INTSODE: Text, Abgleich
// Alle/Eine, Häkchenlisten für Priorität, Fortschritt, Fälligkeit, Symbole,
// Tags und Ressourcen (je mit Anzahl in der Map), Aufgabeninfo (Start, Ende,
// Dauer, Meilenstein, Überfällig) und weitere Eigenschaften (Links,
// Notizen, Angehängte Dateien). Genutzt vom Filter-Register und vom Dialog
// „Power-Auswahl".

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../input/input_actions.dart' show DateTimeStyle, formatDateTime;
import '../tasks/german_date_picker.dart';
import 'filter_engine.dart';
import 'topic_filter.dart';

/// Ändert Kriterien; [debounce] für Texteingaben.
typedef CriteriaChange =
    void Function(void Function(TopicFilter f) change, {bool debounce});

/// Weitere Eigenschaften wie im Power-Filter der Referenz 17 (Lesezeichen
/// sind dort dasselbe wie Beschriftungen und erscheinen nicht eigens).
const kFilterProperties = [
  QueryProperty.hyperlink,
  QueryProperty.notes,
  QueryProperty.attachments,
  QueryProperty.labels,
  QueryProperty.alert,
];

class CriteriaEditor extends StatefulWidget {
  const CriteriaEditor({
    super.key,
    required this.criteria,
    required this.map,
    required this.onChange,
    this.now,
    this.keyPrefix = 'filter',
  });

  final TopicFilter criteria;
  final MindMap map;
  final CriteriaChange onChange;
  final DateTime? now;

  /// Präfix der Widget-Keys (Tests), z. B. `filter` oder `power`.
  final String keyPrefix;

  @override
  State<CriteriaEditor> createState() => _CriteriaEditorState();
}

class _CriteriaEditorState extends State<CriteriaEditor> {
  final TextEditingController _text = TextEditingController();
  final Set<String> _collapsed = {'Aufgabeninfo', 'Weitere Eigenschaften'};

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _change(void Function(TopicFilter f) change, {bool debounce = false}) =>
      widget.onChange(change, debounce: debounce);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.criteria;
    final kp = widget.keyPrefix;
    if (_text.text != c.text) {
      _text.value = TextEditingValue(
        text: c.text,
        selection: TextSelection.collapsed(offset: c.text.length),
      );
    }
    final now = widget.now ?? DateTime.now();
    final topics = walkWithParents(widget.map).map((e) => e.$1).toList();

    // Werte, die in der Map vorkommen, mit Anzahl.
    final prio = <int, int>{};
    final prog = <int, int>{};
    final due = <DueFilter, int>{};
    final icons = <String, int>{};
    final tags = <String, int>{};
    final res = <String, int>{};
    final props = <QueryProperty, int>{};
    for (final t in topics) {
      final pr = t.task.priority ?? 0;
      prio[pr] = (prio[pr] ?? 0) + 1;
      final g = progressStep(t.task.percentage) ?? -1;
      prog[g] = (prog[g] ?? 0) + 1;
      final d = dueBucket(t.task.dueDate, now);
      due[d] = (due[d] ?? 0) + 1;
      for (final i in t.icons) {
        icons[i] = (icons[i] ?? 0) + 1;
      }
      for (final x in t.tags) {
        tags[x] = (tags[x] ?? 0) + 1;
      }
      for (final r in t.task.resources) {
        res[r] = (res[r] ?? 0) + 1;
      }
      for (final q in kFilterProperties) {
        if (topicHasProperty(t, q)) props[q] = (props[q] ?? 0) + 1;
      }
    }
    final milestones = topics.where((t) => t.task.milestone).length;
    final pastDue = topics.where((t) => isTaskOverdue(t.task, now)).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: Key('$kp-text'),
          controller: _text,
          onChanged: (v) => _change((x) => x.text = v, debounce: true),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            hintText: 'Zweigtext enthält … (auch Notiz, Tag)',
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
        const SizedBox(height: 10),
        Row(
          children: [
            Text('Abgleich', style: criteriaLabelStyle(p)),
            const Spacer(),
            SegmentSwitch(
              labels: const ['Alle (UND)', 'Eine (ODER)'],
              index: c.matchAll ? 0 : 1,
              onTap: (i) => _change((x) => x.matchAll = i == 0),
              keyPrefix: '$kp-match',
            ),
          ],
        ),
        const SizedBox(height: 6),
        _section(p, 'Priorität', [
          for (final pr in [1, 2, 3, 4, 5, 6, 7, 8, 9, 0])
            if (prio.containsKey(pr))
              _check(
                p,
                key: 'prio-$pr',
                lead: pr == 0 ? null : PriorityMarkerView(pr, size: 16),
                label: pr == 0 ? 'Ohne Priorität' : 'Priorität $pr',
                count: prio[pr]!,
                on: c.priorities.contains(pr),
                onTap: () => _change((x) => toggleIn(x.priorities, pr)),
              ),
        ]),
        _section(p, 'Fortschritt', [
          for (final g in [...progressSteps, -1])
            if (prog.containsKey(g))
              _check(
                p,
                key: 'progress-$g',
                lead: g < 0 ? null : ProgressMarkerView(g, size: 16),
                label: g < 0
                    ? 'Ohne Fortschritt'
                    : g == 100
                    ? 'Erledigt (100 %)'
                    : '$g %',
                count: prog[g]!,
                on: c.progress.contains(g),
                onTap: () => _change((x) => toggleIn(x.progress, g)),
              ),
        ]),
        _section(p, 'Fälligkeit', [
          for (final d in DueFilter.values)
            if (due.containsKey(d))
              _check(
                p,
                key: 'due-${d.name}',
                lead: Icon(
                  d == DueFilter.overdue
                      ? Icons.warning_amber_rounded
                      : Icons.event_outlined,
                  size: 16,
                  color: d == DueFilter.overdue ? p.warning : p.textMuted,
                ),
                label: d.label,
                count: due[d]!,
                on: c.due.contains(d),
                onTap: () => _change((x) => toggleIn(x.due, d)),
              ),
        ]),
        _section(p, 'Aufgabeninfo', [
          _dateRow(
            p,
            label: 'Start',
            key: 'start',
            value: c.start,
            from: c.startFrom,
            to: c.startTo,
            onChanged: (v, f, t) => _change((x) {
              x
                ..start = v
                ..startFrom = f
                ..startTo = t;
            }),
          ),
          _dateRow(
            p,
            label: 'Ende',
            key: 'end',
            value: c.end,
            from: c.endFrom,
            to: c.endTo,
            onChanged: (v, f, t) => _change((x) {
              x
                ..end = v
                ..endFrom = f
                ..endTo = t;
            }),
          ),
          _durationRow(p, c),
          _check(
            p,
            key: 'milestone',
            lead: Icon(Icons.diamond_outlined, size: 16, color: p.textMuted),
            label: 'Meilenstein',
            count: milestones,
            on: c.milestone,
            onTap: () => _change((x) => x.milestone = !x.milestone),
          ),
          _check(
            p,
            key: 'pastdue',
            lead: Icon(
              Icons.warning_amber_rounded,
              size: 16,
              color: p.warning,
            ),
            label: 'Überfällig',
            count: pastDue,
            on: c.pastDue,
            onTap: () => _change((x) => x.pastDue = !x.pastDue),
          ),
        ]),
        _section(p, 'Weitere Eigenschaften', [
          for (final q in kFilterProperties)
            _check(
              p,
              key: 'prop-${q.name}',
              lead: Icon(_propertyIcon(q), size: 16, color: p.textMuted),
              label: q.label,
              count: props[q] ?? 0,
              on: c.properties.contains(q),
              onTap: () => _change((x) => toggleIn(x.properties, q)),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 6),
            child: Row(
              children: [
                Text('Übereinstimmung', style: criteriaLabelStyle(p)),
                const Spacer(),
                SegmentSwitch(
                  labels: const ['Einer', 'Aller'],
                  index: c.propertiesMatchAll ? 1 : 0,
                  onTap: (i) => _change((x) => x.propertiesMatchAll = i == 1),
                  keyPrefix: '$kp-propmatch',
                ),
              ],
            ),
          ),
        ]),
        if (icons.isNotEmpty)
          _section(p, 'Symbole', [
            for (final e in icons.entries)
              _check(
                p,
                key: 'icon-${e.key}',
                lead: StockIconView(e.key, size: 16),
                label: StockIcons.info(e.key)?.label ?? e.key,
                count: e.value,
                on: c.icons.contains(e.key),
                onTap: () => _change((x) => toggleIn(x.icons, e.key)),
              ),
          ]),
        if (tags.isNotEmpty)
          _section(p, 'Tags', [
            for (final e
                in (tags.entries.toList()
                  ..sort((a, b) => a.key.compareTo(b.key))))
              _check(
                p,
                key: 'tag-${e.key}',
                lead: Icon(Icons.sell_outlined, size: 15, color: p.textMuted),
                label: e.key,
                count: e.value,
                on: c.tags.contains(e.key),
                onTap: () => _change((x) => toggleIn(x.tags, e.key)),
              ),
          ]),
        if (res.isNotEmpty)
          _section(p, 'Ressourcen', [
            for (final e in res.entries)
              _check(
                p,
                key: 'res-${e.key}',
                lead: Icon(
                  Icons.person_outline_rounded,
                  size: 16,
                  color: p.textMuted,
                ),
                label: e.key,
                count: e.value,
                on: c.resources.contains(e.key),
                onTap: () => _change((x) => toggleIn(x.resources, e.key)),
              ),
          ]),
        const SizedBox(height: 8),
        _check(
          p,
          key: 'expand',
          label: 'Zweige erweitern, um alle Treffer anzuzeigen',
          on: c.expandMatches,
          onTap: () => _change((x) => x.expandMatches = !x.expandMatches),
        ),
      ],
    );
  }

  static IconData _propertyIcon(QueryProperty q) => switch (q) {
    QueryProperty.hyperlink => Icons.link_rounded,
    QueryProperty.notes => Icons.sticky_note_2_outlined,
    QueryProperty.attachments => Icons.attach_file_rounded,
    QueryProperty.alert => Icons.alarm_rounded,
    _ => Icons.label_outline_rounded,
  };

  Widget _dateRow(
    AreolePalette p, {
    required String label,
    required String key,
    required QueryDate value,
    required DateTime? from,
    required DateTime? to,
    required void Function(QueryDate v, DateTime? from, DateTime? to)
    onChanged,
  }) {
    final kp = widget.keyPrefix;
    String fmt(DateTime? d) =>
        d == null ? '…' : formatDateTime(d, DateTimeStyle.date);
    // „Datum auswählen …": von und bis nacheinander (leer = offen).
    Future<void> pickRange() async {
      final now = widget.now ?? DateTime.now();
      final a = await showGermanDatePicker(
        context,
        initial: from ?? now,
        title: '$label ab',
        today: now,
      );
      if (a == null || !mounted) return;
      final b = await showGermanDatePicker(
        context,
        initial: to ?? a.date ?? now,
        title: '$label bis',
        today: now,
      );
      if (b == null) return;
      var f = a.date, t = b.date;
      if (f != null && t != null && t.isBefore(f)) (f, t) = (t, f);
      onChanged(QueryDate.custom, f, t);
    }

    return Padding(
      padding: const EdgeInsets.only(left: 6, top: 4, bottom: 2),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(label, style: criteriaLabelStyle(p)),
          ),
          Expanded(
            child: CompactDropdown<QueryDate>(
              key: Key('$kp-$key'),
              value: value,
              items: {for (final q in QueryDate.taskChoices) q: q.label},
              onChanged: (v) {
                if (v == QueryDate.custom) {
                  pickRange();
                } else {
                  onChanged(v, null, null);
                }
              },
            ),
          ),
          if (value == QueryDate.custom)
            TextButton(
              onPressed: pickRange,
              child: Text(
                '${fmt(from)} – ${fmt(to)}',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 11.5,
                  fontFeatures: kTabularFigures,
                  color: p.accent,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _durationRow(AreolePalette p, TopicFilter c) {
    final kp = widget.keyPrefix;
    return Padding(
      padding: const EdgeInsets.only(left: 6, top: 4, bottom: 4),
      child: Row(
        children: [
          SizedBox(width: 44, child: Text('Dauer', style: criteriaLabelStyle(p))),
          Expanded(
            flex: 3,
            child: CompactDropdown<QueryCompare?>(
              key: Key('$kp-duration'),
              value: c.durationCompare,
              items: {
                null: '<Keine>',
                for (final q in QueryCompare.values) q: q.label,
              },
              onChanged: (v) => _change((x) => x.durationCompare = v),
            ),
          ),
          if (c.durationCompare != null) ...[
            const SizedBox(width: 6),
            SizedBox(
              width: 46,
              child: _NumberField(
                key: Key('$kp-duration-value'),
                value: c.duration,
                onChanged: (v) => _change((x) => x.duration = v),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: CompactDropdown<QueryDurationUnit>(
                value: c.durationUnit,
                items: {
                  for (final u in QueryDurationUnit.values.skip(1))
                    u: u.label,
                },
                onChanged: (v) => _change((x) => x.durationUnit = v),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _section(AreolePalette p, String title, List<Widget> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    final open = !_collapsed.contains(title);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: Key('${widget.keyPrefix}-section-$title'),
            borderRadius: BorderRadius.circular(AreoleRadius.s),
            onTap: () => setState(() {
              if (!_collapsed.remove(title)) _collapsed.add(title);
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    open
                        ? Icons.expand_more_rounded
                        : Icons.chevron_right_rounded,
                    size: 18,
                    color: p.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (open) ...items,
        ],
      ),
    );
  }

  Widget _check(
    AreolePalette p, {
    required String key,
    required String label,
    required bool on,
    required VoidCallback onTap,
    int? count,
    Widget? lead,
  }) => CriteriaCheck(
    key: Key('${widget.keyPrefix}-$key'),
    label: label,
    on: on,
    onTap: onTap,
    count: count,
    lead: lead,
  );
}

void toggleIn<T>(Set<T> s, T v) {
  if (!s.remove(v)) s.add(v);
}

TextStyle criteriaLabelStyle(AreolePalette p) => TextStyle(
  fontFamily: kAreoleFont,
  fontSize: 11,
  fontWeight: FontWeight.w600,
  color: p.textMuted,
);

/// Häkchenzeile im INTSODE-Stil (Kasten · Symbol · Text · Anzahl).
class CriteriaCheck extends StatelessWidget {
  const CriteriaCheck({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
    this.count,
    this.lead,
    this.enabled = true,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;
  final int? count;
  final Widget? lead;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(AreoleRadius.s),
      onTap: enabled ? onTap : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.only(left: 6, right: 4),
        decoration: BoxDecoration(
          color: on ? p.accentSoft : null,
          borderRadius: BorderRadius.circular(AreoleRadius.s),
        ),
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: Row(
            children: [
              AnimatedContainer(
                duration: AreoleMotion.fast,
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: on ? p.accent : null,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: on ? p.accent : p.textMuted.withValues(alpha: 0.6),
                    width: 1.4,
                  ),
                ),
                child: on
                    ? const Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: AreoleColors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              if (lead != null) ...[lead!, const SizedBox(width: 8)],
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 12.5,
                      color: p.textBody,
                    ),
                  ),
                ),
              ),
              if (count != null)
                Text(
                  '$count',
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 11.5,
                    color: p.textMuted,
                    fontFeatures: kTabularFigures,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kleine Auswahlliste im INTSODE-Stil.
class CompactDropdown<T> extends StatelessWidget {
  const CompactDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
        border: Border.all(color: p.chromeLine),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          dropdownColor: p.chrome,
          icon: Icon(Icons.expand_more_rounded, size: 16, color: p.textMuted),
          style: TextStyle(
            fontFamily: kAreoleFont,
            fontSize: 12,
            color: p.textBody,
          ),
          items: [
            for (final e in items.entries)
              DropdownMenuItem<T>(
                value: e.key,
                child: Text(e.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => onChanged(v as T),
        ),
      ),
    );
  }
}

class _NumberField extends StatefulWidget {
  const _NumberField({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final TextEditingController _c = TextEditingController(
    text: '${widget.value}',
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 30,
      child: TextField(
        controller: _c,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 12,
          fontFeatures: kTabularFigures,
          color: p.textBody,
        ),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          filled: true,
          fillColor: p.chromeRaised,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
            borderSide: BorderSide(color: p.chromeLine),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
            borderSide: BorderSide(color: p.chromeLine),
          ),
        ),
        onChanged: (v) {
          final n = int.tryParse(v.trim());
          if (n != null && n >= 0) widget.onChanged(n);
        },
      ),
    );
  }
}

/// Segment-Schalter im INTSODE-Stil.
class SegmentSwitch extends StatelessWidget {
  const SegmentSwitch({
    super.key,
    required this.labels,
    required this.index,
    required this.onTap,
    this.expand = false,
    this.keyPrefix,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onTap;
  final bool expand;
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget seg(int i) {
      final on = i == index;
      final child = GestureDetector(
        key: keyPrefix == null ? null : Key('$keyPrefix-$i'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(i),
        child: AnimatedContainer(
          duration: AreoleMotion.fast,
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? p.chrome : null,
            borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
            boxShadow: on ? AreoleShadows.topic(p.brightness) : null,
          ),
          child: Text(
            labels[i],
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12,
              fontWeight: on ? FontWeight.w600 : FontWeight.w500,
              color: on ? p.text : p.textMuted,
            ),
          ),
        ),
      );
      return expand ? Expanded(child: child) : child;
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(color: p.chromeLine),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [for (var i = 0; i < labels.length; i++) seg(i)],
      ),
    );
  }
}
