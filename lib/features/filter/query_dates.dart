// Datumsfilter des Power-Filters (`pri:DateCriteria` der Referenz):
// Zeitraum zu „Heute", „Diese Woche", „Bis Monatsende" … berechnen.
// Wochen laufen wie in Deutschland von Montag bis Sonntag.

import '../../model/day_math.dart';
import '../../model/map_views.dart';

/// Zeitraum [from] (einschließlich) bis [to] (ausschließlich).
class DateSpan {
  const DateSpan(this.from, this.to);
  final DateTime from;
  final DateTime to;

  bool contains(DateTime d) => !d.isBefore(from) && d.isBefore(to);

  @override
  String toString() => 'DateSpan($from – $to)';
}

/// Zeitraum zu [c] relativ zu [now]. `custom` nutzt [from]/[to]
/// (Tage einschließlich; fehlt eins, ist die Seite offen). `notUsed` = null.
DateSpan? querySpan(
  QueryDate c,
  DateTime now, {
  DateTime? from,
  DateTime? to,
}) {
  final today = dayOf(now);
  final monday = startOfWeek(today);
  final month = startOfMonth(today);
  final nextMonth = DateTime(today.year, today.month + 1);
  return switch (c) {
    QueryDate.notUsed => null,
    QueryDate.custom => DateSpan(
      from == null ? DateTime(0) : dayOf(from),
      to == null ? DateTime(9999) : shiftDays(dayOf(to), 1),
    ),
    QueryDate.yesterday => DateSpan(shiftDays(today, -1), today),
    QueryDate.today => DateSpan(today, shiftDays(today, 1)),
    QueryDate.tomorrow => DateSpan(shiftDays(today, 1), shiftDays(today, 2)),
    QueryDate.lastWeek => DateSpan(shiftDays(monday, -7), monday),
    QueryDate.thisWeek => DateSpan(monday, shiftDays(monday, 7)),
    QueryDate.nextWeek => DateSpan(shiftDays(monday, 7), shiftDays(monday, 14)),
    QueryDate.lastTwoWeeks => DateSpan(shiftDays(monday, -14), monday),
    QueryDate.nextTwoWeeks => DateSpan(shiftDays(monday, 7), shiftDays(monday, 21)),
    QueryDate.lastMonth => DateSpan(DateTime(today.year, today.month - 1), month),
    QueryDate.thisMonth => DateSpan(month, nextMonth),
    QueryDate.throughEndOfMonth => DateSpan(today, nextMonth),
    QueryDate.nextMonth => DateSpan(
      nextMonth,
      DateTime(today.year, today.month + 2),
    ),
  };
}

/// Passt [value] (Minuten) zum Vergleich [compare] mit [amount] [unit]?
bool compareDuration(
  int? value,
  QueryCompare compare,
  int amount,
  QueryDurationUnit unit,
) {
  if (value == null) return false;
  final limit = amount * unit.minutes;
  return switch (compare) {
    QueryCompare.greaterThan => value > limit,
    QueryCompare.lessThan => value < limit,
    QueryCompare.equalTo => value == limit,
  };
}
