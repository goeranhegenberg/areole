// Rechtschreibprüfung unter Linux mit Hunspell (die Engine von LibreOffice,
// Firefox und GNOME) per FFI: `libhunspell-1.7.so.0` und die Wörterbücher
// des Systems (`/usr/share/hunspell/de_DE.{aff,dic}`, Pakete
// `libhunspell-1.7-0`, `hunspell-de-de`, `hunspell-en-us`). Fehlt etwas,
// gibt es wie bisher keine Prüfung – nichts wird mitgeliefert.
//
// Hunspell prüft nur einzelne Wörter; die Zerlegung in Wörter (Buchstaben,
// Bindestrich und Apostroph im Wort, keine Zahlen/Adressen) und die
// Wortdopplung („der der") macht [WordSpellBackend].

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'spell_backend.dart';

/// Prüft Texte Wort für Wort über [isCorrect]/[suggestWord] (je Sprache).
abstract class WordSpellBackend implements SpellBackend {
  final Set<String> _ignored = {};

  bool isCorrect(String word, String language);
  List<String> suggestWord(String word, String language);

  static final _word = RegExp(
    r"[\p{L}][\p{L}\p{M}'’-]*[\p{L}\p{M}]|[\p{L}]",
    unicode: true,
  );

  /// Wörter in [text] (UTF-16-Bereiche).
  static Iterable<RegExpMatch> words(String text) => _word.allMatches(text);

  @override
  List<SpellError> check(String text, String language) {
    final out = <SpellError>[];
    String? last;
    var lastEnd = -1;
    for (final m in words(text)) {
      final w = m.group(0)!;
      // Wortdopplung: gleiches Wort, nur Leerraum dazwischen.
      if (last != null &&
          last.toLowerCase() == w.toLowerCase() &&
          text.substring(lastEnd, m.start).trim().isEmpty &&
          w.length > 1) {
        out.add(SpellError(m.start, w.length, repeated: true));
      } else if (!_skip(text, m) &&
          !_ignored.contains(w) &&
          !isCorrect(w, language)) {
        out.add(SpellError(m.start, w.length));
      }
      last = w;
      lastEnd = m.end;
    }
    return out;
  }

  /// Teile von Adressen, Dateinamen und Wörter mit Ziffern prüfen auch
  /// andere Programme nicht.
  static bool _skip(String text, RegExpMatch m) {
    String? at(int i) => i >= 0 && i < text.length ? text[i] : null;
    bool glued(String? c) => c != null && _isGlue(c.codeUnitAt(0));
    bool inner(String? c) => c != null && _inner.hasMatch(c);
    final before = at(m.start - 1), after = at(m.end);
    if (glued(before) || glued(after)) return true;
    // Dateiname, Adresse: „liste.pdf", „www.beispiel", „http:"
    if ((before == '.' || before == ':') && inner(at(m.start - 2))) return true;
    if (after == '.' && inner(at(m.end + 1))) return true;
    // Laufwerk/Schema: „C:\…", „mailto:…"
    final next = at(m.end + 1);
    if (after == ':' && next != null && next.trim().isNotEmpty) return true;
    // Einzelne Buchstaben (Abkürzungen, Aufzählungen) nicht anmerken.
    return m.end - m.start == 1;
  }

  static final _inner = RegExp(r'[\p{L}0-9]', unicode: true);

  /// Ziffer, `@`, `/`, `\` oder `_` (hängt an Adressen und Dateinamen).
  static bool _isGlue(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      c == 0x40 ||
      c == 0x2F ||
      c == 0x5C ||
      c == 0x5F;

  @override
  List<String> suggest(String word, String language) =>
      suggestWord(word, language);

  @override
  void ignore(String word) => _ignored.add(word);
}

// ------------------------------------------------------------------ FFI

typedef _CreateC = Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _DestroyC = Void Function(Pointer<Void>);
typedef _DestroyD = void Function(Pointer<Void>);
typedef _SpellC = Int32 Function(Pointer<Void>, Pointer<Uint8>);
typedef _SpellD = int Function(Pointer<Void>, Pointer<Uint8>);
typedef _SuggestC = Int32 Function(
  Pointer<Void>,
  Pointer<Pointer<Pointer<Uint8>>>,
  Pointer<Uint8>,
);
typedef _SuggestD = int Function(
  Pointer<Void>,
  Pointer<Pointer<Pointer<Uint8>>>,
  Pointer<Uint8>,
);
typedef _FreeListC = Void Function(
  Pointer<Void>,
  Pointer<Pointer<Pointer<Uint8>>>,
  Int32,
);
typedef _FreeListD = void Function(
  Pointer<Void>,
  Pointer<Pointer<Pointer<Uint8>>>,
  int,
);
typedef _EncodingC = Pointer<Utf8> Function(Pointer<Void>);

class _Dictionary {
  _Dictionary(this.handle, this.latin1);
  final Pointer<Void> handle;

  /// Wörterbuch in ISO-8859-1 (ältere deutsche Wörterbücher), sonst UTF-8.
  final bool latin1;
}

/// Hunspell über die Systembibliothek.
///
/// Wörterbücher werden erst geladen, wenn ihre Sprache zum ersten Mal prüft
/// (ein deutsches Wörterbuch kostet spürbar Zeit und Speicher): nur aktive
/// Sprachen, en-GB nur, wenn en-US fehlt (so wählt `AreoleSpelling` sie aus).
class HunspellSpellBackend extends WordSpellBackend {
  HunspellSpellBackend._(DynamicLibrary lib, this._bases)
    : _create = lib.lookupFunction<_CreateC, _CreateC>('Hunspell_create'),
      _encoding = lib.lookupFunction<_EncodingC, _EncodingC>(
        'Hunspell_get_dic_encoding',
      ),
      _spell = lib.lookupFunction<_SpellC, _SpellD>('Hunspell_spell'),
      _suggest = lib.lookupFunction<_SuggestC, _SuggestD>('Hunspell_suggest'),
      _freeList = lib.lookupFunction<_FreeListC, _FreeListD>(
        'Hunspell_free_list',
      ),
      _destroy = lib.lookupFunction<_DestroyC, _DestroyD>('Hunspell_destroy');

  /// Gefundene Wörterbücher: Sprache → Pfad ohne Endung.
  final Map<String, String> _bases;

  /// Geladene Wörterbücher (null = Laden fehlgeschlagen, kein neuer Versuch).
  final Map<String, _Dictionary?> _dicts = {};
  final _CreateC _create;
  final _EncodingC _encoding;
  final _SpellD _spell;
  final _SuggestD _suggest;
  final _FreeListD _freeList;
  final _DestroyD _destroy;

  /// Namen der Bibliothek (neueste zuerst).
  static const libraries = [
    'libhunspell-1.7.so.0',
    'libhunspell-1.7.so',
    'libhunspell-1.6.so.0',
    'libhunspell.so',
  ];

  /// Ordner mit Wörterbüchern (Debian/Ubuntu, Fedora, Snap/Flatpak-Laufzeit).
  static List<String> dictionaryDirs() => [
    ?Platform.environment['AREOLE_HUNSPELL_DIR'],
    '/usr/share/hunspell',
    '/usr/share/myspell',
    '/usr/share/myspell/dicts',
    '/app/share/hunspell',
    '${Platform.environment['HOME'] ?? ''}/.local/share/hunspell',
  ];

  /// Sprache → Dateiname ohne Endung (in dieser Reihenfolge gesucht).
  static const _files = {
    'de-DE': ['de_DE', 'de_DE_frami', 'de-DE', 'de_AT', 'de_CH'],
    'en-US': ['en_US', 'en-US'],
    'en-GB': ['en_GB', 'en-GB'],
  };

  static HunspellSpellBackend? tryCreate() {
    DynamicLibrary? lib;
    for (final name in libraries) {
      try {
        lib = DynamicLibrary.open(name);
        break;
      } on Object {
        // nächste Variante
      }
    }
    if (lib == null) return null;
    final bases = <String, String>{
      for (final e in _files.entries) e.key: ?_find(e.value),
    };
    if (bases.isEmpty) return null;
    try {
      return HunspellSpellBackend._(lib, bases);
    } on Object {
      return null;
    }
  }

  /// Wörterbuch der Sprache, beim ersten Abruf geladen.
  _Dictionary? _dict(String language) {
    if (_dicts.containsKey(language)) return _dicts[language];
    final base = _bases[language];
    _Dictionary? d;
    if (base != null) {
      final aff = '$base.aff'.toNativeUtf8(), dic = '$base.dic'.toNativeUtf8();
      try {
        final h = _create(aff, dic);
        if (h != nullptr) {
          final enc = _encoding(h).toDartString().toUpperCase();
          d = _Dictionary(h, !enc.contains('UTF'));
        }
      } on Object {
        d = null;
      } finally {
        malloc
          ..free(aff)
          ..free(dic);
      }
    }
    return _dicts[language] = d;
  }

  static String? _find(List<String> names) {
    for (final dir in dictionaryDirs()) {
      for (final n in names) {
        final base = '$dir/$n';
        if (File('$base.aff').existsSync() && File('$base.dic').existsSync()) {
          return base;
        }
      }
    }
    return null;
  }

  @override
  Set<String> get languages => _bases.keys.toSet();

  static final _notLatin1 = RegExp(r'[^\u0000-ÿ]');

  Pointer<Uint8> _encode(String s, bool latin) {
    final bytes = latin
        ? latin1.encode(s.replaceAll(_notLatin1, '?'))
        : utf8.encode(s);
    final p = malloc<Uint8>(bytes.length + 1);
    p.asTypedList(bytes.length).setAll(0, bytes);
    p[bytes.length] = 0;
    return p;
  }

  String _decode(Pointer<Uint8> p, bool latin) {
    var n = 0;
    while (p[n] != 0) {
      n++;
    }
    final bytes = p.asTypedList(n);
    return latin
        ? latin1.decode(bytes)
        : utf8.decode(bytes, allowMalformed: true);
  }

  @override
  bool isCorrect(String word, String language) {
    final d = _dict(language);
    if (d == null) return true;
    final w = _encode(word.replaceAll('’', "'"), d.latin1);
    try {
      return _spell(d.handle, w) != 0;
    } finally {
      malloc.free(w);
    }
  }

  @override
  List<String> suggestWord(String word, String language) {
    final d = _dict(language);
    if (d == null) return const [];
    final w = _encode(word, d.latin1);
    final list = malloc<Pointer<Pointer<Uint8>>>();
    try {
      final n = _suggest(d.handle, list, w);
      final out = [
        for (var i = 0; i < n && i < 8; i++) _decode(list.value[i], d.latin1),
      ];
      if (n > 0) _freeList(d.handle, list, n);
      return out;
    } finally {
      malloc
        ..free(w)
        ..free(list);
    }
  }

  @override
  void dispose() {
    for (final d in _dicts.values) {
      if (d != null) _destroy(d.handle);
    }
    _dicts.clear();
    _bases.clear();
  }
}
