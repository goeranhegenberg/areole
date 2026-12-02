// Struktur-Befehle auf dem Dokument: Verbindungen, Umrandungen, Anmerkungen,
// Positionen, Layout, Nummerierung, Sortieren.
//
// Jede Funktion ist genau ein Undo-Schritt (`MapDocument.mutate`) und nutzt
// nur die öffentliche Dokument-API – so bleibt der Dokument-Controller
// unverändert. Neue Objekte bekommen IDs mit `newMmapId()`.

import 'dart:ui';

import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';

// ---------------------------------------------------------------------------
// Verbindungen
// ---------------------------------------------------------------------------

Relationship? findRelationship(MapDocument doc, String id) {
  for (final r in doc.map.relationships) {
    if (r.id == id) return r;
  }
  return null;
}

/// Ändert eine Verbindung in einem Undo-Schritt.
void updateRelationship(
  MapDocument doc,
  String id,
  String label,
  void Function(Relationship r) change,
) {
  if (findRelationship(doc, id) == null) return;
  doc.mutate(label, () {
    final r = findRelationship(doc, id);
    if (r != null) change(r);
  });
}

/// „Umkehren" (Referenz): Richtung tauschen, Pfeile und Kontrollpunkte mit.
void reverseRelationship(MapDocument doc, String id) =>
    updateRelationship(doc, id, 'Verbindung umkehren', (r) {
      final from = r.fromId;
      r
        ..fromId = r.toId
        ..toId = from;
      final start = r.startArrow;
      r
        ..startArrow = r.endArrow
        ..endArrow = start;
      final c1 = r.control1;
      r
        ..control1 = r.control2
        ..control2 = c1;
    });

/// Referenz-Befehl „Automatisch anpassen": Linie folgt wieder dem besten Weg.
void autoRouteRelationship(MapDocument doc, String id) =>
    updateRelationship(doc, id, 'Automatisch anpassen', (r) {
      r.autoRoute = true;
    });

void deleteRelationship(MapDocument doc, String id) {
  if (findRelationship(doc, id) == null) return;
  doc.mutate('Verbindung löschen', () {
    doc.map.relationships.removeWhere((r) => r.id == id);
  });
}

/// Verbindet zwei Zweige direkt (z. B. zwei ausgewählte).
Relationship? connectTopics(MapDocument doc, String fromId, String toId) {
  if (fromId == toId) return null;
  final r = Relationship(
    id: newMmapId(),
    fromId: fromId,
    toId: toId,
    autoRoute: true,
  );
  doc.mutate('Verbindung einfügen', () => doc.map.relationships.add(r));
  return r;
}

// ---------------------------------------------------------------------------
// Umrandungen
// ---------------------------------------------------------------------------

Boundary? findBoundary(MapDocument doc, String topicId) {
  for (final b in doc.map.boundaries) {
    if (b.topicId == topicId) return b;
  }
  return null;
}

/// Umrandung um alle ausgewählten Zweige (Referenz: Strg+Umschalt+B).
/// Haben schon alle eine, werden sie entfernt. [shape] = Umrandungstyp.
void toggleBoundaries(MapDocument doc, {BoundaryShape? shape}) {
  final ids = doc.selectedTopics
      .where((t) => !doc.isRoot(t))
      .map((t) => t.id)
      .toList();
  if (ids.isEmpty && doc.primary != null) ids.add(doc.primary!.id);
  if (ids.isEmpty) return;
  final all = ids.every((id) => findBoundary(doc, id) != null);
  doc.mutate(all ? 'Umrandung entfernen' : 'Umrandung', () {
    for (final id in ids) {
      if (all) {
        doc.map.boundaries.removeWhere((b) => b.topicId == id);
      } else if (findBoundary(doc, id) == null) {
        doc.map.boundaries.add(Boundary(topicId: id, shape: shape));
      }
    }
  });
}

/// Setzt die Form der Umrandungen an [topicIds] (legt fehlende an).
void setBoundaryShape(
  MapDocument doc,
  Iterable<String> topicIds,
  BoundaryShape shape,
) {
  final ids = topicIds.toList();
  if (ids.isEmpty) return;
  doc.mutate('Umrandungsform', () {
    for (final id in ids) {
      final b = findBoundary(doc, id);
      if (b == null) {
        doc.map.boundaries.add(Boundary(topicId: id, shape: shape));
      } else {
        b.shape = shape;
      }
    }
  });
}

void updateBoundary(
  MapDocument doc,
  String topicId,
  String label,
  void Function(Boundary b) change,
) {
  if (findBoundary(doc, topicId) == null) return;
  doc.mutate(label, () {
    final b = findBoundary(doc, topicId);
    if (b != null) change(b);
  });
}

void deleteBoundary(MapDocument doc, String topicId) {
  if (findBoundary(doc, topicId) == null) return;
  doc.mutate('Umrandung löschen', () {
    doc.map.boundaries.removeWhere((b) => b.topicId == topicId);
  });
}

// ---------------------------------------------------------------------------
// Anmerkungen, freie Anmerkungen, Positionen
// ---------------------------------------------------------------------------

/// Hängt die freie Anmerkung [floatingId] als Anmerkung (Callout) an
/// [ownerId] – Referenz-Befehl „Als Anmerkung einfügen".
bool attachAsCallout(MapDocument doc, String floatingId, String ownerId) {
  final f = doc.findById(floatingId);
  final owner = doc.findById(ownerId);
  if (f == null || owner == null || !doc.isFloating(f) || doc.isRoot(owner)) {
    return false;
  }
  doc.mutate('Als Anmerkung anhängen', () {
    doc.map.floatingTopics.remove(f);
    f
      ..offsetX = null
      ..offsetY = null;
    owner.callouts.add(f);
  });
  doc.select(f.id);
  return true;
}

/// Löst eine Anmerkung vom Zweig: wird zur freien Anmerkung an derselben
/// Stelle ([centerMm] = Mitte relativ zum Hauptthema, mm).
bool detachCallout(MapDocument doc, String calloutId, {Offset? centerMm}) {
  final c = doc.findById(calloutId);
  if (c == null) return false;
  final owner = doc.calloutOwnerOf(c);
  if (owner == null) return false;
  doc.mutate('Anmerkung lösen', () {
    owner.callouts.remove(c);
    c
      ..offsetX = centerMm?.dx
      ..offsetY = centerMm?.dy;
    doc.map.floatingTopics.add(c);
  });
  doc.select(c.id);
  return true;
}

/// Hat das Thema eine manuelle Position (Offset)?
bool hasManualPosition(MapDocument doc, Topic t) {
  if (doc.isRoot(t)) return false;
  final isMain = doc.parentOf(t) != null && doc.isRoot(doc.parentOf(t)!);
  if (isMain) return t.offsetPinned;
  return doc.calloutOwnerOf(t) != null && t.offsetX != null;
}

/// Referenz-Befehl „Position zurücksetzen": frei positionierte Hauptzweige und
/// verschobene Anmerkungen kehren ins Auto-Layout zurück.
void resetPositions(MapDocument doc, Iterable<Topic> topics) {
  final list = topics.where((t) => hasManualPosition(doc, t)).toList();
  if (list.isEmpty) return;
  doc.mutate('Position zurücksetzen', () {
    for (final t in list) {
      t
        ..offsetX = null
        ..offsetY = null
        ..offsetPinned = false;
    }
  });
}

/// Strg+Alt+Leertaste „Alle Hauptzweigpositionen zurücksetzen".
void resetAllPositions(MapDocument doc) {
  final mains = doc.map.root.children.where((t) => t.offsetPinned).toList();
  if (mains.isEmpty) return;
  resetPositions(doc, mains);
}

// ---------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------

/// Layout für alle ausgewählten Zweige (Hauptthema = ganze Map).
void setLayoutForSelection(MapDocument doc, TopicLayout layout) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) {
    doc.setLayout(layout, id: doc.map.root.id);
    return;
  }
  if (sel.length == 1) {
    doc.setLayout(layout, id: sel.single.id);
    return;
  }
  doc.mutate('Layout ändern', () {
    for (final t in sel) {
      t.layout = layout;
    }
  });
}

/// Wirksames Layout eines Zweigs (geerbt aufgelöst).
TopicLayout effectiveLayout(MapDocument doc, Topic t) {
  Topic? cur = t;
  while (cur != null) {
    if (cur.layout != TopicLayout.inherit) return cur.layout;
    cur = doc.parentOf(cur);
  }
  return TopicLayout.map;
}

// ---------------------------------------------------------------------------
// Nummerierung
// ---------------------------------------------------------------------------

/// Vorlagen wie „Nummerierung ▾" in der Referenz.
enum NumberingScheme {
  decimal('1. · 1.1. · 1.1.1.', ['1', '1', '1', '1', '1']),
  romanDecimal('I. · I.1. · I.1.1.', ['I', '1', '1', '1', '1']),
  alphaDecimal('A. · A.1. · A.1.1.', ['A', '1', '1', '1', '1']),
  outline('I. · A. · 1. · a.', ['I', 'A', '1', 'a', 'i']);

  const NumberingScheme(this.label, this.styles);
  final String label;
  final List<String> styles;
}

/// Setzt die Nummerierung ab dem Fokus-Zweig (Hauptthema = ganze Map).
void setNumbering(
  MapDocument doc,
  NumberingScheme? scheme, {
  int depth = 2,
  bool fullNumbers = true,
  String? topicId,
}) {
  final t = topicId != null
      ? doc.findById(topicId)
      : (doc.primary ?? doc.map.root);
  if (t == null) return;
  doc.mutate(scheme == null ? 'Nummerierung entfernen' : 'Nummerierung', () {
    if (scheme == null) {
      t.numbering = null;
      return;
    }
    final old = t.numbering;
    t.numbering = TopicNumbering(
      depth: depth.clamp(1, 5),
      styles: List.of(scheme.styles),
      separators: old?.separators ?? ['.', '.', '.', '.', ''],
      levelTexts: old?.levelTexts ?? ['', '', '', '', ''],
      repeat: fullNumbers ? 3 : 0,
      source: old?.source,
    );
  });
}

/// Zweig, dessen Nummerierung für [t] gilt (er selbst oder ein Vorfahr).
Topic? numberingOwner(MapDocument doc, Topic t) {
  Topic? cur = t;
  while (cur != null) {
    if (cur.numbering != null) return cur;
    cur = doc.parentOf(cur);
  }
  return null;
}

// ---------------------------------------------------------------------------
// Sortieren
// ---------------------------------------------------------------------------

/// Sortierschlüssel wie „Sortieren" in der Referenz.
enum SortKey {
  alphabetical('Alphabetisch'),
  priority('Nach Priorität'),
  progress('Nach Fortschritt'),
  dueDate('Nach Fälligkeit'),
  startDate('Nach Startdatum');

  const SortKey(this.label);
  final String label;
}

bool _missing(Topic t, SortKey key) => switch (key) {
      SortKey.alphabetical => false,
      SortKey.priority => t.task.priority == null,
      SortKey.progress => t.task.percentage == null,
      SortKey.dueDate => t.task.dueDate == null,
      SortKey.startDate => t.task.startDate == null,
    };

int _compare(Topic a, Topic b, SortKey key) {
  int nullsLast<T extends Comparable<T>>(T? x, T? y) {
    if (x == null && y == null) return 0;
    if (x == null) return 1;
    if (y == null) return -1;
    return x.compareTo(y);
  }

  return switch (key) {
    SortKey.alphabetical =>
      a.text.toLowerCase().compareTo(b.text.toLowerCase()),
    // Priorität 1 zuerst, ohne Priorität ans Ende.
    SortKey.priority => nullsLast(a.task.priority, b.task.priority),
    // Unerledigtes zuerst (0 % … 100 %), ohne Fortschritt ans Ende.
    SortKey.progress => nullsLast(a.task.percentage, b.task.percentage),
    SortKey.dueDate => nullsLast(a.task.dueDate, b.task.dueDate),
    SortKey.startDate => nullsLast(a.task.startDate, b.task.startDate),
  };
}

/// Sortiert die Unterzweige des Fokus-Zweigs (Hauptthema = Hauptzweige),
/// stabil; [allLevels] sortiert den ganzen Teilbaum. Frei positionierte
/// Hauptzweige behalten ihren Platz (wie in der Referenz).
void sortSubtopics(
  MapDocument doc,
  SortKey key, {
  bool descending = false,
  bool allLevels = false,
  String? topicId,
}) {
  final t = topicId != null
      ? doc.findById(topicId)
      : (doc.primary ?? doc.map.root);
  if (t == null || t.children.length < 2 && !allLevels) return;
  doc.mutate('Sortieren: ${key.label}', () {
    void sort(Topic p) {
      final indexed = [
        for (var i = 0; i < p.children.length; i++) (i, p.children[i]),
      ];
      indexed.sort((x, y) {
        final c = _compare(x.$2, y.$2, key);
        // Ohne Wert bleibt auch absteigend am Ende.
        final missing = _missing(x.$2, key) != _missing(y.$2, key);
        if (c != 0) return descending && !missing ? -c : c;
        return x.$1.compareTo(y.$1);
      });
      p.children
        ..clear()
        ..addAll(indexed.map((e) => e.$2));
      if (allLevels) p.children.forEach(sort);
    }

    sort(t);
    // Neu sortierte Hauptzweige verteilen sich wieder automatisch.
    if (doc.isRoot(t)) {
      for (final c in t.children) {
        if (!c.offsetPinned) {
          c
            ..offsetX = null
            ..offsetY = null;
        }
      }
    }
  });
}
