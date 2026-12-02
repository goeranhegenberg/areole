// Store-Texte (docs/store/listing/<sprache>/) halten die Play-Limits ein:
// Titel ≤ 30, Kurzbeschreibung ≤ 80, Beschreibung ≤ 4000, Release-Notes ≤ 500
// Zeichen (Unicode-Zeichen inkl. Leerzeichen, wie die Play Console zählt).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _limits = {
  'title.txt': 30,
  'short_description.txt': 80,
  'full_description.txt': 4000,
  'release_notes.txt': 500,
};

/// Text wie er in die Console kopiert wird (ohne Zeilenende am Dateiende).
String _text(File f) =>
    f.readAsStringSync().replaceAll('\r\n', '\n').trimRight();

void main() {
  for (final lang in ['de-DE', 'en-US']) {
    for (final MapEntry(key: name, value: max) in _limits.entries) {
      test('$lang/$name ≤ $max Zeichen', () {
        final f = File('docs/store/listing/$lang/$name');
        expect(f.existsSync(), isTrue, reason: f.path);
        final t = _text(f);
        expect(t, isNotEmpty);
        expect(t.runes.length, lessThanOrEqualTo(max), reason: f.path);
        if (name == 'title.txt' || name == 'short_description.txt') {
          expect(t.contains('\n'), isFalse, reason: 'einzeilig: ${f.path}');
        }
      });
    }
  }

  test('Keine verbotenen Werbewörter in Titel und Kurzbeschreibung', () {
    final bad = RegExp(r'\b(nr\. ?1|#1|beste[rns]?|best|top|kostenlos|free|gratis)\b',
        caseSensitive: false);
    for (final lang in ['de-DE', 'en-US']) {
      for (final name in ['title.txt', 'short_description.txt']) {
        final t = _text(File('docs/store/listing/$lang/$name'));
        expect(bad.hasMatch(t), isFalse, reason: '$lang/$name: $t');
      }
    }
  });
}
