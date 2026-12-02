// Lock-Dateien sind wie bei der Referenz versteckt (lib/format/mmap/hide_file.dart).

import 'dart:io';

import 'package:areole/format/mmap/hide_file.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('macOS: Lock-Datei bekommt das Finder-Flag hidden', () async {
    final dir = Directory.systemTemp.createTempSync('areole_lock');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/~\$karte.mmap.~\$lock')..writeAsStringSync('x');
    await hideLockFile(f.path);
    final flags = Process.runSync('/bin/ls', ['-lO', f.path]).stdout as String;
    expect(flags, contains('hidden'));
  }, skip: Platform.isMacOS ? null : 'nur macOS');

  test('fehlende Datei: kein Fehler', () async {
    await hideLockFile('${Directory.systemTemp.path}/gibt_es_nicht.~\$lock');
  });
}
