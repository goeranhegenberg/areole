// Inno-Installer (Areole-Setup-<v>.exe): Testfassung bauen, über eine
// Skript-Installation still installieren, laufende Areole (Test-Mutex),
// Update, stille Deinstallation – alles in umgelenkten Zielen
// (tool/installer/test_installer.ps1). Die echte Installation wird vorher und
// nachher verglichen. Läuft nur unter Windows mit Release-Build und portablem
// Inno Setup unter P:\programs\innosetup.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  const iscc = r'P:\programs\innosetup\ISCC.exe';
  final release = File(
    p.join('build', 'windows', 'x64', 'runner', 'Release', 'areole.exe'),
  );
  final skip = !Platform.isWindows
      ? 'nur Windows'
      : !File(iscc).existsSync()
      ? 'Inno Setup fehlt ($iscc, siehe CLAUDE.md §6)'
      : !release.existsSync()
      ? 'kein Release-Build (flutter build windows --release)'
      : null;

  test(
    'Installer: stille Installation, Übernahme, Deinstallation (Testziele)',
    () async {
      final r = await Process.run('powershell.exe', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        p.join('tool', 'installer', 'test_installer.ps1'),
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      expect('${r.stdout}', contains('Alle Pruefungen bestanden'));
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
