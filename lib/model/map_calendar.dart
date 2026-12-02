// Map-Kalender wie in der Referenz 17 („Kalender- und Anzeigeoptionen" im
// Aufgabeninfo-Bereich): welche Wochentage Werktage sind, wie viele Stunden
// ein Werktag hat und welche Tage Feiertage (freie Tage) sind. Reines Dart.
//
// Die Referenz rechnet damit alle Termine: Fällig = Start + Dauer, wobei je
// Werktag `workHours` Stunden verbraucht werden; die Uhrzeit des
// Fälligkeitsdatums sind die am letzten Tag gearbeiteten Stunden
// (Standard 08:00, bei 6 h-Tagen 06:00, eine 9-h-Aufgabe endet am 2. Tag um
// 03:00). Ein Start an einem freien Tag rückt auf den nächsten Werktag.
// Per COM geprüft (Referenz 17.1.178, `tool/ref_calendar_check.ps1`).
//
// In der Datei steht der Kalender am Hauptthema im `cor:Custom` der
// Aufgabenplanung: `Calendar="0111110;46380.000000;…"` (7 Ziffern Sonntag …
// Samstag, 1 = Werktag; danach je Feiertag ein OLE-Datum = Tage seit
// 30.12.1899) und `WorkHours="6"` (siehe `format/mmap/mmap_planning.dart`).

import 'dart:math' as math;

import 'day_math.dart';

class MapCalendar {
  const MapCalendar({
    this.workdayMask = _monToFri,
    this.workHours = 8,
    this.holidays = const [],
  });

  /// Kalender aus Werktag-Liste (Index 0 = Montag … 6 = Sonntag).
  factory MapCalendar.of({
    required List<bool> workdays,
    int workHours = 8,
    Iterable<DateTime> holidays = const [],
  }) {
    var mask = 0;
    for (var i = 0; i < 7 && i < workdays.length; i++) {
      if (workdays[i]) mask |= 1 << i;
    }
    return MapCalendar(
      workdayMask: mask == 0 ? _monToFri : mask,
      workHours: workHours.clamp(1, 24),
      holidays: _normalize(holidays),
    );
  }

  /// Standard der Referenz: Montag bis Freitag, 8 Stunden, keine Feiertage.
  static const standard = MapCalendar();

  static const _monToFri = 0x1F;

  /// Werktage als Bits (Bit 0 = Montag … Bit 6 = Sonntag).
  final int workdayMask;

  /// Arbeitsstunden je Werktag (1–24).
  final int workHours;

  /// Feiertage (freie Tage), aufsteigend, nur Tagesdaten.
  final List<DateTime> holidays;

  int get minutesPerDay => workHours * 60;

  /// Ist [weekday] (`DateTime.monday` … `DateTime.sunday`) ein Werktag?
  bool isWorkWeekday(int weekday) => workdayMask & (1 << (weekday - 1)) != 0;

  /// Werktage je Woche.
  int get workdaysPerWeek {
    var n = 0;
    for (var d = 1; d <= 7; d++) {
      if (isWorkWeekday(d)) n++;
    }
    return n;
  }

  bool get isStandard =>
      workdayMask == _monToFri && workHours == 8 && holidays.isEmpty;

  static final Expando<Set<int>> _keys = Expando('holidays');
  Set<int> get _holidayKeys =>
      _keys[this] ??= {for (final h in holidays) _key(h)};

  static int _key(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  bool isHoliday(DateTime d) => _holidayKeys.contains(_key(d));

  /// Werktag = Wochentag ist Werktag und kein Feiertag.
  bool isWorkingDay(DateTime d) =>
      isWorkWeekday(d.weekday) && (holidays.isEmpty || !isHoliday(d));

  // ------------------------------------------------------------ Tage

  /// Nächster Werktag nach [d] (Uhrzeit weg).
  DateTime nextWorkday(DateTime d) {
    var x = shiftDays(dayOf(d), 1);
    for (var guard = 0; !isWorkingDay(x) && guard < 3660; guard++) {
      x = shiftDays(x, 1);
    }
    return x;
  }

  /// Voriger Werktag vor [d].
  DateTime previousWorkday(DateTime d) {
    var x = shiftDays(dayOf(d), -1);
    for (var guard = 0; !isWorkingDay(x) && guard < 3660; guard++) {
      x = shiftDays(x, -1);
    }
    return x;
  }

  /// [d], wenn Werktag, sonst der nächste (Start an freiem Tag rückt wie in
  /// der Referenz auf den nächsten Werktag).
  DateTime onOrAfter(DateTime d) =>
      isWorkingDay(d) ? dayOf(d) : nextWorkday(d);

  /// [d], wenn Werktag, sonst der vorige.
  DateTime onOrBefore(DateTime d) =>
      isWorkingDay(d) ? dayOf(d) : previousWorkday(d);

  /// Werktage von [start] bis [end] einschließlich (0, wenn [end] davor).
  int workdaysBetween(DateTime start, DateTime end) {
    final a = dayOf(start);
    final b = dayOf(end);
    if (b.isBefore(a)) return 0;
    // Ganze Wochen auf einmal, den Rest ab dem Wochentag von [a] einzeln,
    // danach die Feiertage im Zeitraum, die auf einen Werktag fallen.
    final days = daysBetween(a, b) + 1;
    var n = days ~/ 7 * workdaysPerWeek;
    for (var i = 0; i < days % 7; i++) {
      if (isWorkWeekday((a.weekday - 1 + i) % 7 + 1)) n++;
    }
    if (holidays.isEmpty) return n;
    final seen = <int>{};
    for (final h in holidays) {
      final d = dayOf(h);
      if (!d.isBefore(a) &&
          !d.isAfter(b) &&
          isWorkWeekday(d.weekday) &&
          seen.add(_key(d))) {
        n--;
      }
    }
    return n;
  }

  /// Datum [workdays] Werktage nach [start] (0 = [start] selbst).
  DateTime addWorkdays(DateTime start, int workdays) {
    var d = dayOf(start);
    var left = workdays;
    while (left > 0) {
      d = shiftDays(d, 1);
      if (isWorkingDay(d)) left--;
    }
    return d;
  }

  /// Letzter Tag einer Aufgabe, die an [start] beginnt und [workdays]
  /// Werktage dauert (mindestens der Starttag selbst).
  DateTime endAfterWorkdays(DateTime start, int workdays) {
    var x = dayOf(start);
    var left = workdays;
    if (isWorkingDay(x)) left--;
    while (left > 0) {
      x = shiftDays(x, 1);
      if (isWorkingDay(x)) left--;
    }
    return x;
  }

  /// Erster Tag einer Aufgabe, die an [end] endet und [workdays] Werktage
  /// dauert.
  DateTime startBeforeWorkdays(DateTime end, int workdays) {
    var x = dayOf(end);
    var left = workdays;
    if (isWorkingDay(x)) left--;
    while (left > 0) {
      x = shiftDays(x, -1);
      if (isWorkingDay(x)) left--;
    }
    return x;
  }

  /// Werktage einer Dauer in Minuten (aufgerundet, mindestens 1).
  int workdaysFor(int minutes) =>
      math.max(1, (minutes / minutesPerDay).ceil());

  // ------------------------------------------------------------ Stunden

  /// Fälligkeit wie die Referenz: ab [start] (auf Werktag gerückt) werden je
  /// Werktag [workHours] Stunden verbraucht; die Uhrzeit ist die am letzten
  /// Tag gearbeitete Zeit (08:00 bei vollen 8-h-Tagen).
  DateTime dueAfter(DateTime start, int minutes) {
    var day = onOrAfter(start);
    // Abhängige Aufgaben der Referenz beginnen mitten am Tag; die Uhrzeit
    // zählt dann als schon gearbeitete Zeit (≥ Arbeitszeit: Rest bis 24 Uhr).
    final startMin = start.hour * 60 + start.minute;
    var used = sameDayAs(day, start) && startMin > 0
        ? (startMin < minutesPerDay
              ? startMin
              : math.max(0, minutesPerDay - (24 * 60 - startMin)))
        : 0;
    if (minutes <= 0) return day.add(Duration(minutes: used));
    var left = minutes;
    for (var guard = 0; guard < 100000; guard++) {
      final free = minutesPerDay - used;
      if (left <= free) {
        return DateTime(day.year, day.month, day.day, 0, used + left);
      }
      left -= free;
      used = 0;
      day = nextWorkday(day);
    }
    return day;
  }

  /// Gearbeitete Minuten zwischen [start] und [due] (Rollup-Dauer der
  /// Referenz): je Werktag zählt die Überschneidung mit 00:00–[workHours].
  int workingMinutes(DateTime start, DateTime due) {
    if (!due.isAfter(start)) return 0;
    var n = 0;
    for (var d = dayOf(start); !d.isAfter(dayOf(due)); d = shiftDays(d, 1)) {
      if (!isWorkingDay(d)) continue;
      final a = sameDayAs(d, start) ? start.hour * 60 + start.minute : 0;
      final b = sameDayAs(d, due)
          ? math.min(due.hour * 60 + due.minute, minutesPerDay)
          : minutesPerDay;
      if (b > a) n += b - a;
    }
    return n;
  }

  // ------------------------------------------------------------ Datei

  /// `Calendar`-Wert der Datei: 7 Ziffern Sonntag … Samstag, dann Feiertage
  /// als OLE-Datum mit sechs Nachkommastellen (wie die Referenz).
  String encode() {
    final days = StringBuffer();
    for (final wd in const [7, 1, 2, 3, 4, 5, 6]) {
      days.write(isWorkWeekday(wd) ? '1' : '0');
    }
    for (final h in holidays) {
      days.write(';${toOleDate(h)}.000000');
    }
    return days.toString();
  }

  /// Liest `Calendar`/`WorkHours` der Datei; null, wenn beides fehlt.
  static MapCalendar? decode(String? calendar, String? workHours) {
    final hours = int.tryParse(workHours?.trim() ?? '');
    if ((calendar == null || calendar.trim().isEmpty) && hours == null) {
      return null;
    }
    var mask = _monToFri;
    final holidays = <DateTime>[];
    final parts = (calendar ?? '').split(';');
    final days = parts.first.trim();
    if (RegExp(r'^[01]{7}$').hasMatch(days)) {
      mask = 0;
      // Ziffer 0 = Sonntag, 1 = Montag … 6 = Samstag.
      for (var i = 0; i < 7; i++) {
        if (days[i] == '1') mask |= 1 << ((i + 6) % 7);
      }
      if (mask == 0) mask = _monToFri;
    }
    for (final p in parts.skip(1)) {
      final v = double.tryParse(p.trim());
      if (v != null) holidays.add(fromOleDate(v.floor()));
    }
    return MapCalendar(
      workdayMask: mask,
      workHours: (hours ?? 8).clamp(1, 24),
      holidays: _normalize(holidays),
    );
  }

  /// Tage seit 30.12.1899 (OLE-Automatisierungsdatum).
  static int toOleDate(DateTime d) => oleDateSerial(dayOf(d)).toInt();

  static DateTime fromOleDate(int days) => dateFromOleSerial(days.toDouble());

  MapCalendar copyWith({
    int? workdayMask,
    int? workHours,
    Iterable<DateTime>? holidays,
  }) => MapCalendar(
    workdayMask: workdayMask ?? this.workdayMask,
    workHours: (workHours ?? this.workHours).clamp(1, 24),
    holidays: holidays == null ? this.holidays : _normalize(holidays),
  );

  static List<DateTime> _normalize(Iterable<DateTime> days) {
    final seen = <int>{};
    final out = <DateTime>[];
    for (final d in days) {
      if (seen.add(_key(d))) out.add(DateTime(d.year, d.month, d.day));
    }
    return out..sort();
  }

  @override
  bool operator ==(Object other) =>
      other is MapCalendar &&
      other.workdayMask == workdayMask &&
      other.workHours == workHours &&
      other.holidays.length == holidays.length &&
      other._holidayKeys.containsAll(_holidayKeys);

  @override
  int get hashCode => Object.hash(workdayMask, workHours, holidays.length);

  @override
  String toString() => 'MapCalendar(${encode()}, ${workHours}h)';
}

/// Weiterleitung auf [sameDay] (model/day_math.dart).
bool sameDayAs(DateTime a, DateTime b) => sameDay(a, b);
