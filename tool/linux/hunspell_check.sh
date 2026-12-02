#!/usr/bin/env bash
# Prüft die Hunspell-Anbindung (lib/features/search/spell/hunspell_backend.dart)
# in einem Wegwerf-Container mit Ubuntu-Paketen libhunspell-1.7-0,
# hunspell-de-de, hunspell-en-us. Aufruf auf dem Build-Server (nur Docker):
#   tool/linux/hunspell_check.sh <ordner mit hunspell_backend.dart>
# Ausgabe: je Wort „richtig"/„falsch" und Vorschläge.
set -euo pipefail
src="$1"
image="${AREOLE_IMAGE:-areole-linux-build:3.47.2}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/lib"
cp "$src/hunspell_backend.dart" "$work/lib/"
# Schmale Schnittstelle statt spell_backend.dart (ohne win32/Flutter).
cat > "$work/lib/spell_backend.dart" <<'EOF'
class SpellError {
  const SpellError(this.start, this.length, {this.repeated = false});
  final int start;
  final int length;
  final bool repeated;
  int get end => start + length;
}
abstract class SpellBackend {
  Set<String> get languages;
  List<SpellError> check(String text, String language);
  List<String> suggest(String word, String language);
  void ignore(String word);
  void dispose();
}
EOF
cat > "$work/pubspec.yaml" <<'EOF'
name: hunspell_check
environment:
  sdk: ^3.8.0
dependencies:
  ffi: ^2.1.0
EOF
cat > "$work/lib/main.dart" <<'EOF'
import 'hunspell_backend.dart';

void main() {
  final b = HunspellSpellBackend.tryCreate();
  if (b == null) throw StateError('Hunspell nicht gefunden');
  print('Sprachen: ${b.languages.toList()..sort()}');
  for (final (w, l) in [
    ('Schlafsack', 'de-DE'), ('Schlafsak', 'de-DE'), ('Größe', 'de-DE'),
    ('Grösse', 'de-DE'), ('Sleeping', 'en-US'), ('sleping', 'en-US'),
  ]) {
    final ok = b.isCorrect(w, l);
    print('$l $w: ${ok ? 'richtig' : 'falsch → ${b.suggestWord(w, l).take(3).join(', ')}'}');
  }
  final text = 'Zelt und Schlafsak der der Isomatte, liste.pdf';
  print('Text: ${b.check(text, 'de-DE').map((e) => '${text.substring(e.start, e.end)}${e.repeated ? ' (doppelt)' : ''}').join(' | ')}');
  b.dispose();
}
EOF
docker run --rm -v "$work:/w" -w /w "$image" bash -c '
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq >/dev/null && apt-get install -y -qq libhunspell-1.7-0 hunspell-de-de hunspell-en-us >/dev/null
  dart pub get >/dev/null && dart run lib/main.dart'
