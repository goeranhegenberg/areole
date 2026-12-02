// Lock-Dateien verstecken (reines Dart, auch für das Konsolenprogramm
// areole-mcp, lib/mcp/file_backend.dart).

import 'dart:io';

/// Versteckt eine Lock-Datei wie die Referenz (Windows: Attribut „versteckt",
/// macOS: Finder-Flag `hidden`; unter Linux bleibt sie sichtbar). Fehler
/// stören nie.
Future<void> hideLockFile(String lockPath) async {
  try {
    if (Platform.isWindows) {
      await Process.run('attrib', ['+h', lockPath]);
    } else if (Platform.isMacOS) {
      await Process.run('/usr/bin/chflags', ['hidden', lockPath]);
    }
  } on Object {
    // Kosmetik: ohne Verstecken weiterarbeiten.
  }
}
