// Drag & Drop von Themen: Ziel bestimmen und anwenden.
//
// Über einem Thema entscheidet die Position: Rand in Stapelrichtung der
// Geschwister → davor/danach einsortieren, Mitte → als Unterthema anhängen.
// Neben einem Thema (bis 70 px) → Unterthema des nächsten. Sonst: freies Thema.

import 'dart:math' as math;
import 'dart:ui';

import '../document/map_document.dart';
import '../layout/map_layout.dart';
import '../model/mind_map.dart';

enum DropKind { child, before, after, floating }

class DropPreview {
  const DropPreview(this.kind, this.targetId, this.pointer);
  final DropKind kind;
  final String? targetId;

  /// Zeigerposition in Map-Koordinaten.
  final Offset pointer;
}

double _distanceToRect(Rect r, Offset p) {
  final dx = math.max(0.0, math.max(r.left - p.dx, p.dx - r.right));
  final dy = math.max(0.0, math.max(r.top - p.dy, p.dy - r.bottom));
  return math.sqrt(dx * dx + dy * dy);
}

DropPreview computeDrop(
  MapLayout layout,
  MapDocument doc,
  Offset p,
  List<String> dragged,
) {
  final excluded = <String>{};
  for (final id in dragged) {
    excluded.add(id);
    final t = doc.findById(id);
    if (t != null) excluded.addAll(t.descendants.map((d) => d.id));
  }
  bool eligible(TopicBox b) =>
      !excluded.contains(b.id) && b.kind != TopicKind.callout;

  // Anmerkungen bleiben an ihrem Zweig (Referenz: anderer Besitzer nur per
  // Ausschneiden/Einfügen) – Ziehen verschiebt sie nur.
  final callouts = dragged
      .map(doc.findById)
      .whereType<Topic>()
      .where((t) => doc.calloutOwnerOf(t) != null);
  if (callouts.length == dragged.length && dragged.isNotEmpty) {
    return DropPreview(DropKind.floating, null, p);
  }

  TopicBox? hit;
  for (var i = layout.paintOrder.length - 1; i >= 0; i--) {
    final b = layout.paintOrder[i];
    if (eligible(b) && b.rect.inflate(4).contains(p)) {
      hit = b;
      break;
    }
  }
  if (hit == null) {
    TopicBox? near;
    var best = 70.0;
    for (final b in layout.paintOrder) {
      if (!eligible(b)) continue;
      final d = _distanceToRect(b.rect, p);
      if (d < best) {
        best = d;
        near = b;
      }
    }
    if (near != null) return DropPreview(DropKind.child, near.id, p);
    return DropPreview(DropKind.floating, null, p);
  }

  final hasParent = hit.parentId != null && hit.kind != TopicKind.central;
  if (!hasParent) return DropPreview(DropKind.child, hit.id, p);
  final r = hit.rect;
  final rel = hit.siblingsHorizontal
      ? (p.dx - r.left) / r.width
      : (p.dy - r.top) / r.height;
  if (rel < 0.28) return DropPreview(DropKind.before, hit.id, p);
  if (rel > 0.72) return DropPreview(DropKind.after, hit.id, p);
  return DropPreview(DropKind.child, hit.id, p);
}

/// Führt den Drop aus. [mmPerPx] rechnet Map-Pixel in mm der Datei um.
void applyDrop(
  MapDocument doc,
  DropPreview drop,
  List<String> dragged,
  double mmPerPx, {
  bool copy = false,
  bool detach = false,
  MapLayout? layout,
  MapLayout Function()? relayout,
}) {
  switch (drop.kind) {
    case DropKind.floating:
      if (!copy &&
          !detach &&
          _moveFree(doc, drop, dragged, mmPerPx, layout, relayout)) {
        return;
      }
      // Mitte des (ersten) Zweigs unter den Zeiger; Datei-Offset
      // freier Anmerkungen = linke untere Ecke.
      final size = dragged.isEmpty
          ? Size.zero
          : layout?[dragged.first]?.rect.size ?? Size.zero;
      final at =
          (drop.pointer + Offset(-size.width / 2, size.height / 2)) * mmPerPx;
      if (copy) {
        // Kopie als freie Anmerkung: erst kopieren (unter das Hauptthema),
        // dann die Kopien lösen.
        doc.duplicateTopics(dragged, doc.map.root.id);
        doc.makeFloating(List.of(doc.selection), at);
      } else {
        doc.makeFloating(dragged, at);
      }
    case DropKind.child:
      if (copy) {
        doc.duplicateTopics(dragged, drop.targetId!);
      } else {
        doc.moveTopics(dragged, drop.targetId!);
      }
    case DropKind.before:
    case DropKind.after:
      final target = doc.findById(drop.targetId!);
      if (target == null) return;
      final parent = doc.parentOf(target);
      if (parent == null) return;
      final i = parent.children.indexOf(target);
      final index = drop.kind == DropKind.before ? i : i + 1;
      if (copy) {
        doc.duplicateTopics(dragged, parent.id, index: index);
      } else {
        doc.moveTopics(dragged, parent.id, index: index);
      }
  }
}

/// Verschiebt freie Anmerkungen und Anmerkungen (Callouts) an die Ablage-
/// stelle, ohne sie aus ihrer Liste zu lösen. Liefert false, wenn auch
/// normale Zweige dabei sind (die werden zu freien Anmerkungen).
bool _moveFree(
  MapDocument doc,
  DropPreview drop,
  List<String> dragged,
  double mmPerPx,
  MapLayout? layout,
  MapLayout Function()? relayout,
) {
  final topics = dragged.map(doc.findById).whereType<Topic>().toList();
  if (topics.isEmpty) return false;
  final owners = <Topic, Topic?>{
    for (final t in topics) t: doc.calloutOwnerOf(t),
  };
  final free = topics.every((t) => doc.isFloating(t) || owners[t] != null);
  if (!free) return false;
  // Zeiger = neue Mitte des ersten Themas; weitere behalten ihren Abstand.
  final first = layout?[topics.first.id]?.rect.center;
  doc.mutate('Verschieben', () {
    for (final t in topics) {
      final box = layout?[t.id]?.rect.center;
      final target = first == null || box == null
          ? drop.pointer
          : drop.pointer + (box - first);
      final owner = owners[t];
      final ref = owner == null
          ? (layout?[doc.map.root.id]?.rect.center ?? Offset.zero)
          : (layout?[owner.id]?.rect.center ?? Offset.zero);
      // Freie Anmerkungen: Datei-Offset = linke untere Ecke.
      final size = layout?[t.id]?.rect.size ?? Size.zero;
      final anchor = owner == null
          ? target + Offset(-size.width / 2, size.height / 2)
          : target;
      final mm = (anchor - ref) * mmPerPx;
      t
        ..offsetX = (mm.dx * 10).roundToDouble() / 10
        ..offsetY = (mm.dy * 10).roundToDouble() / 10;
    }
    // Anmerkungen beanspruchen Platz im Teilbaum – dadurch rutscht der
    // Besitzer nach (Referenz: Geschwister machen Platz), die Anmerkung
    // wandert um einen Bruchteil der Offset-Änderung mit. Nachführen mit
    // geschätzter Steigung je Achse (Sekanten-Verfahren), bis sie unter dem
    // Zeiger liegt; am Ende gilt der beste Stand.
    if (relayout == null || first == null) return;
    List<(double?, double?)> snapshot() => [
      for (final t in topics) (t.offsetX, t.offsetY),
    ];
    var best = snapshot();
    var bestErr = double.infinity;
    var gx = 1.0, gy = 1.0;
    Offset? lastErr;
    double? lastX, lastY;
    for (var i = 0; i < 12; i++) {
      final l = relayout();
      final now = l[topics.first.id]?.rect.center;
      if (now == null) return;
      final err = drop.pointer - now;
      if (err.distance < bestErr) {
        bestErr = err.distance;
        best = snapshot();
      }
      if (err.distance < 0.25) return;
      final t0 = topics.first;
      if (lastErr != null) {
        // Bewegung der Anmerkung je Pixel Offset-Änderung.
        double slope(double dErr, double dOff, double g) =>
            dOff.abs() < 1e-4 ? g : (dErr / dOff).clamp(0.2, 2.0);
        gx = slope(lastErr.dx - err.dx, (t0.offsetX! - lastX!) / mmPerPx, gx);
        gy = slope(lastErr.dy - err.dy, (t0.offsetY! - lastY!) / mmPerPx, gy);
      }
      lastErr = err;
      lastX = t0.offsetX;
      lastY = t0.offsetY;
      for (final t in topics) {
        t
          ..offsetX = (t.offsetX ?? 0) + err.dx / gx * mmPerPx
          ..offsetY = (t.offsetY ?? 0) + err.dy / gy * mmPerPx;
      }
    }
    final l = relayout();
    final now = l[topics.first.id]?.rect.center;
    if (now != null && (drop.pointer - now).distance <= bestErr) return;
    for (var j = 0; j < topics.length; j++) {
      topics[j]
        ..offsetX = best[j].$1
        ..offsetY = best[j].$2;
    }
  });
  return true;
}
