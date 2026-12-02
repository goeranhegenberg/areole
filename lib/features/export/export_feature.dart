// Befehle für Export, Drucken und Import (Menü Export bzw. Datei, Palette,
// Strg+P / Strg+F2 / Strg+Umschalt+E).

import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../document/map_document.dart';
import '../../format/formats.dart';
import '../../model/mind_map.dart';
import '../../render/map_image.dart';
import '../files/bin_images.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../templates/template_logic.dart'
    show mapFromTemplateBytes, mapFromTemplateFile;
import 'export_dialog.dart';
import 'map_exporter.dart';
import 'print_dialog.dart';

typedef _K = LogicalKeyboardKey;

String? _dirOf(MapDocument d) => d.path == null ? null : p.dirname(d.path!);

/// Höchstens so viele Pixel für den PNG-Export (Speicher!).
const _maxPngPixels = 40e6;

/// PNG über `renderMapPng` – derselbe Maler wie die Map-Fläche (auch
/// durchsichtig: nur ohne Hintergrund).
Future<Uint8List> exportPng(MindMap map, double pixelRatio, bool transparent) async {
  final ex = MapExporter(map);
  final b = ex.layout.bounds.inflate(32);
  // Riesige Maps begrenzen, statt den Speicher zu sprengen.
  final maxRatio = math.sqrt(_maxPngPixels / math.max(1, b.width * b.height));
  final ratio = math.min(pixelRatio, maxRatio);
  await BinImageCache.preload(map);
  return renderMapPng(
    map,
    maxSize: const Size(1e6, 1e6),
    padding: 32,
    pixelRatio: ratio,
    imageResolver: binImageResolver(() => map, () {}),
    transparent: transparent,
  );
}

Future<void> openExportDialog(CommandContext c, [ExportFormat? format]) {
  final d = c.doc!;
  if (d.editingId != null) d.commitEdit();
  return showExportDialog(
    c.context,
    map: d.map,
    mapName: d.title,
    directory: _dirOf(d),
    mapPath: d.path != null && !d.path!.contains("://") ? d.path : null,
    initial: format ?? ExportFormat.pdf,
    toast: c.toast,
  );
}

Future<void> openPrintDialog(CommandContext c) {
  final d = c.doc!;
  if (d.editingId != null) d.commitEdit();
  return showPrintDialog(c.context,
      map: d.map, mapName: d.title, directory: _dirOf(d), toast: c.toast);
}

/// Importiert eine Datei in einem lesbaren Format (OPML, Text, Markdown,
/// .areole, .mmat-Vorlage …) als neue, ungespeicherte Map.
Future<void> importMapFile(Workspace ws, {String? path}) async {
  var file = path;
  if (file == null) {
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'Importieren',
        type: FileType.custom,
        allowedExtensions: MapFormats.instance.readableExtensions,
      );
      if (picked.isNotEmpty && picked.first.path == null) {
        // Web: kein Pfad, nur die Bytes der gewählten Datei.
        final f = picked.first;
        await importMapBytes(ws, f.name, await f.readAsBytes());
        return;
      }
      file = picked.isEmpty ? null : picked.first.path;
    } catch (e) {
      ws.toast('Dateiauswahl nicht möglich: $e');
      return;
    }
  }
  if (file == null) return;
  try {
    final ext = p.extension(file).toLowerCase();
    final MindMap map = switch (ext) {
      '.mmat' || '.mmap' => await mapFromTemplateFile(file),
      _ => await importFile(file),
    };
    final title = p.basenameWithoutExtension(file);
    final doc = MapDocument(map: map, title: title)..select(map.root.id);
    ws.openDocument(doc);
    ws.toast('„$title" importiert – zum Behalten „Speichern unter" (F12).');
  } on FileSystemException catch (e) {
    ws.toast('Datei nicht lesbar: ${e.message}');
  } catch (e) {
    ws.toast('Import fehlgeschlagen: $e');
  }
}

/// Wie [importMapFile], aber aus Bytes (Web: Dateiauswahl ohne Pfad).
Future<void> importMapBytes(Workspace ws, String name, Uint8List bytes) async {
  try {
    final ext = p.extension(name).toLowerCase();
    final MindMap map;
    if (ext == '.mmat' || ext == '.mmap') {
      map = mapFromTemplateBytes(bytes);
    } else {
      // Erkennung am Inhalt; wirft eine verständliche Meldung bei Fremdem.
      map = readMapBytes(bytes, fileName: name).map;
    }
    final title = p.basenameWithoutExtension(name);
    final doc = MapDocument(map: map, title: title)..select(map.root.id);
    ws.openDocument(doc);
    ws.toast('„$title" importiert – zum Behalten „Speichern unter" (F12).');
  } catch (e) {
    ws.toast('Import fehlgeschlagen: $e');
  }
}

void registerExportFeature(Workspace ws) {
  MapExporter.defaultPngRenderer ??= exportPng;
  // Platzhalter der Shell ersetzen.
  for (var i = 0; i < 4; i++) {
    ws.commands.unregister('export.planned.$i');
  }
  ws.commands.registerAll([
    AreoleCommand(
      id: 'export.dialog',
      label: 'Exportieren …',
      menu: CommandMenu.export,
      icon: Icons.ios_share_rounded,
      order: 1,
      scope: CommandScope.global,
      shortcuts: [SingleActivator(_K.keyE, control: true, shift: true)],
      keywords: 'speichern als bild pdf word datei',
      isEnabled: (c) => c.hasDoc,
      run: openExportDialog,
    ),
    for (final (i, f) in ExportFormat.values.indexed)
      AreoleCommand(
        id: 'export.${f.name}',
        label: switch (f) {
          ExportFormat.png => 'Als Bild (PNG) …',
          ExportFormat.jpeg => 'Als Bild (JPEG) …',
          ExportFormat.bmp => 'Als Bild (BMP) …',
          ExportFormat.gif => 'Als Bild (GIF) …',
          ExportFormat.emf => 'Als Vektorbild (EMF) …',
          ExportFormat.svg => 'Als SVG …',
          ExportFormat.pdf => 'Als PDF …',
          ExportFormat.pptx => 'Als PowerPoint-Präsentation …',
          ExportFormat.docx => 'Als Word-Dokument …',
          ExportFormat.xlsx => 'Als Excel-Tabelle …',
          ExportFormat.html => 'Als Webseite (HTML) …',
          ExportFormat.mspdi => 'Nach Microsoft Project (XML) …',
          ExportFormat.mpx => 'Nach Microsoft Project (MPX) …',
          ExportFormat.markdown => 'Als Markdown …',
          ExportFormat.opml => 'Als OPML …',
          ExportFormat.text => 'Als Text …',
          ExportFormat.csv => 'Aufgaben als CSV …',
          ExportFormat.packAndGo => 'Pack & Go …',
        },
        menu: CommandMenu.export,
        icon: formatIcon(f),
        group: switch (f.family) {
          ExportFamily.image || ExportFamily.svg || ExportFamily.pdf => 'Map',
          ExportFamily.pptx || ExportFamily.docx || ExportFamily.xlsx || ExportFamily.html => 'Office & Web',
          ExportFamily.project => 'Projekt',
          ExportFamily.packAndGo => 'Weitergeben',
          _ => 'Gliederung',
        },
        // Weitere Dateitypen einer Gruppe nur in der Befehlspalette.
        inMenu: f == f.siblings.first,
        order: 20 + i,
        keywords: '${f.extension} export ${f.label}${f == ExportFormat.packAndGo ? ' zip weitergeben paket' : ''}',
        isEnabled: (c) => c.hasDoc,
        run: (c) => openExportDialog(c, f),
      ),
    AreoleCommand(
      id: 'file.print',
      label: 'Drucken …',
      menu: CommandMenu.file,
      icon: Icons.print_outlined,
      order: 45,
      scope: CommandScope.global,
      shortcuts: [
        SingleActivator(_K.keyP, control: true),
        SingleActivator(_K.f2, control: true),
      ],
      keywords: 'seitenansicht druckvorschau seite einrichten',
      isEnabled: (c) => c.hasDoc,
      run: openPrintDialog,
    ),
    AreoleCommand(
      id: 'file.import',
      label: 'Importieren …',
      menu: CommandMenu.file,
      icon: Icons.file_download_outlined,
      order: 22,
      scope: CommandScope.global,
      keywords: 'opml markdown text mmat vorlage öffnen word docx project xml mpx',
      description: 'Word (.docx), Project (XML, MPX), OPML, Markdown, Text oder Vorlage (.mmat)',
      run: (c) => importMapFile(c.workspace),
    ),
  ]);
}
