// Tages-Hilfen (reines Dart): Tage zählen und verschieben ohne
// Sommerzeit-Fallen, Wochen- und Monatsanfang (Wochen laufen wie in
// Deutschland von Montag bis Sonntag), OLE-Datum (Tage seit 30.12.1899,
// wie Excel und die Referenz es speichern) und deutsche Monats- und
// Wochentagsnamen.

/// Tagesanfang von [d] (Uhrzeit weg).
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// [d] um [n] Kalendertage verschoben; die Uhrzeit bleibt (die Referenz
/// speichert Fälligkeiten oft mit 08:00 – das soll erhalten bleiben).
DateTime shiftDays(DateTime d, int n) =>
    DateTime(d.year, d.month, d.day + n, d.hour, d.minute, d.second);

/// Kalendertage von [a] bis [b] (b − a), unabhängig von der Uhrzeit.
int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Liegen [a] und [b] am selben Kalendertag?
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Montag der Woche von [d].
DateTime startOfWeek(DateTime d) => shiftDays(dayOf(d), 1 - d.weekday);

/// Erster Tag des Monats von [d].
DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);

final _oleEpoch = DateTime.utc(1899, 12, 30);

/// OLE-Datum von [d]: Tage seit 30.12.1899, Uhrzeit als Tagesbruchteil
/// (Ortszeit-Felder, ohne Sommerzeit-Verschiebung).
double oleDateSerial(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second)
        .difference(_oleEpoch)
        .inSeconds /
    Duration.secondsPerDay;

/// Datum (Ortszeit) aus einem OLE-Datum, auf Sekunden gerundet.
DateTime dateFromOleSerial(double serial) {
  final u = _oleEpoch.add(
    Duration(seconds: (serial * Duration.secondsPerDay).round()),
  );
  return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second);
}

const germanMonths = [
  'Januar',
  'Februar',
  'März',
  'April',
  'Mai',
  'Juni',
  'Juli',
  'August',
  'September',
  'Oktober',
  'November',
  'Dezember',
];

const germanMonthsShort = [
  'Jan.',
  'Feb.',
  'März',
  'Apr.',
  'Mai',
  'Juni',
  'Juli',
  'Aug.',
  'Sep.',
  'Okt.',
  'Nov.',
  'Dez.',
];

const germanWeekdays = [
  'Montag',
  'Dienstag',
  'Mittwoch',
  'Donnerstag',
  'Freitag',
  'Samstag',
  'Sonntag',
];

const germanWeekdaysShort = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
