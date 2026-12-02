// Symbole: Areole ↔ FreeMind/Freeplane (`<icon BUILTIN="…"/>`).
//
// Zuerst die klassischen Symbole, die schon FreeMind kennt (sie sehen in
// beiden Programmen gleich aus), danach für **jedes** Areole-Symbol das
// passende Emoji-Symbol von Freeplane (`emoji-1F600`, Twemoji, ab 1.8). So
// lässt sich jedes Areole-Symbol schreiben; beim Lesen werden auch die
// Emoji-Symbole erkannt. Fortschritt (`0%` … `100%`, erweitert als Bild),
// Priorität (`full-1` … `full-9`) und der Haken bei 100 % (`button_ok`)
// liest der Reader als Aufgabe, nicht als Symbol.

import '../codec/icon_mapping.dart';
import '../mmap/format_ids.dart';
import '../stock_icons.dart';

/// Klassische Symbole (FreeMind 1.0 und Freeplane).
const _classic = <(String, String)>[
  ('FlagRed', 'flag'),
  ('FlagBlue', 'flag-blue'),
  ('FlagGreen', 'flag-green'),
  ('FlagBlack', 'flag-black'),
  ('FlagOrange', 'flag-orange'),
  ('FlagYellow', 'flag-yellow'),
  ('FlagPurple', 'flag-pink'),
  ('QuestionMark', 'help'),
  ('ExclamationMark', 'yes'),
  ('Lightbulb', 'idea'),
  ('Check', 'button_ok'),
  ('Information', 'info'),
  ('Stop', 'stop-sign'),
  ('NoEntry', 'closed'),
  ('TrafficLightsRed', 'stop'),
  ('Calendar', 'calendar'),
  ('Clock', 'clock'),
  ('Hourglass', 'hourglass'),
  ('Email', 'Mail'),
  ('Letter', 'kmail'),
  ('Folder', 'folder'),
  ('House', 'gohome'),
  ('Key', 'password'),
  ('MagnifyingGlass', 'xmag'),
  ('Note', 'edit'),
  ('ArrowUp', 'up'),
  ('ArrowDown', 'down'),
  ('ArrowLeft', 'back'),
  ('ArrowRight', 'forward'),
  ('SmileyHappy', 'ksmiletris'),
  ('SmileyNeutral', 'smiley-neutral'),
  ('SmileySad', 'smily_bad'),
  ('SmileyAngry', 'smiley-angry'),
  ('SmileyScreaming', 'smiley-oh'),
  ('Bomb', 'clanbomber'),
  ('Meeting', 'group'),
  ('BrokenConnection', 'broken-line'),
  ('Rolodex', 'kaddressbook'),
  ('Rocket', 'launch'),
  // Nur beim Lesen (die erste Zeile je Areole-Symbol gewinnt beim Schreiben):
  ('Check', 'checked'),
];

/// Freeplane-Name des Emoji-Symbols zu einem Emoji (`😀` → `emoji-1F600`;
/// Variantenwähler U+FE0F fällt weg wie in den Twemoji-Dateinamen).
String emojiIconName(String emoji) => 'emoji-${[
      for (final r in emoji.runes)
        if (r != 0xfe0f) r.toRadixString(16).toUpperCase(),
    ].join('-')}';

/// Tabelle für Freeplane (klassisch zuerst, dann Emoji für alle Symbole).
final freeplaneIcons = IconMapping('freeplane', [
  ..._classic,
  for (final e in mmapStockIconEmoji.entries)
    (e.key.substring(kUrn.length), emojiIconName(e.value)),
]);

/// Fortschritts-Symbole in Freeplane-Reihenfolge (0, 25, 50, 75, 100 %).
const progressIcons = ['0%', '25%', '50%', '75%', '100%'];

/// Haken, den Freeplane bei 100 % zusätzlich setzt.
const doneIcon = 'button_ok';

/// `full-1` … `full-9` → 1 … 9, sonst null.
int? priorityOfIcon(String name) {
  final m = RegExp(r'^full-([1-9])$').firstMatch(name);
  return m == null ? null : int.parse(m.group(1)!);
}

/// Erweiterter Fortschritt (Bild aus Freeplane):
/// `freeplaneresource:/images/svg/Progress_tenth_03.svg` → 30.
int? extendedProgressOf(String? uri) {
  if (uri == null) return null;
  final m = RegExp(r'[Pp]rogress_(tenth|quarter)_([0-9]{2})\.[A-Za-z0-9]+$')
      .firstMatch(uri);
  if (m == null) return null;
  final n = int.parse(m.group(2)!);
  return m.group(1) == 'tenth' ? (n * 10).clamp(0, 100) : (n * 25).clamp(0, 100);
}

/// URI des erweiterten Fortschritts in Zehnteln (Freeplane „Erweiterter
/// Fortschritt 10 %").
String extendedProgressUri(int tenth) =>
    'freeplaneresource:/images/svg/Progress_tenth_${tenth.toString().padLeft(2, '0')}.svg';

/// Fortschritts-Symbol zu einem Zehntel wie Freeplane (0–1 → 0 %,
/// 2–3 → 25 %, 4–6 → 50 %, 7–9 → 75 %, 10 → 100 %).
String progressIconForTenth(int tenth) => switch (tenth) {
      <= 1 => '0%',
      <= 3 => '25%',
      <= 6 => '50%',
      <= 9 => '75%',
      _ => '100%',
    };
