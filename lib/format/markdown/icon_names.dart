// Deutsche Namen der Stock-Symbole für Text-Exporte (Markdown für KI) –
// reines Dart, damit auch das Konsolen-Hilfsprogramm sie kennt. Gleiche
// Namen wie die Symbol-Bibliothek der Oberfläche (Test prüft die Gleichheit).

import '../mmap/format_ids.dart';

/// Symbol-URN → deutscher Anzeigename.
const Map<String, String> stockIconNames = {
  '${kUrn}FlagGreen': 'Flagge grün',
  '${kUrn}FlagYellow': 'Flagge gelb',
  '${kUrn}FlagOrange': 'Flagge orange',
  '${kUrn}FlagRed': 'Flagge rot',
  '${kUrn}FlagPurple': 'Flagge lila',
  '${kUrn}FlagBlue': 'Flagge blau',
  '${kUrn}FlagBlack': 'Flagge schwarz',
  '${kUrn}SmileyHappy': 'Glücklich',
  '${kUrn}SmileyNeutral': 'Neutral',
  '${kUrn}SmileySad': 'Traurig',
  '${kUrn}SmileyAngry': 'Verärgert',
  '${kUrn}SmileyScreaming': 'Entsetzt',
  '${kUrn}ArrowUp': 'Pfeil auf',
  '${kUrn}ArrowDown': 'Pfeil nach unten',
  '${kUrn}ArrowLeft': 'Pfeil links',
  '${kUrn}ArrowRight': 'Pfeil rechts',
  '${kUrn}TwoEndArrow': 'Doppelpfeil',
  '${kUrn}Check': 'Erledigt',
  '${kUrn}QuestionMark': 'Frage',
  '${kUrn}ExclamationMark': 'Achtung',
  '${kUrn}Information': 'Information',
  '${kUrn}Stop': 'Stopp',
  '${kUrn}NoEntry': 'Kein Zutritt',
  '${kUrn}TrafficLightsRed': 'Ampel rot',
  '${kUrn}OnHold': 'Angehalten',
  '${kUrn}Hourglass': 'Sanduhr',
  '${kUrn}Clock': 'Uhr',
  '${kUrn}Emergency': 'Alarm',
  '${kUrn}Bomb': 'Bombe',
  '${kUrn}BrokenConnection': 'Unterbrochen',
  '${kUrn}ThumbsUp': 'Pro',
  '${kUrn}ThumbsDown': 'Contra',
  '${kUrn}JudgeHammer': 'Entscheidung',
  '${kUrn}Scales': 'Abwägen',
  '${kUrn}Lightbulb': 'Idee',
  '${kUrn}Rocket': 'Start',
  '${kUrn}Redo': 'Wiederholen',
  '${kUrn}Marker1': 'Markierer blau',
  '${kUrn}Marker2': 'Markierer rot',
  '${kUrn}Marker3': 'Markierer gelb',
  '${kUrn}Marker4': 'Markierer grün',
  '${kUrn}Marker5': 'Markierer orange',
  '${kUrn}Marker6': 'Markierer lila',
  '${kUrn}Marker7': 'Markierer schwarz',
  '${kUrn}Phone': 'Telefon',
  '${kUrn}Cellphone': 'Handy',
  '${kUrn}Fax': 'Fax',
  '${kUrn}Letter': 'Brief',
  '${kUrn}Email': 'E-Mail',
  '${kUrn}Mailbox': 'Briefkasten',
  '${kUrn}Megaphone': 'Ankündigung',
  '${kUrn}Meeting': 'Besprechung',
  '${kUrn}Rolodex': 'Kontakt',
  '${kUrn}Resource1': 'Person',
  '${kUrn}Resource2': 'Person 2',
  '${kUrn}Calendar': 'Datum',
  '${kUrn}Note': 'Notiz',
  '${kUrn}Book': 'Buch',
  '${kUrn}Folder': 'Ordner',
  '${kUrn}MagnifyingGlass': 'Lupe',
  '${kUrn}Glasses': 'Brille',
  '${kUrn}Key': 'Schlüssel',
  '${kUrn}PadlockLocked': 'Gesperrt',
  '${kUrn}PadlockUnlocked': 'Entsperrt',
  '${kUrn}Camera': 'Kamera',
  '${kUrn}CoffeeCup': 'Kaffee',
  '${kUrn}House': 'Haus',
  '${kUrn}TwoFeet': 'Fußweg',
  '${kUrn}Dollar': 'Kosten',
  '${kUrn}Euro': 'Euro',
  '${kUrn}Unknown': 'Unbekannt',
};

/// URN zu einem Namen, Emoji oder einer URN-Kurzform (`FlagRed`,
/// „Flagge rot", „🚩", `urn:…`). Groß-/Kleinschreibung egal; null = unbekannt.
String? stockIconFromName(String name, Map<String, String> emoji) {
  final n = name.trim();
  if (n.isEmpty) return null;
  final lower = n.toLowerCase();
  for (final e in stockIconNames.entries) {
    if (e.key.toLowerCase() == lower ||
        e.key.substring(e.key.lastIndexOf(':') + 1).toLowerCase() == lower ||
        e.value.toLowerCase() == lower) {
      return e.key;
    }
  }
  for (final e in emoji.entries) {
    if (e.value == n || e.value.replaceAll('️', '') == n.replaceAll('️', '')) {
      return e.key;
    }
  }
  return null;
}
