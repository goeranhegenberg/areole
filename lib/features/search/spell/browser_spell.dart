// Rechtschreibprüfung im Web: der Browser prüft das (unsichtbare)
// Eingabefeld, das Flutter beim Bearbeiten eines Textes anlegt. Flutter
// schaltet `spellcheck` für die ganze Seite ab; Areole schaltet es für
// Eingabefelder wieder ein (Sprache Deutsch) und lässt, solange ein Editor den
// Fokus hat, das Kontextmenü des Browsers zu – dort stehen die Vorschläge.
// Auf Desktop/Android wirkungslos (eigene Prüfung, siehe spell_service).

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'browser_spell_stub.dart'
    if (dart.library.js_interop) 'browser_spell_web.dart'
    as impl;

abstract final class BrowserSpelling {
  static bool _installed = false;
  static bool _menuOn = false;

  /// Prüfung im Browser einschalten (einmalig; [enabled] fragt den Schalter
  /// „Rechtschreibung beim Tippen prüfen", [language] die erste Sprache).
  static void ensureInstalled({
    required bool Function() enabled,
    required String Function() language,
  }) {
    if (_installed) return;
    _installed = true;
    impl.installBrowserSpellcheck(enabled: enabled, language: language);
    FocusManager.instance.addListener(() {
      final on = enabled() && editorHasFocus();
      if (on == _menuOn) return;
      _menuOn = on;
      // Fehler (z. B. ohne Browser) ändern nichts an der Bearbeitung.
      (on
              ? BrowserContextMenu.enableContextMenu()
              : BrowserContextMenu.disableContextMenu())
          .catchError((Object _) {});
    });
  }

  /// Hat gerade ein Texteditor den Tastaturfokus?
  static bool editorHasFocus() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }
}
