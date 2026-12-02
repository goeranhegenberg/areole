// Auswählen wie Referenz 17 (Erweitert → Zweige bearbeiten → Auswählen):
// Zweige derselben Ebene (Unterzweige: features/input, Umschalt+F3),
// Auswahl umkehren, Spezialauswahl (nach Typ) und Power-Auswahl (nach Eigenschaften, auch per gespeicherter
// Abfrage). Ausgewählt wird nur, was zu sehen ist (nicht durch Filter
// ausgeblendet); die Power-Auswahl klappt auf Wunsch den Weg zu den Treffern
// auf (ein Undo-Schritt, die Auswahl selbst ist kein Undo-Schritt).

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../filter/topic_filter.dart';

/// Art eines Themas für die Spezialauswahl.
enum TopicKindFilter { standard, callout, floating }

class _Entry {
  _Entry(
    this.topic,
    this.depth,
    this.kind, {
    required this.hidden,
    required this.folded,
  });
  final Topic topic;

  /// Ebene: Hauptthema 0, Hauptzweige 1 … (freie Anmerkungen 0, Anmerkungen
  /// wie ihr Besitzer + 1).
  final int depth;
  final TopicKindFilter kind;

  /// Durch Filter ausgeblendet (selbst oder ein Vorfahr).
  final bool hidden;

  /// Unter einem eingeklappten Zweig (Anmerkungen eines eingeklappten
  /// Zweigs bleiben zu sehen).
  final bool folded;

  /// Zu sehen: weder ausgeblendet noch eingeklappt.
  bool get visible => !hidden && !folded;
}

/// Alle Themen in Dokumentreihenfolge mit Ebene, Art und Sichtbarkeit
/// (ein Durchlauf).
List<_Entry> _entries(MindMap map) {
  final out = <_Entry>[];
  void walk(
    Topic t,
    int depth,
    TopicKindFilter kind,
    bool hiddenAbove,
    bool folded,
  ) {
    final hidden = hiddenAbove || (t.hidden && !identical(t, map.root));
    out.add(_Entry(t, depth, kind, hidden: hidden, folded: folded));
    for (final c in t.callouts) {
      walk(c, depth + 1, TopicKindFilter.callout, hidden, folded);
    }
    for (final c in t.children) {
      walk(c, depth + 1, kind, hidden, folded || t.collapsed);
    }
  }

  walk(map.root, 0, TopicKindFilter.standard, false, false);
  for (final f in map.floatingTopics) {
    walk(f, 0, TopicKindFilter.floating, false, false);
  }
  return out;
}

/// Nicht ausgeblendete (gefilterte) Themen in Dokumentreihenfolge – auch
/// unter eingeklappten Zweigen.
List<Topic> unfilteredTopics(MindMap map) => [
  for (final e in _entries(map))
    if (!e.hidden) e.topic,
];

/// [unfilteredTopics] der Map von [doc].
List<Topic> visibleTopics(MapDocument doc) => unfilteredTopics(doc.map);

/// „Nebenzweige auswählen" im Sinne der Referenz-Hilfe: alle Zweige auf
/// derselben Ebene (bzw. denselben Ebenen) wie die gewählten.
void selectSameLevel(MapDocument doc) {
  final sel = doc.selection.toSet();
  if (sel.isEmpty) return;
  final entries = _entries(doc.map);
  final levels = <(int, TopicKindFilter)>{
    for (final e in entries)
      if (sel.contains(e.topic.id)) (e.depth, e.kind),
  };
  doc.setSelection([
    for (final e in entries)
      if (e.visible && levels.contains((e.depth, e.kind))) e.topic.id,
  ]);
}

/// „Auswahl umkehren": alle sichtbaren, bisher nicht gewählten Themen.
void invertSelection(MapDocument doc) {
  final sel = doc.selection.toSet();
  doc.setSelection([
    for (final e in _entries(doc.map))
      if (e.visible && !sel.contains(e.topic.id)) e.topic.id,
  ]);
}

/// „Spezialauswahl": Themen nach Art. [branchOnly] = nur im gewählten
/// Zweig (samt Unterzweigen), sonst die ganze Map. Liefert die Anzahl.
int specialSelect(
  MapDocument doc, {
  required Set<TopicKindFilter> kinds,
  bool branchOnly = false,
}) {
  final entries = _entries(doc.map);
  Set<String>? scope;
  if (branchOnly && doc.selectedTopics.isNotEmpty) {
    scope = {};
    void add(Topic t) {
      scope!.add(t.id);
      t.callouts.forEach(add);
      t.children.forEach(add);
    }

    doc.selectedTopics.forEach(add);
  }
  final ids = [
    for (final e in entries)
      if (e.visible &&
          kinds.contains(e.kind) &&
          (scope == null || scope.contains(e.topic.id)))
        e.topic.id,
  ];
  doc.setSelection(ids);
  return ids.length;
}

/// „Power-Auswahl": Themen, die [filter] erfüllen ([matching]) bzw. nicht
/// erfüllen. Mit `expandMatches` werden eingeklappte Zweige auf dem Weg
/// aufgeklappt (ein Undo-Schritt). Liefert die Anzahl.
int powerSelect(
  MapDocument doc,
  TopicFilter filter, {
  bool matching = true,
  DateTime? now,
}) {
  final entries = [
    for (final e in _entries(doc.map))
      if (!e.hidden) e,
  ];
  final hits = <Topic>[
    for (final e in entries)
      if (filter.matches(e.topic, now: now) == matching) e.topic,
  ];
  if (filter.expandMatches && hits.isNotEmpty) {
    final closed = <Topic>{};
    // Gemeinsame Wege nur einmal hochlaufen: ab einem besuchten Thema ist der
    // Rest des Wegs schon erfasst.
    final seen = <Topic>{};
    for (final t in hits) {
      Topic? p = doc.parentOf(t) ?? doc.calloutOwnerOf(t);
      while (p != null && seen.add(p)) {
        if (p.collapsed) closed.add(p);
        p = doc.parentOf(p) ?? doc.calloutOwnerOf(p);
      }
    }
    if (closed.isNotEmpty) {
      doc.mutate('Zu den Treffern aufklappen', () {
        for (final c in closed) {
          c.collapsed = false;
        }
      });
    }
  } else if (hits.isNotEmpty) {
    // Ohne Aufklappen nur, was zu sehen ist.
    final folded = {
      for (final e in entries)
        if (e.folded) e.topic.id,
    };
    hits.removeWhere((t) => folded.contains(t.id));
  }
  doc.setSelection(hits.map((t) => t.id));
  return hits.length;
}
