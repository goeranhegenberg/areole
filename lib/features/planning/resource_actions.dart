// Ressourcen verwalten (Referenz: Register Aufgabe → Ressourcen ▾ →
// „Ressourcen verwalten …" bzw. Aufgabenbereich „Ressourcen"): anlegen,
// umbenennen, duplizieren, entfernen, zusammenführen, Verfügbarkeit setzen
// und der Auswahl zuweisen. Jede Aktion ist ein Undo-Schritt und wirkt auf
// die Markierungsliste (`ap:TaskResourceMarker`) und alle Aufgaben.

import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';

NamedMarkerDef? _entry(MindMap map, String name) => map
    .markerList
    ?.resources
    .where((r) => r.name == name)
    .firstOrNull;

/// Eintrag in der Markierungsliste anlegen, falls er fehlt (Ressourcen, die
/// nur an Aufgaben stehen, bekommen so einen eigenen Eintrag).
NamedMarkerDef _ensure(MindMap map, String name) {
  final l = map.markerList ??= MarkerList.standard();
  final e = _entry(map, name);
  if (e != null) return e;
  final n = NamedMarkerDef(name: name, id: newMmapId());
  l.resources.add(n);
  return n;
}

/// Neue Ressource (Referenz: Verfügbarkeit 40 h je Woche).
bool createResource(MapDocument doc, String name, {int? availability}) {
  final n = name.trim();
  if (n.isEmpty || _entry(doc.map, n) != null) return false;
  doc.mutate('Neue Ressource', () {
    _ensure(doc.map, n).availability = availability;
  });
  return true;
}

/// Benennt [from] überall in [to] um. Gibt es [to] schon, werden beide
/// zusammengeführt (Aufgaben tragen die Ressource dann nur einmal).
void renameResource(MapDocument doc, String from, String to) {
  final target = to.trim();
  if (target.isEmpty || target == from) return;
  doc.mutate(
    _entry(doc.map, target) != null ? 'Ressourcen zusammenführen' : 'Ressource umbenennen',
    () => _merge(doc.map, [from], target),
  );
}

/// Führt [sources] in [target] zusammen (Referenz: in der Liste umbenennen
/// auf einen vorhandenen Namen).
void mergeResources(MapDocument doc, Iterable<String> sources, String target) {
  final from = [for (final s in sources) if (s != target) s];
  if (from.isEmpty) return;
  doc.mutate('Ressourcen zusammenführen', () => _merge(doc.map, from, target));
}

void _merge(MindMap map, List<String> from, String target) {
  final l = map.markerList;
  final existing = _entry(map, target);
  if (l != null) {
    for (final name in from) {
      final e = _entry(map, name);
      if (e == null) continue;
      if (existing == null && !l.resources.any((r) => r.name == target)) {
        e.name = target; // Umbenennen: Eintrag und OId bleiben.
      } else {
        l.resources.remove(e);
      }
    }
  }
  for (final t in map.allTopics) {
    final task = t.task;
    if (!task.resources.any(from.contains)) continue;
    // Doppelt nach dem Zusammenführen: Belastungen addieren sich.
    final sum = <String, int>{};
    final out = <String>[];
    for (final r in task.resources) {
      final name = from.contains(r) ? target : r;
      if (!out.contains(name)) out.add(name);
      sum[name] = (sum[name] ?? 0) + task.loadOf(r);
    }
    task
      ..resources = out
      ..resourceLoads = {
        for (final e in sum.entries)
          if (e.value != 100) e.key: e.value,
      };
  }
}

/// Kopie einer Ressource mit gleicher Verfügbarkeit (Referenz:
/// „Duplizieren"). Liefert den neuen Namen.
String duplicateResource(MapDocument doc, String name) {
  var copy = '$name (Kopie)';
  for (var i = 2; _entry(doc.map, copy) != null || _usedAnywhere(doc.map, copy); i++) {
    copy = '$name (Kopie $i)';
  }
  final availability = _entry(doc.map, name)?.availability;
  doc.mutate('Ressource duplizieren', () {
    _ensure(doc.map, copy).availability = availability;
  });
  return copy;
}

bool _usedAnywhere(MindMap map, String name) =>
    map.allTopics.any((t) => t.task.resources.contains(name));

/// Entfernt Ressourcen aus der Liste und von allen Aufgaben.
void deleteResources(MapDocument doc, Iterable<String> names) {
  final set = names.toSet();
  if (set.isEmpty) return;
  doc.mutate(set.length == 1 ? 'Ressource entfernen' : 'Ressourcen entfernen', () {
    doc.map.markerList?.resources.removeWhere((r) => set.contains(r.name));
    for (final t in doc.map.allTopics) {
      final task = t.task;
      if (!task.resources.any(set.contains)) continue;
      task
        ..resources = [for (final r in task.resources) if (!set.contains(r)) r]
        ..resourceLoads = {
          for (final e in task.resourceLoads.entries)
            if (!set.contains(e.key)) e.key: e.value,
        };
    }
  });
}

/// Verfügbarkeit in Stunden je Woche (null = Standard 40).
void setAvailability(MapDocument doc, String name, int? hours) {
  final e = _entry(doc.map, name);
  if (e != null && e.availability == hours) return;
  doc.mutate('Verfügbarkeit', () {
    _ensure(doc.map, name).availability = hours;
  });
}

/// Ressource den gewählten Zweigen zuweisen (Referenz: „Zu Map zuweisen" /
/// „Weist der Map diese Ressource zu").
void assignResourceToSelection(MapDocument doc, String name) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return;
  doc.mutate('Ressource zuweisen', () {
    _ensure(doc.map, name);
    for (final t in sel) {
      if (!t.task.resources.contains(name)) {
        t.task.resources = [...t.task.resources, name];
      }
    }
  });
}

/// Belastung einer Ressource an der Aufgabe [topicId] in Prozent
/// (Referenz: Rechtsklick auf die Ressource → „Laden").
void setResourceLoad(MapDocument doc, String topicId, String name, int percent) {
  final t = doc.findById(topicId);
  if (t == null || !t.task.resources.contains(name)) return;
  if (t.task.loadOf(name) == percent) return;
  doc.mutate('Ressourcenbelastung', () {
    final loads = Map.of(t.task.resourceLoads);
    if (percent == 100) {
      loads.remove(name);
    } else {
      loads[name] = percent;
    }
    t.task.resourceLoads = loads;
  });
}
