// Anschlusspunkte zur Format-Schicht (lib/format).
//
// Die Shell kennt das Dateiformat nicht. Sie ruft beim Öffnen/Speichern diese
// Hooks auf; die Datei-Schicht (`lib/features/files`) setzt sie beim
// App-Start, z. B.:
//
//   MapFileHooks.onOpenRequested = (path) => service.open(path);
//   MapFileHooks.onSaveRequested = (doc, path) => service.save(doc, path);
//
// Solange ein Hook fehlt, meldet die Shell verständlich, dass die Funktion
// noch nicht angeschlossen ist.

import 'package:flutter/widgets.dart' show BuildContext;

import '../model/mind_map.dart';
import 'map_document.dart';

typedef OpenMapHandler = Future<MindMap> Function(String path);
typedef SaveMapHandler = Future<void> Function(MapDocument doc, String path);
typedef CloseMapHandler = Future<void> Function(MapDocument doc);
typedef PickSavePathHandler = Future<String?> Function(
    MapDocument doc, String suggestedName);
typedef PickOpenPathHandler = Future<String?> Function(
    {String? initialDirectory});

/// Antwort auf „Beim Speichern ginge etwas verloren".
enum SaveConfirmation {
  /// Trotzdem im Format der Datei speichern.
  save,

  /// Stattdessen als eigenes Format (.areole) speichern („Speichern unter").
  saveAsNative,

  /// Nicht speichern.
  cancel,
}

/// Antwort auf „Beim Beenden ginge etwas verloren" (Android-Zurück-Taste).
enum ExitChoice {
  /// Als eigenes Format (.areole) sichern („Speichern unter").
  saveNative,

  /// Trotzdem im Format der Datei speichern (nur bei Maps mit Datei).
  saveInFormat,

  /// Änderungen verwerfen.
  discard,

  /// Nicht beenden.
  cancel,
}

/// Vor dem Beenden: [doc] hat Änderungen, die nicht automatisch gespeichert
/// werden können (neue Map oder Format mit Verlusten).
typedef ConfirmExitHandler = Future<ExitChoice> Function(
    BuildContext context, MapDocument doc);

/// Format-Wahl für „Speichern unter": Endung ohne Punkt, null = abgebrochen.
typedef PickSaveFormatHandler = Future<String?> Function(
    BuildContext context, MapDocument doc);

/// Strg+S, aber die Datei [path] wurde seit dem Öffnen außerhalb von Areole
/// geändert: Ziel klären. Liefert [path] (überschreiben), einen anderen Pfad
/// (als Kopie speichern) oder null (abbrechen).
typedef ResolveSaveConflictHandler = Future<String?> Function(
    BuildContext context, MapDocument doc, String path);

/// Vor dem Speichern nach [path]: Verluste zeigen und bestätigen lassen.
typedef ConfirmSaveHandler = Future<SaveConfirmation> Function(
    BuildContext context, MapDocument doc, String path);

abstract final class MapFileHooks {
  /// Liest eine Datei und liefert das Modell.
  static OpenMapHandler? onOpenRequested;

  /// Schreibt [MapDocument.map] nach `path` (atomar, inkl. Backup/Lock).
  static SaveMapHandler? onSaveRequested;

  /// Dateiendungen, die der Öffnen-Dialog anbietet.
  static List<String> openExtensions = ['mmap'];

  /// Endungen, die direkt zurückgespeichert werden (ohne [saveInPlace]).
  /// Andere öffnen als neue, ungespeicherte Map → „Speichern unter".
  static List<String> nativeExtensions = ['mmap'];

  /// Darf diese Datei direkt zurückgespeichert werden? Die Datei-Schicht
  /// entscheidet nach dem erkannten Format (null = nach [nativeExtensions]).
  static bool Function(String path)? saveInPlace;

  /// Endung des eigenen Formats (ohne Punkt) – Ziel von „Als .areole
  /// speichern" im Verlust-Dialog.
  static String ownExtension = 'areole';

  /// Endung (ohne Punkt) für das erste Speichern einer neuen Map bzw. einer
  /// nur importierten Datei (Standard: das eigene Format).
  static String Function(MapDocument doc)? defaultSaveExtension;

  /// Format-Wahl bei „Speichern unter" (null = direkt der Dateidialog).
  static PickSaveFormatHandler? onPickSaveFormat;

  /// Konfliktprüfung vor Strg+S: Datei von außen geändert? (null = ohne
  /// Rückfrage überschreiben).
  static ResolveSaveConflictHandler? onResolveSaveConflict;

  /// Verlust-Dialog vor dem Speichern (null = ohne Rückfrage speichern).
  static ConfirmSaveHandler? onConfirmSave;

  /// Rückfrage beim Beenden über die Zurück-Taste für Maps, die nicht
  /// automatisch gespeichert werden können (null = ohne Rückfrage beenden).
  static ConfirmExitHandler? onConfirmExit;

  /// Darf [doc] ohne Rückfrage automatisch gespeichert werden (Android beim
  /// Wechsel in den Hintergrund)? Standard: [isNative]. Die Datei-Schicht
  /// verbietet es, wenn dabei etwas verloren ginge.
  static bool Function(MapDocument doc)? autoSaveAllowed;

  /// Map wird geschlossen (Tab zu): Lock freigeben o. ä.
  static CloseMapHandler? onCloseRequested;

  /// Zielpfad für „Speichern unter" erfragen (nativer Dialog); null =
  /// abgebrochen. Ohne Hook fragt die Shell per Textfeld.
  static PickSavePathHandler? onPickSavePath;

  /// Datei zum Öffnen erfragen (Android: System-Dateiauswahl mit dauerhafter
  /// Berechtigung, liefert eine content://-Adresse); null = abgebrochen.
  /// Ohne Hook nutzt die Shell den Dialog von file_picker.
  static PickOpenPathHandler? onPickOpenPath;

  /// Darf [path] direkt zurückgespeichert werden?
  static bool isNative(String path) {
    final hook = saveInPlace;
    if (hook != null) return hook(path);
    final ext = fileExtension(path);
    return ext.isNotEmpty && nativeExtensions.contains(ext);
  }

  /// Darf [doc] automatisch gespeichert werden (siehe [autoSaveAllowed])?
  static bool canAutoSave(MapDocument doc) {
    final path = doc.path;
    if (path == null) return false;
    return autoSaveAllowed?.call(doc) ?? isNative(path);
  }

  /// Endung von [path] ohne Punkt, klein (leer = keine). Versteht auch
  /// Android- (`content://…#/<Name>`) und Browser-Pfade.
  static String fileExtension(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }
}

/// Fehler, wenn ein Hook noch nicht gesetzt ist.
class HookMissingException implements Exception {
  HookMissingException(this.what);
  final String what;

  @override
  String toString() =>
      '$what ist noch nicht angeschlossen: Die Format-Schicht (lib/format) '
      'setzt MapFileHooks beim Start. Bis dahin bitte die Beispiel-Map nutzen.';
}
