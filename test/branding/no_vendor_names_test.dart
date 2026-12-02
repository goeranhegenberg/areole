// Wächter: Hersteller- und Produktname des Referenzprogramms stehen nirgends
// im Repo – weder in Code, Kommentaren, Bezeichnern, Texten, Tests, Tools,
// Doku noch in Dateinamen. Die Kennungen, die das .mmap-Format zwingend
// verlangt, setzen nur die zentralen Kennungs-Dateien aus Teilen zusammen
// (Dart: lib/format/mmap/format_ids.dart, PowerShell: tool/lib/ref_ids.ps1,
// Android: android/app/build.gradle.kts). Ein zweiter Test prüft, dass sie
// genau die vom Format vorgegebenen Werte ergeben (SHA-256).
//
// Auch dieser Test baut seine Suchmuster aus Teilen.

import 'dart:convert';
import 'dart:io';

import 'package:areole/format/mmap/format_ids.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

final _vendor = RegExp('mind ?man' 'ager|mind' 'jet', caseSensitive: false);

/// Binärdateien: Inhalt kommt vom Format bzw. Referenzprogramm (z. B. die
/// XSD-Namen im ZIP-Verzeichnis einer .mmap, die Beispiel-Lock-Datei).
const _binaryExt = {
  '.mmap', '.mmat', '.mmmp', '.bin', '.png', '.jpg', '.jpeg', '.gif', '.ico',
  '.webp', '.ttf', '.otf', '.jar', '.jks', '.keystore', '.zip', '.gz', '.pdf',
};

List<String> _trackedFiles() {
  final r = Process.runSync('git', ['ls-files', '-z'],
      stdoutEncoding: utf8, runInShell: Platform.isWindows);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String).split('\x00').where((f) => f.isNotEmpty).toList();
}

bool _isBinary(String path, List<int> bytes) {
  final dot = path.lastIndexOf('.');
  if (dot >= 0 && _binaryExt.contains(path.substring(dot).toLowerCase())) {
    return true;
  }
  final n = bytes.length < 8000 ? bytes.length : 8000;
  for (var i = 0; i < n; i++) {
    if (bytes[i] == 0) return true;
  }
  return false;
}

String _sha(String s) => sha256.convert(utf8.encode(s)).toString();

void main() {
  test('kein Hersteller-/Produktname in Dateien und Dateinamen', () {
    final hits = <String>[];
    for (final path in _trackedFiles()) {
      if (_vendor.hasMatch(path)) hits.add('Dateiname: $path');
      final file = File(path);
      if (!file.existsSync()) continue; // gelöscht, aber noch nicht committet
      final bytes = file.readAsBytesSync();
      if (_isBinary(path, bytes)) continue;
      final lines = utf8.decode(bytes, allowMalformed: true).split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (_vendor.hasMatch(lines[i])) {
          hits.add('$path:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.take(50).join('\n'));
  });

  test('zentrale Kennungen ergeben die Werte des Formats', () {
    // SHA-256 der vom .mmap-Format vorgegebenen Zeichenketten (so stehen sie
    // in jeder Datei des Referenzprogramms; ein abweichendes Byte macht die
    // Dateien dort unlesbar).
    final dart = <String, String>{
      kUrn: '69005c63c48c672729a444cf789239fb48c69a1980d6d41f3d1014d7b697e7f3',
      kSchemaBase:
          'c754c05e567bf383ec4264d6aea6c98f5eaa1a97547b437be18993b46134e858',
      apNs: '1a9c44f1acf090adffccb7ef11337019820498c8b892a1bbc2c4d693555a52d5',
      corNs: 'e6c5f16d2c97a492bb534595a5d405ac94b6897c44aeeac462f85febaaef3c92',
      priNs: '2f53edd2bf8ab834f6a6f52aca0fcc5ec89528dd3397e7242ee70759f11c7a03',
      deltaNs:
          '04b0c8266591af673d2e5e7484f4ae0a1e2c59e2aa2baaa256477b63e2bd10e8',
      internalSchemaUri:
          'c8cf3b6596d240654a23ad255281d3da368e6ff1a53e1842f9f6b4632ad1b409',
      lockNs: 'd0df8b5b43772a326438069479782067b8dbf5b1e61952646619a4a0a3db6145',
      numberingUri:
          'b1c407a6a8ca3ad5ad6b74215768d36666e127a7e229140cfbec1774b40c1af6',
      updateCompatibilityUri:
          'a7fb869d4efa0baa13daf2057e0717b8440c49b710b16a25b02dbec8645cb942',
      customPropertiesUri:
          '495312da86a8ebaab2f7506777bc0481c45748edb17fa65b6a335d8afde80a6a',
      xsdApplicationFile:
          'ef2d23497ec109a10ee5e42c1cd483a8b5ac63b360bc38d2aefbe4389a4c9872',
      xsdCoreFile:
          '05531172d0b15cb12823c290bfcdaaefe3cea602547c95f9e4ada3ae38528a9b',
      xsdPrimitiveFile:
          '894c6568dc216be3b0bf1c980a4eeebb122a7a61a4b4dcdd39b10eeed7d577e3',
      xsdDeltaFile:
          '71ac578a8b808f6bd354f88c27976f9c4e14be57daf2fd24abff3a6fe424aef2',
      refLibraryPath.join('/'):
          '8a76e4d7f95ced250fb56600950d01fd280e3ead222fa8ea596630cd8233ca0a',
      mmapMimeType:
          '13e898c3aba1df402e8cf1fa102fceda6efee22efd97b40ede52a45dad061180',
      vendorAuthorPattern.pattern:
          'f24dbfbdc3f5de2e131f9ffe0546d6eb5a573add5f2efb315214f8ce3c1199e0',
    };
    for (final e in dart.entries) {
      expect(_sha(e.key), e.value);
    }

    // Android: MIME-Typ aus build.gradle.kts (Platzhalter fürs Manifest).
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final vals = {
      for (final m in RegExp(r'val (\w+) = "(\w+)" \+ "(\w+)"').allMatches(gradle))
        m[1]!: '${m[2]}${m[3]}',
    };
    final mime = RegExp(r'manifestPlaceholders\["mmapMimeType"\] = "([^"]+)"')
        .firstMatch(gradle)![1]!
        .replaceAllMapped(RegExp(r'\$(\w+)'), (m) => vals[m[1]]!);
    expect(_sha(mime), dart[mmapMimeType]);
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains(r'android:mimeType="${mmapMimeType}"'));
  });

  test('PowerShell-Kennungen der Prüf-Tools ergeben dieselben Werte', () {
    const ps1 = {
      'RefUrn': '69005c63c48c672729a444cf789239fb48c69a1980d6d41f3d1014d7b697e7f3',
      'RefNsAp': '1a9c44f1acf090adffccb7ef11337019820498c8b892a1bbc2c4d693555a52d5',
      'RefNsCor':
          'e6c5f16d2c97a492bb534595a5d405ac94b6897c44aeeac462f85febaaef3c92',
      'RefProgId':
          '4dff493dd2ea495d2607f1df889bb9615ee73cbee966115f431ed5cc78ab9eb2',
      'RefProcess':
          'dd8eecd438ff784dd6b1345e33f4eb0c18e4148bbfd9808a7f4d049d68aacd8d',
      'RefInterop':
          '5c3931c5e0162e362ea6e4e61fd2e130106dd5b1be791d4f183b6d368c9bbb70',
    };
    final script = ". '${File('tool/lib/ref_ids.ps1').absolute.path}'; "
        '${ps1.keys.map((k) => '\$$k').join('; ')}';
    final r = Process.runSync(
        'powershell', ['-NoProfile', '-NonInteractive', '-Command', script],
        stdoutEncoding: utf8);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final out = const LineSplitter().convert((r.stdout as String).trim());
    expect(out, hasLength(ps1.length));
    var i = 0;
    for (final e in ps1.entries) {
      expect(_sha(out[i++].trim()), e.value, reason: e.key);
    }
  }, skip: Platform.isWindows ? false : 'PowerShell-Prüf-Tools nur unter Windows');

  test('Installer und Windows-Metadaten ohne Herstellernamen', () {
    for (final path in [
      'windows/runner/Runner.rc',
      'pubspec.yaml',
      // Web-App und Projektseite areole.intsode.com (öffentlich).
      'web/index.html',
      'web/manifest.json',
      'web/flutter_bootstrap.js',
      'tool/website/site/index.html',
      'tool/website/build_site.py',
      'tool/website/nginx/areole.intsode.com.conf',
      'tool/deploy_website.ps1',
      'tool/install_windows.ps1',
      'tool/uninstall_windows.ps1',
    ]) {
      final t = File(path).readAsStringSync();
      expect(_vendor.hasMatch(t), isFalse, reason: path);
    }
  });
}
