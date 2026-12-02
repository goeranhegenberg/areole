// Symbole: Areole ↔ SimpleMind.
//
// SimpleMind speichert ein Symbol je Thema im Attribut `icon`, z. B.
// `ic8_96_yellow_flag` (Mac/iOS-Vorlagen) oder `ic8_48_bell` (Windows); die
// Zahl ist nur die Auflösung, Windows 2.10.1 zeigt beide an. Die Namen
// stammen aus der Symbolauswahl von SimpleMind (186 Stück, Liste in
// docs/formats/simplemind.md). Eigene Symbole (SHA-1-Namen) und Symbole
// ohne Gegenstück bleiben in der Quelle.

import '../codec/icon_mapping.dart';

/// Areole-Name ↔ SimpleMind-Name (ohne `ic8_<n>_`).
const simplemindIcons = IconMapping('simplemind', [
  ('FlagRed', 'red_flag'),
  ('FlagGreen', 'green_flag'),
  ('FlagYellow', 'yellow_flag'),
  ('ArrowUp', 'arrow_up'),
  ('ArrowDown', 'arrow_down'),
  ('ArrowLeft', 'arrow_left'),
  ('ArrowRight', 'arrow_right'),
  ('Check', 'ok'),
  ('QuestionMark', 'question'),
  ('ExclamationMark', 'bang'),
  ('Information', 'information'),
  ('ThumbsUp', 'thumbs_up'),
  ('ThumbsDown', 'thumbs_down'),
  ('SmileyHappy', 'emoticon_happy'),
  ('SmileySad', 'emoticon_sad'),
  ('SmileyNeutral', 'neutral'),
  ('Calendar', 'calendar'),
  ('Clock', 'time'),
  ('Hourglass', 'hourglass'),
  ('Camera', 'camera'),
  ('Phone', 'phone'),
  ('Email', 'email'),
  ('CoffeeCup', 'coffee'),
  ('Dollar', 'banknotes'),
  ('Folder', 'folder'),
  ('House', 'home'),
  ('JudgeHammer', 'hammer'),
  ('Key', 'key'),
  ('Lightbulb', 'light_on'),
  ('MagnifyingGlass', 'find'),
  ('Note', 'note'),
  ('PadlockLocked', 'lock'),
  ('PadlockUnlocked', 'unlock'),
  ('Scales', 'balance'),
  ('Book', 'book_open'),
  ('Emergency', 'warning'),
]);

final _prefix = RegExp(r'^ic8_\d+_');

/// Name ohne Auflösungs-Präfix (`ic8_96_bell` → `bell`), null = kein
/// Standardsymbol (z. B. eigenes Symbol).
String? smmxIconName(String icon) =>
    _prefix.hasMatch(icon) ? icon.replaceFirst(_prefix, '') : null;

/// Wert für das Attribut `icon` (Präfix der plattformübergreifenden
/// Vorlagen).
String smmxIconAttribute(String name) => 'ic8_96_$name';
