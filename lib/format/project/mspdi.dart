// Project-XML (MSPDI, Namensraum `http://schemas.microsoft.com/project`)
// lesen und schreiben. Geschrieben wird, was Project zum Öffnen braucht:
// Kopf mit Standardkalender (Mo–Fr 8–12, 13–17 Uhr), Vorgänge in
// Schema-Reihenfolge, Ressourcen und Zuordnungen. Gelesen werden Vorgänge,
// Termine, Dauer, Fortschritt, Priorität, Meilensteine, Notizen, Links,
// Vorgänger und Ressourcen. Reines Dart.

import 'package:xml/xml.dart';

import '../mmap/mmap_xml.dart' show formatMmDate;
import '../office/ooxml.dart' show ooxmlEscape;
import 'project_data.dart';

/// Namensraum der Project-XML-Dateien.
const mspdiNamespace = 'http://schemas.microsoft.com/project';

class Mspdi {
  Mspdi._();

  // ------------------------------------------------------------ Schreiben

  static String write(ProjectData data, {String fileName = 'project.xml', DateTime? now}) {
    final created = now ?? DateTime.now();
    final start = data.earliestStart ?? _day(created);
    final finish = data.latestFinish ?? start;
    final sb = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n')
      ..write('<Project xmlns="$mspdiNamespace">\n')
      ..write(_e('SaveVersion', '14'))
      ..write(_e('Name', fileName))
      ..write(_e('Title', data.title));
    if (data.author != null && data.author!.isNotEmpty) sb.write(_e('Author', data.author!));
    sb
      ..write(_e('CreationDate', formatMmDate(created)))
      ..write(_e('LastSaved', formatMmDate(created)))
      ..write(_e('ScheduleFromStart', '1'))
      ..write(_e('StartDate', formatMmDate(start)))
      ..write(_e('FinishDate', formatMmDate(finish)))
      ..write(_e('FYStartDate', '1'))
      ..write(_e('CriticalSlackLimit', '0'))
      ..write(_e('CurrencyDigits', '2'))
      ..write(_e('CurrencySymbol', '€'))
      ..write(_e('CurrencyCode', 'EUR'))
      ..write(_e('CurrencySymbolPosition', '3'))
      ..write(_e('CalendarUID', '1'))
      ..write(_e('DefaultStartTime', '08:00:00'))
      ..write(_e('DefaultFinishTime', '17:00:00'))
      ..write(_e('MinutesPerDay', '480'))
      ..write(_e('MinutesPerWeek', '2400'))
      ..write(_e('DaysPerMonth', '20'))
      ..write(_e('DefaultTaskType', '0'))
      ..write(_e('DurationFormat', '7'))
      ..write(_e('WorkFormat', '2'))
      ..write(_e('NewTasksEstimated', '1'))
      ..write(_e('WeekStartDay', '1'))
      ..write(_e('CurrentDate', formatMmDate(created)))
      ..write(_e('NewTasksAreManual', '0'))
      ..write('<Calendars><Calendar><UID>1</UID><Name>Standard</Name><IsBaseCalendar>1</IsBaseCalendar>'
          '<IsBaselineCalendar>0</IsBaselineCalendar><BaseCalendarUID>-1</BaseCalendarUID><WeekDays>');
    for (var d = 1; d <= 7; d++) {
      final working = d >= 2 && d <= 6;
      sb.write('<WeekDay><DayType>$d</DayType><DayWorking>${working ? 1 : 0}</DayWorking>');
      if (working) {
        sb.write('<WorkingTimes><WorkingTime><FromTime>08:00:00</FromTime><ToTime>12:00:00</ToTime></WorkingTime>'
            '<WorkingTime><FromTime>13:00:00</FromTime><ToTime>17:00:00</ToTime></WorkingTime></WorkingTimes>');
      }
      sb.write('</WeekDay>');
    }
    sb.write('</WeekDays></Calendar></Calendars>\n<Tasks>\n');
    // Projekt-Sammelvorgang (UID 0) wie Project ihn schreibt.
    sb.write('<Task><UID>0</UID><ID>0</ID>${_e('Name', data.title)}<Type>1</Type><IsNull>0</IsNull>'
        '<WBS>0</WBS><OutlineNumber>0</OutlineNumber><OutlineLevel>0</OutlineLevel><Priority>500</Priority>'
        '<Start>${formatMmDate(start)}</Start><Finish>${formatMmDate(finish)}</Finish>'
        '<Milestone>0</Milestone><Summary>1</Summary></Task>\n');
    final numbers = _outlineNumbers(data.tasks);
    for (var i = 0; i < data.tasks.length; i++) {
      final t = data.tasks[i];
      sb.write('<Task>${_e('UID', '${t.uid}')}${_e('ID', '${i + 1}')}${_e('Name', t.name)}'
          '<Active>1</Active><Manual>0</Manual><Type>0</Type><IsNull>0</IsNull>'
          '${_e('WBS', numbers[i])}${_e('OutlineNumber', numbers[i])}${_e('OutlineLevel', '${t.outlineLevel}')}'
          '${_e('Priority', '${t.priority ?? 500}')}');
      if (t.start != null) sb.write(_e('Start', formatMmDate(t.start!)));
      if (t.finish != null) sb.write(_e('Finish', formatMmDate(t.finish!)));
      if (t.durationMinutes != null) {
        sb.write('${_e('Duration', _duration(t.durationMinutes!))}<DurationFormat>7</DurationFormat>');
      }
      sb.write('<Estimated>${t.start == null && t.durationMinutes == null ? 1 : 0}</Estimated>'
          '<Milestone>${t.milestone ? 1 : 0}</Milestone><Summary>${t.summary ? 1 : 0}</Summary>');
      if (t.percentComplete != null) sb.write(_e('PercentComplete', '${t.percentComplete}'));
      // Feste Termine als „Anfang nicht früher als", damit Project sie hält.
      if (t.start != null && !t.summary) {
        sb.write('<ConstraintType>4</ConstraintType><CalendarUID>-1</CalendarUID>'
            '${_e('ConstraintDate', formatMmDate(t.start!))}');
      } else {
        sb.write('<ConstraintType>0</ConstraintType><CalendarUID>-1</CalendarUID>');
      }
      if (t.hyperlink != null && t.hyperlink!.isNotEmpty) {
        sb.write('${_e('Hyperlink', t.hyperlink!)}${_e('HyperlinkAddress', t.hyperlink!)}');
      }
      if (t.notes != null && t.notes!.isNotEmpty) sb.write(_e('Notes', t.notes!));
      for (final l in t.predecessors) {
        sb.write('<PredecessorLink>${_e('PredecessorUID', '${l.predecessorUid}')}'
            '<Type>${l.type.code}</Type><CrossProject>0</CrossProject>'
            '<LinkLag>${l.lagMinutes * 10}</LinkLag><LagFormat>7</LagFormat></PredecessorLink>');
      }
      sb.write('</Task>\n');
    }
    sb.write('</Tasks>\n<Resources>\n<Resource><UID>0</UID><ID>0</ID><Type>1</Type><IsNull>0</IsNull></Resource>\n');
    final resources = data.resourceNames;
    for (var i = 0; i < resources.length; i++) {
      sb.write('<Resource><UID>${i + 1}</UID><ID>${i + 1}</ID>${_e('Name', resources[i])}'
          '<Type>1</Type><IsNull>0</IsNull><MaxUnits>1</MaxUnits></Resource>\n');
    }
    sb.write('</Resources>\n<Assignments>\n');
    var a = 1;
    for (final t in data.tasks) {
      for (final r in t.resources) {
        sb.write('<Assignment><UID>${a++}</UID><TaskUID>${t.uid}</TaskUID>'
            '<ResourceUID>${resources.indexOf(r) + 1}</ResourceUID><Units>1</Units></Assignment>\n');
      }
    }
    sb.write('</Assignments>\n</Project>\n');
    return sb.toString();
  }

  static String _e(String name, String value) => '<$name>${ooxmlEscape(value)}</$name>';

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day, 8);

  static String _duration(int minutes) => 'PT${minutes ~/ 60}H${minutes % 60}M0S';

  /// Gliederungsnummern „1", „1.2", „1.2.1" aus den Ebenen.
  static List<String> _outlineNumbers(List<ProjectTask> tasks) {
    final counters = <int>[];
    return [
      for (final t in tasks) () {
        final lvl = t.outlineLevel < 1 ? 1 : t.outlineLevel;
        while (counters.length > lvl) {
          counters.removeLast();
        }
        while (counters.length < lvl) {
          counters.add(0);
        }
        counters[lvl - 1]++;
        return counters.join('.');
      }(),
    ];
  }

  // ------------------------------------------------------------ Lesen

  /// Ist [rootName]/[xmlns] eine Project-XML-Datei?
  static bool looksLike(String? rootName, Map<String, String> attributes) =>
      rootName == 'Project' && attributes['xmlns'] == mspdiNamespace;

  static ProjectData read(String xml) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(xml);
    } on XmlException catch (e) {
      throw FormatException('Die Project-XML-Datei ist beschädigt: ${e.message}');
    }
    final root = doc.rootElement;
    if (root.name.local != 'Project') {
      throw const FormatException('Keine Project-XML-Datei (Wurzel ist nicht <Project>).');
    }
    String? text(XmlElement e, String name) {
      final c = e.childElements.where((x) => x.name.local == name).firstOrNull;
      final v = c?.innerText.trim();
      return v == null || v.isEmpty ? null : v;
    }

    int? integer(XmlElement e, String name) {
      final v = text(e, name);
      return v == null ? null : (int.tryParse(v) ?? double.tryParse(v)?.round());
    }

    Iterable<XmlElement> children(XmlElement e, String name) =>
        e.childElements.where((x) => x.name.local == name);

    XmlElement? child(XmlElement e, String name) => children(e, name).firstOrNull;

    final data = ProjectData(
      title: text(root, 'Title') ?? '',
      start: _parseDate(text(root, 'StartDate')),
      author: text(root, 'Author'),
    );
    final resources = <int, String>{};
    final resEl = child(root, 'Resources');
    if (resEl != null) {
      for (final r in children(resEl, 'Resource')) {
        final uid = integer(r, 'UID');
        final name = text(r, 'Name');
        if (uid == null || name == null || text(r, 'IsNull') == '1') continue;
        resources[uid] = name;
      }
    }
    final assignments = <int, List<String>>{};
    final asEl = child(root, 'Assignments');
    if (asEl != null) {
      for (final a in children(asEl, 'Assignment')) {
        final t = integer(a, 'TaskUID'), r = integer(a, 'ResourceUID');
        final name = r == null ? null : resources[r];
        if (t == null || name == null) continue;
        final list = assignments.putIfAbsent(t, () => []);
        if (!list.contains(name)) list.add(name);
      }
    }
    final tasksEl = child(root, 'Tasks');
    final rows = <(int, ProjectTask)>[];
    if (tasksEl != null) {
      for (final t in children(tasksEl, 'Task')) {
        final uid = integer(t, 'UID');
        if (uid == null || text(t, 'IsNull') == '1') continue;
        final level = integer(t, 'OutlineLevel') ?? 1;
        final name = text(t, 'Name') ?? '';
        if (level == 0 || uid == 0) {
          if (data.title.isEmpty && name.isNotEmpty) data.title = name;
          continue;
        }
        final links = <ProjectLink>[
          for (final l in children(t, 'PredecessorLink'))
            if (integer(l, 'PredecessorUID') != null && text(l, 'CrossProject') != '1')
              ProjectLink(
                integer(l, 'PredecessorUID')!,
                type: ProjectLinkType.fromCode(integer(l, 'Type')),
                // LinkLag in Zehntelminuten.
                lagMinutes: (integer(l, 'LinkLag') ?? 0) ~/ 10,
              ),
        ];
        final pct = integer(t, 'PercentComplete');
        rows.add((
          integer(t, 'ID') ?? uid,
          ProjectTask(
            uid: uid,
            name: name,
            outlineLevel: level,
            start: _parseDate(text(t, 'Start')),
            finish: _parseDate(text(t, 'Finish')),
            durationMinutes: _parseDuration(text(t, 'Duration')),
            percentComplete: pct,
            milestone: text(t, 'Milestone') == '1',
            priority: integer(t, 'Priority'),
            notes: text(t, 'Notes'),
            hyperlink: text(t, 'HyperlinkAddress') ?? text(t, 'Hyperlink'),
            summary: text(t, 'Summary') == '1',
            resources: assignments[uid],
            predecessors: links,
          ),
        ));
      }
    }
    rows.sort((a, b) => a.$1.compareTo(b.$1));
    data.tasks.addAll(rows.map((r) => r.$2));
    return data;
  }

  static DateTime? _parseDate(String? s) {
    if (s == null) return null;
    final d = DateTime.tryParse(s);
    if (d == null) return null;
    // Ohne Zone lesen (lokale Projektzeit).
    return DateTime(d.year, d.month, d.day, d.hour, d.minute, d.second);
  }

  static final _durationRe = RegExp(
      r'^-?P(?:(\d+(?:\.\d+)?)Y)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)D)?(?:T(?:(\d+(?:\.\d+)?)H)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)S)?)?$');

  /// ISO-Dauer `PT24H0M0S` in Arbeitsminuten (Tage zählen 8 h).
  static int? _parseDuration(String? s) {
    if (s == null) return null;
    final m = _durationRe.firstMatch(s.trim());
    if (m == null) return null;
    double g(int i) => double.tryParse(m.group(i) ?? '') ?? 0;
    final minutes = g(3) * 480 + g(4) * 60 + g(5) + g(6) / 60;
    return minutes.round();
  }
}
