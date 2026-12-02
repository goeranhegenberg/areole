// Brücke zum Browser (nur Web): Drag & Drop von Dateien aufs Fenster,
// Rückfrage beim Verlassen der Seite mit ungespeicherten Änderungen, echtes
// Zurückschreiben über die File System Access API (Chromium) und Dateien, mit
// denen die installierte Web-App geöffnet wurde („Öffnen mit", launchQueue).
//
// Desktop und Android haben eigene Wege (Explorer „Öffnen mit", Teilen,
// Rückfrage beim Beenden); dort sind die Funktionen wirkungslos.

import 'dart:typed_data';

import 'browser_bridge_stub.dart'
    if (dart.library.js_interop) 'browser_bridge_web.dart'
    as impl;

/// Eine hereingezogene Datei.
typedef DroppedFile = ({String name, Uint8List bytes});

/// Meldet hereingezogene Dateien an [onFiles]; [onHover] zeigt an, ob gerade
/// Dateien über dem Fenster schweben. Liefert eine Abmelde-Funktion.
void Function() listenForDroppedFiles(
  void Function(List<DroppedFile> files) onFiles, {
  void Function(bool hovering)? onHover,
}) => impl.listenForDroppedFiles(onFiles, onHover: onHover);

/// Lässt den Browser vor dem Schließen/Neuladen nachfragen, solange [dirty]
/// true liefert (Änderungen gehen sonst verloren). Liefert eine
/// Abmelde-Funktion.
void Function() warnBeforeUnload(bool Function() dirty) =>
    impl.warnBeforeUnload(dirty);

/// Datei mit Schreib-Zugriff (File System Access): Name, Inhalt, Handle.
typedef HandleFile = ({String name, Uint8List bytes, Object handle});

/// Gibt es die File System Access API (`showSaveFilePicker`, Chromium)?
bool get canUseFileSystemAccess => impl.canUseFileSystemAccess;

/// Datei wählen und Schreib-Handle behalten; null = abgebrochen.
/// [accept]: MIME-Typ → Endungen mit Punkt.
Future<HandleFile?> pickFileWithHandle(Map<String, List<String>> accept,
        {String description = 'Mindmaps'}) =>
    impl.pickFileWithHandle(accept, description: description);

/// Speicherort wählen (Browser-Dialog); liefert Name und Handle, null =
/// abgebrochen.
Future<({String name, Object handle})?> pickSaveHandle(String suggestedName,
        {required String description,
        required String mimeType,
        required List<String> extensions}) =>
    impl.pickSaveHandle(suggestedName,
        description: description, mimeType: mimeType, extensions: extensions);

/// Schreibt [bytes] in die Datei hinter [handle] (überschreibt sie).
Future<void> writeToHandle(Object handle, Uint8List bytes) =>
    impl.writeToHandle(handle, bytes);

/// Dateien, mit denen die installierte Web-App gestartet wurde (Datei-
/// Zuordnung des Betriebssystems, `launchQueue`). Liefert eine
/// Abmelde-Funktion.
void Function() listenForLaunchedFiles(
        void Function(List<HandleFile> files) onFiles) =>
    impl.listenForLaunchedFiles(onFiles);
