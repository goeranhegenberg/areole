// Zweigelemente aus dem Bereich „Eingabe“ im .mmap-Format:
//
// * weitere Links: `ap:HyperlinkGroup/ap:IndexedHyperlink` (Referenz 17
//   schreibt den ersten Link in `ap:Hyperlink`, jeden weiteren mit `Index`
//   ab 0 und `HyperlinkId` in die Gruppe – per COM erzeugte Vergleichsdatei),
// * Beschriftung (Label): `ap:Bookmark Name="…"`,
// * Kommentare liest/schreibt `mmap_annotations.dart` (Feature „Überprüfen“),
// * Zweig-Erinnerung: die Referenz speichert sie nicht in der Datei (sie liegt
//   im Erinnerungsdienst des Rechners); Areole schreibt sie als `cor:Custom`
//   mit eigener Uri, die die Referenz unverändert mitführt.
//
// Lesen über [readInputFields], Schreiben über [patchInputFields] (nur wenn
// sich der Modellwert vom aus der Quelle gelesenen unterscheidet).

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_ids.dart';
import 'mmap_xml.dart';

/// Uri des Areole-Eintrags für Zweig-Erinnerungen.
const areoleReminderUri = 'http://schemas.intsode.com/Areole/Reminder/2026';

/// Liest weitere Links, Beschriftung und Erinnerung in [t].
void readInputFields(XmlElement e, Topic t) {
  t.moreLinks = [
    for (final h in apChildren(
      apChild(e, 'HyperlinkGroup'),
      'IndexedHyperlink',
    ))
      if (h.getAttribute('Url') case final url?)
        Hyperlink(
          url: url,
          absolute: parseMmBool(h.getAttribute('Absolute')) ?? false,
          id: h.getAttribute('HyperlinkId'),
        ),
  ];
  final name = apChild(e, 'Bookmark')?.getAttribute('Name');
  t.label = name == null || name.isEmpty ? null : name;
  t.reminder = _readReminder(e);
}

/// Schreibt die Felder, die sich gegenüber [o] (aus der Quelle gelesen)
/// geändert haben.
void patchInputFields(XmlElement e, Topic t, Topic o) {
  if (!linksEqual(t.moreLinks, o.moreLinks)) _patchMoreLinks(e, t.moreLinks);
  if (t.label != o.label) _patchLabel(e, t.label);
  final r = t.reminder;
  if (r == null ? o.reminder != null : !r.sameAs(o.reminder)) {
    _patchReminder(e, r);
  }
}

/// Gleiche Link-Liste (Ziel, absolut/relativ)?
bool linksEqual(List<Hyperlink> a, List<Hyperlink> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].url != b[i].url || a[i].absolute != b[i].absolute) return false;
  }
  return true;
}

/// Name einer Beschriftung wie die Referenz: Leerzeichen, Ziffern und
/// Sonderzeichen werden zu Unterstrichen (der Name ist ein `xsd:NCName`).
String normalizeLabelName(String name) {
  final b = StringBuffer();
  for (final r in name.trim().runes) {
    final ch = String.fromCharCode(r);
    final letter = ch.toLowerCase() != ch.toUpperCase();
    b.write(letter || ch == '_' ? ch : '_');
  }
  return b.toString();
}

// ---------------------------------------------------------------- Links

void _patchMoreLinks(XmlElement e, List<Hyperlink> links) {
  final group = apChild(e, 'HyperlinkGroup');
  final old = <String?, XmlElement>{
    for (final h in apChildren(group, 'IndexedHyperlink'))
      h.getAttribute('HyperlinkId'): h,
  };
  if (links.isEmpty) {
    removeApChildren(e, 'HyperlinkGroup');
    return;
  }
  final g =
      group ??
      ensureApChild(
        e,
        'HyperlinkGroup',
        topicChildOrder,
        create: () => newAp('HyperlinkGroup'),
      );
  g.children.removeWhere((c) => isAp(c, 'IndexedHyperlink'));
  for (var i = 0; i < links.length; i++) {
    final l = links[i];
    l.id ??= newMmapId();
    final src = old[l.id];
    final h =
        src?.copy() ??
        newAp('IndexedHyperlink', {
          'Index': '$i',
          'Dirty': dirtyTrue,
          'HyperlinkId': l.id!,
          'Name': '',
          'Url': l.url,
          'Hidden': 'false',
          'Target': '',
          'Absolute': formatMmBool(l.absolute),
        });
    h
      ..setAttribute('Index', '$i')
      ..setAttribute('Url', l.url)
      ..setAttribute('Absolute', formatMmBool(l.absolute));
    g.children.add(h);
  }
}

// ---------------------------------------------------------------- Beschriftung

void _patchLabel(XmlElement e, String? label) {
  if (label == null || label.isEmpty) {
    removeApChildren(e, 'Bookmark');
    return;
  }
  ensureApChild(
    e,
    'Bookmark',
    topicChildOrder,
  ).setAttribute('Name', normalizeLabelName(label));
}

// ---------------------------------------------------------------- Erinnerung

TopicReminder? _readReminder(XmlElement e) {
  final c = corCustom(e, areoleReminderUri);
  if (c == null) return null;
  final due = parseMmDate(customAttr(c, 'DueDate'));
  if (due == null) return null;
  return TopicReminder(
    due: due,
    subject: customAttr(c, 'Subject') ?? '',
    leadMinutes: int.tryParse(customAttr(c, 'Reminder') ?? '') ?? 0,
    recurrence: ReminderRecurrence.values.firstWhere(
      (r) => r.name == customAttr(c, 'Recurrence'),
      orElse: () => ReminderRecurrence.none,
    ),
    snoozeUntil: parseMmDate(customAttr(c, 'SnoozeTime')),
    dismissed: customAttr(c, 'Dismissed') == 'true',
    source: c,
  );
}

void _patchReminder(XmlElement e, TopicReminder? r) {
  final old = corCustom(e, areoleReminderUri);
  if (old != null) e.children.remove(old);
  if (r == null) return;
  final attrs = <String, String>{
    'Subject': r.subject,
    'DueDate': formatMmDate(r.due),
    'Reminder': '${r.leadMinutes}',
    'Recurrence': r.recurrence.name,
    if (r.snoozeUntil != null) 'SnoozeTime': formatMmDate(r.snoozeUntil!),
    if (r.dismissed) 'Dismissed': 'true',
  };
  insertOrdered(
    e,
    newCorCustom(areoleReminderUri, attrs, index: nextCustomIndex(e)),
    topicChildOrder,
  );
}
