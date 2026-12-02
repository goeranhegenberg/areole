// Gesetzliche Feiertage in Deutschland je Bundesland (reines Dart) – als
// Vorschlag für den Map-Kalender. Stand 2026: Frauentag in Berlin (seit 2019)
// und Mecklenburg-Vorpommern (seit 2023), Weltkindertag in Thüringen (seit
// 2019), Reformationstag auch in Bremen, Hamburg, Niedersachsen und
// Schleswig-Holstein (seit 2018). Feiertage, die nur in einzelnen Gemeinden
// gelten (Fronleichnam in Teilen Sachsens/Thüringens, Augsburger
// Friedensfest), fehlen; Mariä Himmelfahrt in Bayern und Heiligabend/
// Silvester sind als „regional/üblich" markiert und standardmäßig abgewählt.

enum GermanState {
  bw('Baden-Württemberg'),
  by('Bayern'),
  be('Berlin'),
  bb('Brandenburg'),
  hb('Bremen'),
  hh('Hamburg'),
  he('Hessen'),
  mv('Mecklenburg-Vorpommern'),
  ni('Niedersachsen'),
  nw('Nordrhein-Westfalen'),
  rp('Rheinland-Pfalz'),
  sl('Saarland'),
  sn('Sachsen'),
  st('Sachsen-Anhalt'),
  sh('Schleswig-Holstein'),
  th('Thüringen');

  const GermanState(this.label);
  final String label;
}

class HolidaySuggestion {
  const HolidaySuggestion(this.date, this.name, {this.optional = false});
  final DateTime date;
  final String name;

  /// Nicht überall bzw. kein gesetzlicher Feiertag (standardmäßig abgewählt).
  final bool optional;
}

/// Ostersonntag (gregorianisch, Algorithmus nach Gauß/Meeus).
DateTime easterSunday(int year) {
  final a = year % 19;
  final b = year ~/ 100;
  final c = year % 100;
  final d = b ~/ 4;
  final e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4;
  final k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31;
  final day = (h + l - 7 * m + 114) % 31 + 1;
  return DateTime(year, month, day);
}

/// Feiertage in [year] für [state] (null = nur bundesweite), nach Datum.
List<HolidaySuggestion> germanHolidays(int year, GermanState? state) {
  final easter = easterSunday(year);
  DateTime e(int days) =>
      DateTime(easter.year, easter.month, easter.day + days);
  bool inState(Set<GermanState> s) => state != null && s.contains(state);
  final out = <HolidaySuggestion>[
    HolidaySuggestion(DateTime(year, 1, 1), 'Neujahr'),
    if (inState({GermanState.bw, GermanState.by, GermanState.st}))
      HolidaySuggestion(DateTime(year, 1, 6), 'Heilige Drei Könige'),
    if ((state == GermanState.be && year >= 2019) ||
        (state == GermanState.mv && year >= 2023))
      HolidaySuggestion(DateTime(year, 3, 8), 'Internationaler Frauentag'),
    HolidaySuggestion(e(-2), 'Karfreitag'),
    if (state == GermanState.bb) HolidaySuggestion(easter, 'Ostersonntag'),
    HolidaySuggestion(e(1), 'Ostermontag'),
    HolidaySuggestion(DateTime(year, 5, 1), 'Tag der Arbeit'),
    HolidaySuggestion(e(39), 'Christi Himmelfahrt'),
    if (state == GermanState.bb) HolidaySuggestion(e(49), 'Pfingstsonntag'),
    HolidaySuggestion(e(50), 'Pfingstmontag'),
    if (inState({
      GermanState.bw,
      GermanState.by,
      GermanState.he,
      GermanState.nw,
      GermanState.rp,
      GermanState.sl,
    }))
      HolidaySuggestion(e(60), 'Fronleichnam'),
    if (state == GermanState.sl)
      HolidaySuggestion(DateTime(year, 8, 15), 'Mariä Himmelfahrt'),
    if (state == GermanState.by)
      HolidaySuggestion(
        DateTime(year, 8, 15),
        'Mariä Himmelfahrt (kath. Gemeinden)',
        optional: true,
      ),
    if (state == GermanState.th && year >= 2019)
      HolidaySuggestion(DateTime(year, 9, 20), 'Weltkindertag'),
    HolidaySuggestion(DateTime(year, 10, 3), 'Tag der Deutschen Einheit'),
    if (inState({
          GermanState.bb,
          GermanState.mv,
          GermanState.sn,
          GermanState.st,
          GermanState.th,
        }) ||
        (year >= 2018 &&
            inState({
              GermanState.hb,
              GermanState.hh,
              GermanState.ni,
              GermanState.sh,
            })))
      HolidaySuggestion(DateTime(year, 10, 31), 'Reformationstag'),
    if (inState({
      GermanState.bw,
      GermanState.by,
      GermanState.nw,
      GermanState.rp,
      GermanState.sl,
    }))
      HolidaySuggestion(DateTime(year, 11, 1), 'Allerheiligen'),
    if (state == GermanState.sn)
      HolidaySuggestion(_repentanceDay(year), 'Buß- und Bettag'),
    HolidaySuggestion(
      DateTime(year, 12, 24),
      'Heiligabend (kein gesetzl. Feiertag)',
      optional: true,
    ),
    HolidaySuggestion(DateTime(year, 12, 25), '1. Weihnachtstag'),
    HolidaySuggestion(DateTime(year, 12, 26), '2. Weihnachtstag'),
    HolidaySuggestion(
      DateTime(year, 12, 31),
      'Silvester (kein gesetzl. Feiertag)',
      optional: true,
    ),
  ];
  return out..sort((a, b) => a.date.compareTo(b.date));
}

/// Buß- und Bettag: Mittwoch vor dem 23. November.
DateTime _repentanceDay(int year) {
  var d = DateTime(year, 11, 22);
  while (d.weekday != DateTime.wednesday) {
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return d;
}

/// Name eines (bundesweiten oder regionalen) Feiertags an [d], sonst null –
/// für die Anzeige der Feiertagsliste.
String? germanHolidayName(DateTime d, [GermanState? state]) {
  final states = state == null ? GermanState.values : [state];
  for (final s in states) {
    for (final h in germanHolidays(d.year, s)) {
      if (h.date.year == d.year &&
          h.date.month == d.month &&
          h.date.day == d.day) {
        return h.name;
      }
    }
  }
  return null;
}
