// Analyseansichten ändern – je ein Undo-Schritt (`MapDocument.mutate`).
// Gespeichert in `MindMap.views.analyses` (Datei: `cor:Custom` des Add-ins).

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import 'analysis_logic.dart';

/// Neue Ansicht aus [template] mit den Zweigen [topicIds] als unsortierte
/// Zweige (Referenz: Zweige wählen → Analyse → Neu). Liefert den Index.
int createAnalysis(
  MapDocument doc,
  AnalysisView template,
  Iterable<String> topicIds, {
  String? name,
}) {
  final view = template.copy()
    ..name = _uniqueName(doc, name ?? template.name)
    ..placements = {
      for (final id in topicIds)
        id: const AnalysisPlacement(status: AnalysisPlacement.used),
    };
  doc.mutate('Analyseansicht erstellen', () {
    doc.map.views.analyses.add(view);
  });
  return doc.map.views.analyses.length - 1;
}

String _uniqueName(MapDocument doc, String name) {
  final names = doc.map.views.analyses.map((a) => a.name).toSet();
  if (!names.contains(name)) return name;
  var n = 2;
  while (names.contains('$name ($n)')) {
    n++;
  }
  return '$name ($n)';
}

void deleteAnalysis(MapDocument doc, int index) {
  if (index < 0 || index >= doc.map.views.analyses.length) return;
  doc.mutate(
    'Analyseansicht löschen',
    () => doc.map.views.analyses.removeAt(index),
  );
}

/// Einstellungen ersetzen ([def] ohne Zweiglagen); [keepPositions] = false
/// legt alle Zweige zurück in die unsortierte Liste (wie die Referenz beim
/// Typwechsel fragt).
void configureAnalysis(
  MapDocument doc,
  int index,
  AnalysisView def, {
  bool keepPositions = true,
}) {
  if (index < 0 || index >= doc.map.views.analyses.length) return;
  doc.mutate('Analyseansicht konfigurieren', () {
    final v = doc.map.views.analyses[index];
    final placements = keepPositions
        ? v.placements
        : {
            for (final e in v.placements.entries)
              e.key: e.value.status == AnalysisPlacement.notUsed
                  ? e.value
                  : e.value.copyWith(status: AnalysisPlacement.used),
          };
    doc.map.views.analyses[index] = def.copy()..placements = placements;
  });
}

/// Zweige als unsortierte Zweige hinzufügen (Analyse → Hinzufügen).
int addTopicsToAnalysis(MapDocument doc, int index, Iterable<String> ids) {
  final v = doc.map.views.analyses[index];
  final add = [
    for (final id in ids)
      if ((v.placements[id]?.status ?? AnalysisPlacement.notUsed) ==
          AnalysisPlacement.notUsed)
        id,
  ];
  if (add.isEmpty) return 0;
  doc.mutate('Zweige zur Analyseansicht hinzufügen', () {
    final p = doc.map.views.analyses[index].placements;
    for (final id in add) {
      p[id] = const AnalysisPlacement(status: AnalysisPlacement.used);
    }
  });
  return add.length;
}

/// Zweig im Diagramm an [x], [y] setzen („Zweig in Ansicht verschieben"
/// bzw. Ziehen im Diagramm).
void placeTopic(MapDocument doc, int index, String id, double x, double y) {
  final v = doc.map.views.analyses[index];
  final next = AnalysisPlacement(
    x: clampCoord(x),
    y: clampCoord(y),
    status: AnalysisPlacement.inUse,
  );
  if (v.placements[id] == next) return;
  doc.mutate('Zweig in der Analyseansicht verschieben', () {
    doc.map.views.analyses[index].placements[id] = next;
  });
}

/// Zweig aus dem Diagramm zurück in die unsortierte Liste (Entf im
/// Diagramm).
void unplaceTopic(MapDocument doc, int index, String id) {
  final p = doc.map.views.analyses[index].placements[id];
  if (p == null || !p.placed) return;
  doc.mutate('Zweig aus der Analyseansicht nehmen', () {
    doc.map.views.analyses[index].placements[id] = p.copyWith(
      status: AnalysisPlacement.used,
    );
  });
}

/// Zweig aus der Liste der Ansicht entfernen (Markierungen bleiben).
void removeTopicFromAnalysis(MapDocument doc, int index, String id) {
  final p = doc.map.views.analyses[index].placements[id];
  if (p == null || p.status == AnalysisPlacement.notUsed) return;
  doc.mutate('Zweig aus der Analyseansicht entfernen', () {
    doc.map.views.analyses[index].placements[id] = p.copyWith(
      status: AnalysisPlacement.notUsed,
    );
  });
}

/// „Markierungen anwenden": Bereichs-Markierungen auf die Zweige der Map.
int applyAnalysisMarkers(MapDocument doc, int index) {
  if (index < 0 || index >= doc.map.views.analyses.length) return 0;
  var n = 0;
  doc.mutate('Markierungen anwenden', () {
    n = applyAnalysisMarkersTo(
      doc.map.views.analyses[index],
      doc.findById,
    );
  });
  return n;
}
