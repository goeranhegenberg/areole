// Schnittstelle zu einer Rechtschreib-Engine. Unter Windows die eingebaute
// Spell-Checking-API (`windows_spell_backend.dart`, Wörterbücher des Systems,
// keine Lizenzkosten, keine Assets), auf Android/iOS der Systemdienst über
// Flutter. Andere Plattformen: keine Prüfung (siehe Abschlussbericht).

import 'spell_backend_stub.dart'
    if (dart.library.ffi) 'windows_spell_backend.dart'
    as platform;

/// Ein Fehler im geprüften Text (UTF-16-Indizes wie Dart-Strings).
class SpellError {
  const SpellError(this.start, this.length, {this.repeated = false});
  final int start;
  final int length;

  /// Wort doppelt („der der") – Vorschlag: löschen.
  final bool repeated;

  int get end => start + length;

  @override
  bool operator ==(Object other) =>
      other is SpellError && other.start == start && other.length == length;

  @override
  int get hashCode => Object.hash(start, length);
}

abstract class SpellBackend {
  /// Sprachen, die geprüft werden können (BCP-47, z. B. `de-DE`).
  Set<String> get languages;

  List<SpellError> check(String text, String language);
  List<String> suggest(String word, String language);

  /// Wort in dieser Sitzung nicht mehr anmerken (alle Sprachen).
  void ignore(String word);

  void dispose();

  /// Engine der Plattform, null wenn keine verfügbar ist.
  static SpellBackend? create() => platform.createPlatformSpellBackend();
}
