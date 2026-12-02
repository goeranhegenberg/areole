// Befehle: Neu aus Vorlage (Galerie), Neue Reise aus alter Reise, Als
// Vorlage speichern.

import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../../format/mmap/mmap_writer.dart';
import '../../model/mind_map.dart';
import '../../render/map_image.dart';
import '../export/dialog_frame.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'new_trip_dialog.dart';
import 'template_gallery.dart';
import 'template_logic.dart';

typedef _K = LogicalKeyboardKey;

/// Ordner der eigenen Vorlagen (Tests setzen ihn um).
Directory? debugUserTemplateDir;

Future<UserTemplateStore> userTemplateStore() async {
  final dir = debugUserTemplateDir ??
      Directory(p.join((await getApplicationSupportDirectory()).path, 'Vorlagen'));
  return UserTemplateStore(dir);
}

Future<Uint8List?> _preview(MindMap map) async {
  try {
    return await renderMapPng(map);
  } catch (_) {
    return null; // Vorschau ist Beiwerk
  }
}

/// Öffnet eine neue, ungespeicherte Map im Arbeitsbereich.
OpenMap openNewMap(Workspace ws, MindMap map, String title) {
  final doc = MapDocument(map: map, title: title)..select(map.root.id);
  return ws.openDocument(doc);
}

Future<void> newFromTemplate(CommandContext c) async {
  // Web: keine eigenen Vorlagen (kein Ordner im Browser).
  final store = kIsWeb ? null : await userTemplateStore();
  if (!c.context.mounted) return;
  final r = await showTemplateGallery(c.context, userTemplates: store);
  if (!c.context.mounted) return;
  switch (r) {
    case null:
      return;
    case GalleryBlank():
      c.workspace.newMap();
    case GalleryNewTrip():
      await newTripFromOld(c);
    case GalleryMap(:final map, :final title):
      openNewMap(c.workspace, map, title);
      c.toast(keysText('Neue Map aus „$title" – zum Behalten speichern (Strg+S).'));
  }
}

/// Quellen für die neue Reise: die geöffnete Map (mit ungespeicherten
/// Änderungen) und zuletzt verwendete .mmap-Dateien.
List<TripSource> tripSources(Workspace ws) {
  final out = <TripSource>[];
  final seen = <String>{};
  final d = ws.showingStart ? null : ws.current?.document;
  if (d?.path != null && d!.path!.toLowerCase().endsWith('.mmap')) {
    Uint8List? live;
    // Dokument-Adressen (Android content://) lassen sich nicht als Datei
    // lesen: immer den Stand der geöffneten Map nehmen.
    if (d.dirty || d.path!.contains('://')) {
      try {
        live = MmapWriter.write(d.map);
      } catch (_) {}
    }
    out.add(TripSource(d.path!, liveBytes: live));
    seen.add(p.normalize(d.path!).toLowerCase());
  }
  for (final path in ws.recent.paths) {
    final key = p.normalize(path).toLowerCase();
    if (!key.endsWith('.mmap') || !seen.add(key)) continue;
    // Dokument-URIs (Android content://, Web browser://) sind keine Dateien.
    if (path.contains('://')) continue;
    if (File(path).existsSync()) out.add(TripSource(path));
  }
  return out;
}

Future<void> newTripFromOld(CommandContext c) async {
  final r = await showNewTripDialog(
    c.context,
    sources: tripSources(c.workspace),
    preview: (trip) => _preview(trip.map),
    saveElsewhere: (trip, name) => saveTripElsewhere(trip.map, name),
  );
  if (r == null) return;
  await c.workspace.openPath(r.path);
  c.toast('Neue Reise angelegt: ${p.basename(r.path)} – '
      '${r.resetCount == 0 ? 'alle Haken waren schon leer' : '${r.resetCount} Haken zurückgesetzt'}.');
}

/// Neue Reise per „Speichern unter" ablegen (Android: System-Dialog legt die
/// Datei an, der Dateidienst schreibt wie beim normalen Speichern).
Future<String?> saveTripElsewhere(MindMap map, String fileName) async {
  final pick = MapFileHooks.onPickSavePath;
  if (pick == null || MapFileHooks.onSaveRequested == null) {
    throw const FileSystemException(
        'Speichern unter ist hier nicht möglich – alte Reise bitte über '
        '„Andere Datei …" wählen.');
  }
  final doc = MapDocument(
    map: map,
    title: p.basenameWithoutExtension(fileName),
  );
  final path = await pick(doc, fileName);
  if (path == null || path.isEmpty) return null;
  await doc.save(asPath: path);
  // Der Dienst hält die Datei jetzt; geöffnet wird sie gleich neu.
  await MapFileHooks.onCloseRequested?.call(doc);
  return path;
}

Future<void> saveAsTemplate(CommandContext c) async {
  final d = c.doc!;
  if (d.editingId != null) d.commitEdit();
  final ctrl = TextEditingController(text: d.title);
  final name = await showDialog<String>(
    context: c.context,
    builder: (ctx) => AlertDialog(
      title: const Text('Als Vorlage speichern'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          LabeledField(
            label: 'Name der Vorlage',
            controller: ctrl,
            autofocus: true,
          ),
          const Text(
            'Die Vorlage erscheint unter „Neu aus Vorlage" bei „Meine Vorlagen". '
            'Haken werden dabei auf 0 gesetzt, die offene Map bleibt unverändert.',
            style: TextStyle(fontSize: 12.5),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: const Text('Speichern'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  if (name == null || name.isEmpty) return;
  try {
    final store = await userTemplateStore();
    await store.save(d.map, name, previewPng: await _preview(d.map));
    c.toast('Vorlage „$name" gespeichert.');
  } catch (e) {
    c.toast('Vorlage nicht gespeichert: $e');
  }
}

void registerTemplatesFeature(Workspace ws) {
  ws.commands.registerAll([
    AreoleCommand(
      id: 'file.newFromTemplate',
      label: 'Neu aus Vorlage …',
      menu: CommandMenu.file,
      icon: Icons.note_add_outlined,
      order: 12,
      scope: CommandScope.global,
      // Strg+Umschalt+N ist in der Referenz „Map Part“ (Bibliothek).
      shortcuts: [SingleActivator(_K.keyN, control: true, alt: true)],
      keywords: 'vorlage galerie packliste projekt brainstorming wochenplan '
          'entscheidung meeting mmat',
      run: newFromTemplate,
    ),
    AreoleCommand(
      id: 'file.newTrip',
      label: 'Neue Reise aus alter Reise …',
      menu: CommandMenu.file,
      icon: Icons.luggage_outlined,
      order: 14,
      scope: CommandScope.global,
      keywords: 'packliste kopieren haken zurücksetzen jahr neu von vorhandener map',
      run: newTripFromOld,
    ),
    AreoleCommand(
      id: 'file.saveAsTemplate',
      label: 'Als Vorlage speichern …',
      menu: CommandMenu.file,
      icon: Icons.bookmark_add_outlined,
      order: 42,
      keywords: 'meine vorlagen',
      isEnabled: (c) => c.hasDoc,
      run: saveAsTemplate,
    ),
  ]);
}
