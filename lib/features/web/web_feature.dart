// Web-App: Datei-Schicht über Bytes, Drag & Drop, Rückfrage beim Verlassen.
//
// Registrierung in `main()` nur bei `kIsWeb`:
//   final web = WebMapFileService();
//   registerFilesFeature(ws, service: web);
//   registerWebFeature(ws, web);

import 'dart:async';

import '../../document/map_file_hooks.dart';
import '../../format/browser_files.dart';
import '../../format/formats.dart';
import '../shell/status_bar.dart';
import '../shell/workspace.dart';
import 'browser_bridge.dart';
import 'web_file_service.dart';

/// Befehle, die Ordner im Dateisystem brauchen und im Browser fehlen:
/// „Neue Reise aus alter Reise" (legt die Datei neben der alten an),
/// eigene Vorlagen und die Map-Teile-Bibliothek (Ordner im App-Speicher).
const kWebUnsupportedCommands = [
  'file.newTrip',
  'file.saveAsTemplate',
  'library.toggle',
  'library.saveTopic',
];

/// Endungen, die sich per Drag & Drop öffnen lassen (alle lesbaren Formate;
/// entschieden wird am Inhalt).
List<String> get kWebDropExtensions =>
    [for (final e in MapFormats.instance.readableExtensions) '.$e'];

class WebFeature {
  WebFeature._(this.workspace, this.service);

  final Workspace workspace;
  final WebMapFileService service;
  final List<void Function()> _unlisten = [];

  /// Öffnet hereingezogene Dateien (je ein Tab); Fremdes wird gemeldet.
  /// Liefert die Namen der abgelehnten Dateien.
  Future<List<String>> openDropped(List<DroppedFile> files) async {
    final rejected = <String>[];
    for (final f in files) {
      // Erkennung am Inhalt – Endungen fehlen oder stimmen oft nicht.
      final format = MapFormats.instance.detect(f.bytes, fileName: f.name);
      if (format == null || !format.canRead) {
        rejected.add(f.name);
        try {
          detectFormat(f.bytes, fileName: f.name);
        } on UnsupportedFormatException catch (e) {
          workspace.toast(e.message);
        }
        continue;
      }
      await workspace.openPath(service.addFile(f.name, f.bytes));
    }
    return rejected;
  }

  /// Öffnet Dateien, mit denen die installierte Web-App gestartet wurde
  /// (Schreib-Handle bleibt: Strg+S schreibt in die Datei zurück).
  Future<void> openLaunched(List<HandleFile> files) async {
    for (final f in files) {
      await workspace.openPath(
          service.addFile(f.name, f.bytes, handle: f.handle));
    }
  }

  /// Gibt es ungespeicherte Änderungen in einem Tab?
  bool get hasUnsaved {
    for (final t in workspace.tabs) {
      if (t.document.dirty) return true;
    }
    return false;
  }

  void dispose() {
    for (final u in _unlisten) {
      u();
    }
    _unlisten.clear();
  }
}

/// Ort einer Browser-Datei unter dem Namen auf der Startseite.
String? _location(String path) =>
    BrowserFiles.isBrowserPath(path) ? 'Im Browser geladen' : null;

/// Datei in der Statusleiste: Name statt `browser://…`.
String? Function(String path) _statusPath(WebMapFileService service) =>
    (path) => !BrowserFiles.isBrowserPath(path)
        ? null
        : service.writesBack(path)
            ? '${BrowserFiles.nameOf(path)} · im Browser (Speichern schreibt in die Datei)'
            : '${BrowserFiles.nameOf(path)} · im Browser (Speichern lädt herunter)';

/// Schließt die Web-Besonderheiten an [ws] an. [browser] = Ereignisse des
/// Browserfensters abonnieren (Tests: false).
WebFeature registerWebFeature(
  Workspace ws,
  WebMapFileService service, {
  bool browser = true,
}) {
  final f = WebFeature._(ws, service);
  // Dateien der Sitzung: nach dem Neuladen sind die Bytes weg.
  RecentFiles.isAvailable = service.files.contains;
  RecentFiles.describeLocation = _location;
  StatusBar.describePath = _statusPath(service);
  MapFileHooks.openExtensions = MapFormats.instance.readableExtensions;
  for (final id in kWebUnsupportedCommands) {
    ws.commands.unregister(id);
  }
  if (browser) {
    f._unlisten
      ..add(listenForDroppedFiles((files) => unawaited(f.openDropped(files))))
      ..add(warnBeforeUnload(() => f.hasUnsaved))
      ..add(listenForLaunchedFiles((files) => unawaited(f.openLaunched(files))));
  }
  return f;
}
