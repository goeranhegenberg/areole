// Ohne Browser: kein Drag & Drop aufs Fenster, keine Rückfrage beim Verlassen,
// kein File System Access.

import 'dart:typed_data';

import 'browser_bridge.dart';

void Function() listenForDroppedFiles(
  void Function(List<DroppedFile> files) onFiles, {
  void Function(bool hovering)? onHover,
}) => () {};

void Function() warnBeforeUnload(bool Function() dirty) => () {};

bool get canUseFileSystemAccess => false;

Future<HandleFile?> pickFileWithHandle(Map<String, List<String>> accept,
        {String description = ''}) async =>
    null;

Future<({String name, Object handle})?> pickSaveHandle(String suggestedName,
        {required String description,
        required String mimeType,
        required List<String> extensions}) async =>
    null;

Future<void> writeToHandle(Object handle, Uint8List bytes) async =>
    throw UnsupportedError('Kein Browser – kein Schreiben über Datei-Handles.');

void Function() listenForLaunchedFiles(
        void Function(List<HandleFile> files) onFiles) =>
    () {};
