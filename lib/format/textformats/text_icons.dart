// Symbol-Tabellen der Text-Formate. Reines Dart.
//
// Mermaid: `::icon(fa fa-flag)` – Font-Awesome-Klassen (gespeichert ist nur
// der Name hinter `fa-`). PlantUML: `<&flag>` – OpenIconic. Beide kennen keine
// Farbvarianten; die erste Zeile je Richtung gewinnt (alle Flaggen werden
// `flag`, `flag` wird beim Lesen „Flagge rot"). Was fehlt, bleibt im
// Areole-Kommentar erhalten bzw. steht in der Verlustliste.

import '../codec/icon_mapping.dart';

/// Areole-Symbol ↔ Font-Awesome-Name (ohne `fa-`).
const mermaidIcons = IconMapping('mermaid', [
  ('FlagRed', 'flag'),
  ('FlagGreen', 'flag'),
  ('FlagBlue', 'flag'),
  ('FlagYellow', 'flag'),
  ('FlagOrange', 'flag'),
  ('FlagPurple', 'flag'),
  ('FlagBlack', 'flag'),
  ('Check', 'check'),
  ('QuestionMark', 'question'),
  ('ExclamationMark', 'exclamation'),
  ('Information', 'info'),
  ('ThumbsUp', 'thumbs-up'),
  ('ThumbsDown', 'thumbs-down'),
  ('SmileyHappy', 'smile'),
  ('SmileyNeutral', 'meh'),
  ('SmileySad', 'frown'),
  ('SmileyAngry', 'angry'),
  ('SmileyScreaming', 'surprise'),
  ('ArrowUp', 'arrow-up'),
  ('ArrowDown', 'arrow-down'),
  ('ArrowLeft', 'arrow-left'),
  ('ArrowRight', 'arrow-right'),
  ('TwoEndArrow', 'arrows-alt-h'),
  ('Clock', 'clock'),
  ('Calendar', 'calendar'),
  ('Hourglass', 'hourglass'),
  ('Email', 'envelope'),
  ('Letter', 'envelope-open'),
  ('Mailbox', 'inbox'),
  ('Megaphone', 'bullhorn'),
  ('House', 'home'),
  ('Rolodex', 'address-book'),
  ('Dollar', 'dollar-sign'),
  ('Euro', 'euro-sign'),
  ('TrafficLightsRed', 'traffic-light'),
  ('Resource1', 'user'),
  ('Resource2', 'users'),
  ('Meeting', 'users'),
  ('PadlockLocked', 'lock'),
  ('PadlockUnlocked', 'lock-open'),
  ('Phone', 'phone'),
  ('Cellphone', 'mobile-alt'),
  ('Camera', 'camera'),
  ('Fax', 'fax'),
  ('Stop', 'stop-circle'),
  ('OnHold', 'pause'),
  ('Emergency', 'ambulance'),
  ('NoEntry', 'ban'),
  ('Bomb', 'bomb'),
  ('Key', 'key'),
  ('Glasses', 'glasses'),
  ('JudgeHammer', 'gavel'),
  ('Rocket', 'rocket'),
  ('Scales', 'balance-scale'),
  ('Redo', 'redo'),
  ('Lightbulb', 'lightbulb'),
  ('CoffeeCup', 'coffee'),
  ('TwoFeet', 'shoe-prints'),
  ('Note', 'sticky-note'),
  ('Book', 'book'),
  ('MagnifyingGlass', 'search'),
  ('BrokenConnection', 'unlink'),
  ('Folder', 'folder'),
  ('Marker1', 'circle'),
  ('Unknown', 'question-circle'),
]);

/// Font-Awesome-Name aus einer Mermaid-Symbolangabe (`fa fa-book`,
/// `fas fa-book`, `fa-solid fa-book`) oder null (z. B. `mdi mdi-x`).
String? fontAwesomeName(String icon) {
  for (final part in icon.trim().split(RegExp(r'\s+')).reversed) {
    if (!part.startsWith('fa-')) continue;
    final name = part.substring(3);
    const styles = {'solid', 'regular', 'light', 'thin', 'duotone', 'brands'};
    if (!styles.contains(name) && name.isNotEmpty) return name;
  }
  return null;
}

/// Areole-Symbol ↔ OpenIconic-Name (PlantUML `<&name>`).
const plantumlIcons = IconMapping('plantuml', [
  ('FlagRed', 'flag'),
  ('FlagGreen', 'flag'),
  ('FlagBlue', 'flag'),
  ('FlagYellow', 'flag'),
  ('FlagOrange', 'flag'),
  ('FlagPurple', 'flag'),
  ('FlagBlack', 'flag'),
  ('Check', 'check'),
  ('QuestionMark', 'question-mark'),
  ('ExclamationMark', 'warning'),
  ('Information', 'info'),
  ('ThumbsUp', 'thumb-up'),
  ('ThumbsDown', 'thumb-down'),
  ('ArrowUp', 'arrow-top'),
  ('ArrowDown', 'arrow-bottom'),
  ('ArrowLeft', 'arrow-left'),
  ('ArrowRight', 'arrow-right'),
  ('TwoEndArrow', 'resize-width'),
  ('Clock', 'clock'),
  ('Calendar', 'calendar'),
  ('Hourglass', 'timer'),
  ('Email', 'envelope-closed'),
  ('Letter', 'envelope-open'),
  ('Mailbox', 'inbox'),
  ('Megaphone', 'bullhorn'),
  ('House', 'home'),
  ('Dollar', 'dollar'),
  ('Euro', 'euro'),
  ('Resource1', 'person'),
  ('Resource2', 'people'),
  ('Meeting', 'people'),
  ('PadlockLocked', 'lock-locked'),
  ('PadlockUnlocked', 'lock-unlocked'),
  ('Phone', 'phone'),
  ('Cellphone', 'phone'),
  ('Camera', 'camera-slr'),
  ('Stop', 'media-stop'),
  ('OnHold', 'media-pause'),
  ('Emergency', 'medical-cross'),
  ('NoEntry', 'ban'),
  ('Key', 'key'),
  ('Redo', 'loop-circular'),
  ('Lightbulb', 'lightbulb'),
  ('Note', 'document'),
  ('Book', 'book'),
  ('MagnifyingGlass', 'magnifying-glass'),
  ('BrokenConnection', 'link-broken'),
  ('Folder', 'folder'),
]);
