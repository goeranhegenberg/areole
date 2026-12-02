// Rechtschreibprüfung über die Windows-Spell-Checking-API (ISpellChecker,
// seit Windows 8) per FFI/COM. Nutzt die Wörterbücher des Systems
// (Deutsch/Englisch sind bei deutschem Windows vorhanden) – keine Assets,
// keine Lizenzkosten. Auf anderen Plattformen liefert die Fabrik null.

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'hunspell_backend.dart';
import 'spell_backend.dart';

SpellBackend? createPlatformSpellBackend() {
  // Linux: Hunspell der Distribution (falls installiert).
  if (Platform.isLinux) return HunspellSpellBackend.tryCreate();
  if (!Platform.isWindows) return null;
  return WindowsSpellBackend.tryCreate();
}

class WindowsSpellBackend implements SpellBackend {
  WindowsSpellBackend._(this._factory, this._checkers);

  /// Gewünschte Sprachen; vorhanden ist, was Windows unterstützt.
  static const wanted = ['de-DE', 'en-US', 'en-GB'];

  static WindowsSpellBackend? tryCreate() {
    try {
      // Mehrfaches Initialisieren ist erlaubt (S_FALSE / anderes Modell).
      CoInitializeEx(COINIT_APARTMENTTHREADED);
      final factory = createInstance<ISpellCheckerFactory>(SpellCheckerFactory);
      final checkers = <String, ISpellChecker>{};
      for (final lang in wanted) {
        final tag = lang.toPcwstr();
        try {
          if (factory.isSupported(tag)) {
            final c = factory.createSpellChecker(tag);
            if (c != null) checkers[lang] = c;
          }
        } finally {
          free(tag);
        }
      }
      if (checkers.isEmpty) {
        factory.release();
        return null;
      }
      return WindowsSpellBackend._(factory, checkers);
    } catch (_) {
      return null;
    }
  }

  final ISpellCheckerFactory _factory;
  final Map<String, ISpellChecker> _checkers;

  @override
  Set<String> get languages => _checkers.keys.toSet();

  @override
  List<SpellError> check(String text, String language) {
    final c = _checkers[language];
    if (c == null || text.trim().isEmpty) return const [];
    final out = <SpellError>[];
    final tag = text.toPcwstr();
    final slot = calloc<VTablePointer>();
    try {
      final errors = c.check(tag);
      if (errors == null) return const [];
      try {
        while (errors.next(slot) == S_OK) {
          final e = ISpellingError(slot.value);
          try {
            out.add(
              SpellError(
                e.startIndex,
                e.length,
                repeated: e.correctiveAction == CORRECTIVE_ACTION_DELETE,
              ),
            );
          } finally {
            e.release();
          }
        }
      } finally {
        errors.release();
      }
    } catch (_) {
      return const [];
    } finally {
      free(tag);
      calloc.free(slot);
    }
    return out;
  }

  @override
  List<String> suggest(String word, String language) {
    final c = _checkers[language];
    if (c == null || word.trim().isEmpty) return const [];
    final out = <String>[];
    final tag = word.toPcwstr();
    final slot = calloc<Pointer<Utf16>>();
    try {
      final list = c.suggest(tag);
      if (list == null) return const [];
      try {
        while (list.next(1, slot, null) == S_OK) {
          final p = slot.value;
          out.add(p.toDartString());
          CoTaskMemFree(p);
          if (out.length >= 8) break;
        }
      } finally {
        list.release();
      }
    } catch (_) {
      return out;
    } finally {
      free(tag);
      calloc.free(slot);
    }
    return out;
  }

  @override
  void ignore(String word) {
    for (final c in _checkers.values) {
      final tag = word.toPcwstr();
      try {
        c.ignore(tag);
      } catch (_) {
        // Ignorieren ist eine Komfortfunktion – Fehler nicht weiterreichen.
      } finally {
        free(tag);
      }
    }
  }

  @override
  void dispose() {
    for (final c in _checkers.values) {
      c.release();
    }
    _checkers.clear();
    _factory.release();
  }
}
