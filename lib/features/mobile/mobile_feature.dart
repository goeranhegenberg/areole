// Mobile Bedienung und Android-Datei-Anbindung.
//
// Registrierung in `main()` nach `registerFilesFeature` (Android bekommt dort
// den `AndroidMapFileService`):
//
//   final mobile = registerMobileFeature(ws, service: androidService);
//   mobile.start();   // nach runApp: „Öffnen mit"/Teilen abholen
//
// - Öffnen-Dialog = System-Dateiauswahl (SAF) mit dauerhafter Berechtigung,
//   Start im Ordner der zuletzt geöffneten Datei.
// - „Öffnen mit" / Teilen-Ziel: beschreibbare URIs werden direkt bearbeitet,
//   nur lesbare (Mail, Messenger) als Kopie im App-Speicher („Eingang").
// - Automatisch speichern, wenn die App in den Hintergrund geht (Android
//   beendet Apps im Hintergrund ohne Rückfrage – Haken dürfen nicht verloren
//   gehen). Vorher legt der Dienst eine Sicherung an.
// - Packlisten öffnen auf dem Handy direkt im Abhak-Modus (Checkliste).

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../../document/map_file_hooks.dart';
import '../../model/mind_map.dart';
import '../packing/packing_mode.dart';
import '../packing/packing_view.dart';
import '../shell/areole_shell.dart' show useMobileLayout;
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'android_file_service.dart';
import 'android_files.dart';
import 'mobile_back_scope.dart';
import 'saf_path.dart';

class MobileFeature {
  MobileFeature._(this.workspace, this.service);

  final Workspace workspace;

  /// Android-Dateidienst; null auf anderen Plattformen.
  final AndroidMapFileService? service;
  AndroidFiles? get files => service?.files;

  final Set<OpenMap> _seen = {};
  AppLifecycleListener? _lifecycle;

  /// Holt Dateien aus „Öffnen mit"/Teilen ab (nach dem ersten Frame).
  void start() {
    final f = files;
    if (f == null) return;
    f.listen(() => unawaited(openIncoming()));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(openIncoming());
      unawaited(prunePermissions());
    });
  }

  // ------------------------------------------------------------ Dateien

  /// Öffnen-Dialog (Hook für `openFileDialog`).
  Future<String?> pickOpenPath({String? initialDirectory}) async {
    final s = service!;
    final last = workspace.recent.paths
        .map(SafPath.tryParse)
        .whereType<SafPath>()
        .firstOrNull;
    final d = await s.files.pickOpen(initialUri: last?.uri);
    if (d == null) return null;
    return _resolve(d);
  }

  Future<String?> _resolve(SafDocument d) async {
    if (d.error != null) {
      workspace.toast('Datei nicht lesbar: ${d.error}');
      return null;
    }
    try {
      return await service!.resolve(
        d,
        readOnlyCopy: (name) => workspace.toast(
          '„$name" ist nur zum Lesen freigegeben – Areole arbeitet mit einer '
          'Kopie. Zum Zurückspeichern die Datei über „Öffnen …" wählen.',
        ),
      );
    } on FormatException catch (e) {
      workspace.toast(e.message);
    } catch (e) {
      workspace.toast('Datei nicht lesbar: $e');
    }
    return null;
  }

  /// Öffnet alle per „Öffnen mit"/Teilen übergebenen Dateien.
  Future<void> openIncoming() async {
    final f = files;
    if (f == null) return;
    for (final d in await f.takeIncoming()) {
      final path = await _resolve(d);
      if (path != null) await workspace.openPath(path);
    }
  }

  /// Gibt Berechtigungen frei, die weder „Zuletzt geöffnet" noch offene Maps
  /// brauchen (Android begrenzt sie je App).
  Future<void> prunePermissions() async {
    final s = service;
    if (s == null) return;
    await workspace.recent.load();
    final keep = {
      for (final path in workspace.recent.paths) ?SafPath.tryParse(path)?.uri,
      ...s.openUris,
    };
    try {
      await s.files.releaseExcept(keep.toList());
    } catch (_) {
      // Aufräumen ist Kür.
    }
  }

  /// Speichert alle geänderten Maps mit Speicherort (App geht in den
  /// Hintergrund). Neue Maps ohne Datei bleiben im Speicher.
  Future<int> saveAllDirty() async {
    var n = 0;
    for (final t in workspace.tabs.toList()) {
      final doc = t.document;
      final path = doc.path;
      if (!doc.dirty || path == null || !MapFileHooks.canAutoSave(doc)) continue;
      try {
        await doc.save();
        n++;
      } catch (e) {
        workspace.toast('Automatisch speichern fehlgeschlagen: $e');
      }
    }
    return n;
  }

  // ------------------------------------------------------------ Abhak-Modus

  void _onWorkspace() {
    final ws = workspace;
    _seen.removeWhere((t) => !ws.tabs.contains(t));
    for (final tab in ws.tabs) {
      if (!_seen.add(tab)) continue;
      if (tab.document.path == null || !isPackingList(tab.document.map)) {
        continue;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoPacking(tab));
    }
  }

  void _autoPacking(OpenMap tab) {
    final context = workspace.navigatorKey.currentContext;
    if (context == null || !workspace.tabs.contains(tab)) return;
    final size = MediaQuery.maybeSizeOf(context);
    if (size == null || !useMobileLayout(size)) return;
    final mode = PackingMode.of(tab);
    if (mode.active || workspace.current != tab) return;
    setPackingActive(CommandContext(workspace, context), mode, true);
    // Auch quer als Checkliste (große Zeilen statt Map).
    mode.listView = true;
  }

  void dispose() {
    if (MobileBackScope.autosave == saveAllDirty) {
      MobileBackScope.autosave = null;
    }
    workspace.removeListener(_onWorkspace);
    _lifecycle?.dispose();
  }
}

/// Sieht [map] wie eine Packliste aus? (Mindestens fünf Zweige und die
/// Hälfte aller Zweige tragen einen Referenz-Fortschritt – so sind alle
/// Packlisten mit der Referenz gebaut.)
bool isPackingList(MindMap map) {
  final topics = map.allTopics.where((t) => !identical(t, map.root)).toList();
  if (topics.length < 5) return false;
  final tasks = topics.where((t) => t.task.percentage != null).length;
  return tasks >= 5 && tasks * 2 >= topics.length;
}

/// Ort einer Datei für „Zuletzt geöffnet" (null = Standardanzeige).
String? describeMobileLocation(String path) {
  final saf = SafPath.tryParse(path);
  if (saf != null) return saf.location;
  if (!kIsWeb &&
      Platform.isAndroid &&
      path.contains('${p.separator}Eingang${p.separator}')) {
    return 'Kopie in Areole';
  }
  return null;
}

/// Meldet die mobile Bedienung an. Mit [service] (Android) auch den
/// System-Dateidialog, „Öffnen mit"/Teilen und das automatische Speichern.
MobileFeature registerMobileFeature(
  Workspace ws, {
  AndroidMapFileService? service,
  bool lifecycle = true,
}) {
  final f = MobileFeature._(ws, service);
  ws.addListener(f._onWorkspace);
  RecentFiles.describeLocation = describeMobileLocation;
  if (service != null) {
    MapFileHooks.onPickOpenPath = f.pickOpenPath;
    MobileBackScope.autosave = f.saveAllDirty;
    if (lifecycle) {
      f._lifecycle = AppLifecycleListener(
        onPause: () => unawaited(f.saveAllDirty()),
      );
    }
  }
  return f;
}
