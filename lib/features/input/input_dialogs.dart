// Dialoge der Eingabe-Befehle (INTSODE-Optik, Begriffe wie die Referenz):
// Datum und Uhrzeit einfügen, Inhalte einfügen…, Beschriftung,
// Erinnerung und die Meldung fälliger Zweig-Erinnerungen.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../design/dialog_frame.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../tasks/german_date_picker.dart';
import 'input_actions.dart';

String _fmtDate(DateTime d) => formatDateTime(d, DateTimeStyle.date);
String _fmtTime(DateTime d) => formatDateTime(d, DateTimeStyle.time);

/// `hh:mm` → (Stunde, Minute), sonst null.
(int, int)? parseTime(String s) {
  final m = RegExp(r'^\s*(\d{1,2})[:.](\d{2})\s*$').firstMatch(s);
  if (m == null) return null;
  final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return (h, min);
}

Widget _label(BuildContext context, String text) {
  final p = context.palette;
  return Padding(
    padding: const EdgeInsets.only(bottom: AreoleSpace.xs),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: p.textMuted,
      ),
    ),
  );
}

/// Feld mit Datum (Klick öffnet den Datumswähler) und Uhrzeit.
class _DateTimeFields extends StatelessWidget {
  const _DateTimeFields({
    required this.value,
    required this.timeCtrl,
    required this.onDate,
    required this.onTime,
  });

  final DateTime value;
  final TextEditingController timeCtrl;
  final ValueChanged<DateTime> onDate;
  final VoidCallback onTime;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: OutlinedButton.icon(
            key: const Key('input-date'),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              foregroundColor: p.text,
              side: BorderSide(color: p.chromeLine),
              minimumSize: const Size(0, 42),
            ),
            icon: Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: p.accent,
            ),
            label: Text(formatGermanDate(value)),
            onPressed: () async {
              final pick = await showGermanDatePicker(
                context,
                initial: value,
                title: 'Datum',
              );
              final d = pick?.date;
              if (d != null) onDate(d);
            },
          ),
        ),
        const SizedBox(width: AreoleSpace.s),
        SizedBox(
          width: 96,
          child: TextField(
            key: const Key('input-time'),
            controller: timeCtrl,
            onChanged: (_) => onTime(),
            textAlign: TextAlign.center,
            keyboardType: TextInputType.datetime,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9:.]')),
            ],
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'hh:mm',
              prefixIcon: Icon(Icons.schedule_rounded, size: 16),
              prefixIconConstraints: BoxConstraints(minWidth: 32),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Datum

/// Ergebnis von „Datum und Uhrzeit einfügen“.
class DateTimeChoice {
  const DateTimeChoice(this.when, this.style);
  final DateTime when;
  final DateTimeStyle style;
}

/// Alt+Strg+D: Datum/Uhrzeit wählen, Format aus der Liste.
Future<DateTimeChoice?> showDateTimeDialog(
  BuildContext context, {
  DateTime? now,
  DateTimeStyle initialStyle = DateTimeStyle.dateTime,
}) => showDialog<DateTimeChoice>(
  context: context,
  builder: (_) =>
      _DateTimeDialog(now: now ?? DateTime.now(), style: initialStyle),
);

class _DateTimeDialog extends StatefulWidget {
  const _DateTimeDialog({required this.now, required this.style});
  final DateTime now;
  final DateTimeStyle style;

  @override
  State<_DateTimeDialog> createState() => _DateTimeDialogState();
}

class _DateTimeDialogState extends State<_DateTimeDialog> {
  late DateTime _day = widget.now;
  late final _time = TextEditingController(text: _time0());
  late DateTimeStyle _style = widget.style;

  String _time0() => _fmtTime(widget.now);

  DateTime? get _value {
    final t = parseTime(_time.text);
    if (t == null) return null;
    return DateTime(_day.year, _day.month, _day.day, t.$1, t.$2);
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = _value;
    return AreoleDialogFrame(
      fitContent: true,
      maxWidth: 420,
      title: 'Datum und Uhrzeit einfügen',
      icon: Icons.event_note_outlined,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('datetime-ok'),
          onPressed: v == null
              ? null
              : () => Navigator.pop(context, DateTimeChoice(v, _style)),
          child: const Text('Einfügen'),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label(context, 'Datum und Uhrzeit'),
          _DateTimeFields(
            value: _day,
            timeCtrl: _time,
            onDate: (d) => setState(() => _day = d),
            onTime: () => setState(() {}),
          ),
          const SizedBox(height: AreoleSpace.l),
          _label(context, 'Format'),
          for (final s in DateTimeStyle.values)
            RadioListTile<DateTimeStyle>(
              key: Key('datetime-style-${s.name}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              value: s,
              // ignore: deprecated_member_use
              groupValue: _style,
              // ignore: deprecated_member_use
              onChanged: (x) => setState(() => _style = x ?? _style),
              title: Text(
                v == null ? s.example : formatDateTime(v, s),
                style: TextStyle(color: p.text),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Inhalte einfügen

/// Ziele von „Inhalte einfügen…“ (Referenz: Einfügen ▸ …).
enum PasteSpecial {
  normal(
    'Einfügen',
    'Als Unterzweig der Auswahl (ohne Auswahl als freie '
        'Anmerkung)',
    Icons.content_paste_rounded,
  ),
  inside(
    'Innerhalb einfügen',
    'Text an den Zweigtext anhängen',
    Icons.text_increase_rounded,
  ),
  plainText(
    'Unformatierten Text einfügen',
    'Nur Text, Formatierung vom '
        'Map-Design',
    Icons.text_fields_rounded,
  ),
  image(
    'Bild einfügen',
    'Bild der Zwischenablage am Zweig',
    Icons.image_outlined,
  ),
  link(
    'Link einfügen',
    'URL, E-Mail-Adresse oder Pfad als Link',
    Icons.link_rounded,
  ),
  notes(
    'Notizen einfügen',
    'Text als Notiz am Zweig',
    Icons.sticky_note_2_outlined,
  ),
  callout(
    'Als Anmerkung einfügen',
    'Anmerkung am ausgewählten Zweig',
    Icons.chat_bubble_outline_rounded,
  ),
  nextTopic(
    'Als nächsten Zweig einfügen',
    'Nebenzweig unter dem '
        'ausgewählten Zweig',
    Icons.playlist_add_rounded,
  );

  const PasteSpecial(this.label, this.hint, this.icon);
  final String label;
  final String hint;
  final IconData icon;
}

Future<PasteSpecial?> showPasteSpecialDialog(
  BuildContext context, {
  required Set<PasteSpecial> available,
}) => showDialog<PasteSpecial>(
  context: context,
  builder: (context) {
    final p = context.palette;
    return AreoleDialogFrame(
      fitContent: true,
      title: 'Inhalte einfügen',
      icon: Icons.content_paste_go_rounded,
      maxWidth: 460,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final k in PasteSpecial.values)
            ListTile(
              key: Key('paste-${k.name}'),
              dense: true,
              enabled: available.contains(k),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AreoleRadius.m),
              ),
              leading: Icon(
                k.icon,
                size: 19,
                color: available.contains(k) ? p.accent : p.textMuted,
              ),
              title: Text(k.label),
              subtitle: Text(k.hint),
              onTap: () => Navigator.pop(context, k),
            ),
        ],
      ),
    );
  },
);

// ---------------------------------------------------------------- Beschriftung

/// Strg+Umschalt+F5: Name der Beschriftung (leer bzw. „Entfernen“ = weg).
/// Liefert null bei Abbruch, '' zum Entfernen.
Future<String?> showLabelDialog(
  BuildContext context, {
  required String initial,
  required bool exists,
}) {
  final ctrl = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return showDialog<String>(
    context: context,
    builder: (context) {
      final p = context.palette;
      return AreoleDialogFrame(
        fitContent: true,
        maxWidth: 420,
        title: exists ? 'Beschriftung bearbeiten' : 'Beschriftung einfügen',
        icon: Icons.label_outline_rounded,
        actions: [
          if (exists)
            TextButton(
              key: const Key('label-remove'),
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Entfernen'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            key: const Key('label-ok'),
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: Text(exists ? 'Übernehmen' : 'Hinzufügen'),
          ),
        ],
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _label(context, 'Name der Beschriftung'),
            TextField(
              key: const Key('label-name'),
              controller: ctrl,
              autofocus: true,
              onSubmitted: (v) => Navigator.pop(context, v),
              decoration: const InputDecoration(isDense: true),
            ),
            const SizedBox(height: AreoleSpace.s),
            Text(
              'Kennzeichnet den Zweig als Sprungziel für Links. Leerzeichen, '
              'Ziffern und Sonderzeichen werden zu Unterstrichen.',
              style: TextStyle(fontSize: 12, color: p.textMuted),
            ),
          ],
        ),
      );
    },
  );
}

// ---------------------------------------------------------------- Erinnerung

/// Vorlaufzeiten wie die Referenz (bis zu 2 Wochen), in Minuten.
const reminderLeads = <(int, String)>[
  (0, 'zum Termin'),
  (5, '5 Minuten'),
  (10, '10 Minuten'),
  (15, '15 Minuten'),
  (30, '30 Minuten'),
  (60, '1 Stunde'),
  (120, '2 Stunden'),
  (1440, '1 Tag'),
  (2880, '2 Tage'),
  (10080, '1 Woche'),
  (20160, '2 Wochen'),
];

const recurrenceLabels = <ReminderRecurrence, String>{
  ReminderRecurrence.none: 'Keine Serie',
  ReminderRecurrence.daily: 'Täglich',
  ReminderRecurrence.weekly: 'Wöchentlich',
  ReminderRecurrence.monthly: 'Monatlich',
  ReminderRecurrence.yearly: 'Jährlich',
};

/// Ergebnis des Erinnerungsdialogs: [reminder] oder [remove].
class ReminderChoice {
  const ReminderChoice.set(TopicReminder this.reminder) : remove = false;
  const ReminderChoice.remove() : reminder = null, remove = true;
  final TopicReminder? reminder;
  final bool remove;
}

Future<ReminderChoice?> showReminderDialog(
  BuildContext context, {
  required String subject,
  TopicReminder? existing,
  DateTime? now,
}) => showDialog<ReminderChoice>(
  context: context,
  builder: (_) => _ReminderDialog(
    subject: subject,
    existing: existing,
    now: now ?? DateTime.now(),
  ),
);

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog({
    required this.subject,
    required this.existing,
    required this.now,
  });
  final String subject;
  final TopicReminder? existing;
  final DateTime now;

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  late final _subject = TextEditingController(
    text: widget.existing?.subject ?? widget.subject,
  );
  late DateTime _day = widget.existing?.due ?? _defaultDue();
  late final _time = TextEditingController(text: _fmtTime(_day));
  late int _lead = widget.existing?.leadMinutes ?? 15;
  late ReminderRecurrence _rec =
      widget.existing?.recurrence ?? ReminderRecurrence.none;

  /// Vorbelegung: nächste volle Stunde.
  DateTime _defaultDue() {
    final n = widget.now;
    return DateTime(n.year, n.month, n.day, n.hour + 1);
  }

  @override
  void dispose() {
    _subject.dispose();
    _time.dispose();
    super.dispose();
  }

  TopicReminder? get _value {
    final t = parseTime(_time.text);
    if (t == null) return null;
    return TopicReminder(
      due: DateTime(_day.year, _day.month, _day.day, t.$1, t.$2),
      subject: _subject.text.trim(),
      leadMinutes: _lead,
      recurrence: _rec,
      source: widget.existing?.source,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = _value;
    final leads = [
      ...reminderLeads,
      if (!reminderLeads.any((l) => l.$1 == _lead)) (_lead, '$_lead Minuten'),
    ];
    return AreoleDialogFrame(
      fitContent: true,
      maxWidth: 420,
      title: 'Zweig-Erinnerung',
      icon: Icons.alarm_rounded,
      actions: [
        if (widget.existing != null)
          TextButton(
            key: const Key('reminder-remove'),
            onPressed: () =>
                Navigator.pop(context, const ReminderChoice.remove()),
            child: const Text('Entfernen'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('reminder-ok'),
          onPressed: v == null
              ? null
              : () => Navigator.pop(context, ReminderChoice.set(v)),
          child: const Text('OK'),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label(context, 'Betreff'),
          TextField(
            key: const Key('reminder-subject'),
            controller: _subject,
            decoration: const InputDecoration(isDense: true),
          ),
          const SizedBox(height: AreoleSpace.m),
          _label(context, 'Datum und Uhrzeit'),
          _DateTimeFields(
            value: _day,
            timeCtrl: _time,
            onDate: (d) => setState(() => _day = d),
            onTime: () => setState(() {}),
          ),
          const SizedBox(height: AreoleSpace.m),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(context, 'Erinnerung'),
                    DropdownButtonFormField<int>(
                      key: const Key('reminder-lead'),
                      isExpanded: true,
                      initialValue: _lead,
                      isDense: true,
                      items: [
                        for (final l in leads)
                          DropdownMenuItem(
                            value: l.$1,
                            child: Text(l.$1 == 0 ? l.$2 : '${l.$2} vorher'),
                          ),
                      ],
                      onChanged: (x) => setState(() => _lead = x ?? _lead),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AreoleSpace.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(context, 'Serie'),
                    DropdownButtonFormField<ReminderRecurrence>(
                      key: const Key('reminder-recurrence'),
                      isExpanded: true,
                      initialValue: _rec,
                      isDense: true,
                      items: [
                        for (final r in ReminderRecurrence.values)
                          DropdownMenuItem(
                            value: r,
                            child: Text(recurrenceLabels[r]!),
                          ),
                      ],
                      onChanged: (x) => setState(() => _rec = x ?? _rec),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AreoleSpace.m),
          Text(
            'Areole meldet die Erinnerung, solange die Map geöffnet ist. '
            'Sie wird mit der Map gespeichert.',
            style: TextStyle(fontSize: 12, color: p.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Eine fällige Erinnerung für die Meldung.
class DueReminder {
  const DueReminder({
    required this.mapTitle,
    required this.topicId,
    required this.topicText,
    required this.reminder,
  });
  final String mapTitle;
  final String topicId;
  final String topicText;
  final TopicReminder reminder;
}

/// Antwort auf die Meldung (Referenz: Map öffnen · Verwerfen · Erneut
/// erinnern).
enum ReminderAnswer { open, dismiss, snooze }

/// Meldung „Zweig-Erinnerung“: liefert Antwort und Schlummerzeit.
Future<(ReminderAnswer, Duration)?> showReminderAlert(
  BuildContext context,
  DueReminder due, {
  DateTime? now,
}) => showDialog<(ReminderAnswer, Duration)>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ReminderAlert(due: due, now: now ?? DateTime.now()),
);

class _ReminderAlert extends StatefulWidget {
  const _ReminderAlert({required this.due, required this.now});
  final DueReminder due;
  final DateTime now;

  @override
  State<_ReminderAlert> createState() => _ReminderAlertState();
}

class _ReminderAlertState extends State<_ReminderAlert> {
  Duration _snooze = const Duration(minutes: 5);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = widget.due.reminder;
    final overdue = widget.now.isAfter(r.due);
    return AreoleDialogFrame(
      fitContent: true,
      title: 'Zweig-Erinnerung',
      icon: Icons.alarm_rounded,
      maxWidth: 460,
      actions: [
        DropdownButton<Duration>(
          key: const Key('reminder-snooze-time'),
          value: _snooze,
          underline: const SizedBox.shrink(),
          items: const [
            DropdownMenuItem(
              value: Duration(minutes: 5),
              child: Text('5 Min.'),
            ),
            DropdownMenuItem(
              value: Duration(minutes: 15),
              child: Text('15 Min.'),
            ),
            DropdownMenuItem(value: Duration(hours: 1), child: Text('1 Std.')),
            DropdownMenuItem(value: Duration(days: 1), child: Text('1 Tag')),
          ],
          onChanged: (d) => setState(() => _snooze = d ?? _snooze),
        ),
        TextButton(
          key: const Key('reminder-snooze'),
          onPressed: () =>
              Navigator.pop(context, (ReminderAnswer.snooze, _snooze)),
          child: const Text('Erneut erinnern'),
        ),
        TextButton(
          key: const Key('reminder-open'),
          onPressed: () =>
              Navigator.pop(context, (ReminderAnswer.open, Duration.zero)),
          child: const Text('Zum Zweig'),
        ),
        FilledButton(
          key: const Key('reminder-dismiss'),
          onPressed: () =>
              Navigator.pop(context, (ReminderAnswer.dismiss, Duration.zero)),
          child: const Text('Verwerfen'),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            r.subject.isEmpty ? widget.due.topicText : r.subject,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: p.text, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AreoleSpace.xs),
          Text(
            'Map „${widget.due.mapTitle}“ · Zweig „${widget.due.topicText}“',
            style: TextStyle(color: p.textBody),
          ),
          const SizedBox(height: AreoleSpace.s),
          Row(
            children: [
              Icon(
                overdue ? Icons.warning_amber_rounded : Icons.schedule_rounded,
                size: 16,
                color: overdue ? p.warning : p.accent,
              ),
              const SizedBox(width: 6),
              Text(
                '${overdue ? 'Überfällig seit' : 'Fällig am'} '
                '${_fmtDate(r.due)} um ${_fmtTime(r.due)}',
                style: TextStyle(color: overdue ? p.warning : p.textBody),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
