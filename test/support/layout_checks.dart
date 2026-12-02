// Prüfungen am fertigen Layout: Überlappungen von Zweigen und ihren
// Inhalten (Symbole, Tags, Aufgabeninfo-Karte, Bild, Nummer).

import 'dart:ui';

import 'package:areole/layout/map_layout.dart';
import 'package:areole/model/mind_map.dart';

/// Toleranz: Kanten dürfen sich berühren (Rundung).
const _eps = 0.75;

bool _overlaps(Rect a, Rect b) =>
    a.deflate(_eps).overlaps(b.deflate(_eps)) &&
    a.width > 2 * _eps &&
    b.width > 2 * _eps;

/// Liste lesbarer Befunde (leer = sauber).
List<String> layoutCollisions(MapLayout layout, {String label = ''}) {
  final out = <String>[];
  final boxes = layout.paintOrder;
  // 1. Zweige untereinander (Sweep über x, sonst O(n²) bei 2 000 Zweigen).
  final sorted = [...boxes]..sort((a, b) => a.rect.left.compareTo(b.rect.left));
  for (var i = 0; i < sorted.length; i++) {
    final a = sorted[i];
    for (var j = i + 1; j < sorted.length; j++) {
      final b = sorted[j];
      if (b.rect.left >= a.rect.right - _eps) break;
      if (_overlaps(a.rect, b.rect)) {
        out.add(
          '$label: Zweige überlappen „${_t(a.topic)}" ${_r(a.rect)} ↔ '
          '„${_t(b.topic)}" ${_r(b.rect)}',
        );
      }
    }
  }
  // 2. Inhalte innerhalb eines Zweigs.
  for (final b in boxes) {
    final c = b.content;
    final parts = <(String, Rect)>[
      ('Text', c.textRect),
      if (c.progressRect != null) ('Fortschritt', c.progressRect!),
      if (c.priorityRect != null) ('Priorität', c.priorityRect!),
      for (final (n, r) in c.iconRects) ('Symbol $n', r),
      for (final (k, r) in c.indicatorRects) ('Indikator ${k.name}', r),
      for (final (n, r) in c.tagRects) ('Tag $n', r),
      if (c.imageRect != null) ('Bild', c.imageRect!),
      if (c.taskCardRect != null) ('Aufgabenkarte', c.taskCardRect!),
      if (c.propertyCardRect != null) ('Eigenschaften', c.propertyCardRect!),
      if (c.numberRect != null) ('Nummer', c.numberRect!),
    ];
    final bounds = Offset.zero & c.size;
    for (final (n, r) in parts) {
      if (!bounds.inflate(1).contains(r.topLeft) ||
          !bounds.inflate(1).contains(r.bottomRight - const Offset(.01, .01))) {
        out.add('$label: „${_t(b.topic)}": $n ${_r(r)} ragt aus ${_r(bounds)}');
      }
    }
    for (var i = 0; i < parts.length; i++) {
      for (var j = i + 1; j < parts.length; j++) {
        if (_overlaps(parts[i].$2, parts[j].$2)) {
          out.add(
            '$label: „${_t(b.topic)}": ${parts[i].$1} ${_r(parts[i].$2)} ↔ '
            '${parts[j].$1} ${_r(parts[j].$2)}',
          );
        }
      }
    }
  }
  // 3. Gruppierende Umrandungen: fremde Zweige gehören nicht hinein.
  for (final g in layout.boundaries) {
    if (g.summary) continue;
    final owner = layout[g.boundary.topicId];
    if (owner == null) continue;
    final inside = <String>{};
    void walk(Topic t) {
      inside.add(t.id);
      for (final c in t.children) {
        walk(c);
      }
      for (final c in t.callouts) {
        walk(c);
      }
    }

    walk(owner.topic);
    for (final b in boxes) {
      if (inside.contains(b.id)) continue;
      if (_overlaps(g.area, b.rect)) {
        out.add(
          '$label: Umrandung um „${_t(owner.topic)}" überdeckt „${_t(b.topic)}"',
        );
      }
    }
  }
  return out;
}

String _t(Topic t) {
  final s = t.text.replaceAll('\n', ' ');
  return s.length > 30 ? '${s.substring(0, 30)}…' : s;
}

String _r(Rect r) =>
    '(${r.left.toStringAsFixed(0)},${r.top.toStringAsFixed(0)} '
    '${r.width.toStringAsFixed(0)}×${r.height.toStringAsFixed(0)})';
