// Installer-Probelauf: tool/install_windows.ps1 mit umgelenkten Zielen
// (Temp-Ordner, eigener Registry-Zweig) installieren und wieder entfernen –
// aus dem Repo und wie aus dem entpackten Download-ZIP (Skript neben
// areole.exe, ohne pubspec/Flutter). Läuft nur unter Windows und nur, wenn
// ein Release-Build existiert.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Future<ProcessResult> _ps(String script, List<String> args) => Process.run(
  'powershell.exe',
  ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, ...args],
);

Future<bool> _regKeyExists(String key) async {
  final r = await Process.run('powershell.exe', [
    '-NoProfile',
    '-Command',
    "if (Test-Path '$key') { 'yes' } else { 'no' }",
  ]);
  return '${r.stdout}'.trim() == 'yes';
}

void main() {
  final release0 = File(
    p.join('build', 'windows', 'x64', 'runner', 'Release', 'areole.exe'),
  );
  final skip = !Platform.isWindows
      ? 'nur Windows'
      : !release0.existsSync()
      ? 'kein Release-Build (flutter build windows --release)'
      : null;

  test('WhatIf ändert nichts', () async {
    final tmp = Directory.systemTemp.createTempSync('areole_inst_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final dir = p.join(tmp.path, 'Programs', 'Areole');
    const reg = r'HKCU:\Software\AreoleInstallerTestWhatIf';
    final r = await _ps(p.join('tool', 'install_windows.ps1'), [
      '-SkipBuild',
      '-WhatIf',
      '-InstallDir',
      dir,
      '-StartMenuDir',
      p.join(tmp.path, 'Start'),
      '-RegistryRoot',
      reg,
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    expect('${r.stdout}', contains('WhatIf'));
    expect(Directory(dir).existsSync(), isFalse);
    expect(await _regKeyExists(reg), isFalse);
  }, skip: Platform.isWindows ? null : 'nur Windows');

  test(
    'Installieren und Entfernen (umgelenkte Ziele)',
    () async {
      final tmp = Directory.systemTemp.createTempSync('areole_inst_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final dir = p.join(tmp.path, 'Programs', 'Areole');
      final start = p.join(tmp.path, 'Start');
      const reg = r'HKCU:\Software\AreoleInstallerTest';
      final args = [
        '-InstallDir',
        dir,
        '-StartMenuDir',
        start,
        '-RegistryRoot',
        reg,
      ];
      addTearDown(
        () => Process.run('powershell.exe', [
          '-NoProfile',
          '-Command',
          "Remove-Item '$reg' -Recurse -Force -ErrorAction SilentlyContinue",
        ]),
      );

      final inst = await _ps(p.join('tool', 'install_windows.ps1'), [
        '-SkipBuild',
        ...args,
      ]);
      expect(inst.exitCode, 0, reason: '${inst.stdout}\n${inst.stderr}');
      expect(File(p.join(dir, 'areole.exe')).existsSync(), isTrue);
      expect(File(p.join(dir, 'uninstall_windows.ps1')).existsSync(), isTrue);
      expect(File(p.join(start, 'Areole Mindmap.lnk')).existsSync(), isTrue);
      expect(
        await _regKeyExists(
          '$reg\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Areole',
        ),
        isTrue,
      );
      expect(
        await _regKeyExists('$reg\\Classes\\Areole.mmap\\shell\\open\\command'),
        isTrue,
      );
      // Standard-App von .mmap wird nicht gesetzt (nur OpenWithProgids).
      final def = await Process.run('powershell.exe', [
        '-NoProfile',
        '-Command',
        "(Get-Item '$reg\\Classes\\.mmap').GetValue('')",
      ]);
      expect('${def.stdout}'.trim(), isEmpty);
      // Eigenes Format: Areole ist Standard-App, Dateisymbol = Symbol 1;
      // weitere Formate nur „Öffnen mit". Ein PowerShell-Aufruf für alles.
      final probe = await Process.run('powershell.exe', [
        '-NoProfile',
        '-Command',
        [
          "\$c = '$reg\\Classes'",
          "'own=' + (Get-Item \"\$c\\.areole\").GetValue('')",
          "'mime=' + (Get-Item \"\$c\\.areole\").GetValue('Content Type')",
          "'icon=' + (Get-Item \"\$c\\Areole.areole\\DefaultIcon\").GetValue('')",
          "foreach (\$e in '.xmind','.mm','.opml','.smmx','.canvas') { "
              "'ow' + \$e + '=' + (Test-Path \"\$c\\\$e\\OpenWithProgids\") + '|' + "
              "(Get-Item \"\$c\\\$e\").GetValue('') }",
        ].join('; '),
      ]);
      final values = {
        for (final l in '${probe.stdout}'.split(RegExp(r'\r?\n')))
          if (l.contains('=')) l.substring(0, l.indexOf('=')): l.substring(l.indexOf('=') + 1).trim(),
      };
      expect(values['own'], 'Areole.areole', reason: '${probe.stdout}${probe.stderr}');
      expect(values['mime'], 'application/vnd.intsode.areole+zip');
      expect(values['icon'], endsWith('areole.exe,1'));
      for (final ext in ['.xmind', '.mm', '.opml', '.smmx', '.canvas']) {
        expect(values['ow$ext'], 'True|',
            reason: '$ext: „Öffnen mit" ja, Standard-App unberührt');
      }
      final un = await _ps(p.join(dir, 'uninstall_windows.ps1'), [
        ...args,
        '-Quiet',
      ]);
      expect(un.exitCode, 0, reason: '${un.stdout}\n${un.stderr}');
      expect(File(p.join(start, 'Areole Mindmap.lnk')).existsSync(), isFalse);
      expect(await _regKeyExists('$reg\\Classes\\Areole.mmap'), isFalse);
      expect(await _regKeyExists('$reg\\Classes\\Areole.areole'), isFalse);
      expect(await _regKeyExists('$reg\\Classes\\.areole'), isFalse);
      expect(
        await _regKeyExists('$reg\\Classes\\Applications\\areole.exe'),
        isFalse,
      );
      // Ordner wird kurz nach Skriptende entfernt (Skript lag darin).
      for (var i = 0; i < 40 && Directory(dir).existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(Directory(dir).existsSync(), isFalse);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 6)),
  );

  test(
    'Aus dem entpackten ZIP installieren (ohne Repo, ohne Build)',
    () async {
      final tmp = Directory.systemTemp.createTempSync('areole_zip_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      // ZIP-Inhalt nachbauen: Release-Dateien + Installer + Hilfen.
      final pkg = Directory(p.join(tmp.path, 'Areole-1.0.0-windows-x64'));
      final release = release0.parent;
      for (final e in release.listSync(recursive: true)) {
        final rel = p.relative(e.path, from: release.path);
        if (e is Directory) {
          Directory(p.join(pkg.path, rel)).createSync(recursive: true);
        } else if (e is File) {
          File(p.join(pkg.path, rel)).parent.createSync(recursive: true);
          e.copySync(p.join(pkg.path, rel));
        }
      }
      for (final s in ['install_windows.ps1', 'uninstall_windows.ps1']) {
        File(p.join('tool', s)).copySync(p.join(pkg.path, s));
      }
      File(p.join(pkg.path, 'Areole installieren.cmd'))
          .writeAsStringSync('@echo off');
      File(p.join(pkg.path, 'LIESMICH.txt')).writeAsStringSync('Hallo');

      final dir = p.join(tmp.path, 'Programs', 'Areole');
      final start = p.join(tmp.path, 'Start');
      const reg = r'HKCU:\Software\AreoleInstallerTestZip';
      final args = [
        '-InstallDir',
        dir,
        '-StartMenuDir',
        start,
        '-RegistryRoot',
        reg,
      ];
      addTearDown(
        () => Process.run('powershell.exe', [
          '-NoProfile',
          '-Command',
          "Remove-Item '$reg' -Recurse -Force -ErrorAction SilentlyContinue",
        ]),
      );
      // Ohne -SkipBuild: neben dem Skript liegt areole.exe → nichts bauen.
      final inst = await _ps(p.join(pkg.path, 'install_windows.ps1'), args);
      expect(inst.exitCode, 0, reason: '${inst.stdout}\n${inst.stderr}');
      expect('${inst.stdout}', isNot(contains('Baue Release')));
      expect(File(p.join(dir, 'areole.exe')).existsSync(), isTrue);
      expect(File(p.join(dir, 'uninstall_windows.ps1')).existsSync(), isTrue);
      // Installationshilfen landen nicht im Programmordner.
      for (final n in [
        'install_windows.ps1',
        'Areole installieren.cmd',
        'LIESMICH.txt',
      ]) {
        expect(File(p.join(dir, n)).existsSync(), isFalse, reason: n);
      }
      expect(File(p.join(start, 'Areole Mindmap.lnk')).existsSync(), isTrue);
      // Version aus areole.exe (kein pubspec.yaml im ZIP).
      final ver = await Process.run('powershell.exe', [
        '-NoProfile',
        '-Command',
        "(Get-Item '$reg\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Areole')"
            ".GetValue('DisplayVersion')",
      ]);
      expect('${ver.stdout}'.trim(), matches(RegExp(r'^\d+\.\d+\.\d+$')));

      final un = await _ps(p.join(dir, 'uninstall_windows.ps1'), [
        ...args,
        '-Quiet',
      ]);
      expect(un.exitCode, 0, reason: '${un.stdout}\n${un.stderr}');
      for (var i = 0; i < 40 && Directory(dir).existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(Directory(dir).existsSync(), isFalse);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
