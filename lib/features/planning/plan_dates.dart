// Datums-Hilfen der Planungsansichten (reines Dart): Tage zählen ohne
// Sommerzeit-Fallen, Werktage nach dem Map-Kalender (`MapCalendar`, Standard
// Mo–Fr wie die Referenz), Kalenderwochen nach ISO 8601 und deutsche
// Bezeichnungen.

import '../../model/day_math.dart';

// Weiterleitung: Tages-Hilfen und Monatsnamen leben in model/day_math.dart.
export '../../model/day_math.dart';
export '../../model/map_calendar.dart' show MapCalendar;

/// Kalenderwoche nach ISO 8601.
int isoWeek(DateTime d) {
  final thursday = shiftDays(dayOf(d), DateTime.thursday - d.weekday);
  final firstThursday = DateTime(thursday.year, 1, 1);
  return daysBetween(firstThursday, thursday) ~/ 7 + 1;
}

String _two(int v) => v.toString().padLeft(2, '0');

/// `02.11.` bzw. mit Jahr `02.11.2026`.
String formatDay(DateTime d, {bool year = false}) =>
    '${_two(d.day)}.${_two(d.month)}.${year ? d.year : ''}';

/// `Mo 02.11.`
String formatWeekday(DateTime d) =>
    '${germanWeekdaysShort[d.weekday - 1]} ${formatDay(d)}';

/// Zeitraum kurz deutsch: `2.–8. Nov. 2026`, über Monatsgrenzen
/// `30. Nov. – 6. Dez. 2026`.
String formatRange(DateTime a, DateTime b) {
  if (a.year != b.year) {
    return '${a.day}. ${germanMonthsShort[a.month - 1]} ${a.year} – '
        '${b.day}. ${germanMonthsShort[b.month - 1]} ${b.year}';
  }
  if (a.month != b.month) {
    return '${a.day}. ${germanMonthsShort[a.month - 1]} – '
        '${b.day}. ${germanMonthsShort[b.month - 1]} ${b.year}';
  }
  return '${a.day}.–${b.day}. ${germanMonthsShort[a.month - 1]} ${a.year}';
}

/// Uhr der Planungsansichten (Tests setzen einen festen Tag).
abstract final class PlanningClock {
  static DateTime Function() now = DateTime.now;
  static DateTime today() => dayOf(now());
}
