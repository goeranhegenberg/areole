// Folien der Folienansicht ändern (Referenz 17: „Folie von Zweig erstellen",
// Umbenennen, Löschen, per Ziehen umsortieren, „Alle Folien löschen") – je
// ein Undo-Schritt. Gespeichert in `MindMap.views.slides`
// (`ap:NamedViewGroup` der Datei).

import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';

/// Folie für den Zweig [topicId]; Name = Zweigtext wie in der Referenz.
MapSlide createSlide(MapDocument doc, String topicId) {
  final t = doc.findById(topicId);
  final name = t == null || t.text.trim().isEmpty
      ? 'Folie ${doc.map.views.slides.length + 1}'
      : t.text.replaceAll('\n', ' ').trim();
  late MapSlide slide;
  doc.mutate('Folie von Zweig erstellen', () {
    final views = doc.map.views;
    slide = MapSlide(
      id: newMmapId(),
      name: name,
      topicId: doc.isRoot(t ?? doc.map.root) ? null : topicId,
      viewIndex: views.nextViewIndex,
    );
    views.slides.add(slide);
  });
  return slide;
}

void renameSlide(MapDocument doc, String id, String name) {
  final s = _byId(doc, id);
  if (s == null || s.name == name || name.trim().isEmpty) return;
  doc.mutate('Folie umbenennen', () => _byId(doc, id)?.name = name.trim());
}

void deleteSlide(MapDocument doc, String id) {
  if (_byId(doc, id) == null) return;
  doc.mutate(
    'Folie löschen',
    () => doc.map.views.slides.removeWhere((s) => s.id == id),
  );
}

void deleteAllSlides(MapDocument doc) {
  if (doc.map.views.slides.isEmpty) return;
  doc.mutate('Alle Folien löschen', () => doc.map.views.slides.clear());
}

/// Folie von [from] nach [to] verschieben (Index nach dem Entfernen).
void moveSlide(MapDocument doc, int from, int to) {
  final n = doc.map.views.slides.length;
  if (from < 0 || from >= n) return;
  final target = to.clamp(0, n - 1);
  if (target == from) return;
  doc.mutate('Folie verschieben', () {
    final list = doc.map.views.slides;
    list.insert(target, list.removeAt(from));
  });
}

MapSlide? _byId(MapDocument doc, String id) {
  for (final s in doc.map.views.slides) {
    if (s.id == id) return s;
  }
  return null;
}

/// Zweige mit Folien (für das Folien-Symbol an der Map).
Map<String, int> slideCounts(MindMap map) {
  final out = <String, int>{};
  for (final s in map.views.slides) {
    final id = s.topicId ?? map.root.id;
    out[id] = (out[id] ?? 0) + 1;
  }
  return out;
}

/// „Folien automatisch erstellen": eine Folie für das Hauptthema und je
/// Hauptzweig (wie die Referenz), ohne vorhandene zu verdoppeln. Ein
/// Undo-Schritt; liefert die Zahl neuer Folien.
int autoCreateSlides(MapDocument doc) {
  final map = doc.map;
  final have = {
    for (final s in map.views.slides) s.topicId ?? map.root.id,
  };
  final topics = [
    map.root,
    ...map.root.children,
  ].where((t) => !have.contains(t.id)).toList();
  if (topics.isEmpty) return 0;
  doc.mutate('Folien automatisch erstellen', () {
    final views = doc.map.views;
    for (final t in topics) {
      final text = t.text.replaceAll('\n', ' ').trim();
      views.slides.add(
        MapSlide(
          id: newMmapId(),
          name: text.isEmpty ? 'Folie ${views.slides.length + 1}' : text,
          topicId: identical(t, doc.map.root) ? null : t.id,
          viewIndex: views.nextViewIndex,
        ),
      );
    }
  });
  return topics.length;
}
