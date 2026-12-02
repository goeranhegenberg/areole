// XMind-Marker ↔ Areole: Symbole, Priorität, Fortschritt.
//
// XMind legt alle Symbole als `markers: [{markerId: "flag-red"}, …]` ab.
// Priorität (`priority-1` … `priority-9`) und Fortschritt (`task-start` …
// `task-done`, in Achteln) sind in Areole Aufgabenfelder, der Rest Symbole.
// Was hier fehlt (Sterne, Personen, Länderflaggen, Monate …), bleibt in der
// Quelle des Zweigs erhalten und wird beim Zurückschreiben wieder eingefügt.

import '../codec/icon_mapping.dart';

/// Areole-Symbol ↔ XMind-Marker; je Richtung gewinnt der erste Eintrag.
const xmindIcons = IconMapping('xmind', [
  ('FlagRed', 'flag-red'),
  ('FlagOrange', 'flag-orange'),
  ('FlagYellow', 'flag-yellow'),
  ('FlagGreen', 'flag-green'),
  ('FlagBlue', 'flag-blue'),
  ('FlagPurple', 'flag-purple'),
  ('FlagBlack', 'flag-dark-gray'),
  ('FlagBlack', 'flag-black'),
  ('FlagBlack', 'flag-gray'),
  ('FlagGreen', 'flag-dark-green'),
  ('FlagBlue', 'flag-dark-blue'),
  ('SmileyHappy', 'smiley-smile'),
  ('SmileyHappy', 'smiley-laugh'),
  ('SmileyNeutral', 'smiley-boring'),
  ('SmileySad', 'smiley-cry'),
  ('SmileySad', 'smiley-sad'),
  ('SmileyAngry', 'smiley-angry'),
  ('SmileyScreaming', 'smiley-surprise'),
  ('ArrowUp', 'arrow-up'),
  ('ArrowDown', 'arrow-down'),
  ('ArrowLeft', 'arrow-left'),
  ('ArrowRight', 'arrow-right'),
  ('TwoEndArrow', 'arrow-left-right'),
  ('Redo', 'arrow-refresh'),
  ('QuestionMark', 'symbol-question'),
  ('QuestionMark', 'other-question'),
  ('ExclamationMark', 'symbol-exclam'),
  ('ExclamationMark', 'other-exclam'),
  ('ExclamationMark', 'symbol-exclamation'),
  ('Emergency', 'symbol-attention'),
  ('NoEntry', 'symbol-no-entry'),
  ('Stop', 'symbol-wrong'),
  ('Stop', 'other-no'),
  ('Check', 'symbol-right'),
  ('Check', 'other-yes'),
  ('OnHold', 'symbol-pause'),
  ('OnHold', 'task-pause'),
  ('Information', 'symbol-info'),
  ('Lightbulb', 'symbol-idea'),
  ('Lightbulb', 'other-lightbulb'),
  ('ThumbsUp', 'c_symbol_like'),
  ('ThumbsUp', 'symbol-like'),
  ('ThumbsDown', 'c_symbol_dislike'),
  ('ThumbsDown', 'symbol-dislike'),
  ('Hourglass', 'c_symbol_hourglass'),
  ('Hourglass', 'symbol-hourglass'),
  ('Phone', 'c_symbol_telephone'),
  ('Phone', 'other-phone'),
  ('Phone', 'symbol-telephone'),
  ('Cellphone', 'other-phone2'),
  ('Dollar', 'c_symbol_money'),
  ('Calendar', 'other-calendar'),
  ('Email', 'other-email'),
  ('Fax', 'other-fax'),
  ('Clock', 'other-clock'),
  ('CoffeeCup', 'other-coffee-cup'),
  ('Note', 'other-note'),
  ('PadlockLocked', 'other-lock'),
  ('PadlockLocked', 'c_symbol_lock'),
  ('PadlockUnlocked', 'other-unlock'),
  ('PadlockUnlocked', 'symbol-unlock'),
  ('Bomb', 'other-bomb'),
  ('Rolodex', 'other-businesscard'),
  ('Resource1', 'other-people'),
  ('Resource2', 'other-people2'),
  ('Marker1', 'tag-red'),
  ('Marker2', 'tag-orange'),
  ('Marker3', 'tag-yellow'),
  ('Marker4', 'tag-green'),
  ('Marker5', 'tag-blue'),
  ('Marker6', 'tag-purple'),
  ('Marker7', 'tag-grey'),
]);

/// Fortschritts-Marker in Achteln (Prozent wie Areole sie ganzzahlig führt).
const xmindProgressMarkers = <(String, int)>[
  ('task-start', 0),
  ('task-oct', 13),
  ('task-quarter', 25),
  ('task-3oct', 38),
  ('task-half', 50),
  ('task-5oct', 63),
  ('task-3quar', 75),
  ('task-7oct', 88),
  ('task-done', 100),
];

/// Fortschritt eines Markers, null = kein Fortschritts-Marker.
int? progressOfMarker(String id) {
  for (final (m, p) in xmindProgressMarkers) {
    if (m == id) return p;
  }
  return null;
}

/// Marker zu einem Fortschritt (nächstgelegenes Achtel).
String markerForProgress(int percent) {
  var best = xmindProgressMarkers.first;
  for (final e in xmindProgressMarkers) {
    if ((e.$2 - percent).abs() < (best.$2 - percent).abs()) best = e;
  }
  return best.$1;
}

/// Priorität eines Markers (`priority-3` → 3), sonst null.
int? priorityOfMarker(String id) {
  final m = RegExp(r'^priority-([1-9])$').firstMatch(id);
  return m == null ? null : int.parse(m.group(1)!);
}

/// Kennt Areole diesen Marker (Symbol, Priorität oder Fortschritt)?
bool isMappedMarker(String id) =>
    priorityOfMarker(id) != null ||
    progressOfMarker(id) != null ||
    xmindIcons.toAreole(id) != null;
