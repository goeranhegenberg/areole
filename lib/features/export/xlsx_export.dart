// Excel-Export (.xlsx) wie „Nach Excel exportieren" der Referenz: Spalten
// „Ebene 1 … n" für die Zweige, dann Aufgabeninfo (Priorität, Fortschritt,
// Start, Fällig, Dauer/Aufwand in Tagen, Ressourcen, Meilenstein) und die
// Zweigeigenschaften – mit echten Zahlen-, Datums- und Wahrheitswerten.
// Drei Layouts wie die Referenz: Gliederung (jeder Zweig eine Zeile, Excel-
// Gruppierung), Tabelle (Blätter, übergeordnete Zweige nur beim ersten Mal)
// und Pivot (Blätter mit vollständigem Pfad, zum Sortieren/Auswerten).

import 'dart:typed_data';

import '../../format/office/xlsx_writer.dart';
import '../../model/mind_map.dart';
import '../../model/task_schedule.dart';
import 'outline_model.dart';

enum XlsxLayout {
  outline('Gliederung', 'Jeder Zweig eine Zeile, in Excel auf- und zuklappbar'),
  table('Tabelle', 'Eine Zeile je Endzweig, übergeordnete Zweige nur einmal'),
  pivot('Pivot', 'Eine Zeile je Endzweig mit ganzem Pfad – zum Sortieren und Auswerten');

  const XlsxLayout(this.label, this.hint);
  final String label;
  final String hint;
}

class XlsxOptions {
  const XlsxOptions({
    this.layout = XlsxLayout.outline,
    this.header = true,
    this.floatingTopics = true,
    this.taskInfo = true,
    this.properties = true,
    this.markers = true,
    this.notes = true,
  });

  final XlsxLayout layout;

  /// Kopfzeile (Ebene 1, Ebene 2, …, Priorität …).
  final bool header;
  final bool floatingTopics;
  final bool taskInfo;

  /// Zweigeigenschaften als eigene Spalten.
  final bool properties;

  /// Symbole und Tags als Text (Areole-Ergänzung).
  final bool markers;

  /// Notizen als Klartext (Areole-Ergänzung).
  final bool notes;
}

/// Tabelle als Zeilen (für Datei und Vorschau).
class XlsxTable {
  XlsxTable(this.header, this.rows);
  final List<String> header;
  final List<XlsxRow> rows;

  /// Zellen als Text (Vorschau im Dialog).
  List<List<String>> asText() => [
        header,
        for (final r in rows)
          [for (final c in r.cells) c == null ? '' : _show(c)],
      ];

  static String _show(XlsxCell c) {
    final v = c.value;
    return switch (v) {
      null => '',
      DateTime() => formatDate(v),
      bool() => v ? 'WAHR' : 'FALSCH',
      num() when c.style == XlsxStyle.percent => '${(v * 100).round()} %',
      num() => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(2).replaceAll('.', ','),
      _ => '$v',
    };
  }
}

class XlsxExport {
  XlsxExport._();

  static const taskColumns = [
    'Priorität',
    'Fortschritt',
    'Start',
    'Fällig',
    'Dauer (Tage)',
    'Aufwand (Tage)',
    'Ressourcen',
    'Meilenstein',
  ];

  static Uint8List export(MindMap map,
      {XlsxOptions options = const XlsxOptions(), String? title, DateTime? now}) {
    final t = table(map, options: options);
    final name = title ?? map.root.text;
    return XlsxWriter.write([
      XlsxSheet(
        name: name.trim().isEmpty ? 'Map' : name,
        header: options.header ? t.header : const [],
        rows: t.rows,
        autoFilter: options.header,
      ),
    ], title: name, now: now);
  }

  static XlsxTable table(MindMap map, {XlsxOptions options = const XlsxOptions()}) {
    // Zweige mit Pfad (ohne Hauptthema; Hauptthema = Blattname).
    final entries = <(Topic, List<Topic>)>[];
    void walk(Topic t, List<Topic> path) {
      if (t.hidden) return;
      final p = [...path, t];
      entries.add((t, p));
      for (final c in t.children) {
        walk(c, p);
      }
    }

    for (final c in map.root.children) {
      walk(c, const []);
    }
    if (options.floatingTopics) {
      for (final f in map.floatingTopics) {
        walk(f, const []);
      }
    }
    final depth = entries.fold<int>(1, (m, e) => e.$2.length > m ? e.$2.length : m);
    final props = <String>[];
    final propTypes = <String, String>{};
    if (options.properties) {
      for (final (t, _) in entries) {
        for (final p in t.properties) {
          if (p.name.trim().isEmpty) continue;
          if (!propTypes.containsKey(p.name)) {
            props.add(p.name);
            propTypes[p.name] = p.type;
          }
        }
      }
    }
    final header = <String>[
      for (var i = 1; i <= depth; i++) 'Ebene $i',
      if (options.taskInfo) ...taskColumns,
      ...props,
      if (options.markers) ...['Symbole', 'Tags'],
      if (options.notes) 'Notiz',
    ];

    List<XlsxCell?> data(Topic t) {
      final task = t.task;
      final cells = <XlsxCell?>[];
      if (options.taskInfo) {
        cells.addAll([
          task.priority == null ? null : XlsxCell(task.priority, style: XlsxStyle.integer),
          task.percentage == null
              ? null
              : XlsxCell(task.percentage! / 100, style: XlsxStyle.percent),
          task.startDate == null ? null : XlsxCell(task.startDate),
          task.dueDate == null ? null : XlsxCell(task.dueDate),
          task.durationMinutes == null
              ? null
              : XlsxCell(_days(task.durationMinutes!), style: XlsxStyle.decimal),
          task.effortMinutes == null
              ? null
              : XlsxCell(_days(task.effortMinutes!), style: XlsxStyle.decimal),
          task.resources.isEmpty ? null : XlsxCell(task.resources.join(', ')),
          task.milestone ? const XlsxCell(true) : null,
        ]);
      }
      for (final name in props) {
        final p = t.properties.where((p) => p.name == name).firstOrNull;
        cells.add(p == null ? null : propertyCell(p));
      }
      if (options.markers) {
        cells.add(t.icons.isEmpty ? null : XlsxCell(t.icons.map(iconLabel).join(', ')));
        cells.add(t.tags.isEmpty ? null : XlsxCell(t.tags.join(', ')));
      }
      if (options.notes) {
        final n = topicPlainNotes(t);
        cells.add(n == null ? null : XlsxCell(n));
      }
      return cells;
    }

    final rows = <XlsxRow>[];
    switch (options.layout) {
      case XlsxLayout.outline:
        for (final (t, path) in entries) {
          final level = path.length;
          rows.add(XlsxRow([
            for (var i = 1; i <= depth; i++) i == level ? XlsxCell(topicDisplayText(t)) : null,
            ...data(t),
          ], outlineLevel: level - 1, bold: level == 1));
        }
      case XlsxLayout.table:
      case XlsxLayout.pivot:
        List<Topic>? previous;
        for (final (t, path) in entries) {
          if (t.children.any((c) => !c.hidden)) continue;
          final cells = <XlsxCell?>[];
          for (var i = 0; i < depth; i++) {
            if (i >= path.length) {
              cells.add(null);
              continue;
            }
            final same = previous != null &&
                i < previous.length &&
                identical(previous[i], path[i]) &&
                i < path.length - 1;
            cells.add(options.layout == XlsxLayout.table && same
                ? null
                : XlsxCell(topicDisplayText(path[i])));
          }
          rows.add(XlsxRow([...cells, ...data(t)]));
          previous = path;
        }
    }
    return XlsxTable(header, rows);
  }

  static double _days(int minutes) =>
      ((minutes / minutesPerWorkday) * 100).round() / 100;

  /// Zweigeigenschaft als typisierte Zelle (Zahl, Währung, Datum, Ja/Nein).
  static XlsxCell? propertyCell(CustomProperty p) {
    final v = p.value.trim();
    if (v.isEmpty) return null;
    switch (p.type) {
      case 'number':
      case 'currency':
        final n = double.tryParse(v.endsWith('.') ? v.substring(0, v.length - 1) : v);
        if (n == null) return XlsxCell(v);
        return XlsxCell(n,
            style: p.type == 'currency'
                ? XlsxStyle.currency
                : (n == n.roundToDouble() ? XlsxStyle.integer : XlsxStyle.decimal));
      case 'date':
        final d = DateTime.tryParse(v);
        return d == null ? XlsxCell(v) : XlsxCell(d);
      case 'boolean':
        return XlsxCell(v == 'true' || v == '1');
      default:
        return XlsxCell(v);
    }
  }
}
