// Nachbildung des Android-Dokumentanbieters für Tests: beantwortet den echten
// Kanal `areole/android_files` (MainActivity.kt) aus einem Speicher im RAM.
// Inhalte sind echte Packlisten-Kopien aus test/fixtures.

import 'dart:io';

import 'package:areole/features/mobile/android_files.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class FakeSafProvider {
  FakeSafProvider() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, _handle);
  }

  static const channel = MethodChannel(AndroidFiles.channelName);

  final Map<String, Uint8List> files = {};
  final Map<String, String> names = {};
  final Map<String, DateTime> modified = {};
  final Set<String> readOnly = {};

  /// Antwort des nächsten Öffnen-/Speichern-Dialogs (null = abgebrochen).
  String? nextPick;
  String? nextSaveName;
  String? lastInitialUri;
  final List<String> incoming = [];
  List<String>? keptPermissions;

  /// Anbieter, der beim Überschreiben nicht kürzt (Fehlerfall).
  bool noTruncate = false;
  int writes = 0;

  void dispose() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  }

  /// Legt eine Fixture-Kopie unter einer Downloads-URI ab (private
  /// Packliste: nur in Tests mit `skip: packlistenSkip` verwenden).
  String addFixture(String fixture, {bool writable = true, String? name}) {
    final bytes = File(p.join('test', 'fixtures', 'packlisten', fixture))
        .readAsBytesSync();
    return add(name ?? fixture, bytes, writable: writable);
  }

  String add(String name, Uint8List bytes, {bool writable = true}) {
    final id = Uri.encodeComponent('primary:Download/Packlisten/$name');
    final uri = 'content://com.android.externalstorage.documents/document/$id';
    files[uri] = bytes;
    names[uri] = name;
    modified[uri] = DateTime(2026, 11, 2, 10, files.length);
    if (!writable) readOnly.add(uri);
    return uri;
  }

  Map<String, Object?> _describe(String uri) => {
    'uri': uri,
    'name': names[uri],
    'size': files[uri]?.length,
    'modified': modified[uri]?.millisecondsSinceEpoch,
    'writable': !readOnly.contains(uri),
    'document': true,
  };

  Future<Object?> _handle(MethodCall call) async {
    final args = (call.arguments as Map?) ?? const {};
    switch (call.method) {
      case 'pickOpen':
        lastInitialUri = args['initialUri'] as String?;
        final uri = nextPick;
        nextPick = null;
        return uri == null ? null : _describe(uri);
      case 'pickSave':
        final name = nextSaveName ?? args['name'] as String;
        final uri = add(name, Uint8List(0));
        return _describe(uri);
      case 'read':
        final uri = args['uri'] as String;
        final b = files[uri];
        if (b == null) {
          throw PlatformException(code: 'permission', message: 'Kein Zugriff');
        }
        return b;
      case 'write':
        final uri = args['uri'] as String;
        if (readOnly.contains(uri)) {
          throw PlatformException(code: 'permission', message: 'Nur lesen');
        }
        final bytes = args['bytes'] as Uint8List;
        final old = files[uri] ?? Uint8List(0);
        files[uri] = noTruncate && old.length > bytes.length
            ? Uint8List.fromList([...bytes, ...old.sublist(bytes.length)])
            : Uint8List.fromList(bytes);
        modified[uri] = (modified[uri] ?? DateTime(2026)).add(
          const Duration(minutes: 1),
        );
        writes++;
        return null;
      case 'describe':
        return _describe(args['uri'] as String);
      case 'takeIncoming':
        final list = [for (final u in incoming) _describe(u)];
        incoming.clear();
        return list;
      case 'releaseExcept':
        keptPermissions = (args['keep'] as List).cast<String>();
        return null;
    }
    return null;
  }
}
