// Ansichts-Projektion: welche Themen eine Ansicht zeigt.
//
// Filter („ausgeblendet") und „Zweig allein einblenden" ändern nicht den
// Baum des Dokuments, sondern nur, was Map und Gliederung zeigen. Dafür wird
// eine flache Stellvertreter-Map gebaut: neue `Topic`-Objekte mit denselben
// IDs, die alle Eigenschaften per Referenz teilen, aber gefilterte
// `children`/`callouts` haben. Layout und Zeichnen lesen nur – Befehle gehen
// über die ID immer an das echte Thema im `MapDocument`.

import '../../model/mind_map.dart';

/// Gibt es in [map] durch Filter ausgeblendete Themen?
bool hasHiddenTopics(MindMap map) => map.allTopics.any((t) => t.hidden);

/// Gibt es abgeblendete Themen?
bool hasFadedTopics(MindMap map) => map.allTopics.any((t) => t.faded);

/// Projiziert [map] für eine Ansicht.
///
/// [rootId] = „Zweig allein einblenden": dieses Thema wird zum Hauptthema der
/// Ansicht, freie Anmerkungen entfallen. [hideFiltered] blendet Themen mit
/// `hidden` samt Unterzweigen aus (das Hauptthema bleibt immer sichtbar).
/// [expandAll] zeigt alle Zweige aufgeklappt (Präsentation), ohne das
/// Dokument zu ändern. [elements] = „Ein-/Ausblenden" der Referenz:
/// ausgeblendete Elementklassen fehlen in der Ansicht (nur Map-Ansicht).
/// Ohne Änderung wird [map] selbst geliefert.
MindMap projectMap(
  MindMap map, {
  String? rootId,
  bool hideFiltered = true,
  bool expandAll = false,
  ElementVisibility? elements,
}) {
  final drill = rootId == null ? null : _find(map, rootId);
  final filter = hideFiltered && hasHiddenTopics(map);
  final hide = elements == null
      ? const <MapElementClass>{}
      : elements.hidden;
  final strip = hide.any(_shownInAreole.contains);
  if (drill == null && !filter && !expandAll && !strip) return map;
  bool off(MapElementClass c) => hide.contains(c);

  Topic? proxy(Topic t, {bool forceVisible = false}) {
    if (filter && t.hidden && !forceVisible) return null;
    var task = t.task;
    if (off(MapElementClass.icons) || off(MapElementClass.taskInfo)) {
      task = task.copy();
      if (off(MapElementClass.icons)) {
        // Priorität und Fortschritt sind Symbole der Referenz.
        task
          ..priority = null
          ..percentage = null;
      }
      if (off(MapElementClass.taskInfo)) {
        task
          ..startDate = null
          ..dueDate = null
          ..durationMinutes = null
          ..effortMinutes = null
          ..resources = const []
          ..milestone = false;
      }
    }
    // Alles per Referenz teilen, nur Ausgeblendetes und die Zweige ersetzen.
    final p = t.shallowCopy()
      ..notesXhtml = off(MapElementClass.notesIcons) ? null : t.notesXhtml
      ..hyperlink = off(MapElementClass.linkIcons) ? null : t.hyperlink
      ..moreLinks = off(MapElementClass.linkIcons) ? [] : t.moreLinks
      ..label = off(MapElementClass.labels) ? null : t.label
      ..comments = off(MapElementClass.comments) ? [] : t.comments
      ..reminder = off(MapElementClass.reminders) ? null : t.reminder
      ..attachments = off(MapElementClass.attachments) ? [] : t.attachments
      ..image = off(MapElementClass.images) ? null : t.image
      ..icons = off(MapElementClass.icons) ? [] : t.icons
      ..tags = off(MapElementClass.tags) ? [] : t.tags
      ..task = task
      ..formulas = off(MapElementClass.formulaIcons) ? [] : t.formulas
      ..collapsed = t.collapsed && !expandAll;
    p.callouts = off(MapElementClass.callouts)
        ? []
        : [for (final c in t.callouts) ?proxy(c)];
    p.children = [for (final c in t.children) ?proxy(c)];
    return p;
  }

  final Topic root;
  if (drill != null) {
    root = proxy(drill, forceVisible: true)!
      ..offsetX = null
      ..offsetY = null
      ..collapsed = false
      ..layout = _drillLayout(map, drill);
  } else {
    root = proxy(map.root, forceVisible: true)!;
  }
  return map.shallowCopy()
    ..root = root
    ..floatingTopics = drill != null || off(MapElementClass.floatingTopics)
        ? []
        : [for (final f in map.floatingTopics) ?proxy(f)]
    ..relationships = off(MapElementClass.relationships)
        ? []
        : map.relationships;
}

/// Elementklassen, die Areole zeichnet (die übrigen – Gruppennamen für
/// Tags, Revisionsnummer, Anschlusspunkte – kennt Areole nicht; ihr
/// Schalter wird nur mit der Map gespeichert).
const _shownInAreole = {
  MapElementClass.icons,
  MapElementClass.tags,
  MapElementClass.images,
  MapElementClass.taskInfo,
  MapElementClass.notesIcons,
  MapElementClass.linkIcons,
  MapElementClass.formulaIcons,
  MapElementClass.reminders,
  MapElementClass.attachments,
  MapElementClass.labels,
  MapElementClass.comments,
  MapElementClass.callouts,
  MapElementClass.relationships,
  MapElementClass.floatingTopics,
};

/// Sucht auch in Callouts (die `MindMap.findById` nicht kennt).
Topic? _find(MindMap map, String id) {
  Topic? found;
  map.visitTopics((t, _, _) {
    if (t.id == id) found ??= t;
  });
  return found;
}

/// Anordnung eines allein eingeblendeten Zweigs: wie in der Referenz wird er
/// zum Hauptthema einer Map; Baum, Organigramm und Zeitleiste bleiben erhalten.
TopicLayout _drillLayout(MindMap map, Topic t) {
  var l = t.layout;
  if (l == TopicLayout.inherit) {
    // Geerbte Anordnung über die Vorfahren bestimmen.
    final path = pathTo(map, t.id);
    for (final a in path.reversed.skip(1)) {
      if (a.layout != TopicLayout.inherit) {
        l = a.layout;
        break;
      }
    }
  }
  return switch (l) {
    TopicLayout.treeRight ||
    TopicLayout.treeLeft ||
    TopicLayout.orgChartDown ||
    TopicLayout.orgChartUp ||
    TopicLayout.timeline => l,
    _ => TopicLayout.map,
  };
}

/// Weg vom Hauptthema (bzw. freien Thema) bis [id] einschließlich.
/// Leer, wenn [id] nicht im Baum hängt.
List<Topic> pathTo(MindMap map, String id) {
  final path = <Topic>[];
  bool walk(Topic t) {
    path.add(t);
    if (t.id == id) return true;
    for (final c in t.children) {
      if (walk(c)) return true;
    }
    for (final c in t.callouts) {
      if (walk(c)) return true;
    }
    path.removeLast();
    return false;
  }

  if (walk(map.root)) return path;
  for (final f in map.floatingTopics) {
    if (walk(f)) return path;
  }
  return const [];
}
