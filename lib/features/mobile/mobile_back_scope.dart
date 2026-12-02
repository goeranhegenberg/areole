// Zurück-Taste (Android) bzw. Zurück-Geste: schließt Schritt für Schritt,
// was offen ist, statt die App zu beenden.
//
// Reihenfolge: Bottom-Sheets/Dialoge schließen sich selbst (eigene Routen) →
// Inline-Editor übernehmen (die Tastatur schließt Android vorher selbst) →
// von der Map zur Startseite → erst auf der Startseite beendet Zurück die App.
//
// Mit [MobileBackScope.autosave] (Android) wird beim Wechsel zur Startseite
// und vor dem Beenden gespeichert. Beim Beenden über Zurück reicht
// `onPause` nicht: Die Activity wird sofort zerstört, die Dart-Seite läuft
// nicht mehr lange genug zum Schreiben (im Emulator nachgewiesen) – deshalb
// erst speichern, dann selbst beenden.
//
// Maps, die nicht automatisch gespeichert werden können (neue, nie
// gespeicherte Maps; Formate, die nicht alles tragen), fragen vor dem
// Beenden: „Als .areole sichern · Trotzdem im Format speichern · Verwerfen ·
// Abbrechen" (`MapFileHooks.onConfirmExit`).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../shell/core_commands.dart' show saveDocument;
import '../shell/workspace.dart';

class MobileBackScope extends StatelessWidget {
  const MobileBackScope({
    super.key,
    required this.workspace,
    required this.child,
  });

  final Workspace workspace;
  final Widget child;

  /// Speichert alle geänderten Maps mit Datei (gesetzt von
  /// `registerMobileFeature` auf Android); null = nicht automatisch speichern.
  static Future<int> Function()? autosave;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: workspace,
      builder: (context, child) => PopScope<Object?>(
        canPop: !wouldHandleBack(workspace) &&
            !_mustSaveFirst(workspace) &&
            !_atRisk(workspace),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (handleBack(workspace)) {
            final save = autosave;
            if (save != null && workspace.showingStart) unawaited(save());
            return;
          }
          unawaited(confirmAndExit(workspace));
        },
        child: child!,
      ),
      child: child,
    );
  }
}

bool _mustSaveFirst(Workspace ws) =>
    MobileBackScope.autosave != null &&
    ws.tabs.any((t) {
      return t.document.dirty && MapFileHooks.canAutoSave(t.document);
    });

/// Ginge [doc] beim Beenden verloren (geändert und nicht automatisch
/// speicherbar)?
bool exitWouldLose(MapDocument doc) =>
    doc.dirty &&
    !(MobileBackScope.autosave != null && MapFileHooks.canAutoSave(doc));

bool _atRisk(Workspace ws) =>
    MapFileHooks.onConfirmExit != null &&
    ws.tabs.any((t) => exitWouldLose(t.document));

Future<ExitChoice?> _ask(
    Workspace ws, ConfirmExitHandler ask, MapDocument doc) async {
  final context = ws.navigatorKey.currentContext;
  if (context == null) return null;
  return ask(context, doc);
}

/// Beenden über Zurück: erst je gefährdeter Map fragen, dann alles
/// automatisch Speicherbare speichern und die App schließen. Liefert false,
/// wenn abgebrochen wurde (die App bleibt offen).
Future<bool> confirmAndExit(Workspace ws,
    {Future<void> Function() exit = SystemNavigator.pop}) async {
  final ask = MapFileHooks.onConfirmExit;
  for (final t in ws.tabs.toList()) {
    final doc = t.document..flushPendingEdits();
    if (ask == null || !exitWouldLose(doc)) continue;
    final choice = await _ask(ws, ask, doc);
    switch (choice) {
      case null || ExitChoice.cancel:
        return false;
      case ExitChoice.discard:
        continue;
      case ExitChoice.saveInFormat:
        try {
          await doc.save();
        } catch (e) {
          ws.toast('Speichern fehlgeschlagen: $e');
          return false;
        }
      case ExitChoice.saveNative:
        final ctx = ws.navigatorKey.currentContext;
        if (ctx == null || !ctx.mounted) return false;
        if (!await saveDocument(ws, doc, ctx,
            extension: MapFileHooks.ownExtension)) {
          return false;
        }
    }
  }
  await MobileBackScope.autosave?.call();
  await exit();
  return true;
}

/// Würde Zurück in der App etwas schließen (statt sie zu beenden)?
bool wouldHandleBack(Workspace ws) => !ws.showingStart && ws.current != null;

/// Führt einen Zurück-Schritt aus. Liefert false, wenn nichts mehr offen ist.
bool handleBack(Workspace ws) {
  final tab = ws.current;
  if (ws.showingStart || tab == null) return false;
  final doc = tab.document;
  if (doc.editingId != null) {
    // Fokus weg = der Editor übernimmt selbst (inkl. #Tags und Formaten).
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (doc.editingId != null) doc.commitEdit();
    });
    return true;
  }
  ws.showStart();
  return true;
}
