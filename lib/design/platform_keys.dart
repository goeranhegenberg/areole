// Tastenkürzel je Plattform: auf dem Mac ⌘ statt Strg (Gegenstück zu den
// Strg-Kürzeln, die überall im Code stehen) und Mac-Schreibweise in Texten.
// Die Befehls-Registry (features/shell/commands.dart) nutzt das für alle
// Befehle, [platformBindings] für die Kürzel einzelner Widgets
// (CallbackShortcuts), [keysText] für Kürzel in Tooltips und Hinweisen.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Mac-Bedienung: Kürzel mit ⌘ statt Strg (wie jedes Mac-Programm), Anzeige
/// in Mac-Schreibweise (⇧⌘S). Strg-Kürzel lösen zusätzlich weiter aus. Im
/// Browser nicht – dort gehören ⌘N/⌘T/⌘W dem Browser. Tests laufen mit
/// `defaultTargetPlatform` Android, außer sie stellen macOS ein.
bool get macShortcuts =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

/// Tasten, die mit ⌘ dem System gehören (⌘Tab App-Wechsel, ⌘Leertaste
/// Spotlight) – dort bleibt es auf dem Mac bei Strg (⌃).
final _keepControlOnMac = {
  LogicalKeyboardKey.tab,
  LogicalKeyboardKey.space,
  LogicalKeyboardKey.escape,
};

/// Mac-Gegenstück eines Strg-Kürzels (Strg → ⌘), sonst null.
SingleActivator? macCommandVariant(SingleActivator a) {
  if (!a.control || a.meta || _keepControlOnMac.contains(a.trigger)) {
    return null;
  }
  return SingleActivator(
    a.trigger,
    meta: true,
    shift: a.shift,
    alt: a.alt,
    numLock: a.numLock,
    includeRepeats: a.includeRepeats,
  );
}

/// Kürzel-Text in Fließtext („Rückgängig mit Strg+Z") für die Plattform:
/// auf dem Mac „⌘Z", sonst unverändert.
String keysText(String text) {
  if (!macShortcuts) return text;
  return text.replaceAllMapped(_keysPattern, (m) {
    final parts = m[0]!.split('+');
    final key = parts.removeLast();
    final ctrl = parts.contains('Strg');
    final keepCtrl = key == 'Leertaste' || key == 'Tab' || key == 'Esc';
    return [
      if (ctrl && keepCtrl) '⌃',
      if (parts.contains('Alt')) '⌥',
      if (parts.contains('Umschalt')) '⇧',
      if (ctrl && !keepCtrl) '⌘',
      _macTextKeys[key] ?? key,
    ].join();
  });
}

final _keysPattern = RegExp(
  r'Strg(\+(Umschalt|Alt))*\+(Leertaste|Eingabe|Entf|Einfg|Rück|Tab|Esc|'
  r'Pos1|Ende|F\d{1,2}|[A-Z0-9=+−\-↑↓←→])',
);

const _macTextKeys = {
  'Eingabe': '↩',
  'Entf': '⌦',
  'Rück': '⌫',
  'Esc': '⎋',
  'Tab': '⇥',
  'Pos1': '↖',
  'Ende': '↘',
};

/// Bindungen für `CallbackShortcuts`: auf dem Mac zu jedem Strg-Kürzel das
/// ⌘-Gegenstück (Strg bleibt), sonst unverändert.
Map<ShortcutActivator, VoidCallback> platformBindings(
  Map<ShortcutActivator, VoidCallback> bindings,
) {
  if (!macShortcuts) return bindings;
  return {
    ...bindings,
    for (final e in bindings.entries)
      if (e.key is SingleActivator)
        ?macCommandVariant(e.key as SingleActivator): e.value,
  };
}
