// Datei-Integration der App: Hooks, Banner, Bilder, Startseiten-Ordner,
// Fenstertitel, Dateien aus der Kommandozeile/zweitem Programmstart,
// externe Änderungen beim Fokuswechsel und Rückfrage beim Beenden.
//
// Registrierung in `createWorkspace()` (lib/main.dart):
//   final files = registerFilesFeature(ws);
//   files.openPaths(args);   // nach runApp

import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../../format/codec/map_format.dart' show MapWriteOptions;
import '../shell/core_commands.dart';
import '../shell/workspace.dart';
import 'bin_images.dart';
import 'file_banners.dart';
import 'format_dialogs.dart';
import 'map_file_service.dart';
import 'window_bridge.dart';

/// Ordner der Packlisten (Schnellzugriff auf der Startseite).
const kPacklistenDir = r'D:\Allgemein\Packlisten';

class FilesFeature {
  FilesFeature._(this.workspace, this.service, this.bridge);

  final Workspace workspace;
  final MapFileService service;
  final WindowBridge bridge;
  AppLifecycleListener? _lifecycle;

  /// Dateien, für die der Verlust-Dialog nicht mehr kommt („Für diese Datei
  /// nicht mehr fragen", dauerhaft in den Einstellungen).
  final Set<String> lossMuted = {};
  static const _mutedKey = 'areole.lossDialogMuted';

  Future<void> _loadMuted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      lossMuted.addAll(prefs.getStringList(_mutedKey) ?? const []);
    } catch (_) {
      // Ohne Einstellungs-Speicher fragt der Dialog weiter.
    }
  }

  Future<void> _mute(String path) async {
    lossMuted.add(MapFileService.keyFor(path));
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = lossMuted.toList();
      await prefs.setStringList(
          _mutedKey, list.length > 200 ? list.sublist(list.length - 200) : list);
    } catch (_) {}
  }

  bool _isMuted(String path) => lossMuted.contains(MapFileService.keyFor(path));

  /// Konflikt vor Strg+S (Hook `MapFileHooks.onResolveSaveConflict`): Wurde
  /// die Datei seit dem Öffnen von außen geändert, fragt der Dialog
  /// „Überschreiben · Als Kopie speichern · Abbrechen".
  Future<String?> resolveSaveConflict(
      BuildContext context, MapDocument doc, String path) async {
    if (!await service.changedSinceOpen(path)) return path;
    if (!context.mounted) return null;
    final choice = await showSaveConflictDialog(
      context,
      fileName: path.split(RegExp(r'[\\/]')).last,
      copyName: MapFileService.copyPathFor(path).split(RegExp(r'[\\/]')).last,
    );
    return switch (choice) {
      SaveConflictChoice.overwrite => path,
      SaveConflictChoice.saveCopy => MapFileService.copyPathFor(path),
      SaveConflictChoice.cancel => null,
    };
  }

  /// Verlust-Dialog vor dem Speichern (Hook `MapFileHooks.onConfirmSave`).
  Future<SaveConfirmation> confirmSave(
      BuildContext context, MapDocument doc, String path) async {
    final format = (path == doc.path ? service.formatOf(path) : null) ??
        service.formats.writableFor(path);
    if (format == null) return SaveConfirmation.save;
    final losses = service.lossesFor(doc, path);
    if (losses.isEmpty || _isMuted(path)) return SaveConfirmation.save;
    final name = path.split(RegExp(r'[\\/]')).last;
    final answer = await showLossDialog(
      context,
      fileName: name,
      format: format,
      native: service.formats.native,
      losses: losses,
    );
    if (answer.mute) await _mute(path);
    return answer.choice;
  }

  /// Rückfrage beim Beenden über die Zurück-Taste (Hook
  /// `MapFileHooks.onConfirmExit`): neue Maps bzw. Maps, deren Format beim
  /// Speichern etwas verlöre.
  Future<ExitChoice> confirmExit(BuildContext context, MapDocument doc) {
    final path = doc.path;
    final format = path != null && MapFileHooks.isNative(path)
        ? service.formatOf(path)
        : null;
    return showExitDialog(
      context,
      doc: doc,
      native: service.formats.native,
      format: format,
      losses: format == null ? const [] : service.lossesFor(doc, path!),
    );
  }

  /// Format-Wahl bei „Speichern unter" (Hook `MapFileHooks.onPickSaveFormat`).
  /// Der Zusatzdaten-Schalter der Text-Formate gilt danach für dieses
  /// Dokument (auch bei Strg+S).
  Future<String?> pickSaveFormat(BuildContext context, MapDocument doc) async {
    final choice = await showSaveFormatDialog(
      context,
      doc: doc,
      formats: service.formats.writable.toList(),
      selected: service.defaultSaveExtension(doc),
      textExtras: service.textExtrasFor(doc),
      lossesOf: (f, extras) => f.losses(doc.map,
          options: MapWriteOptions(
              sidecars: service.sidecarsFor(doc.path), textExtras: extras)),
    );
    if (choice == null) return null;
    service.setTextExtras(doc, choice.textExtras);
    return choice.extension;
  }

  /// Automatisch speichern nur, wenn nichts verloren ginge (oder der Nutzer
  /// für diese Datei „nicht mehr fragen" gewählt hat).
  bool autoSaveAllowed(MapDocument doc) {
    final path = doc.path;
    if (path == null || !MapFileHooks.isNative(path)) return false;
    return _isMuted(path) || service.lossesFor(doc, path).isEmpty;
  }

  /// Öffnet Dateien aus Kommandozeile oder zweitem Programmstart.
  /// Unbekannte Argumente (Schalter, fehlende Dateien) werden übergangen.
  Future<void> openPaths(List<String> args) async {
    for (final a in args) {
      if (a.startsWith('-') || a.trim().isEmpty) continue;
      final path = File(a).absolute.path;
      if (!File(path).existsSync()) {
        workspace.toast('Datei nicht gefunden: $a');
        continue;
      }
      await workspace.openPath(path);
    }
  }

  /// Lädt die Datei des Tabs neu (nach Änderung von außen).
  Future<void> reload(OpenMap tab) async {
    final path = tab.document.path;
    if (path == null) return;
    try {
      final doc = await MapDocument.open(path);
      doc.select(doc.map.root.id);
      final i = workspace.tabs.indexOf(tab);
      if (i < 0) return;
      workspace.replaceDocument(i, doc);
      workspace.toast('Neu geladen: ${doc.title}');
    } catch (e) {
      workspace.toast('Neu laden fehlgeschlagen: $e');
    }
  }

  void _updateTitle() {
    final doc = workspace.showingStart ? null : workspace.current?.document;
    unawaited(
      bridge.setTitle(
          windowTitleFor(doc?.fileName, dirty: doc?.dirty ?? false)),
    );
  }

  Future<AppExitResponse> _onExitRequested() async {
    for (final t in workspace.tabs) {
      t.document.flushPendingEdits();
    }
    final dirty = [
      for (final t in workspace.tabs)
        if (t.document.dirty) t.document,
    ];
    if (dirty.isNotEmpty) {
      final context = workspace.navigatorKey.currentContext;
      if (context == null) return AppExitResponse.cancel;
      final choice = await askUnsaved(context, dirty);
      if (choice == UnsavedChoice.cancel) return AppExitResponse.cancel;
      if (choice == UnsavedChoice.save) {
        for (final d in dirty) {
          final ctx = workspace.navigatorKey.currentContext;
          if (ctx == null || !ctx.mounted) return AppExitResponse.cancel;
          if (!await saveDocument(workspace, d, ctx)) {
            return AppExitResponse.cancel;
          }
        }
      }
    }
    await service.closeAll();
    return AppExitResponse.exit;
  }

  void dispose() {
    _lifecycle?.dispose();
    workspace.removeListener(_updateTitle);
  }
}

/// Schließt die Datei-Schicht an [ws] an.
FilesFeature registerFilesFeature(
  Workspace ws, {
  MapFileService? service,
  WindowBridge? bridge,
  bool lifecycle = true,
  bool quickFolders = true,
}) {
  final f = FilesFeature._(
    ws,
    service ?? MapFileService(),
    bridge ?? WindowBridge(),
  );
  f.service.install();
  MapFileHooks.onConfirmSave = f.confirmSave;
  MapFileHooks.onResolveSaveConflict = f.resolveSaveConflict;
  MapFileHooks.onPickSaveFormat = f.pickSaveFormat;
  MapFileHooks.onConfirmExit = f.confirmExit;
  MapFileHooks.autoSaveAllowed = f.autoSaveAllowed;
  MapFileHooks.ownExtension = f.service.formats.native.extensions.first;
  unawaited(f._loadMuted());

  ws.canvasBanners.add(
    (context, tab) => fileBannerFor(context, tab, f.service, f.reload),
  );
  ws.imageResolverFor = (tab) => binImageResolver(() => tab.document.map, () {
    // Neu zeichnen, sobald ein Bild dekodiert ist.
    final vp = tab.canvas.viewport;
    vp.set(vp.scale, vp.offset);
  });

  if (quickFolders && !kIsWeb && Directory(kPacklistenDir).existsSync()) {
    ws.quickFolders.add(
      const QuickFolder(
        label: 'Packlisten',
        path: kPacklistenDir,
        subtitle: 'D:\\Allgemein\\Packlisten',
      ),
    );
  }

  ws.addListener(f._updateTitle);
  f.bridge.listen((paths) => unawaited(f.openPaths(paths)));

  if (lifecycle) {
    f._lifecycle = AppLifecycleListener(
      onResume: () => unawaited(f.service.checkDiskChanges()),
      onExitRequested: f._onExitRequested,
    );
  }
  return f;
}
