// Aufgaben-Hervorhebung einstellen (Referenz: „Kalender- und
// Anzeigeoptionen" → Aufgabenanzeige) und alte Hervorhebungsfarben aus der
// Datei entfernen. Regeln und Darstellung: `lib/model/task_highlight.dart`.

import '../../document/map_document.dart';
import '../../model/mind_map.dart';

/// Schaltet die Hervorhebung für alle Zweige ([all]; aus = nur aufgerollte
/// Zweige) und setzt die Farben je Zustand – ein Undo-Schritt.
void setTaskHighlights(
  MapDocument doc, {
  required bool all,
  TaskHighlightColors? colors,
}) {
  final map = doc.map;
  final c = colors ?? map.taskHighlightColors;
  if (map.taskHighlights == all && map.taskHighlightColors == c) return;
  doc.mutate('Aufgaben hervorheben', () {
    map
      ..taskHighlights = all
      ..taskHighlightColors = c;
  });
}

/// Zweige, deren eigene Füllfarbe eine Farbe der Hervorhebung ist – meist
/// von der Referenz gespeicherte Hervorhebungen („grün, weil erledigt").
List<Topic> storedHighlightFills(MindMap map) => [
      for (final t in map.allTopics)
        if (t.fillColor case final f?
            when map.taskHighlightColors.isHighlightColor(f))
          t,
    ];

/// Entfernt die Füllfarbe aller Zweige aus [storedHighlightFills] (ein
/// Undo-Schritt). Die Hervorhebung selbst zeigt Areole weiter beim Zeichnen,
/// solange sie eingeschaltet ist. Liefert die Zahl der Zweige.
int clearStoredHighlightFills(MapDocument doc) {
  final topics = storedHighlightFills(doc.map);
  if (topics.isEmpty) return 0;
  doc.mutate('Hervorhebungsfarben entfernen', () {
    for (final t in topics) {
      t.fillColor = null;
    }
  });
  return topics.length;
}
