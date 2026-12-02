// Eingerückter Text über die Format-Schnittstelle (Bausatz-Prüfungen).

import 'dart:convert';
import 'dart:typed_data';

import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/text/text_codec.dart';
import 'package:flutter_test/flutter_test.dart';

import '../_shared/format_test_kit.dart';

void main() {
  final kit = FormatTestKit(const TextCodec(),
      shape: floatingAsMainBranches, sniffByContent: false);
  kit.standardTests();

  test('reiner Text wird als Text erkannt (mit und ohne .txt)', () {
    final bytes = Uint8List.fromList(utf8.encode('Reise\n\tZelt\n'));
    expect(MapFormats.instance.detect(bytes, fileName: 'a.txt')?.id, 'text');
    expect(MapFormats.instance.detect(bytes)?.id, 'text');
  });

  test('Verlustliste nennt veränderte Zweigtexte', () {
    final map = randomMap(3);
    map.root.children.first.text = 'Zeile 1\nZeile 2';
    final losses = const TextCodec().losses(map);
    expect(losses.map((l) => l.feature), contains(MapFeature.text));
  });
}
