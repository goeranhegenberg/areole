// Schnell-Hinzufügen-Knöpfe am ausgewählten Thema (Referenz: „+"-Rauten
// am Auswahlrahmen). In Areole als runde Polster mit „+":
// davor/danach (in Stapelrichtung der Geschwister), außen = Unterzweig,
// innen = übergeordneter Zweig. Am Hauptthema links/rechts = Hauptzweig.

import 'dart:ui';

import '../layout/map_layout.dart';

enum QuickAdd { before, after, sub, parent }

class QuickAddHandle {
  const QuickAddHandle(this.kind, this.center);
  final QuickAdd kind;
  final Offset center;

  static const radius = 7.5;
}

enum _Edge { top, bottom, left, right }

List<QuickAddHandle> quickAddHandles(TopicBox b) {
  // Ganz außerhalb des Zweigs: sonst verdeckt das „+" rechts Notiz-/Link-
  // Symbol und oben/unten den Text (Linien-Form hat kaum Innenabstand).
  final r = b.rect.inflate(QuickAddHandle.radius + 1.5);
  Offset at(_Edge e) => switch (e) {
    _Edge.top => r.topCenter,
    _Edge.bottom => r.bottomCenter,
    _Edge.left => r.centerLeft,
    _Edge.right => r.centerRight,
  };
  if (b.kind == TopicKind.central) {
    return [
      QuickAddHandle(QuickAdd.sub, at(_Edge.left)),
      QuickAddHandle(QuickAdd.sub, at(_Edge.right)),
    ];
  }
  if (b.kind.isFree) {
    return [QuickAddHandle(QuickAdd.sub, at(_Edge.right))];
  }
  final used = <_Edge>{};
  final handles = <QuickAddHandle>[];
  void add(QuickAdd k, _Edge e) {
    used.add(e);
    handles.add(QuickAddHandle(k, at(e)));
  }

  if (b.siblingsHorizontal) {
    add(QuickAdd.before, _Edge.left);
    add(QuickAdd.after, _Edge.right);
  } else {
    add(QuickAdd.before, _Edge.top);
    add(QuickAdd.after, _Edge.bottom);
  }
  final preferred = switch (b.childArrangement) {
    BranchSide.left => _Edge.left,
    BranchSide.down => _Edge.bottom,
    BranchSide.up => _Edge.top,
    _ => _Edge.right,
  };
  final sub = !used.contains(preferred)
      ? preferred
      : [
          _Edge.right,
          _Edge.left,
          _Edge.bottom,
          _Edge.top,
        ].firstWhere((e) => !used.contains(e));
  // Einklapp-Knopf/Zähler sitzen auf derselben Seite → Knopf dahinter.
  if (b.hasToggle && sub == preferred) {
    used.add(sub);
    final push = b.collapsed ? 38.0 : 22.0;
    final base = at(sub);
    handles.add(
      QuickAddHandle(QuickAdd.sub, switch (sub) {
        _Edge.left => base.translate(-push, 0),
        _Edge.right => base.translate(push, 0),
        _Edge.top => base.translate(0, -push),
        _Edge.bottom => base.translate(0, push),
      }),
    );
  } else {
    add(QuickAdd.sub, sub);
  }
  final opposite = switch (sub) {
    _Edge.left => _Edge.right,
    _Edge.right => _Edge.left,
    _Edge.top => _Edge.bottom,
    _Edge.bottom => _Edge.top,
  };
  if (!used.contains(opposite)) add(QuickAdd.parent, opposite);
  return handles;
}
