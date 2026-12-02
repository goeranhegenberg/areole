// Drucken (Strg+P) und Seitenansicht (Strg+F2): Seiteneinrichtung mit
// Vorschau der Druckseiten, danach System-Druckdialog (Paket `printing`)
// oder als PDF speichern. Vorbelegt aus den .mmap-Druckoptionen.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../../render/vector/print_colors.dart';
import '../../render/vector/scene_builder.dart';
import '../../render/vector/vector_scene.dart';
import 'dialog_frame.dart';
import 'export_dialog.dart' show pageSetupOptions;
import 'export_preview.dart';
import 'map_exporter.dart';
import 'print_settings.dart';

/// Druckt PDF-Bytes über den System-Dialog; Tests ersetzen das.
typedef PdfPrinter = Future<bool> Function(Uint8List pdf, String jobName);

PdfPrinter? debugPdfPrinter;

Future<bool> _systemPrint(Uint8List pdf, String jobName) =>
    Printing.layoutPdf(onLayout: (_) async => pdf, name: jobName);

Future<void> showPrintDialog(
  BuildContext context, {
  required MindMap map,
  required String mapName,
  String? directory,
  void Function(String message)? toast,
}) =>
    showDialog<void>(
      context: context,
      // Handy: Vollbild bis unter die Systemleisten (Rahmen hält sie frei).
      useSafeArea: !isCompact(context),
      builder: (_) => PrintDialog(
          map: map, mapName: mapName, directory: directory, toast: toast),
    );

class PrintDialog extends StatefulWidget {
  const PrintDialog({
    super.key,
    required this.map,
    required this.mapName,
    this.directory,
    this.toast,
    this.exporter,
  });

  final MindMap map;
  final String mapName;
  final String? directory;
  final void Function(String message)? toast;
  final MapExporter? exporter;

  @override
  State<PrintDialog> createState() => _PrintDialogState();
}

class _PrintDialogState extends State<PrintDialog> {
  late final MapExporter _ex =
      widget.exporter ?? MapExporter(widget.map, mapName: widget.mapName);
  late final PrintSettings _s = PrintSettings.forMap(widget.map);
  final Map<(bool, PrintColorMode), VectorScene> _scenes = {};
  bool _busy = false;

  VectorScene get _scene =>
      _scenes[(_s.printBackground, _s.colorMode)] ??= _ex.scene(
          background:
              _s.printBackground ? SceneBackground.map : SceneBackground.white,
          colorMode: _s.colorMode);

  Future<Uint8List> _pdf() =>
      _ex.export(ExportFormat.pdf, ExportOptions(print: _s));

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      widget.toast?.call('Drucken fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _print() => _run(() async {
        final pdf = await _pdf();
        final ok = await (debugPdfPrinter ?? _systemPrint)(pdf, widget.mapName);
        if (!mounted) return;
        if (ok) Navigator.of(context).pop();
      });

  Future<void> _savePdf() => _run(() async {
        final pdf = await _pdf();
        final where = await saveBytesWithDialog(
            _ex.fileName(ExportFormat.pdf), pdf, ExportFormat.pdf.mimeType,
            initialDirectory: widget.directory);
        if (where != null) widget.toast?.call('PDF gespeichert: $where');
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final compact = isCompact(context);
    final preview = Container(
      color: p.chromeRaised,
      child: PagesPreview(
        scene: _scene,
        settings: _s,
        map: widget.map,
        mapName: widget.mapName,
      ),
    );
    final options = ListView(
      padding: const EdgeInsets.all(AreoleSpace.l),
      children: pageSetupOptions(context, _s, (f) => setState(f)),
    );
    return AreoleDialogFrame(
      title: 'Drucken',
      subtitle: widget.mapName,
      icon: Icons.print_outlined,
      maxWidth: 1120,
      body: compact
          ? Column(children: [
              SizedBox(height: 320, child: preview),
              Expanded(child: options),
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: preview),
              VerticalDivider(width: 1, color: p.chromeLine),
              SizedBox(width: 320, child: options),
            ]),
      leadingFooter: compact
          ? null
          : Text('Gedruckt wird wie angezeigt: eingeklappte Zweige bleiben eingeklappt.',
              style: TextStyle(fontSize: 12, color: p.textMuted)),
      actions: [
        OutlinedButton.icon(
          onPressed: _busy ? null : _savePdf,
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
          label: const Text('Als PDF'),
        ),
        FilledButton.icon(
          key: const ValueKey('print.go'),
          onPressed: _busy ? null : _print,
          icon: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.print_rounded, size: 18),
          label: const Text('Drucken …'),
        ),
      ],
    );
  }
}
