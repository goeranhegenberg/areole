// Räumliche Pfeiltasten-Navigation über einem berechneten Layout.
//
// Gewählt wird das nächstgelegene Thema in Pfeilrichtung; Abweichung quer
// zur Richtung zählt stärker. Verwandte (Eltern, Kinder, Geschwister) werden
// bevorzugt, damit sich die Navigation wie in der Referenz „am Ast entlang"
// anfühlt.

import 'dart:ui';

import 'map_layout.dart';

enum NavDirection { up, down, left, right }

String? navigate(MapLayout layout, String fromId, NavDirection dir) {
  final from = layout.boxes[fromId];
  if (from == null) return null;
  final c = from.rect.center;

  // Richtung „vom Elternthema weg" → zum mittleren Kind.
  final away = switch (dir) {
    NavDirection.right => BranchSide.right,
    NavDirection.left => BranchSide.left,
    NavDirection.down => BranchSide.down,
    NavDirection.up => BranchSide.up,
  };
  final kids = layout.paintOrder
      .where((b) => b.parentId == fromId && b.kind != TopicKind.callout)
      .toList();
  final kidsThatWay = kids.where((k) => k.side == away).toList();
  if (kidsThatWay.isNotEmpty) {
    if (from.kind == TopicKind.central &&
        (dir == NavDirection.left || dir == NavDirection.right)) {
      // Referenz: vom Hauptthema zum obersten Hauptzweig der Seite.
      kidsThatWay.sort((a, b) => a.rect.top.compareTo(b.rect.top));
    } else {
      kidsThatWay.sort(
        (a, b) => _ortho(
          a.rect.center - c,
          dir,
        ).compareTo(_ortho(b.rect.center - c, dir)),
      );
    }
    return kidsThatWay.first.id;
  }

  // Richtung „zum Elternthema" → Elternthema (wie die Referenz). Im Baum
  // liegen Geschwister untereinander; dort bleibt Hoch/Runter räumlich.
  final towardParent = switch (from.side) {
    BranchSide.right => dir == NavDirection.left,
    BranchSide.left => dir == NavDirection.right,
    BranchSide.down => dir == NavDirection.up && from.siblingsHorizontal,
    BranchSide.up => dir == NavDirection.down && from.siblingsHorizontal,
    BranchSide.none => false,
  };
  if (towardParent && from.parentId != null) return from.parentId;

  TopicBox? best;
  var bestScore = double.infinity;
  for (final b in layout.paintOrder) {
    if (b.id == fromId) continue;
    final d = b.rect.center - c;
    final primary = _primary(d, dir);
    if (primary <= 2) continue;
    // Überlappung quer zur Richtung → kein Quer-Abstand.
    final orth = _overlapsOrtho(from.rect, b.rect, dir) ? 0.0 : _ortho(d, dir);
    var score = primary + orth * 2.5;
    final related =
        b.id == from.parentId ||
        b.parentId == fromId ||
        (b.parentId != null && b.parentId == from.parentId);
    if (related) score *= 0.6;
    if (score < bestScore) {
      bestScore = score;
      best = b;
    }
  }
  return best?.id;
}

double _primary(Offset d, NavDirection dir) => switch (dir) {
  NavDirection.right => d.dx,
  NavDirection.left => -d.dx,
  NavDirection.down => d.dy,
  NavDirection.up => -d.dy,
};

double _ortho(Offset d, NavDirection dir) =>
    dir == NavDirection.left || dir == NavDirection.right
    ? d.dy.abs()
    : d.dx.abs();

bool _overlapsOrtho(Rect a, Rect b, NavDirection dir) =>
    dir == NavDirection.left || dir == NavDirection.right
    ? a.top < b.bottom && b.top < a.bottom
    : a.left < b.right && b.left < a.right;
