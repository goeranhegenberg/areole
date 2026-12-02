// Eigene Map-Designs als `.mmas` (Format der Referenz): speichern unter
// `<AppSupport>/Map-Designs`, zuweisen aus der eigenen Sammlung, aus den
// installierten Designs der Referenz 17 (nur lesen) oder aus einer Datei.

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../format/mmap/mmap_xml.dart' show refLibraryPath;
import '../../format/mmap/mmas_format.dart';
import '../../render/map_image.dart';
import '../content/content_store.dart';
import '../export/dialog_frame.dart';
import '../markers/panel_kit.dart' show showTextPrompt;

/// Ordner der eigenen Map-Designs (wird angelegt), null im Web.
Future<Directory?> userDesignDir() async {
  if (kIsWeb) return null;
  final d = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'Map-Designs'));
  await d.create(recursive: true);
  return d;
}

/// Installierte Designs der Referenz 17 (deutsch), sonst null.
Directory? installedDesignDir() {
  if (kIsWeb) return null;
  final local = Platform.environment['LOCALAPPDATA'];
  if (local == null) return null;
  final d = Directory(p.joinAll([local, ...refLibraryPath, 'GER', 'Styles']));
  return d.existsSync() ? d : null;
}

List<File> _mmasIn(Directory? d) {
  if (d == null) return const [];
  try {
    return d
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.mmas'))
        .toList()
      ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
  } catch (_) {
    return const [];
  }
}

/// Weist das Design aus [bytes] zu (ein Undo-Schritt).
void assignDesignBytes(MapDocument doc, Uint8List bytes, String name) {
  final d = readMmas(bytes);
  doc.mutate('Map-Design: $name', () {
    applyMmas(doc.map, d,
        addBin: (b) => ContentStore.addBin(doc.map, b));
  });
}

/// Speichert das Design der Map als `.mmas` in [dir] unter [name] (nie
/// überschreiben: „Name (2).mmas" …). Liefert die Datei.
Future<File> saveDesignTo(MapDocument doc, Directory dir, String name) async {
  final preview = await renderMapPng(doc.map);
  final bytes = writeMmas(doc.map, preview: preview);
  final file = ContentStore.freeFile(dir, name, 'mmas');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

/// Fragt nach einem Namen und speichert das Design der Map.
Future<void> saveDesignInteractive(
  BuildContext context,
  MapDocument doc, {
  required void Function(String message) toast,
}) async {
  final name = await showTextPrompt(
    context,
    title: 'Als Map-Design speichern',
    initial: 'Mein Design',
    hint: 'Name des Designs',
    confirm: 'Speichern',
  );
  if (name == null) return;
  try {
    if (kIsWeb) {
      final bytes =
          writeMmas(doc.map, preview: await renderMapPng(doc.map));
      await saveBytesWithDialog(
          '${name.trim()}.mmas', bytes, 'application/octet-stream');
      return;
    }
    final dir = await userDesignDir();
    final f = await saveDesignTo(doc, dir!, name);
    toast('Map-Design „${p.basenameWithoutExtension(f.path)}" gespeichert.');
  } catch (e) {
    toast('Design konnte nicht gespeichert werden: $e');
  }
}

/// Galerie: eigene Designs, Designs der Referenz, Datei wählen.
Future<void> showDesignFiles(BuildContext context, MapDocument doc) async {
  final user = _mmasIn(await userDesignDir());
  final installed = _mmasIn(installedDesignDir());
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    useSafeArea: !isCompact(context),
    builder: (_) =>
        DesignFilesDialog(doc: doc, user: user, installed: installed),
  );
}

class DesignFilesDialog extends StatefulWidget {
  const DesignFilesDialog({
    super.key,
    required this.doc,
    required this.user,
    required this.installed,
  });

  final MapDocument doc;
  final List<File> user;
  final List<File> installed;

  @override
  State<DesignFilesDialog> createState() => _DesignFilesDialogState();
}

class _DesignFilesDialogState extends State<DesignFilesDialog> {
  String? _error;

  void _assign(Uint8List bytes, String name) {
    try {
      assignDesignBytes(widget.doc, bytes, name);
      Navigator.pop(context);
    } on FormatException catch (e) {
      setState(() => _error = '„$name" ist kein Map-Design: ${e.message}');
    }
  }

  Future<void> _pickFile() async {
    final f = await FilePicker.pickFile(
      dialogTitle: 'Map-Design zuweisen',
      type: FileType.custom,
      allowedExtensions: const ['mmas'],
    );
    if (f == null) return;
    _assign(await f.readAsBytes(), p.basenameWithoutExtension(f.name));
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final t = Theme.of(context).textTheme;
    Widget grid(String title, List<File> files) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: AreoleSpace.l, bottom: AreoleSpace.s),
              child: Text(title, style: t.titleSmall),
            ),
            if (files.isEmpty)
              Text('Noch keine.', style: t.bodySmall?.copyWith(color: pal.textMuted))
            else
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final f in files) _DesignFileTile(file: f, onTap: _assign),
              ]),
          ],
        );
    return AreoleDialogFrame(
      title: 'Map-Designs',
      subtitle: 'Gespeicherte Designs (.mmas) zuweisen – einzeln formatierte '
          'Zweige behalten ihr Format',
      icon: Icons.style_outlined,
      maxWidth: 820,
      maxHeight: 720,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AreoleSpace.l),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_error != null)
            Text(_error!, style: t.bodySmall?.copyWith(color: pal.warning)),
          grid('Eigene Designs', widget.user),
          if (widget.installed.isNotEmpty)
            grid('Designs der Referenz (installiert)', widget.installed),
        ]),
      ),
      actions: [
        TextButton.icon(
          key: const Key('design-files-pick'),
          onPressed: _pickFile,
          icon: const Icon(Icons.folder_open_rounded, size: 18),
          label: const Text('Aus Datei …'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}

class _DesignFileTile extends StatelessWidget {
  const _DesignFileTile({required this.file, required this.onTap});
  final File file;
  final void Function(Uint8List bytes, String name) onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final name = p.basenameWithoutExtension(file.path);
    Uint8List? bytes;
    Uint8List? preview;
    try {
      bytes = file.readAsBytesSync();
      preview = readMmas(bytes).preview;
    } catch (_) {
      preview = null;
    }
    return Semantics(
      button: true,
      label: 'Map-Design $name',
      child: InkWell(
        key: Key('design-file-$name'),
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        onTap: bytes == null ? null : () => onTap(bytes!, name),
        child: Container(
          width: 168,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: pal.chrome,
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            border: Border.all(color: pal.chromeLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AreoleRadius.m),
              child: Container(
                height: 96,
                width: double.infinity,
                color: const Color(0xFFFFFFFF),
                child: preview == null
                    ? Icon(Icons.style_outlined, color: pal.textMuted)
                    : Image.memory(preview, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 6),
            Text(name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }
}
