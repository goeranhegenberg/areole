// Rechtschreibprüfung für die Inline-Editoren (Map und Gliederung) und die
// Prüfung der ganzen Map (F7).
//
// Ein Wort gilt als falsch, wenn es in KEINER aktiven Sprache bekannt ist –
// Packlisten mischen Deutsch und Englisch („Powerbank", „Sleeping Bag").
// Falsche Wörter bekommen eine orange Wellenlinie; Rechtsklick zeigt
// Vorschläge, „Ignorieren" und „Zum Wörterbuch hinzufügen" (eigenes
// Areole-Wörterbuch, das Windows-Benutzerwörterbuch bleibt unberührt).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../design/tokens.dart';
import '../../../layout/host_os.dart';
import 'browser_spell.dart';
import 'spell_backend.dart';

/// Sprachen der Prüfung (Auswahl im Menü „Sprache").
enum SpellLanguage {
  german('de-DE', 'Deutsch'),
  english('en-US', 'Englisch');

  const SpellLanguage(this.tag, this.label);
  final String tag;
  final String label;
}

abstract final class AreoleSpelling {
  static SpellBackend? _backend;
  static bool _tried = false;

  /// Für Tests: eigene Engine setzen (null = Plattform-Engine).
  static set backendOverride(SpellBackend? b) {
    _backend = b;
    _tried = b != null;
  }

  static SpellBackend? get backend {
    if (!_tried) {
      _tried = true;
      _backend = SpellBackend.create();
      unawaited(_loadDictionary());
    }
    return _backend;
  }

  /// Prüfung eingeschaltet (Menü „Rechtschreibung beim Tippen prüfen").
  static final ValueNotifier<bool> enabled = ValueNotifier(true);

  /// Aktive Sprachen.
  static final ValueNotifier<Set<SpellLanguage>> languages = ValueNotifier({
    SpellLanguage.german,
    SpellLanguage.english,
  });

  static final Set<String> _ignored = {};
  static final Set<String> _dictionary = {};
  static const _prefsKey = 'areole.spelling.dictionary';

  static bool get available => backend != null || _systemService;

  /// Rechtschreibdienst des Systems (Android/iOS). Nach dem echten System,
  /// nicht nach `defaultTargetPlatform`: Tests unter Linux stellen Android
  /// ein, haben dort aber keinen Dienst (Flutter bricht dann ab).
  static bool get _systemService => kIsWeb
      ? defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS
      : hostIsMobile;

  static List<String> get _tags {
    final b = backend;
    if (b == null) return const [];
    final tags = [
      for (final l in languages.value)
        if (b.languages.contains(l.tag)) l.tag,
    ];
    // Englisch notfalls über en-GB.
    if (languages.value.contains(SpellLanguage.english) &&
        !b.languages.contains('en-US') &&
        b.languages.contains('en-GB')) {
      tags.add('en-GB');
    }
    return tags;
  }

  /// Falsch geschriebene Stellen in [text].
  static List<SpellError> misspelled(String text) {
    final b = backend;
    final tags = _tags;
    if (b == null || tags.isEmpty || text.trim().isEmpty) return const [];
    final first = b.check(text, tags.first);
    if (first.isEmpty) return const [];
    final out = <SpellError>[];
    for (final e in first) {
      if (e.end > text.length) continue;
      final word = text.substring(e.start, e.end);
      if (_ignored.contains(word) || _dictionary.contains(word)) continue;
      if (!e.repeated && tags.skip(1).any((t) => b.check(word, t).isEmpty)) {
        continue;
      }
      out.add(e);
    }
    return out;
  }

  /// Vorschläge für [word] aus allen aktiven Sprachen (erste zuerst).
  static List<String> suggestions(String word) {
    final b = backend;
    if (b == null) return const [];
    final out = <String>[];
    for (final t in _tags) {
      for (final s in b.suggest(word, t)) {
        if (!out.contains(s)) out.add(s);
      }
    }
    return out.take(8).toList();
  }

  /// Wort in dieser Sitzung nicht mehr anmerken.
  static void ignore(String word) {
    _ignored.add(word);
    backend?.ignore(word);
    _changed.value++;
  }

  /// Wort dauerhaft ins Areole-Wörterbuch aufnehmen.
  static Future<void> addToDictionary(String word) async {
    _dictionary.add(word);
    backend?.ignore(word);
    _changed.value++;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, _dictionary.toList()..sort());
    } catch (_) {
      // Ohne Plattform-Speicher gilt das Wort nur für diese Sitzung.
    }
  }

  static Future<void> _loadDictionary() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _dictionary.addAll(prefs.getStringList(_prefsKey) ?? const []);
    } catch (_) {}
  }

  /// Zählt bei Ignorieren/Hinzufügen hoch (Editoren prüfen neu).
  static final ValueNotifier<int> _changed = ValueNotifier(0);
  static ValueListenable<int> get changed => _changed;

  /// Wellenlinie wie in Office, aber im INTSODE-Orange (Warnfarbe).
  static const misspelledStyle = TextStyle(
    decoration: TextDecoration.underline,
    decorationStyle: TextDecorationStyle.wavy,
    decorationColor: AreoleColors.warning,
    decorationThickness: 1.4,
  );

  /// Konfiguration für ein `TextField`, null = keine Prüfung.
  static SpellCheckConfiguration? configuration(BuildContext context) {
    if (!enabled.value) return null;
    if (backend != null) {
      return SpellCheckConfiguration(
        spellCheckService: AreoleSpellCheckService(),
        misspelledTextStyle: misspelledStyle,
        spellCheckSuggestionsToolbarBuilder: (context, state) =>
            buildContextMenu(context, state),
      );
    }
    if (_systemService) {
      // Systemdienst der Plattform.
      return const SpellCheckConfiguration(
        misspelledTextStyle: misspelledStyle,
      );
    }
    if (kIsWeb) {
      // Web: der Browser prüft (Kontextmenü mit Vorschlägen im Editor).
      BrowserSpelling.ensureInstalled(
        enabled: () => enabled.value,
        language: () =>
            languages.value.contains(SpellLanguage.german) ? 'de' : 'en',
      );
    }
    return null;
  }

  /// Kontextmenü eines Editors: Vorschläge zum Wort unter dem Cursor,
  /// „Ignorieren", „Zum Wörterbuch hinzufügen", dann die üblichen Befehle.
  static Widget buildContextMenu(
    BuildContext context,
    EditableTextState state,
  ) {
    final value = state.textEditingValue;
    final caret = value.selection.baseOffset;
    final span = caret < 0
        ? null
        : state.findSuggestionSpanAtCursorIndex(caret);
    final items = <ContextMenuButtonItem>[];
    if (span != null && span.range.end <= value.text.length) {
      final word = span.range.textInside(value.text);
      for (final s in span.suggestions.take(5)) {
        items.add(
          ContextMenuButtonItem(
            label: s,
            onPressed: () {
              final text = value.text.replaceRange(
                span.range.start,
                span.range.end,
                s,
              );
              state.userUpdateTextEditingValue(
                TextEditingValue(
                  text: text,
                  selection: TextSelection.collapsed(
                    offset: span.range.start + s.length,
                  ),
                ),
                SelectionChangedCause.toolbar,
              );
              state.hideToolbar();
            },
          ),
        );
      }
      if (span.suggestions.isEmpty) {
        items.add(
          const ContextMenuButtonItem(
            label: 'Keine Vorschläge',
            onPressed: null,
          ),
        );
      }
      items
        ..add(
          ContextMenuButtonItem(
            label: 'Ignorieren',
            onPressed: () {
              ignore(word);
              state.hideToolbar();
              _recheck(state);
            },
          ),
        )
        ..add(
          ContextMenuButtonItem(
            label: 'Zum Wörterbuch hinzufügen',
            onPressed: () {
              unawaited(addToDictionary(word));
              state.hideToolbar();
              _recheck(state);
            },
          ),
        );
    }
    items.addAll(state.contextMenuButtonItems);
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: items,
    );
  }

  /// Erneut prüfen lassen (EditableText prüft bei jeder Wertänderung).
  static void _recheck(EditableTextState state) {
    final v = state.textEditingValue;
    state.userUpdateTextEditingValue(
      v.copyWith(text: '${v.text} '),
      SelectionChangedCause.toolbar,
    );
    state.userUpdateTextEditingValue(v, SelectionChangedCause.toolbar);
  }
}

/// `SpellCheckService` auf Basis von [AreoleSpelling].
class AreoleSpellCheckService implements SpellCheckService {
  @override
  Future<List<SuggestionSpan>?> fetchSpellCheckSuggestions(
    Locale locale,
    String text,
  ) async {
    final errors = AreoleSpelling.misspelled(text);
    return [
      for (final e in errors)
        SuggestionSpan(
          TextRange(start: e.start, end: e.end),
          e.repeated
              ? const []
              : AreoleSpelling.suggestions(text.substring(e.start, e.end)),
        ),
    ];
  }
}
