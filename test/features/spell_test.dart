// Rechtschreibprüfung über die Windows-Spell-Checking-API (läuft nur, wenn
// das System Deutsch/Englisch-Wörterbücher hat – sonst übersprungen).

import 'dart:io';

import 'package:areole/features/search/spell/spell_backend.dart';
import 'package:areole/features/search/spell/spell_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final backend = Platform.isWindows ? SpellBackend.create() : null;
  final skip = backend == null || !backend.languages.contains('de-DE')
      ? 'Keine Windows-Rechtschreibung (de-DE) verfügbar'
      : null;

  setUpAll(() => AreoleSpelling.backendOverride = backend);

  test('Deutsch: Fehler gefunden, Vorschläge passen', () {
    final errors = backend!.check('Zahnbürtse und Handtuch', 'de-DE');
    expect(errors, hasLength(1));
    expect(errors.single.start, 0);
    expect(errors.single.length, 'Zahnbürtse'.length);
    expect(backend.suggest('Zahnbürtse', 'de-DE'), contains('Zahnbürste'));
  }, skip: skip);

  test('Gemischt Deutsch/Englisch: nur wirklich falsche Wörter', () {
    AreoleSpelling.languages.value = {
      SpellLanguage.german,
      SpellLanguage.english,
    };
    final text = 'Sleeping Bag und Schlafsakc';
    final words = AreoleSpelling.misspelled(text)
        .map((e) => text.substring(e.start, e.end))
        .toList();
    if (backend!.languages.any((l) => l.startsWith('en'))) {
      // Englisch installiert: englische Wörter gelten als richtig.
      expect(words, ['Schlafsakc']);
    } else {
      expect(words, contains('Schlafsakc'));
    }
    expect(AreoleSpelling.suggestions('Schlafsakc'), contains('Schlafsack'));

    // Ignorieren wirkt sofort.
    AreoleSpelling.ignore('Schlafsakc');
    expect(
      AreoleSpelling.misspelled(text)
          .map((e) => text.substring(e.start, e.end)),
      isNot(contains('Schlafsakc')),
    );
  }, skip: skip);

  test('SpellCheckService liefert SuggestionSpans für TextField', () async {
    final spans = await AreoleSpellCheckService().fetchSpellCheckSuggestions(
      const Locale('de'),
      'Regenjacke Wanderschue',
    );
    expect(spans, hasLength(1));
    expect(spans!.single.range, const TextRange(start: 11, end: 22));
    expect(spans.single.suggestions, contains('Wanderschuhe'));
  }, skip: skip);
}
