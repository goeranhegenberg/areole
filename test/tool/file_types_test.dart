// Datei-Zuordnungen der Plattformen passen zur Format-Registry:
// Windows (Skript-Installation, Deinstallation, Inno-Installer), Android
// (Intent-Filter) und Web (file_handlers) nennen dieselben Endungen, alle sind
// der Registry bekannt, und .areole ist überall mit seinem MIME-Typ dabei.

import 'dart:io';

import 'package:areole/format/areole/areole_format.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:flutter_test/flutter_test.dart';

/// Endungen in einer PowerShell-Liste `'.a', '.b'` hinter [marker].
Set<String> _psList(String text, String marker) {
  final line = text.split('\n').firstWhere((l) => l.contains(marker));
  return {
    for (final m in RegExp(r"'\.([a-z0-9]+)'").allMatches(line)) m.group(1)!,
  };
}

void main() {
  final known = MapFormats.instance.knownExtensions.toSet();
  final ps1 = File('tool/install_windows.ps1').readAsStringSync();
  final unps1 = File('tool/uninstall_windows.ps1').readAsStringSync();
  final iss = File('tool/installer/areole.iss').readAsStringSync();
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final web = File('web/manifest.json').readAsStringSync();

  final windows = _psList(ps1, r'$openWithTypes =');

  test('Windows: „Öffnen mit"-Liste nur mit bekannten Formaten', () {
    expect(windows, isNotEmpty);
    expect(known, containsAll(windows));
    // Geplante Formate stehen schon drin (ihre Pakete fassen den Installer
    // nicht an).
    expect(windows, containsAll(['mmap', 'opml', 'md', 'xmind', 'mm', 'smmx', 'canvas']));
  });

  test('Deinstallation und Inno-Installer nennen dieselben Endungen', () {
    expect(_psList(unps1, "foreach (\$ext in '.mmap'"), windows);
    final issOpenWith = {
      for (final m in RegExp(r'Classes\\\.([a-z0-9]+)\\OpenWithProgids"; ValueType: string; ValueName: "\{#ProgId\}"')
          .allMatches(iss))
        m.group(1)!,
    };
    expect(issOpenWith, windows);
  });

  test('.areole: eigene Zuordnung mit MIME-Typ und Dateisymbol', () {
    expect(ps1, contains(areoleMimeType));
    expect(ps1, contains(r'"$exe,1"'));
    expect(iss, contains(areoleMimeType));
    expect(iss, contains(r'{app}\{#AppExe},1'));
    expect(manifest, contains(areoleMimeType));
    expect(manifest, contains(r'.*\\.areole'));
    expect(web, contains(areoleMimeType));
    expect(File('windows/runner/resources/areole_document.ico').existsSync(), isTrue);
    expect(File('windows/runner/Runner.rc').readAsStringSync(),
        contains('IDI_DOCUMENT_ICON'));
  });

  test('Android: Endungen im Intent-Filter sind bekannt', () {
    final patterns = {
      for (final m in RegExp(r'pathPattern="\.\*(?:\\\\\.\.\*)*\\\\\.([A-Za-z0-9]+)"')
          .allMatches(manifest))
        m.group(1)!.toLowerCase(),
    };
    expect(patterns, isNotEmpty);
    expect(known, containsAll(patterns));
    expect(patterns, containsAll(windows.difference({'mmat'})));
  });
}
