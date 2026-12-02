// Befehle rund um Markierungen (Symbole, Priorität, Fortschritt, Farben) und
// die Markierungsliste der Map. Jede Aktion ist ein Undo-Schritt
// (`MapDocument.mutate`) und arbeitet auf der Auswahl.
//
// Verhalten des Referenzprogramms (Referenz §3.10):
//  * Klick auf ein Symbol in der Liste schaltet es um: haben es alle
//    ausgewählten Zweige, wird es entfernt, sonst gesetzt.
//  * In „einander ausschließenden" Gruppen (Flaggen, Pfeile, Smileys …) hat
//    ein Zweig höchstens ein Symbol der Gruppe – das neue ersetzt das alte.
//  * Priorität/Fortschritt sind die Aufgabeninfo (`ap:Task`), keine Icons.

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../planning/resource_model.dart';

/// Markierungsliste der Map oder – ohne eigene Liste – der Referenz-Standard
/// (nur lesen; Änderungen über [editMarkerList]).
MarkerList markerListOf(MapDocument doc) => doc.map.markerList ?? _standard;

final _standard = MarkerList.standard();

/// Ändert die Markierungsliste als ein Undo-Schritt. Hat die Map noch keine
/// eigene Liste, wird sie aus dem Referenz-Standard angelegt.
void editMarkerList(
  MapDocument doc,
  String label,
  void Function(MarkerList list) change,
) {
  doc.mutate(label, () {
    final list = doc.map.markerList ??= MarkerList.standard();
    change(list);
  });
}

/// Symbole der exklusiven Gruppe von [urn] außer [urn] selbst.
List<String> _exclusiveSiblings(MarkerList list, String urn) {
  final g = list.groupOf(urn);
  if (g == null || !g.exclusive) return const [];
  return [
    for (final m in g.markers)
      if (m.urn != urn) m.urn,
  ];
}

/// Haben alle ausgewählten Zweige das Symbol [urn]?
bool selectionHasIcon(MapDocument doc, String urn) {
  final sel = doc.selectedTopics;
  return sel.isNotEmpty && sel.every((t) => t.icons.contains(urn));
}

/// Hat irgendein ausgewählter Zweig das Symbol [urn]?
bool selectionHasIconPartly(MapDocument doc, String urn) =>
    doc.selectedTopics.any((t) => t.icons.contains(urn));

/// Symbol umschalten (Referenz-Liste/Strg+1…9): bei allen vorhanden →
/// entfernen, sonst setzen und andere Symbole der exklusiven Gruppe ersetzen.
void toggleIconExclusive(MapDocument doc, String urn) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return;
  final remove = sel.every((t) => t.icons.contains(urn));
  final siblings = _exclusiveSiblings(markerListOf(doc), urn);
  doc.mutate(remove ? 'Symbol entfernen' : 'Symbol setzen', () {
    for (final t in sel) {
      if (remove) {
        t.icons.remove(urn);
        continue;
      }
      if (t.icons.contains(urn)) continue;
      // Ersetzt das Symbol derselben exklusiven Gruppe an seiner Stelle.
      final i = t.icons.indexWhere(siblings.contains);
      if (i >= 0) {
        t.icons[i] = urn;
        t.icons.removeWhere((u) => siblings.contains(u));
      } else {
        t.icons.add(urn);
      }
    }
  });
}

/// Ersetzt an einem Zweig [from] durch [to] (Kontextmenü „Ersetzen durch").
void replaceIcon(MapDocument doc, String topicId, String from, String to) {
  final t = doc.findById(topicId);
  if (t == null || from == to) return;
  doc.mutate('Symbol ersetzen', () {
    t.icons.remove(to);
    final i = t.icons.indexOf(from);
    if (i >= 0) {
      t.icons[i] = to;
    } else {
      t.icons.add(to);
    }
  });
}

/// Entfernt [urn] an einem Zweig (bzw. an der Auswahl, wenn er dazugehört).
void removeIcon(MapDocument doc, String topicId, String urn) {
  final targets = doc.isSelected(topicId)
      ? doc.selectedTopics
      : [?doc.findById(topicId)];
  if (targets.isEmpty) return;
  doc.mutate('Symbol entfernen', () {
    for (final t in targets) {
      t.icons.remove(urn);
    }
  });
}

/// Entfernt alle Symbole einer Gruppe an der Auswahl.
void removeGroupIcons(MapDocument doc, IconMarkerGroup g) {
  final urns = g.markers.map((m) => m.urn).toSet();
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return;
  doc.mutate('Symbole entfernen', () {
    for (final t in sel) {
      t.icons.removeWhere(urns.contains);
    }
  });
}

/// Füllfarben-Markierung: setzt bzw. entfernt (gleiche Farbe) die Füllfarbe.
void toggleFillColor(MapDocument doc, Argb color) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return;
  final remove = sel.every((t) => t.fillColor == color);
  doc.mutate(remove ? 'Füllfarbe entfernen' : 'Füllfarbe setzen', () {
    for (final t in sel) {
      t.fillColor = remove ? null : color;
    }
  });
}

/// Schriftfarben-Markierung: setzt bzw. entfernt die Schriftfarbe.
void toggleTextColor(MapDocument doc, Argb color) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return;
  final remove = sel.every((t) => t.font.color == color);
  doc.mutate(remove ? 'Schriftfarbe entfernen' : 'Schriftfarbe setzen', () {
    for (final t in sel) {
      t.font.color = remove ? null : color;
    }
  });
}

/// Ressource an der Auswahl umschalten (Aufgabeninfo „Ressourcen").
void toggleResource(MapDocument doc, String name) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return;
  final remove = sel.every((t) => t.task.resources.contains(name));
  doc.mutate(remove ? 'Ressource entfernen' : 'Ressource zuweisen', () {
    for (final t in sel) {
      final r = List.of(t.task.resources);
      if (remove) {
        r.remove(name);
      } else if (!r.contains(name)) {
        r.add(name);
      }
      t.task.assignResources(r);
    }
  });
}

/// Alle Ressourcen der Map ([mapResources]), alphabetisch sortiert.
List<String> knownResources(MapDocument doc) => mapResources(doc.map)
  ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

/// Wie viele Zweige tragen das Symbol [urn] (Map-Index-Zähler)?
int countIcon(MapDocument doc, String urn) =>
    doc.map.allTopics.where((t) => t.icons.contains(urn)).length;

int countProgress(MapDocument doc, int value) =>
    doc.map.allTopics.where((t) => t.task.percentage == value).length;

int countPriority(MapDocument doc, int value) =>
    doc.map.allTopics.where((t) => t.task.priority == value).length;

// ------------------------------------------------------------ Liste bearbeiten
//
// Einträge werden über Index/Wert adressiert, nicht über Objekte: Hat die Map
// noch keine eigene Liste, zeigt die UI den Standard, und erst die Änderung
// legt die Liste an.

/// Symbolliste einer Gruppe; [group] = -1 für „Einzelne Symbole".
List<IconMarkerDef> _iconsOf(MarkerList l, int group) =>
    group < 0 ? l.singleIcons : l.groups[group].markers;

void renameGroup(MapDocument doc, int group, String name) => editMarkerList(
  doc,
  'Gruppe umbenennen',
  (l) => l.groups[group].name = name,
);

void renameIconMarker(MapDocument doc, int group, int index, String name) =>
    editMarkerList(
      doc,
      'Bedeutung ändern',
      (l) => _iconsOf(l, group)[index].name = name,
    );

/// Fügt [urn] der Gruppe hinzu (aus anderen Gruppen wird es entfernt –
/// ein Symbol gehört wie in der Referenz zu genau einer Gruppe).
void addIconToGroup(MapDocument doc, int group, String urn, String name) =>
    editMarkerList(doc, 'Symbol zur Gruppe', (l) {
      for (final g in l.groups) {
        g.markers.removeWhere((m) => m.urn == urn);
      }
      l.singleIcons.removeWhere((m) => m.urn == urn);
      _iconsOf(l, group).add(IconMarkerDef(urn: urn, name: name));
    });

void removeIconFromGroup(MapDocument doc, int group, int index) =>
    editMarkerList(
      doc,
      'Symbol aus Gruppe',
      (l) => _iconsOf(l, group).removeAt(index),
    );

void setGroupExclusive(MapDocument doc, int group, bool exclusive) =>
    editMarkerList(
      doc,
      exclusive ? 'Gruppe ausschließend' : 'Gruppe mehrfach',
      (l) => l.groups[group].exclusive = exclusive,
    );

void addGroup(MapDocument doc, String name) => editMarkerList(
  doc,
  'Neue Gruppe',
  (l) => l.groups.add(IconMarkerGroup(name: name)),
);

/// Entfernt die Gruppe aus der Legende; Symbole an Zweigen bleiben.
void deleteGroup(MapDocument doc, int group) =>
    editMarkerList(doc, 'Gruppe löschen', (l) => l.groups.removeAt(group));

void renameProgressMarker(MapDocument doc, int value, String name) =>
    editMarkerList(doc, 'Bedeutung ändern', (l) {
      final i = l.progress.indexWhere((m) => m.value == value);
      if (i >= 0) {
        l.progress[i].name = name;
      } else {
        l.progress
          ..add(ValueMarkerDef(value: value, name: name))
          ..sort((a, b) => a.value.compareTo(b.value));
      }
    });

void renamePriorityMarker(MapDocument doc, int value, String name) =>
    editMarkerList(doc, 'Bedeutung ändern', (l) {
      final i = l.priorities.indexWhere((m) => m.value == value);
      if (i >= 0) {
        l.priorities[i].name = name;
      } else {
        l.priorities
          ..add(ValueMarkerDef(value: value, name: name))
          ..sort((a, b) => a.value.compareTo(b.value));
      }
    });

/// Überschriften der festen Abschnitte.
enum MarkerHeading { singleIcons, fillColors, textColors, progress, priority }

void renameHeading(MapDocument doc, MarkerHeading h, String name) =>
    editMarkerList(doc, 'Gruppe umbenennen', (l) {
      switch (h) {
        case MarkerHeading.singleIcons:
          l.singleIconsName = name;
        case MarkerHeading.fillColors:
          l.fillColorsName = name;
        case MarkerHeading.textColors:
          l.textColorsName = name;
        case MarkerHeading.progress:
          l.progressName = name;
        case MarkerHeading.priority:
          l.priorityName = name;
      }
    });

List<ColorMarkerDef> _colorsOf(MarkerList l, bool fill) =>
    fill ? l.fillColors : l.textColors;

void addColorMarker(
  MapDocument doc, {
  required bool fill,
  required Argb color,
  required String name,
}) => editMarkerList(
  doc,
  fill ? 'Füllfarben-Markierung' : 'Schriftfarben-Markierung',
  (l) => _colorsOf(l, fill).add(ColorMarkerDef(color: color, name: name)),
);

void renameColorMarker(
  MapDocument doc, {
  required bool fill,
  required int index,
  required String name,
}) => editMarkerList(
  doc,
  'Bedeutung ändern',
  (l) => _colorsOf(l, fill)[index].name = name,
);

void removeColorMarker(
  MapDocument doc, {
  required bool fill,
  required int index,
}) => editMarkerList(
  doc,
  'Farbmarkierung entfernen',
  (l) => _colorsOf(l, fill).removeAt(index),
);
