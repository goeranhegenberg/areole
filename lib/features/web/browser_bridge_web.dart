// Browser: dragover/drop am Fenster abfangen und Dateien als Bytes lesen;
// beforeunload bei ungespeicherten Änderungen; File System Access
// (showOpenFilePicker/showSaveFilePicker, nur Chromium) und launchQueue.

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'browser_bridge.dart';

bool _hasFiles(web.DragEvent e) {
  final types = e.dataTransfer?.types.toDart ?? const <JSString>[];
  return types.any((t) => t.toDart == 'Files');
}

void Function() listenForDroppedFiles(
  void Function(List<DroppedFile> files) onFiles, {
  void Function(bool hovering)? onHover,
}) {
  var depth = 0;
  void hover(bool on) => onHover?.call(on);

  final enter = ((web.DragEvent e) {
    if (!_hasFiles(e)) return;
    depth++;
    hover(true);
  }).toJS;
  final over = ((web.DragEvent e) {
    if (!_hasFiles(e)) return;
    // Ohne preventDefault öffnet der Browser die Datei selbst.
    e.preventDefault();
    e.dataTransfer?.dropEffect = 'copy';
  }).toJS;
  final leave = ((web.DragEvent e) {
    if (!_hasFiles(e)) return;
    depth = depth > 0 ? depth - 1 : 0;
    if (depth == 0) hover(false);
  }).toJS;
  final drop = ((web.DragEvent e) {
    if (!_hasFiles(e)) return;
    e.preventDefault();
    depth = 0;
    hover(false);
    final list = e.dataTransfer?.files;
    if (list == null || list.length == 0) return;
    final files = [for (var i = 0; i < list.length; i++) list.item(i)!];
    () async {
      final out = <DroppedFile>[];
      for (final f in files) {
        final buf = await f.arrayBuffer().toDart;
        out.add((name: f.name, bytes: Uint8List.view(buf.toDart)));
      }
      onFiles(out);
    }();
  }).toJS;

  web.window
    ..addEventListener('dragenter', enter)
    ..addEventListener('dragover', over)
    ..addEventListener('dragleave', leave)
    ..addEventListener('drop', drop);
  return () {
    web.window
      ..removeEventListener('dragenter', enter)
      ..removeEventListener('dragover', over)
      ..removeEventListener('dragleave', leave)
      ..removeEventListener('drop', drop);
  };
}

void Function() warnBeforeUnload(bool Function() dirty) {
  final handler = ((web.BeforeUnloadEvent e) {
    if (!dirty()) return;
    // Der Browser zeigt seine eigene Rückfrage („Seite verlassen?").
    e.preventDefault();
    e.returnValue = '';
  }).toJS;
  web.window.addEventListener('beforeunload', handler);
  return () => web.window.removeEventListener('beforeunload', handler);
}

@JS('showOpenFilePicker')
external JSPromise<JSArray<web.FileSystemFileHandle>> _showOpenFilePicker(
    JSAny options);

@JS('showSaveFilePicker')
external JSPromise<web.FileSystemFileHandle> _showSaveFilePicker(JSAny options);

bool get canUseFileSystemAccess =>
    globalContext.has('showSaveFilePicker') &&
    globalContext.has('showOpenFilePicker');

Future<HandleFile> _readHandle(web.FileSystemFileHandle h) async {
  final file = await h.getFile().toDart;
  final buf = await file.arrayBuffer().toDart;
  return (name: file.name, bytes: buf.toDart.asUint8List(), handle: h as Object);
}

bool _aborted(Object e) => '$e'.contains('AbortError');

Future<HandleFile?> pickFileWithHandle(Map<String, List<String>> accept,
    {String description = 'Mindmaps'}) async {
  try {
    final handles = await _showOpenFilePicker({
      'multiple': false,
      'types': [
        {'description': description, 'accept': accept},
      ],
    }.jsify()!)
        .toDart;
    final list = handles.toDart;
    if (list.isEmpty) return null;
    return await _readHandle(list.first);
  } catch (e) {
    if (_aborted(e)) return null;
    rethrow;
  }
}

Future<({String name, Object handle})?> pickSaveHandle(String suggestedName,
    {required String description,
    required String mimeType,
    required List<String> extensions}) async {
  try {
    final h = await _showSaveFilePicker({
      'suggestedName': suggestedName,
      'types': [
        {
          'description': description,
          'accept': {mimeType: extensions},
        },
      ],
    }.jsify()!)
        .toDart;
    return (name: h.name, handle: h as Object);
  } catch (e) {
    if (_aborted(e)) return null;
    rethrow;
  }
}

Future<void> writeToHandle(Object handle, Uint8List bytes) async {
  final h = handle as web.FileSystemFileHandle;
  final w = await h.createWritable().toDart;
  await w.write(bytes.toJS).toDart;
  await w.close().toDart;
}

void Function() listenForLaunchedFiles(
    void Function(List<HandleFile> files) onFiles) {
  final queue = globalContext['launchQueue'];
  if (queue == null || queue.isUndefinedOrNull) return () {};
  var active = true;
  final consumer = ((JSObject params) {
    final files = params['files'];
    if (!active || files == null) return;
    final handles = (files as JSArray<web.FileSystemFileHandle>).toDart;
    () async {
      final out = <HandleFile>[];
      for (final h in handles) {
        out.add(await _readHandle(h));
      }
      if (out.isNotEmpty) onFiles(out);
    }();
  }).toJS;
  (queue as JSObject).callMethod('setConsumer'.toJS, consumer);
  return () => active = false;
}
