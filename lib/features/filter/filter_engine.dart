// Filter auf ein Dokument anwenden: setzt den .mmap-Filterzustand
// (`Topic.hidden` / `Topic.faded`, gespeichert als `ap:Visibility`) als
// einen Undo-Schritt. Das Hauptthema bleibt immer sichtbar, ebenso Zweige
// mit „Filter ignorieren" (`Topic.ignoreFilters`) samt Weg dorthin.

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import 'topic_filter.dart';

/// Alle Themen im Baum mit ihrem Eltern-Thema (inkl. Callouts und freier
/// Anmerkungen), in Dokumentreihenfolge (je Thema erst Callouts, dann
/// Unterzweige). Mit eigenem Stapel statt rekursivem `yield*`: jede Ebene
/// verschachtelter Generatoren kostete je Thema einen weiteren Durchlauf.
Iterable<(Topic, Topic?)> walkWithParents(MindMap map) sync* {
  final roots = [map.root, ...map.floatingTopics];
  final stack = <(Topic, Topic?)>[
    for (final r in roots.reversed) (r, null),
  ];
  while (stack.isNotEmpty) {
    final e = stack.removeLast();
    yield e;
    final t = e.$1;
    for (var i = t.children.length - 1; i >= 0; i--) {
      stack.add((t.children[i], t));
    }
    for (var i = t.callouts.length - 1; i >= 0; i--) {
      stack.add((t.callouts[i], t));
    }
  }
}

/// Treffer von [filter] in [map].
Set<String> filterMatches(MindMap map, TopicFilter filter, {DateTime? now}) {
  if (filter.isEmpty) return {};
  return {
    for (final (t, _) in walkWithParents(map))
      if (filter.matches(t, now: now)) t.id,
  };
}

/// Ist die Map gefiltert (aus der Datei oder in dieser Sitzung)?
bool isMapFiltered(MindMap map) =>
    walkWithParents(map).any((e) => e.$1.hidden || e.$1.faded);

/// Zahl der Themen, die gerade nicht zu sehen sind (ausgeblendet oder unter
/// einem ausgeblendeten Zweig).
int hiddenTopicCount(MindMap map) => filterCounts(map).hidden;

int fadedTopicCount(MindMap map) => filterCounts(map).faded;

/// Ausgeblendete ([hiddenTopicCount]) und abgeblendete Themen in einem
/// Durchlauf; die Map ist gefiltert ([isMapFiltered]), wenn eine der beiden
/// Zahlen größer 0 ist.
({int hidden, int faded}) filterCounts(MindMap map) {
  var hidden = 0, faded = 0;
  void walk(Topic t, bool hiddenAbove) {
    final h = hiddenAbove || t.hidden;
    if (h) hidden++;
    if (t.faded) faded++;
    for (final c in t.children) {
      walk(c, h);
    }
    for (final c in t.callouts) {
      walk(c, h);
    }
  }

  walk(map.root, false);
  for (final f in map.floatingTopics) {
    walk(f, false);
  }
  return (hidden: hidden, faded: faded);
}

/// Wendet [filter] im [mode] an. Ersetzt einen bestehenden Filter (wie
/// die Referenz-Option „Zunächst Filter entfernen"); [keepHidden] bleiben
/// zusätzlich ausgeblendet (manuell ausgeblendete Zweige der Sitzung).
/// [expand] klappt Zweige auf, damit alle Treffer zu sehen sind.
/// Liefert die Treffer.
Set<String> applyFilter(
  MapDocument doc,
  TopicFilter filter,
  FilterMode mode, {
  Set<String> keepHidden = const {},
  bool expand = true,
  DateTime? now,
}) {
  final map = doc.map;
  final matches = filterMatches(map, filter, now: now);
  final parents = <String, Topic?>{
    for (final (t, p) in walkWithParents(map)) t.id: p,
  };
  final byId = {for (final (t, _) in walkWithParents(map)) t.id: t};
  // Treffer + Weg dorthin.
  final path = <String>{};
  for (final id in matches) {
    var p = parents[id];
    while (p != null && path.add(p.id)) {
      p = parents[p.id];
    }
  }
  // „Filter ignorieren": immer sichtbar, samt Weg dorthin.
  final ignored = <String>{
    for (final (t, _) in walkWithParents(map))
      if (t.ignoreFilters) t.id,
  };
  final ignoredPath = <String>{};
  for (final id in ignored) {
    var p = parents[id];
    while (p != null && ignoredPath.add(p.id)) {
      p = parents[p.id];
    }
  }
  final visible = {...matches, ...path, ...ignored, ...ignoredPath};

  final changes = <Topic, (bool, bool)>{};
  final toExpand = <Topic>{};
  for (final (t, parent) in walkWithParents(map)) {
    if (parent == null && identical(t, map.root)) {
      if (t.hidden || t.faded) changes[t] = (false, false);
      continue;
    }
    var hidden = false, faded = false;
    if (!filter.isEmpty) {
      switch (mode) {
        case FilterMode.show:
          hidden = !visible.contains(t.id);
        case FilterMode.fade:
          faded = !matches.contains(t.id) && !ignored.contains(t.id);
        case FilterMode.hide:
          hidden = matches.contains(t.id) && !ignored.contains(t.id);
      }
    }
    if (keepHidden.contains(t.id) && !ignored.contains(t.id)) hidden = true;
    if (mode == FilterMode.hide && ignoredPath.contains(t.id)) hidden = false;
    if (hidden != t.hidden || faded != t.faded) changes[t] = (hidden, faded);
  }
  if (expand && filter.expandMatches && mode != FilterMode.hide) {
    for (final id in path) {
      final t = byId[id];
      if (t != null && t.collapsed && t.children.isNotEmpty) toExpand.add(t);
    }
  }
  if (changes.isEmpty && toExpand.isEmpty) return matches;
  doc.mutate(filter.isEmpty ? 'Filter entfernen' : 'Filter', () {
    for (final e in changes.entries) {
      e.key
        ..hidden = e.value.$1
        ..faded = e.value.$2;
    }
    for (final t in toExpand) {
      t.collapsed = false;
    }
  });
  _dropHiddenSelection(doc);
  return matches;
}

/// Filter entfernen (Alt+Strg+Umschalt+A): alles wieder sichtbar.
void clearFilter(MapDocument doc) {
  final changed = walkWithParents(doc.map)
      .map((e) => e.$1)
      .where((t) => t.hidden || t.faded)
      .toList();
  if (changed.isEmpty) return;
  doc.mutate('Filter entfernen', () {
    for (final t in changed) {
      t
        ..hidden = false
        ..faded = false;
    }
  });
}

/// Ausgewählte Zweige ausblenden (Referenz: „Ausblenden ▸ Ausgewählte
/// Zweige"), außer solchen mit „Filter ignorieren". Liefert die
/// ausgeblendeten IDs.
Set<String> hideSelection(MapDocument doc) {
  final sel = doc.selectedTopics
      .where((t) => !doc.isRoot(t) && !t.ignoreFilters)
      .toList();
  if (sel.isEmpty) return {};
  final first = sel.first;
  final fallback = doc.parentOf(first) ?? doc.calloutOwnerOf(first);
  doc.mutate('Zweige ausblenden', () {
    for (final t in sel) {
      t.hidden = true;
    }
  });
  doc.setSelection([if (fallback != null) fallback.id]);
  return sel.map((t) => t.id).toSet();
}

/// Nur die Auswahl einblenden (Referenz: „Einblenden ▸ Ausgewählte
/// Zweige"): Auswahl samt Unterzweigen und Weg dorthin bleiben sichtbar.
void showOnlySelection(MapDocument doc) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return;
  final map = doc.map;
  final keep = <String>{};
  for (final t in sel) {
    keep.add(t.id);
    keep.addAll(t.descendants.map((d) => d.id));
    for (final c in t.callouts) {
      keep.add(c.id);
    }
    Topic? p = doc.parentOf(t) ?? doc.calloutOwnerOf(t);
    while (p != null) {
      keep.add(p.id);
      p = doc.parentOf(p);
    }
  }
  // „Filter ignorieren" bleibt samt Weg sichtbar.
  for (final (t, _) in walkWithParents(map)) {
    if (!t.ignoreFilters) continue;
    Topic? p = t;
    while (p != null && keep.add(p.id)) {
      p = doc.parentOf(p) ?? doc.calloutOwnerOf(p);
    }
  }
  final changes = <Topic>[];
  for (final (t, _) in walkWithParents(map)) {
    if (identical(t, map.root)) continue;
    final hidden = !keep.contains(t.id);
    if (t.hidden != hidden || t.faded) changes.add(t);
  }
  if (changes.isEmpty) return;
  doc.mutate('Zweige einblenden', () {
    for (final t in changes) {
      t
        ..hidden = !keep.contains(t.id)
        ..faded = false;
    }
  });
}

/// Auswahl auf sichtbare Themen beschränken.
void _dropHiddenSelection(MapDocument doc) {
  bool hidden(Topic t) {
    Topic? cur = t;
    while (cur != null) {
      if (cur.hidden) return true;
      cur = doc.parentOf(cur) ?? doc.calloutOwnerOf(cur);
    }
    return false;
  }

  final sel = doc.selectedTopics;
  final visible = sel.where((t) => !hidden(t)).map((t) => t.id).toList();
  if (visible.length != sel.length) {
    doc.setSelection(visible.isEmpty ? [doc.map.root.id] : visible);
  }
}

/// „Filter ignorieren" für die Auswahl umschalten (Referenz: Kontextmenü
/// „Optionen ▸ Filter ignorieren"), ein Undo-Schritt. Ein so markierter
/// Zweig wird sofort wieder sichtbar.
void toggleIgnoreFilters(MapDocument doc) {
  final sel = doc.selectedTopics.where((t) => !doc.isRoot(t)).toList();
  if (sel.isEmpty) return;
  final on = !sel.every((t) => t.ignoreFilters);
  doc.mutate(on ? 'Filter ignorieren' : 'Filter nicht mehr ignorieren', () {
    for (final t in sel) {
      t.ignoreFilters = on;
      if (!on) continue;
      // Sichtbar machen: der Zweig selbst und der Weg dorthin.
      Topic? p = t;
      while (p != null) {
        p
          ..hidden = false
          ..faded = false;
        p = doc.parentOf(p) ?? doc.calloutOwnerOf(p);
      }
    }
  });
}
