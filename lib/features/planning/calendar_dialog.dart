// Dialog „Map-Kalender" – wie die „Kalender- und Anzeigeoptionen" der
// Referenz 17: Arbeitstage (Mo–So), Arbeitsstunden pro Tag (1–24) und
// Feiertage (Hinzufügen/Löschen). Areole schlägt zusätzlich die gesetzlichen
// Feiertage eines Bundeslands vor. „Übernehmen" ist ein Undo-Schritt und
// passt wie die Referenz alle Termine an (Fällig = Start + Dauer im neuen
// Kalender, Abhängigkeiten und Aufrollen-Zweige werden nachgerechnet).
// Abschnitt „Aufgabenanzeige" wie die Referenz: überfällige, gefährdete und
// abgeschlossene Aufgaben hervorheben (je Farbe oder aus) und „Nur
// aufgerollte Zweige hervorheben" (`task_highlight.dart`).

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/platform_keys.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/task_highlight.dart';
import '../../model/task_schedule.dart';
import '../export/dialog_frame.dart';
import '../../design/color_swatches.dart' show ColorSwatches;
import '../tasks/german_date_picker.dart' show showGermanDatePicker;
import 'german_holidays.dart';
import 'highlight_actions.dart';
import 'plan_actions.dart';
import 'plan_dates.dart';

/// Öffnet den Dialog für [doc]; liefert true, wenn übernommen wurde.
Future<bool> showMapCalendarDialog(BuildContext context, MapDocument doc) async {
  final r = await showDialog<bool>(
    context: context,
    useSafeArea: !isCompact(context),
    builder: (_) => MapCalendarDialog(doc: doc),
  );
  return r ?? false;
}

class MapCalendarDialog extends StatefulWidget {
  const MapCalendarDialog({super.key, required this.doc, this.today});
  final MapDocument doc;

  /// Für Tests/Screenshots: festes „heute" (Jahr der Vorschläge).
  final DateTime? today;

  /// Zuletzt gewähltes Bundesland (Sitzung).
  static GermanState? lastState;

  @override
  State<MapCalendarDialog> createState() => _MapCalendarDialogState();
}

class _MapCalendarDialogState extends State<MapCalendarDialog> {
  late final MapCalendar _orig = widget.doc.map.workCalendar;
  late final List<bool> _days = [
    for (var d = 1; d <= 7; d++) _orig.isWorkWeekday(d),
  ];
  late int _hours = _orig.workHours;
  late final List<DateTime> _holidays = [..._orig.holidays];

  // Aufgabenanzeige
  late bool _highlightAll = widget.doc.map.taskHighlights;
  late TaskHighlightColors _colors = widget.doc.map.taskHighlightColors;

  // Vorschläge
  GermanState? _state = MapCalendarDialog.lastState;
  late int _year = _today.year;
  final Set<DateTime> _picked = {};
  bool _suggest = false;

  DateTime get _today => widget.today ?? PlanningClock.today();

  MapCalendar get _calendar => MapCalendar.of(
    workdays: _days,
    workHours: _hours,
    holidays: _holidays,
  );

  bool get _highlightChanged =>
      _highlightAll != widget.doc.map.taskHighlights ||
      _colors != widget.doc.map.taskHighlightColors;

  bool get _changed => _calendar != _orig || _highlightChanged;

  void _apply() {
    if (_calendar != _orig) setMapCalendar(widget.doc, _calendar);
    if (_highlightChanged) {
      setTaskHighlights(widget.doc, all: _highlightAll, colors: _colors);
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _addHoliday() async {
    final r = await showGermanDatePicker(
      context,
      title: 'Feiertag hinzufügen',
      initial: _today,
      today: _today,
    );
    final d = r?.date;
    if (d == null || !mounted) return;
    setState(() {
      if (!_holidays.any((h) => sameDay(h, d))) {
        _holidays.add(DateTime(d.year, d.month, d.day));
        _holidays.sort();
      }
    });
  }

  void _openSuggestions() {
    setState(() {
      _suggest = true;
      _state ??= GermanState.sn;
      _prefill();
    });
  }

  /// Gesetzliche Feiertage des Jahres vorauswählen (optionale nicht).
  void _prefill() {
    _picked
      ..clear()
      ..addAll([
        for (final h in germanHolidays(_year, _state))
          if (!h.optional && !_holidays.any((x) => sameDay(x, h.date))) h.date,
      ]);
  }

  void _takeSuggestions() {
    setState(() {
      for (final d in _picked) {
        if (!_holidays.any((h) => sameDay(h, d))) _holidays.add(d);
      }
      _holidays.sort();
      _picked.clear();
      _suggest = false;
      MapCalendarDialog.lastState = _state;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final compact = isCompact(context);
    final work = _workSection(context);
    final tasks = _taskSection(context);
    final holidays = _holidaySection(context);
    Widget column(List<Widget> children) => ListView(
          padding: const EdgeInsets.all(AreoleSpace.xl),
          children: children,
        );
    final divider = VerticalDivider(width: 1, color: p.chromeLine);
    final body = compact
        ? ListView(
            padding: const EdgeInsets.all(AreoleSpace.l),
            children: [work, tasks, holidays],
          )
        // Breit: Arbeitszeit | Aufgabenanzeige | Feiertage, sonst die
        // Aufgabenanzeige unter der Arbeitszeit.
        : LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 980;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 330,
                    child: column(wide ? [work] : [work, tasks]),
                  ),
                  divider,
                  if (wide) ...[
                    SizedBox(width: 330, child: column([tasks])),
                    divider,
                  ],
                  Expanded(child: column([holidays])),
                ],
              );
            },
          );
    return AreoleDialogFrame(
      title: 'Map-Kalender',
      subtitle: 'Werktage, Feiertage und Aufgabenanzeige dieser Map',
      icon: Icons.event_available_outlined,
      maxWidth: 1160,
      maxHeight: 640,
      body: body,
      leadingFooter: compact
          ? null
          : Text(
              'Termine werden angepasst: Fällig = Start + Dauer in Werktagen.',
              style: TextStyle(fontSize: 12, color: p.textMuted),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('calendar-apply'),
          onPressed: _changed ? _apply : null,
          child: const Text('Übernehmen'),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ Arbeitszeit

  Widget _workSection(BuildContext context) {
    final p = context.palette;
    final perWeek = _days.where((d) => d).length;
    return OptionSection(
      title: 'Arbeitszeit',
      hint: 'Gilt für alle Aufgaben dieser Map.',
      children: [
        Text('Arbeitstage', style: TextStyle(fontSize: 13.5, color: p.textBody)),
        const SizedBox(height: AreoleSpace.s),
        Wrap(
          spacing: 5,
          runSpacing: 6,
          children: [
            for (var i = 0; i < 7; i++)
              _DayChip(
                key: Key('calendar-day-$i'),
                label: germanWeekdaysShort[i],
                selected: _days[i],
                // Mindestens ein Arbeitstag bleibt.
                onTap: _days[i] && perWeek == 1
                    ? null
                    : () => setState(() => _days[i] = !_days[i]),
              ),
          ],
        ),
        const SizedBox(height: AreoleSpace.l),
        StepperRow(
          key: const Key('calendar-hours'),
          label: 'Arbeitsstunden pro Tag (1–24)',
          value: _hours,
          min: 1,
          max: 24,
          suffix: ' h',
          onChanged: (v) => setState(() => _hours = v),
        ),
        const SizedBox(height: AreoleSpace.m),
        Container(
          padding: const EdgeInsets.all(AreoleSpace.m),
          decoration: BoxDecoration(
            color: p.chromeRaised,
            borderRadius: BorderRadius.circular(AreoleRadius.m),
          ),
          child: Row(
            children: [
              Icon(Icons.schedule_rounded, size: 18, color: p.accent),
              const SizedBox(width: AreoleSpace.s),
              Expanded(
                child: Text(
                  '$perWeek ${perWeek == 1 ? 'Werktag' : 'Werktage'} × $_hours h '
                  '= ${perWeek * _hours} h je Woche · 1 Werktag Dauer = $_hours h',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: p.textBody,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!_calendar.isStandard) ...[
          const SizedBox(height: AreoleSpace.s),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('calendar-reset'),
              onPressed: () => setState(() {
                for (var i = 0; i < 7; i++) {
                  _days[i] = i < 5;
                }
                _hours = 8;
                _holidays.clear();
              }),
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Standard (Mo–Fr, 8 h, keine Feiertage)'),
            ),
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------ Aufgabenanzeige

  /// Farbfelder je Zustand: Standardfarbe der Referenz zuerst, dazu einige
  /// helle Töne (eine abweichende Farbe aus der Datei kommt dazu).
  List<int> _swatches(TaskHighlightKind k) {
    final d = TaskHighlightColors.defaultOf(k);
    final list = [
      d,
      for (final c in const [
        0xffffcccc, 0xfffdf1e7, 0xffffffb9, 0xffabe595, 0xffe2f4fd, //
        0xffede7f6,
      ])
        if (c != d) c,
    ];
    final own = _colors.colorOf(k);
    if (own != null && !list.contains(own)) list.add(own);
    return list;
  }

  Widget _taskSection(BuildContext context) {
    final p = context.palette;
    final stored = storedHighlightFills(widget.doc.map).length;
    Widget kindRow(TaskHighlightKind k, String label) => Padding(
          padding: const EdgeInsets.only(bottom: AreoleSpace.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 13.5, color: p.textBody)),
              const SizedBox(height: 4),
              ColorSwatches(
                key: Key('highlight-${k.name}'),
                keyPrefix: 'highlight-${k.name}',
                colors: _swatches(k),
                selected: _colors.colorOf(k),
                nullLabel: 'Nicht hervorheben',
                onPick: (c) => setState(() => _colors = _colors.withColor(k, c)),
              ),
            ],
          ),
        );
    return OptionSection(
      title: 'Aufgabenanzeige',
      hint: 'Zweige farbig hinterlegen; die eigene Füllfarbe kommt zurück, '
          'sobald der Zustand endet.',
      children: [
        kindRow(TaskHighlightKind.pastDue, 'Überfällige Aufgaben hervorheben'),
        kindRow(TaskHighlightKind.atRisk, 'Gefährdete Aufgaben hervorheben'),
        kindRow(
          TaskHighlightKind.completed,
          'Abgeschlossene Aufgaben hervorheben',
        ),
        SwitchRow(
          key: const Key('highlight-rollup-only'),
          label: 'Nur aufgerollte Zweige hervorheben',
          subtitle: _highlightAll
              ? 'Aus: alle Zweige mit Aufgabeninfo'
              : 'An: nur „Aufgabeninfo bis hierhin aufrollen"',
          value: !_highlightAll,
          onChanged: (v) => setState(() => _highlightAll = !v),
        ),
        if (stored > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: Tooltip(
              message: 'Füllfarben, die nur wegen einer früheren Hervorhebung '
                  'am Zweig stehen (z. B. Grün an erledigten Zweigen), '
                  'aus der Datei entfernen. Rückgängig mit ${keysText('Strg+Z')}.',
              child: TextButton.icon(
                key: const Key('highlight-clear-stored'),
                onPressed: () => setState(
                  () => clearStoredHighlightFills(widget.doc),
                ),
                icon: const Icon(Icons.format_color_reset_outlined, size: 18),
                label: Text(
                  'Gespeicherte Hervorhebungsfarben entfernen '
                  '($stored ${stored == 1 ? 'Zweig' : 'Zweige'})',
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------ Feiertage

  Widget _holidaySection(BuildContext context) {
    final p = context.palette;
    return OptionSection(
      title: 'Feiertage',
      hint: 'Freie Tage zählen nicht als Werktage und sind im Gantt grau.',
      children: [
        Wrap(
          spacing: AreoleSpace.s,
          runSpacing: AreoleSpace.s,
          children: [
            OutlinedButton.icon(
              key: const Key('calendar-add'),
              onPressed: _addHoliday,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Hinzufügen …'),
            ),
            OutlinedButton.icon(
              key: const Key('calendar-suggest'),
              onPressed: _suggest ? null : _openSuggestions,
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: const Text('Deutsche Feiertage vorschlagen'),
            ),
            if (_holidays.isNotEmpty)
              TextButton(
                key: const Key('calendar-clear'),
                onPressed: () => setState(_holidays.clear),
                child: const Text('Alle löschen'),
              ),
          ],
        ),
        if (_suggest) ...[
          const SizedBox(height: AreoleSpace.m),
          _suggestions(context),
        ],
        const SizedBox(height: AreoleSpace.m),
        if (_holidays.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AreoleSpace.m),
            child: Text(
              'Noch keine Feiertage.',
              style: TextStyle(fontSize: 13, color: p.textMuted),
            ),
          )
        else
          for (final h in _holidays) _holidayRow(context, h),
      ],
    );
  }

  Widget _holidayRow(BuildContext context, DateTime h) {
    final p = context.palette;
    final name = germanHolidayName(h, _state);
    final off = !_calendar.isWorkWeekday(h.weekday);
    return Container(
      key: Key('holiday-${formatDay(h, year: true)}'),
      height: 36,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 112,
            child: Text(
              '${germanWeekdaysShort[h.weekday - 1]} ${formatDay(h, year: true)}',
              style: TextStyle(
                fontSize: 13,
                color: p.text,
                fontFeatures: kTabularFigures,
              ),
            ),
          ),
          Expanded(
            child: Text(
              name ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: p.textMuted),
            ),
          ),
          if (off)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Tooltip(
                message: 'Fällt ohnehin auf einen freien Wochentag.',
                child: Icon(Icons.info_outline_rounded, size: 15, color: p.textMuted),
              ),
            ),
          IconButton(
            tooltip: 'Feiertag löschen',
            iconSize: 17,
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _holidays.remove(h)),
            icon: Icon(Icons.close_rounded, color: p.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _suggestions(BuildContext context) {
    final p = context.palette;
    final list = germanHolidays(_year, _state);
    return Container(
      key: const Key('calendar-suggestions'),
      padding: const EdgeInsets.fromLTRB(
        AreoleSpace.m,
        AreoleSpace.s,
        AreoleSpace.m,
        AreoleSpace.m,
      ),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        border: Border.all(color: p.chromeLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AreoleSpace.m,
            runSpacing: AreoleSpace.s,
            children: [
              DropdownButton<GermanState>(
                key: const Key('calendar-state'),
                value: _state,
                isDense: true,
                underline: const SizedBox.shrink(),
                onChanged: (s) => setState(() {
                  _state = s;
                  _prefill();
                }),
                items: [
                  for (final s in GermanState.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
              ),
              for (final y in [_today.year, _today.year + 1, _today.year + 2])
                ChoiceChip(
                  key: Key('calendar-year-$y'),
                  label: Text('$y'),
                  selected: _year == y,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() {
                    _year = y;
                    _prefill();
                  }),
                ),
            ],
          ),
          const SizedBox(height: AreoleSpace.s),
          Row(
            children: [
              FilledButton.tonal(
                key: const Key('calendar-take'),
                onPressed: _picked.isEmpty ? null : _takeSuggestions,
                child: Text(
                  _picked.length == 1
                      ? '1 Feiertag übernehmen'
                      : '${_picked.length} Feiertage übernehmen',
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _suggest = false),
                child: const Text('Schließen'),
              ),
            ],
          ),
          const SizedBox(height: AreoleSpace.xs),
          for (final h in list)
            _SuggestionRow(
              suggestion: h,
              already: _holidays.any((x) => sameDay(x, h.date)),
              picked: _picked.contains(h.date),
              onChanged: (v) => setState(() {
                if (v) {
                  _picked.add(h.date);
                } else {
                  _picked.remove(h.date);
                }
              }),
            ),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: selected ? 'Arbeitstag' : 'frei',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        child: AnimatedContainer(
          duration: AreoleMotion.fast,
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.accent : p.chromeRaised,
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            border: Border.all(color: selected ? p.accent : p.chromeLine),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? (p.isDark ? AreoleColors.ink : Colors.white)
                  : p.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.suggestion,
    required this.already,
    required this.picked,
    required this.onChanged,
  });
  final HolidaySuggestion suggestion;
  final bool already;
  final bool picked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = suggestion.date;
    return InkWell(
      onTap: already ? null : () => onChanged(!picked),
      child: SizedBox(
        height: 30,
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Checkbox(
                value: already || picked,
                visualDensity: VisualDensity.compact,
                onChanged: already ? null : (v) => onChanged(v ?? false),
              ),
            ),
            SizedBox(
              width: 104,
              child: Text(
                '${germanWeekdaysShort[d.weekday - 1]} ${formatDay(d, year: true)}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: p.textBody,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
            Expanded(
              child: Text(
                already ? '${suggestion.name} · schon eingetragen' : suggestion.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: suggestion.optional || already ? p.textMuted : p.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

