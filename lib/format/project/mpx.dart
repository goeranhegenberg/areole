// MPX 4.0 (Austauschformat von Project 4–98, von vielen Planungsprogrammen
// noch gelesen) schreiben und lesen. Textdatei mit Datensätzen
// `Nummer,Feld,Feld,…` in Windows-1252: 10 Währung, 11 Standards, 12 Datum,
// 20/25 Kalender, 30 Projektkopf, 40/41 Ressourcen-Felder, 50 Ressource,
// 60/61 Vorgangs-Felder, 70 Vorgang, 71 Notiz, 75 Zuordnung. Reines Dart.

import 'dart:convert';
import 'dart:typed_data';

import 'project_data.dart';

class Mpx {
  Mpx._();

  /// Feldnummern der Vorgangsdatensätze (Record 61), in Schreibreihenfolge.
  static const _taskFields = <int, String>{
    1: 'Name',
    2: 'WBS',
    3: 'Outline Level',
    40: 'Duration',
    44: '% Complete',
    50: 'Start',
    51: 'Finish',
    70: 'Predecessors',
    80: 'Fixed',
    81: 'Milestone',
    90: 'ID',
    95: 'Priority',
    98: 'Unique ID',
    99: 'Outline Number',
    120: 'Summary',
  };

  static const _priorities = [
    'Lowest',
    'Very Low',
    'Lower',
    'Low',
    'Medium',
    'High',
    'Higher',
    'Very High',
    'Highest',
    'Do Not Level',
  ];

  // ------------------------------------------------------------ Schreiben

  static Uint8List write(ProjectData data, {DateTime? now}) {
    final created = now ?? DateTime.now();
    final lines = <String>[
      'MPX,Areole Mindmap,4.0,ANSI',
      // Währung: Symbol, Stellung (3 = nachgestellt mit Leerzeichen),
      // Stellen, Tausender-, Dezimaltrenner (wie Project: „," und „.").
      '10,€,3,2,",",.',
      // Standards: Dauer in Tagen, 8 h/Tag, 40 h/Woche.
      '11,2,1,1,8.00,40.00,,,0,0',
      // Datum: Tag-Monat-Jahr, 24 h, Standardzeit 08:00, „/" und „:".
      '12,1,1,480,/,:,am,pm,0,0',
      '20,Standard,0,1,1,1,1,1,0',
      '25,1',
      for (var d = 2; d <= 6; d++) '25,$d,08:00,12:00,13:00,17:00',
      '25,7',
      _rec([
        '30',
        data.title,
        '',
        data.author ?? '',
        'Standard',
        _date(data.earliestStart ?? DateTime(created.year, created.month, created.day, 8)),
        _date(data.latestFinish ?? data.earliestStart ?? created),
        '0',
        _date(created),
      ]),
    ];
    final resources = data.resourceNames;
    if (resources.isNotEmpty) {
      lines
        ..add('40,Name,ID,Unique ID')
        ..add('41,1,40,49');
      for (var i = 0; i < resources.length; i++) {
        lines.add(_rec(['50', resources[i], '${i + 1}', '${i + 1}']));
      }
    }
    lines
      ..add(_rec(['60', ..._taskFields.values]))
      ..add(_rec(['61', ..._taskFields.keys.map((k) => '$k')]));
    final ids = {for (var i = 0; i < data.tasks.length; i++) data.tasks[i].uid: i + 1};
    final numbers = _outlineNumbers(data.tasks);
    for (var i = 0; i < data.tasks.length; i++) {
      final t = data.tasks[i];
      final preds = [
        for (final l in t.predecessors)
          if (ids[l.predecessorUid] != null)
            '${ids[l.predecessorUid]}${l.type == ProjectLinkType.finishToStart && l.lagMinutes == 0 ? '' : l.type.mpx}'
                '${l.lagMinutes == 0 ? '' : '${l.lagMinutes > 0 ? '+' : ''}${_dur(l.lagMinutes)}'}',
      ];
      lines.add(_rec([
        '70',
        t.name,
        numbers[i],
        '${t.outlineLevel}',
        t.durationMinutes == null ? '' : _dur(t.durationMinutes!),
        t.percentComplete == null ? '' : '${t.percentComplete}%',
        t.start == null ? '' : _date(t.start!),
        t.finish == null ? '' : _date(t.finish!),
        preds.join(','),
        'No',
        t.milestone ? 'Yes' : 'No',
        '${i + 1}',
        t.priority == null ? '' : _priorityText(t.priority!),
        '${t.uid}',
        numbers[i],
        t.summary ? 'Yes' : 'No',
      ]));
      if (t.notes != null && t.notes!.isNotEmpty) {
        // Zeilenumbrüche stehen in MPX als Zeichen 0x7F.
        lines.add(_rec(['71', t.notes!.replaceAll(RegExp(r'\r?\n'), '\x7F')]));
      }
      for (final r in t.resources) {
        lines.add(_rec(['75', '${resources.indexOf(r) + 1}', '1']));
      }
    }
    return _cp1252Encode('${lines.join('\r\n')}\r\n');
  }

  static String _priorityText(int p) =>
      _priorities[((p / 100).round() - 1).clamp(0, _priorities.length - 1)];

  static int? _priorityValue(String s) {
    final i = _priorities.indexWhere((p) => p.toLowerCase() == s.trim().toLowerCase());
    if (i >= 0) return (i + 1) * 100;
    return int.tryParse(s.trim());
  }

  /// Dauer: ganze/halbe Tage als `3d`, sonst Stunden `4.5h`.
  static String _dur(int minutes) {
    if (minutes % 480 == 0) return '${minutes ~/ 480}d';
    final h = minutes / 60;
    return '${h == h.roundToDouble() ? h.toInt() : h.toStringAsFixed(2)}h';
  }

  static String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  static String _rec(List<String> fields) => fields.map(_field).join(',');

  static String _field(String v) {
    final s = v.replaceAll(RegExp(r'[\r\n]+'), ' ');
    if (s.contains(',') || s.contains('"')) return '"${s.replaceAll('"', '""')}"';
    return s;
  }

  static List<String> _outlineNumbers(List<ProjectTask> tasks) {
    final counters = <int>[];
    final out = <String>[];
    for (final t in tasks) {
      final lvl = t.outlineLevel < 1 ? 1 : t.outlineLevel;
      while (counters.length > lvl) {
        counters.removeLast();
      }
      while (counters.length < lvl) {
        counters.add(0);
      }
      counters[lvl - 1]++;
      out.add(counters.join('.'));
    }
    return out;
  }

  // ------------------------------------------------------------ Lesen

  /// Beginnt der Text mit dem MPX-Kopf?
  static bool looksLike(String firstLine) => firstLine.toUpperCase().startsWith('MPX');

  static ProjectData read(Uint8List bytes) {
    final text = _decode(bytes);
    final lines = text.split(RegExp(r'\r?\n'));
    if (lines.isEmpty || !looksLike(lines.first.trim())) {
      throw const FormatException('Keine MPX-Datei (erste Zeile beginnt nicht mit „MPX").');
    }
    // Trennzeichen steht direkt hinter „MPX" (meist Komma, teils Semikolon).
    final sep = lines.first.trim().length > 3 ? lines.first.trim()[3] : ',';
    var dateOrder = 0; // 0 = M/T/J, 1 = T/M/J, 2 = J/M/T
    var decimal = '.';
    final data = ProjectData(title: '');
    final resourcesById = <int, String>{};
    var resourceFields = <int>[1, 40, 49];
    var taskFields = <int>[];
    final idOf = <ProjectTask, int>{};
    final predText = <ProjectTask, String>{};
    ProjectTask? last;
    for (final raw in lines.skip(1)) {
      if (raw.trim().isEmpty) continue;
      final f = _split(raw, sep);
      final code = int.tryParse(f.first.trim());
      if (code == null) continue;
      String at(int i) => i < f.length ? f[i].trim() : '';
      switch (code) {
        case 10:
          if (at(5).isNotEmpty) decimal = at(5);
        case 12:
          dateOrder = int.tryParse(at(1)) ?? 0;
        case 30:
          data.title = at(1);
          if (at(3).isNotEmpty) data.author = at(3);
          data.start = _parseDate(at(5), dateOrder);
        case 41:
          resourceFields = [for (final v in f.skip(1)) int.tryParse(v.trim()) ?? -1];
        case 50:
          String? name;
          int? id;
          for (var i = 0; i < resourceFields.length; i++) {
            final v = at(i + 1);
            if (resourceFields[i] == 1) name = v;
            if (resourceFields[i] == 40) id = int.tryParse(v);
          }
          if (name != null && name.isNotEmpty && id != null) resourcesById[id] = name;
        case 61:
          taskFields = [for (final v in f.skip(1)) int.tryParse(v.trim()) ?? -1];
        case 70:
          final values = <int, String>{
            for (var i = 0; i < taskFields.length; i++) taskFields[i]: at(i + 1),
          };
          final id = int.tryParse(values[90] ?? '') ?? data.tasks.length + 1;
          final uid = int.tryParse(values[98] ?? '') ?? id;
          final t = ProjectTask(
            uid: uid,
            name: values[1] ?? '',
            outlineLevel: int.tryParse(values[3] ?? '') ??
                (values[99]?.split('.').length ?? 1),
            start: _parseDate(values[50] ?? '', dateOrder),
            finish: _parseDate(values[51] ?? '', dateOrder),
            durationMinutes: _parseDuration(values[40] ?? '', decimal),
            percentComplete: int.tryParse(
                (values[44] ?? '').replaceAll('%', '').replaceAll(decimal, '.').split('.').first.trim()),
            milestone: _yes(values[81]),
            priority: (values[95] ?? '').isEmpty ? null : _priorityValue(values[95]!),
            summary: _yes(values[120]),
          );
          data.tasks.add(t);
          idOf[t] = id;
          if ((values[70] ?? '').isNotEmpty) predText[t] = values[70]!;
          last = t;
        case 71:
          if (last != null) {
            final note = f.skip(1).join(sep).replaceAll('\x7F', '\n').trim();
            last.notes = _unquote(note);
          }
        case 75:
          final rid = int.tryParse(at(1));
          final name = rid == null ? null : resourcesById[rid];
          if (last != null && name != null && !last.resources.contains(name)) {
            last.resources.add(name);
          }
      }
    }
    // Vorgänger verweisen auf IDs (Zeilennummern), nicht auf Unique IDs.
    final byId = {for (final e in idOf.entries) e.value: e.key};
    for (final e in predText.entries) {
      for (final p in e.value.split(RegExp('[,;]'))) {
        final m = RegExp(r'^\s*(\d+)\s*(FS|SS|FF|SF)?\s*([+-]\s*[\d.,]+\s*[a-z]*)?\s*$', caseSensitive: false)
            .firstMatch(p);
        if (m == null) continue;
        final pred = byId[int.parse(m.group(1)!)];
        if (pred == null) continue;
        final lag = m.group(3) == null
            ? 0
            : (_parseDuration(m.group(3)!.replaceAll(RegExp(r'\s'), '').replaceFirst('+', ''), decimal) ?? 0);
        e.key.predecessors.add(ProjectLink(pred.uid,
            type: m.group(2) == null ? ProjectLinkType.finishToStart : ProjectLinkType.fromMpx(m.group(2)!),
            lagMinutes: lag));
      }
    }
    return data;
  }

  static bool _yes(String? s) {
    final v = (s ?? '').trim().toLowerCase();
    return v == 'yes' || v == 'ja' || v == '1' || v == 'true';
  }

  /// Felder trennen; Anführungszeichen schützen Trenner, `""` = `"`.
  static List<String> _split(String line, String sep) {
    final out = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < line.length && line[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(c);
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == sep) {
        out.add(cell.toString());
        cell.clear();
      } else {
        cell.write(c);
      }
    }
    out.add(cell.toString());
    return out;
  }

  static String _unquote(String s) =>
      s.length >= 2 && s.startsWith('"') && s.endsWith('"') ? s.substring(1, s.length - 1).replaceAll('""', '"') : s;

  static final _dateRe = RegExp(
      r'^(\d{1,4})[./\-](\d{1,2})[./\-](\d{1,4})(?:\s+(\d{1,2})[:.](\d{2})\s*([ap]m)?)?$',
      caseSensitive: false);

  static DateTime? _parseDate(String s, int order) {
    final m = _dateRe.firstMatch(s.trim());
    if (m == null) return null;
    final a = int.parse(m.group(1)!), b = int.parse(m.group(2)!), c = int.parse(m.group(3)!);
    final (int y, int mo, int d) = switch (order) {
      1 => (c, b, a),
      2 => (a, b, c),
      _ => (c, a, b),
    };
    final year = y < 100 ? (y < 70 ? 2000 + y : 1900 + y) : y;
    var h = int.tryParse(m.group(4) ?? '') ?? 0;
    final min = int.tryParse(m.group(5) ?? '') ?? 0;
    final ampm = m.group(6)?.toLowerCase();
    if (ampm == 'pm' && h < 12) h += 12;
    if (ampm == 'am' && h == 12) h = 0;
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return DateTime(year, mo, d, h, min);
  }

  /// `3d`, `4.5h`, `90m`, `2w`, `1mo`, `2ed` (elapsed) → Arbeitsminuten.
  static int? _parseDuration(String s, String decimal) {
    final m = RegExp(r'^([\d.,]+)\s*(e?)(mo|m|h|d|w|y)?\??$', caseSensitive: false)
        .firstMatch(s.trim());
    if (m == null) return null;
    final v = double.tryParse(m.group(1)!.replaceAll(decimal, '.').replaceAll(',', '.'));
    if (v == null) return null;
    final unit = (m.group(3) ?? 'd').toLowerCase();
    final factor = switch (unit) {
      'm' => 1,
      'h' => 60,
      'w' => 2400,
      'mo' => 9600,
      'y' => 124800,
      _ => 480,
    };
    return (v * factor).round();
  }

  // Windows-1252 (Zeichen 0x80–0x9F weichen von Latin-1 ab).
  static const _cp1252 = [
    0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
    0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F,
    0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
  ];

  static Uint8List _cp1252Encode(String s) {
    final out = BytesBuilder(copy: false);
    for (final r in s.runes) {
      if (r < 0x80 || (r >= 0xA0 && r <= 0xFF)) {
        out.addByte(r);
      } else {
        final i = _cp1252.indexOf(r);
        out.addByte(i >= 0 ? 0x80 + i : 0x3F);
      }
    }
    return out.toBytes();
  }

  static String _decode(Uint8List b) {
    // UTF-8 mit BOM oder gültiges UTF-8 bevorzugen (manche Programme
    // schreiben „ANSI" und meinen UTF-8), sonst Windows-1252.
    var start = 0;
    if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) start = 3;
    final view = Uint8List.sublistView(b, start);
    if (view.any((x) => x >= 0x80)) {
      try {
        return utf8.decode(view);
      } on FormatException {
        // Windows-1252
      }
    }
    final sb = StringBuffer();
    for (final x in view) {
      sb.writeCharCode(x >= 0x80 && x < 0xA0 ? _cp1252[x - 0x80] : x);
    }
    return sb.toString();
  }
}

