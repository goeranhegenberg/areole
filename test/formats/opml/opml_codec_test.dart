// OPML über die Format-Schnittstelle (Bausatz-Prüfungen).

import 'dart:convert';
import 'dart:typed_data';

import 'package:areole/format/opml/opml_codec.dart';
import 'package:flutter_test/flutter_test.dart';

import '../_shared/format_test_kit.dart';

void main() {
  const opml = OpmlCodec();
  final kit = FormatTestKit(opml);
  kit.standardTests();

  test('freie Zweige bleiben freie Zweige', () {
    final map = fullFeatureMap();
    final back = opml.read(opml.write(map));
    expect(back.floatingTopics.map((t) => t.text), ['Freies Thema']);
    expect(back.root.text, map.root.text);
  });

  test('am Inhalt erkannt, auch ohne Endung', () {
    final bytes = Uint8List.fromList(utf8.encode(
        '<?xml version="1.0"?><opml version="2.0"><body><outline text="A"/></body></opml>'));
    kit.expectSniffed(bytes);
  });
}
