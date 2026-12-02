// Zweigelemente aus dem Bereich „Eingabe“: Zweig-Erinnerungen. Reines Dart.

/// Wiederholung einer Erinnerung (Referenz: „Serie hinzufügen“).
enum ReminderRecurrence { none, daily, weekly, monthly, yearly }

/// Zweig-Erinnerung (Referenz: Einfügen → Erinnerung): Betreff, Termin,
/// Vorlauf (bis zu 2 Wochen) und Serie.
///
/// Die Referenz hält Erinnerungen nicht in der Datei, sondern im
/// Erinnerungsdienst des Rechners (Schlüssel: Map-GUID + Zweig-OId). Areole
/// speichert sie in der Map (`cor:Custom`, eigene Uri), damit sie auf jedem
/// Gerät mit der Map reisen; die Referenz lässt den Eintrag unangetastet.
class TopicReminder {
  TopicReminder({
    required this.due,
    this.subject = '',
    this.leadMinutes = 15,
    this.recurrence = ReminderRecurrence.none,
    this.snoozeUntil,
    this.dismissed = false,
    this.source,
  });

  /// Termin (lokale Zeit, ohne Zone wie alle Daten im Format).
  DateTime due;
  String subject;

  /// Wie lange vor [due] erinnert wird (0 = zum Termin).
  int leadMinutes;
  ReminderRecurrence recurrence;

  /// „Erneut erinnern“: bis dahin schweigt die Erinnerung.
  DateTime? snoozeUntil;

  /// Verworfen (bei Serien wird stattdessen [due] weitergeschoben).
  bool dismissed;
  Object? source;

  /// Zeitpunkt, ab dem gemeldet wird.
  DateTime get alertAt =>
      snoozeUntil ?? due.subtract(Duration(minutes: leadMinutes));

  /// Fällig (zu melden) zum Zeitpunkt [now]?
  bool isDue(DateTime now) => !dismissed && !now.isBefore(alertAt);

  /// Nächster Termin der Serie nach [due] (null = keine Serie).
  DateTime? nextOccurrence() {
    final d = due;
    switch (recurrence) {
      case ReminderRecurrence.none:
        return null;
      case ReminderRecurrence.daily:
        return DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
      case ReminderRecurrence.weekly:
        return DateTime(d.year, d.month, d.day + 7, d.hour, d.minute);
      case ReminderRecurrence.monthly:
        final m = DateTime(d.year, d.month + 1, 1, d.hour, d.minute);
        final last = DateTime(m.year, m.month + 1, 0).day;
        return DateTime(
          m.year,
          m.month,
          d.day.clamp(1, last),
          d.hour,
          d.minute,
        );
      case ReminderRecurrence.yearly:
        final last = DateTime(d.year + 1, d.month + 1, 0).day;
        return DateTime(
          d.year + 1,
          d.month,
          d.day.clamp(1, last),
          d.hour,
          d.minute,
        );
    }
  }

  TopicReminder copy() => TopicReminder(
    due: due,
    subject: subject,
    leadMinutes: leadMinutes,
    recurrence: recurrence,
    snoozeUntil: snoozeUntil,
    dismissed: dismissed,
    source: source,
  );

  bool sameAs(TopicReminder? o) =>
      o != null &&
      due == o.due &&
      subject == o.subject &&
      leadMinutes == o.leadMinutes &&
      recurrence == o.recurrence &&
      snoozeUntil == o.snoozeUntil &&
      dismissed == o.dismissed;
}
