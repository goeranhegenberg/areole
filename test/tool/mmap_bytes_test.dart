// Byte-Vergleich des .mmap-Writers mit einem anderen Code-Stand (z. B. main).
//
// 1. In beiden Ständen dieselben Fixtures unverändert schreiben:
//      flutter test test/tool/mmap_bytes_test.dart --dart-define=MMAP_DUMP=<ordner>
//    (Packlisten-Kopien aus test/fixtures/packlisten/, Beispiel-Maps, weitere
//    .mmap-Fixtures; fester Zeitpunkt für LastModified).
// 2. Vergleichen:
//      flutter test test/tool/mmap_bytes_test.dart --dart-define=MMAP_COMPARE=<ordnerA>;<ordnerB>
//    ZIP-Zeitstempel (DOS-Zeit und „UT"-Zusatzfeld der neu geschriebenen
//    Einträge) werden vor dem Vergleich genullt – sonst muss jedes Byte gleich
//    sein.
// Ohne die Schalter prüft der Test nur, dass der Weg über die Registry
// (`MapFormats`) dieselben Bytes liefert wie `MmapWriter.write`.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/codec/map_format.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _dump = String.fromEnvironment('MMAP_DUMP');
const _compare = String.fromEnvironment('MMAP_COMPARE');

final _now = DateTime(2026, 11, 4, 12, 0, 0);

/// Alle .mmap-Fixtures im Repo und die lokalen Packlisten-Kopien.
List<File> _fixtures() => [
      for (final dir in ['test/fixtures/packlisten', 'test/fixtures/beispiele',
          'test/planning/fixtures'])
        if (Directory(dir).existsSync())
          ...Directory(dir)
              .listSync()
              .whereType<File>()
              .where((f) => f.path.toLowerCase().endsWith('.mmap')),
    ]..sort((a, b) => a.path.compareTo(b.path));

/// ZIP mit genullten Zeitstempeln: DOS-Zeit in lokalen Köpfen und im
/// Zentralverzeichnis sowie Unix-Zeiten im Zusatzfeld „UT" (0x5455).
Uint8List zipWithoutTimes(Uint8List zip) {
  final b = Uint8List.fromList(zip);
  final d = ByteData.sublistView(b);
  void clearExtra(int start, int length) {
    var i = start;
    while (i + 4 <= start + length && i + 4 <= b.length) {
      final id = d.getUint16(i, Endian.little);
      final size = d.getUint16(i + 2, Endian.little);
      if (id == 0x5455) {
        for (var k = i + 5; k < i + 4 + size && k < b.length; k++) {
          b[k] = 0;
        }
      }
      i += 4 + size;
    }
  }

  for (var i = 0; i + 4 <= b.length; i++) {
    final sig = d.getUint32(i, Endian.little);
    if (sig == 0x04034b50 && i + 30 <= b.length) {
      d.setUint32(i + 10, 0, Endian.little); // Zeit + Datum
      final n = d.getUint16(i + 26, Endian.little);
      clearExtra(i + 30 + n, d.getUint16(i + 28, Endian.little));
    } else if (sig == 0x02014b50 && i + 46 <= b.length) {
      d.setUint32(i + 12, 0, Endian.little);
      final n = d.getUint16(i + 28, Endian.little);
      clearExtra(i + 46 + n, d.getUint16(i + 30, Endian.little));
    }
  }
  return b;
}

void main() {
  test('Registry-Weg schreibt dieselben Bytes wie MmapWriter', () {
    final mmap = MapFormats.instance.byId('mmap')!;
    for (final f in _fixtures()) {
      final bytes = f.readAsBytesSync();
      final direct = MmapWriter.write(
          MmapReader.read(bytes), MmapWriteOptions(now: _now));
      final viaRegistry = mmap.write(mmap.read(bytes),
          options: MapWriteOptions(now: _now));
      expect(zipWithoutTimes(viaRegistry), zipWithoutTimes(direct),
          reason: p.basename(f.path));
    }
  });

  test('Fixtures schreiben (MMAP_DUMP)', () {
    final out = Directory(_dump)..createSync(recursive: true);
    for (final f in _fixtures()) {
      final written =
          MmapWriter.write(MmapReader.read(f.readAsBytesSync()), MmapWriteOptions(now: _now));
      File(p.join(out.path, p.basename(f.path))).writeAsBytesSync(written);
    }
  }, skip: _dump.isEmpty ? 'nur mit --dart-define=MMAP_DUMP=<ordner>' : null);

  test('Zwei Stände vergleichen (MMAP_COMPARE)', () {
    final dirs = _compare.split(';');
    final a = Directory(dirs.first), b = Directory(dirs.last);
    final names = a.listSync().whereType<File>().map((f) => p.basename(f.path)).toList()
      ..sort();
    expect(names, isNotEmpty);
    final differ = <String>[];
    for (final n in names) {
      final x = File(p.join(a.path, n)).readAsBytesSync();
      final yFile = File(p.join(b.path, n));
      if (!yFile.existsSync()) {
        differ.add('$n fehlt in ${b.path}');
        continue;
      }
      final y = yFile.readAsBytesSync();
      final nx = zipWithoutTimes(x), ny = zipWithoutTimes(y);
      var same = nx.length == ny.length;
      for (var i = 0; same && i < nx.length; i++) {
        if (nx[i] != ny[i]) same = false;
      }
      if (!same) differ.add('$n: ${x.length} vs ${y.length} Bytes');
    }
    // Ergebnis für den Bericht.
    // ignore: avoid_print
    print('Byte-Vergleich: ${names.length - differ.length}/${names.length} '
        'Dateien gleich');
    expect(differ, isEmpty);
  }, skip: _compare.isEmpty ? 'nur mit --dart-define=MMAP_COMPARE=<a>;<b>' : null);
}
