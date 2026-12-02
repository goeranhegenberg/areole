// Wort-Zerlegung der Linux-Prüfung (Hunspell) mit einem kleinen
// Wörterbuch statt der Systembibliothek; die FFI-Anbindung selbst prüft
// `tool/linux/hunspell_check.sh` in einem Ubuntu-Container.

import 'package:areole/features/search/spell/hunspell_backend.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Words extends WordSpellBackend {
  _Words(this.known);
  final Map<String, Set<String>> known;

  @override
  Set<String> get languages => known.keys.toSet();

  @override
  bool isCorrect(String word, String language) =>
      known[language]!.contains(word);

  @override
  List<String> suggestWord(String word, String language) =>
      known[language]!.where((w) => w[0] == word[0]).toList();

  @override
  void dispose() {}
}

void main() {
  final b = _Words({
    'de-DE': {'Zelt', 'Schlafsack', 'und', 'der', 'Isomatte', 'Gaskocher'},
    'en-US': {'Powerbank', 'and'},
  });

  List<String> wrong(String text, [String lang = 'de-DE']) => [
    for (final e in b.check(text, lang)) text.substring(e.start, e.end),
  ];

  test('falsche Wörter, Zahlen und Adressen bleiben außen vor', () {
    expect(wrong('Zelt und Schlafsak'), ['Schlafsak']);
    expect(wrong('2 Isomatten, 1 Gaskocher'), ['Isomatten']);
    expect(wrong('liste.pdf www.beispiel.de mail@x.de C:\\Zelt'), isEmpty);
    expect(wrong('Zelt-Heringe'), ['Zelt-Heringe']);
  });

  test('Wortdopplung', () {
    final e = b.check('der der Zelt', 'de-DE');
    expect(e.single.repeated, isTrue);
    expect(e.single.start, 4);
  });

  test('mehrere Sprachen: falsch nur, wenn keine es kennt', () {
    AreoleSpelling.backendOverride = b;
    addTearDown(() => AreoleSpelling.backendOverride = null);
    final errors = AreoleSpelling.misspelled('Zelt und Powerbank and Kaffe');
    expect(errors.map((e) => e.start), [23]);
    expect(AreoleSpelling.suggestions('Zelz'), contains('Zelt'));
    b.ignore('Kaffe');
    expect(b.check('Kaffe', 'de-DE'), isEmpty);
  });
}
