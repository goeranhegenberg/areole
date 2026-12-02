// Dialog „Gantt-Diagramm drucken / exportieren" und „Gantt-Diagramm
// kopieren". Wie die Referenz: alle Aufgaben, die im Gantt ausgewählten oder
// die eines Zeitraums; gedruckt wird der angezeigte Zustand (Filter,
// eingeklappte Zweige). Ausgabe als Druck (System-Dialog), PDF, PNG oder SVG;
// „In Zwischenablage" legt das Bild als PNG ab.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pasteboard/pasteboard.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';

import '../../../design/areole_theme.dart';
import '../../../design/tokens.dart';
import '../../../model/mind_map.dart';
import '../../../render/vector/pdf_scene.dart';
import '../../export/dialog_frame.dart';
import '../../export/print_dialog.dart' show debugPdfPrinter;
import '../../shell/workspace.dart';
import '../../tasks/german_date_picker.dart' show showGermanDatePicker;
import '../../views/map_view_state.dart';
import '../plan_dates.dart';
import '../plan_model.dart';
import '../planning_state.dart';
import '../resource_model.dart';
import 'gantt_export.dart';

/// Legt PNG-Bytes in die Zwischenablage; Tests ersetzen das.
typedef ImageClipboard = Future<void> Function(Uint8List png);

ImageClipboard? debugGanttClipboard;

enum GanttOutput {
  print('Drucken'),
  pdf('PDF'),
  png('PNG'),
  svg('SVG');

  const GanttOutput(this.label);
  final String label;

  String get extension => switch (this) {
    print || pdf => 'pdf',
    png => 'png',
    svg => 'svg',
  };

  String get mimeType => switch (this) {
    print || pdf => 'application/pdf',
    png => 'image/png',
    svg => 'image/svg+xml',
  };
}

/// Optionen aus dem Zustand der Map: Zoom wie im Gantt, Auswahl, Titel.
GanttSheetOptions ganttOptionsFor(OpenMap tab) {
  final st = PlanningState.of(tab);
  final doc = tab.document;
  return GanttSheetOptions(
    zoom: st.zoom,
    selected: doc.selection.toSet(),
    title: doc.title,
    overloadedWeeks: st.showOverload ? overloadedWeeks(doc.map) : const {},
  );
}

/// „Gantt-Diagramm kopieren": ganzes Diagramm in aktueller Zoomstufe als
/// Bild in die Zwischenablage. Liefert eine Meldung für den Nutzer.
Future<String> copyGanttImage(OpenMap tab) async {
  final map = MapViewState.of(tab).projected;
  final sheet = GanttSheet.of(map, ganttOptionsFor(tab));
  if (sheet.rows.isEmpty) return 'Keine Aufgaben mit Terminen zum Kopieren.';
  final png = await sheet.png();
  try {
    await (debugGanttClipboard ?? Pasteboard.writeImage)(png);
  } catch (e) {
    return 'Kopieren nicht möglich: $e';
  }
  return 'Gantt-Diagramm als Bild kopiert (${sheet.rows.length} Aufgaben).';
}

Future<void> showGanttExportDialog(
  BuildContext context, {
  required OpenMap tab,
  GanttOutput initial = GanttOutput.print,
  void Function(String message)? toast,
}) => showDialog<void>(
  context: context,
  useSafeArea: !isCompact(context),
  builder: (_) => GanttExportDialog(tab: tab, initial: initial, toast: toast),
);

class GanttExportDialog extends StatefulWidget {
  const GanttExportDialog({
    super.key,
    required this.tab,
    this.initial = GanttOutput.print,
    this.toast,
  });

  final OpenMap tab;
  final GanttOutput initial;
  final void Function(String message)? toast;

  @override
  State<GanttExportDialog> createState() => _GanttExportDialogState();
}

class _GanttExportDialogState extends State<GanttExportDialog> {
  late GanttOutput _out = widget.initial;
  late final GanttSheetOptions _o = ganttOptionsFor(widget.tab);
  late final MindMap _map = MapViewState.of(widget.tab).projected;
  GanttPaper _paper = GanttPaper.a4;
  bool _landscape = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final span = projectSpan(ganttRows(_map));
    _o.from = span?.start ?? PlanningClock.today();
    _o.to = span?.end ?? PlanningClock.today();
  }

  GanttSheet get _sheet => GanttSheet.of(_map, _o);

  String get _fileName {
    final doc = widget.tab.document;
    final base = doc.path == null
        ? (doc.title.isEmpty ? 'Map' : doc.title)
        : p.basenameWithoutExtension(doc.path!);
    return '$base Gantt.${_out.extension}';
  }

  String? get _directory {
    final path = widget.tab.document.path;
    return path == null ? null : p.dirname(path);
  }

  Future<Uint8List> _bytes() async {
    switch (_out) {
      case GanttOutput.print || GanttOutput.pdf:
        final fonts = await PdfFontSet.load(rootBundle.load);
        return ganttPdf(
          _map,
          _o,
          fonts,
          paper: _paper,
          landscape: _landscape,
        );
      case GanttOutput.png:
        return _sheet.png();
      case GanttOutput.svg:
        return Uint8List.fromList(utf8.encode(_sheet.svg()));
    }
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      widget.toast?.call('Gantt-Ausgabe fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _go() => _run(() async {
    final bytes = await _bytes();
    if (_out == GanttOutput.print) {
      final name = '${widget.tab.document.title} – Gantt';
      final ok = await (debugPdfPrinter ??
          (pdf, job) => Printing.layoutPdf(onLayout: (_) async => pdf, name: job))(
        bytes,
        name,
      );
      if (ok && mounted) Navigator.of(context).pop();
      return;
    }
    final where = await saveBytesWithDialog(
      _fileName,
      bytes,
      _out.mimeType,
      initialDirectory: _directory,
    );
    if (where != null) {
      widget.toast?.call('Gantt-Diagramm gespeichert: $where');
      if (mounted) Navigator.of(context).pop();
    }
  });

  Future<void> _copy() => _run(() async {
    final png = await _sheet.png();
    await (debugGanttClipboard ?? Pasteboard.writeImage)(png);
    widget.toast?.call('Gantt-Diagramm als Bild kopiert.');
  });

  Future<void> _pickDate(bool from) async {
    final r = await showGermanDatePicker(
      context,
      title: from ? 'Zeitraum von' : 'Zeitraum bis',
      initial: from ? _o.from : _o.to,
      today: PlanningClock.today(),
    );
    final d = r?.date;
    if (d == null || !mounted) return;
    setState(() {
      if (from) {
        _o.from = d;
        if (_o.to != null && _o.to!.isBefore(d)) _o.to = d;
      } else {
        _o.to = d;
        if (_o.from != null && _o.from!.isAfter(d)) _o.from = d;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final sheet = _sheet;
    final preview = Container(
      key: const Key('gantt-export-preview'),
      color: pal.chromeRaised,
      padding: const EdgeInsets.all(AreoleSpace.l),
      child: sheet.rows.isEmpty
          ? Center(
              child: Text(
                'Keine Aufgaben im gewählten Bereich.',
                style: TextStyle(color: pal.textMuted),
              ),
            )
          : FittedBox(
              child: Container(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: CustomPaint(
                  size: sheet.size,
                  painter: _SheetPainter(sheet),
                ),
              ),
            ),
    );
    final options = ListView(
      padding: const EdgeInsets.all(AreoleSpace.l),
      children: [
        OptionSection(
          title: 'Ausgabe',
          children: [
            ChoiceRow<GanttOutput>(
              values: GanttOutput.values,
              selected: _out,
              label: (o) => o.label,
              onChanged: (o) => setState(() => _out = o),
            ),
          ],
        ),
        OptionSection(
          title: 'Aufgaben',
          children: [
            ChoiceRow<GanttRange>(
              values: GanttRange.values,
              selected: _o.range,
              label: (r) => switch (r) {
                GanttRange.all => 'Alle',
                GanttRange.selected => 'Ausgewählte',
                GanttRange.dates => 'Zeitraum',
              },
              onChanged: (r) => setState(() => _o.range = r),
            ),
            if (_o.range == GanttRange.selected && _o.selected.isEmpty)
              Text(
                'Keine Zweige gewählt – es kommen alle Aufgaben ins Bild.',
                style: TextStyle(fontSize: 12, color: pal.textMuted),
              ),
            if (_o.range == GanttRange.dates)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('gantt-export-from'),
                      onPressed: () => _pickDate(true),
                      child: Text('von ${formatDay(_o.from!, year: true)}'),
                    ),
                  ),
                  const SizedBox(width: AreoleSpace.s),
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('gantt-export-to'),
                      onPressed: () => _pickDate(false),
                      child: Text('bis ${formatDay(_o.to!, year: true)}'),
                    ),
                  ),
                ],
              ),
          ],
        ),
        OptionSection(
          title: 'Darstellung',
          children: [
            ChoiceRow<GanttZoom>(
              title: 'Zeitachse',
              values: GanttZoom.values,
              selected: _o.zoom,
              label: (z) => z.label,
              onChanged: (z) => setState(() => _o.zoom = z),
            ),
            SwitchRow(
              label: 'Aufgabenliste',
              subtitle: 'Aufgabe · Start · Fällig · Dauer · Status · Ressourcen',
              value: _o.table,
              onChanged: (v) => setState(() => _o.table = v),
            ),
          ],
        ),
        if (_out == GanttOutput.print || _out == GanttOutput.pdf)
          OptionSection(
            title: 'Seite',
            children: [
              ChoiceRow<GanttPaper>(
                values: GanttPaper.values,
                selected: _paper,
                label: (x) => x.label,
                onChanged: (x) => setState(() => _paper = x),
              ),
              ChoiceRow<bool>(
                values: const [true, false],
                selected: _landscape,
                label: (l) => l ? 'Querformat' : 'Hochformat',
                onChanged: (l) => setState(() => _landscape = l),
              ),
            ],
          ),
        Text(
          '${sheet.rows.length} ${sheet.rows.length == 1 ? 'Aufgabe' : 'Aufgaben'} · '
          '${formatDay(sheet.first, year: true)} – ${formatDay(sheet.last, year: true)}',
          key: const Key('gantt-export-info'),
          style: TextStyle(
            fontSize: 12,
            color: pal.textMuted,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
    return AreoleDialogFrame(
      title: 'Gantt-Diagramm drucken / exportieren',
      subtitle: widget.tab.document.title,
      icon: Icons.view_timeline_outlined,
      maxWidth: 1120,
      body: SplitDialogBody(
        start: preview,
        end: options,
        endWidth: 330,
        compactStartHeight: 260,
        compactDivider: false,
      ),
      actions: [
        OutlinedButton.icon(
          key: const Key('gantt-export-copy'),
          onPressed: _busy || sheet.rows.isEmpty ? null : _copy,
          icon: const Icon(Icons.content_copy_rounded, size: 16),
          label: const Text('In Zwischenablage'),
        ),
        FilledButton.icon(
          key: const Key('gantt-export-go'),
          onPressed: _busy || sheet.rows.isEmpty ? null : _go,
          icon: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  _out == GanttOutput.print
                      ? Icons.print_rounded
                      : Icons.save_alt_rounded,
                  size: 18,
                ),
          label: Text(_out == GanttOutput.print ? 'Drucken …' : 'Speichern …'),
        ),
      ],
    );
  }
}

class _SheetPainter extends CustomPainter {
  _SheetPainter(this.sheet);
  final GanttSheet sheet;

  @override
  void paint(Canvas canvas, Size size) => sheet.paint(canvas);

  @override
  bool shouldRepaint(_SheetPainter old) => true;
}
