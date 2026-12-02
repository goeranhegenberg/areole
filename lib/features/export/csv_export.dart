// CSV der Aufgaben (Excel-tauglich: UTF-8 mit BOM, Semikolon, CRLF).

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import 'outline_model.dart';

class CsvOptions {
  const CsvOptions({this.onlyTasks = true, this.separator = ';'});

  /// Nur Zweige mit Aufgabendaten (Fortschritt, Priorität, Termin …).
  final bool onlyTasks;
  final String separator;
}

class CsvExport {
  CsvExport._();

  static const header = [
    'Nr.',
    'Ebene',
    'Pfad',
    'Zweig',
    'Fortschritt',
    'Priorität',
    'Start',
    'Fällig',
    'Dauer (h)',
    'Aufwand (h)',
    'Ressourcen',
    'Meilenstein',
    'Symbole',
    'Tags',
    'Notiz',
  ];

  static String exportText(MindMap map, {CsvOptions options = const CsvOptions()}) {
    final outline = buildOutline(map);
    final rows = <List<String>>[header];
    for (final e in outline) {
      if (e.level == 0) continue;
      final t = e.topic.task;
      if (options.onlyTasks && t.isEmpty) continue;
      String hours(int? minutes) =>
          minutes == null ? '' : (minutes / 60).toStringAsFixed(1).replaceAll('.', ',');
      rows.add([
        e.number,
        '${e.level}',
        e.path.take(e.path.length - 1).join(' › '),
        e.topic.text,
        t.percentage == null ? '' : '${t.percentage} %',
        t.priority?.toString() ?? '',
        t.startDate == null ? '' : formatDate(t.startDate!),
        t.dueDate == null ? '' : formatDate(t.dueDate!),
        hours(t.durationMinutes),
        hours(t.effortMinutes),
        t.resources.join(', '),
        t.milestone ? 'ja' : '',
        e.topic.icons.map(iconLabel).join(', '),
        e.topic.tags.join(', '),
        e.notes?.replaceAll('\n', ' / ') ?? '',
      ]);
    }
    return rows.map((r) => r.map((c) => _cell(c, options.separator)).join(options.separator)).join('\r\n');
  }

  static Uint8List export(MindMap map, {CsvOptions options = const CsvOptions()}) =>
      Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(exportText(map, options: options)), 13, 10]);

  static String _cell(String v, String sep) {
    final s = v.replaceAll('\r\n', '\n');
    if (s.contains(sep) || s.contains('"') || s.contains('\n') || s.startsWith(' ')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }
}
