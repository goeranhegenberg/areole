// Deutscher Datumswähler (Monatsraster Mo–So) im Areole-Stil – ohne
// Lokalisierungs-Pakete, damit er überall gleich aussieht.

import 'package:flutter/material.dart';

// Weiterleitung: Monats- und Wochentagsnamen leben in model/day_math.dart.
export '../../model/day_math.dart' show germanMonths, germanWeekdaysShort;

import '../../design/areole_theme.dart';
import '../../model/day_math.dart';
import '../../design/tokens.dart';

/// `Mo, 07.09.2026`
String formatGermanDate(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${germanWeekdaysShort[d.weekday - 1]}, '
      '${two(d.day)}.${two(d.month)}.${d.year}';
}

/// Ergebnis des Wählers: [date] = gewählt, [cleared] = „Entfernen".
class DatePick {
  const DatePick.date(DateTime this.date) : cleared = false;
  const DatePick.clear() : date = null, cleared = true;
  final DateTime? date;
  final bool cleared;
}

/// Zeigt den Wähler. null = abgebrochen.
Future<DatePick?> showGermanDatePicker(
  BuildContext context, {
  DateTime? initial,
  required String title,
  DateTime? today,
}) => showDialog<DatePick>(
  context: context,
  builder: (_) => Dialog(
    child: GermanDatePicker(
      title: title,
      initial: initial,
      today: today ?? DateTime.now(),
    ),
  ),
);

class GermanDatePicker extends StatefulWidget {
  const GermanDatePicker({
    super.key,
    required this.title,
    required this.today,
    this.initial,
  });
  final String title;
  final DateTime? initial;
  final DateTime today;

  @override
  State<GermanDatePicker> createState() => _GermanDatePickerState();
}

class _GermanDatePickerState extends State<GermanDatePicker> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final base = widget.initial ?? widget.today;
    _month = DateTime(base.year, base.month);
  }

  bool _same(DateTime a, DateTime? b) =>
      b != null && a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final first = DateTime(_month.year, _month.month);
    final lead = first.weekday - 1; // Montag = 0
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final cells = <DateTime?>[
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= days; d++) DateTime(_month.year, _month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return SizedBox(
      width: 320,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
                color: p.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${germanMonths[_month.month - 1]} ${_month.year}',
                    key: const Key('picker-month'),
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('picker-prev'),
                  tooltip: 'Voriger Monat',
                  onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                IconButton(
                  key: const Key('picker-next'),
                  tooltip: 'Nächster Monat',
                  onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        germanWeekdaysShort[i],
                        style: TextStyle(
                          fontFamily: kAreoleFont,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: i >= 5
                              ? p.textMuted.withValues(alpha: 0.7)
                              : p.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (var r = 0; r < cells.length ~/ 7; r++)
              Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(child: _day(context, cells[r * 7 + c], c >= 5)),
                ],
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                TextButton(
                  key: const Key('picker-today'),
                  onPressed: () => Navigator.pop(
                    context,
                    DatePick.date(_dateOnly(widget.today)),
                  ),
                  child: const Text('Heute'),
                ),
                if (widget.initial != null)
                  TextButton(
                    key: const Key('picker-clear'),
                    onPressed: () =>
                        Navigator.pop(context, const DatePick.clear()),
                    child: Text(
                      'Entfernen',
                      style: TextStyle(color: p.warning),
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Abbrechen'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  Widget _day(BuildContext context, DateTime? d, bool weekend) {
    final p = context.palette;
    if (d == null) return const SizedBox(height: 38);
    final selected = _same(d, widget.initial);
    final today = _same(d, widget.today);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: selected ? p.accent : Colors.transparent,
        shape: CircleBorder(
          side: today && !selected
              ? BorderSide(color: p.accent, width: 1.4)
              : BorderSide.none,
        ),
        child: InkWell(
          key: Key('day-${d.day}'),
          customBorder: const CircleBorder(),
          onTap: () => Navigator.pop(context, DatePick.date(d)),
          child: SizedBox(
            height: 34,
            child: Center(
              child: Text(
                '${d.day}',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 13,
                  fontFeatures: kTabularFigures,
                  fontWeight: selected || today
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: selected
                      ? AreoleColors.white
                      : weekend
                      ? p.textMuted
                      : p.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
