// Interaktionszustand der Struktur-Elemente auf der Map-Fläche:
// Auswahl einer Verbindung/Umrandung (die Referenz wählt sie wie Zweige aus),
// Werkzeug „Verbindung einfügen", Ziehen an Anfassern (Kontrollpunkte,
// Endpunkte, Ziehpunkt der Hauptzweige) mit Vorschau, Beschriftung bearbeiten.
//
// Geändert wird das Modell erst beim Loslassen – ein Undo-Schritt pro Geste.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../document/map_document.dart';
import '../format/mmap/mmap_ids.dart';
import '../layout/geometry.dart';
import '../layout/layout_engine.dart';
import '../layout/map_layout.dart';
import '../layout/structure_geometry.dart' show dependencyIconRect;
import '../model/mind_map.dart';
import 'canvas_controller.dart';

/// Anfasser einer ausgewählten Verbindung bzw. eines Hauptzweigs.
enum StructureHandle { start, end, control1, control2, mainPin }

class HandleHit {
  const HandleHit(this.handle, this.center);
  final StructureHandle handle;
  final Offset center;
}

/// Laufendes Ziehen an einem Anfasser.
class HandleDrag {
  HandleDrag(this.handle, this.ownerId, this.start);
  final StructureHandle handle;

  /// Verbindungs-ID bzw. Themen-ID (Ziehpunkt).
  final String ownerId;
  final Offset start;
  Offset pointer = Offset.zero;

  /// Ziel-Thema beim Umhängen eines Endpunkts.
  String? retargetId;
}

class StructureState {
  StructureState(this._c);
  final MapCanvasController _c;

  MapDocument get _doc => _c.document;
  double get _mm => _c.engine.config.mmToPx;

  // ------------------------------------------------------------ Auswahl

  String? _relationshipId;
  String? _boundaryTopicId;

  String? get selectedRelationshipId => _relationshipId;
  String? get selectedBoundaryTopicId => _boundaryTopicId;
  bool get hasObjectSelection =>
      _relationshipId != null || _boundaryTopicId != null;

  Relationship? get selectedRelationship {
    final id = _relationshipId;
    if (id == null) return null;
    for (final r in _doc.map.relationships) {
      if (r.id == id) return r;
    }
    return null;
  }

  Boundary? get selectedBoundary {
    final id = _boundaryTopicId;
    if (id == null) return null;
    for (final b in _doc.map.boundaries) {
      if (b.topicId == id) return b;
    }
    return null;
  }

  void selectRelationship(String id) {
    _boundaryTopicId = null;
    _relationshipId = id;
    _clearTopics();
    _c.refresh();
  }

  void selectBoundary(String topicId) {
    _relationshipId = null;
    _boundaryTopicId = topicId;
    _clearTopics();
    _c.refresh();
  }

  void clearObject() {
    if (!hasObjectSelection) return;
    _relationshipId = null;
    _boundaryTopicId = null;
    _c.refresh();
  }

  bool _clearingTopics = false;

  void _clearTopics() {
    _clearingTopics = true;
    _doc.clearSelection();
    _clearingTopics = false;
  }

  /// Vom Controller bei jeder Dokumentänderung aufgerufen.
  void onDocumentChanged() {
    if (_clearingTopics) return;
    // Zweig ausgewählt → Objektauswahl endet (wie die Referenz).
    if (_doc.selection.isNotEmpty) {
      _relationshipId = null;
      _boundaryTopicId = null;
    }
    if (_relationshipId != null && selectedRelationship == null) {
      _relationshipId = null;
    }
    if (_boundaryTopicId != null && selectedBoundary == null) {
      _boundaryTopicId = null;
    }
    if (editingLabelId != null &&
        !_doc.map.relationships.any((r) => r.id == editingLabelId)) {
      editingLabelId = null;
    }
  }

  // ------------------------------------------------------------ Werkzeug

  bool _tool = false;
  String? _toolFrom;
  Offset? toolPointer;

  /// Werkzeug „Verbindung einfügen" aktiv (Cursor wird zum Verbindungssymbol).
  bool get toolActive => _tool;
  String? get toolFromId => _toolFrom;

  /// Startet das Werkzeug. Ist genau ein Zweig gewählt, ist er der Anfang.
  void startTool({String? fromId}) {
    _tool = true;
    _toolFrom = fromId;
    toolPointer = null;
    clearObject();
    _c.refresh();
  }

  void cancelTool() {
    if (!_tool) return;
    _tool = false;
    _toolFrom = null;
    toolPointer = null;
    _c.refresh();
  }

  /// Klick mit aktivem Werkzeug auf [topicId] (null = leere Fläche).
  /// Liefert die neue Verbindung, sobald beide Enden gewählt sind.
  Relationship? toolClick(String? topicId) {
    if (topicId == null) {
      cancelTool();
      return null;
    }
    if (_toolFrom == null || _toolFrom == topicId) {
      _toolFrom = topicId;
      _c.refresh();
      return null;
    }
    final r = addRelationship(_toolFrom!, topicId);
    cancelTool();
    return r;
  }

  void setToolPointer(Offset? p) {
    toolPointer = p;
    _c.refresh();
  }

  /// Neue Verbindung im Map-Design (Undo-Schritt), danach ausgewählt.
  Relationship? addRelationship(String fromId, String toId) {
    if (fromId == toId) return null;
    if (_doc.findById(fromId) == null || _doc.findById(toId) == null) {
      return null;
    }
    final r = Relationship(
      id: newMmapId(),
      fromId: fromId,
      toId: toId,
      autoRoute: true,
    );
    _doc.mutate('Verbindung einfügen', () => _doc.map.relationships.add(r));
    selectRelationship(r.id);
    return r;
  }

  // ------------------------------------------------------------ Anfasser

  HandleDrag? drag;

  /// Anfasser der aktuellen Auswahl (Map-Koordinaten).
  List<HandleHit> handles() {
    final layout = _c.layout;
    final out = <HandleHit>[];
    final g = _relationshipId == null
        ? null
        : layout.relationshipById(_relationshipId!);
    if (g != null && !g.partial) {
      out
        ..add(HandleHit(StructureHandle.start, g.p0))
        ..add(HandleHit(StructureHandle.end, g.p3));
      if (g.shape != RelationshipLineShape.straight) {
        out
          ..add(HandleHit(StructureHandle.control1, g.h1))
          ..add(HandleHit(StructureHandle.control2, g.h2));
      }
    }
    final pin = mainPinHandle();
    if (pin != null) out.add(pin);
    return out;
  }

  /// Ziehpunkt am einzeln ausgewählten Hauptzweig (Referenz: kleines
  /// Dreieck; schwarz = frei positioniert).
  HandleHit? mainPinHandle() {
    if (_doc.selection.length != 1 || _doc.editingId != null) return null;
    final b = _c.layout[_doc.selection.single];
    if (b == null || b.kind != TopicKind.main) return null;
    return HandleHit(StructureHandle.mainPin, mainPinCenter(b));
  }

  static Offset mainPinCenter(TopicBox b) {
    final r = b.rect;
    return b.side == BranchSide.left
        ? Offset(r.right + 7, r.top - 7)
        : Offset(r.left - 7, r.top - 7);
  }

  HandleHit? hitHandle(Offset p, {double slop = 4}) {
    // Das Abhängigkeits-Symbol sitzt an der Kurvenmitte, wo im Referenz-
    // Design auch die Kontrollpunkt-Anfasser liegen: das Symbol hat Vorrang.
    final g = _relationshipId == null
        ? null
        : _c.layout.relationshipById(_relationshipId!);
    final onIcon = g != null &&
        g.relationship.dependency != null &&
        dependencyIconRect(g.mid, g.p0, g.p3).inflate(3).contains(p);
    for (final h in handles().reversed) {
      if (onIcon &&
          (h.handle == StructureHandle.control1 ||
              h.handle == StructureHandle.control2)) {
        continue;
      }
      if ((h.center - p).distance <= 6 + slop) return h;
    }
    return null;
  }

  void beginDrag(HandleHit h, Offset p, {String? ownerId}) {
    final owner = ownerId ??
        (h.handle == StructureHandle.mainPin
            ? _doc.selection.single
            : _relationshipId!);
    drag = HandleDrag(h.handle, owner, p)..pointer = p;
    _c.refresh();
  }

  void updateDrag(Offset p) {
    final d = drag;
    if (d == null) return;
    d.pointer = p;
    if (d.handle == StructureHandle.start || d.handle == StructureHandle.end) {
      final hit = _c.layout.hitTest(p, slop: 4);
      d.retargetId = hit?.id;
    }
    _c.refresh();
  }

  void cancelDrag() {
    if (drag == null) return;
    drag = null;
    _c.refresh();
  }

  /// Vorschau der gerade gezogenen Verbindung (null = keine).
  RelationshipGeometry? previewRelationship() {
    final d = drag;
    if (d == null || d.handle == StructureHandle.mainPin) return null;
    final g = _c.layout.relationshipById(d.ownerId);
    if (g == null) return null;
    switch (d.handle) {
      case StructureHandle.control1:
        return _geometry(g, c1: d.pointer);
      case StructureHandle.control2:
        return _geometry(g, c2: d.pointer);
      case StructureHandle.start:
        final t = d.retargetId == null ? null : _c.layout[d.retargetId!];
        return _geometry(g,
            p0: t == null ? d.pointer : rectEdgePoint(t.rect.inflate(3), g.c1));
      case StructureHandle.end:
        final t = d.retargetId == null ? null : _c.layout[d.retargetId!];
        return _geometry(g,
            p3: t == null ? d.pointer : rectEdgePoint(t.rect.inflate(5), g.c2));
      case StructureHandle.mainPin:
        return null;
    }
  }

  RelationshipGeometry _geometry(RelationshipGeometry g,
      {Offset? p0, Offset? c1, Offset? c2, Offset? p3}) {
    if (g.endRelative) {
      // Referenz-Design: gezogen wird der Anfasser (Scheitel der Kurve).
      final h1 = c1 ?? g.h1, h2 = c2 ?? g.h2;
      final a = p0 ??
          (c1 != null && g.shape != RelationshipLineShape.rightAngle
              ? rectEdgePoint(_rectOf(g.relationship.fromId, 0), c1)
              : g.p0);
      final b = p3 ??
          (c2 != null && g.shape != RelationshipLineShape.rightAngle
              ? rectEdgePoint(_rectOf(g.relationship.toId, 1.5), c2)
              : g.p3);
      return RelationshipGeometry.ref(
        relationship: g.relationship,
        p0: a,
        handle1: p0 != null ? a + (g.h1 - g.p0) : h1,
        handle2: p3 != null ? b + (g.h2 - g.p3) : h2,
        p3: b,
        shape: g.shape,
        fromCenter: g.fromCenter,
        toCenter: g.toCenter,
      );
    }
    return RelationshipGeometry(
        relationship: g.relationship,
        p0: p0 ?? (c1 != null && g.shape != RelationshipLineShape.rightAngle
            ? rectEdgePoint(_rectOf(g.relationship.fromId), c1)
            : g.p0),
        c1: c1 ?? g.c1,
        c2: c2 ?? g.c2,
        p3: p3 ?? (c2 != null && g.shape != RelationshipLineShape.rightAngle
            ? rectEdgePoint(_rectOf(g.relationship.toId), c2)
            : g.p3),
        shape: g.shape,
        fromCenter: g.fromCenter,
        toCenter: g.toCenter,
      );
  }

  Rect _rectOf(String id, [double? gap]) {
    final b = _c.layout[id];
    if (b == null) return Rect.zero;
    // Referenz-Design: Endpunkte an der Form (wie das Layout).
    return gap != null ? b.shapeRect.inflate(gap) : b.rect.inflate(4);
  }

  /// Vorschau-Rechteck des frei verschobenen Hauptzweigs.
  Rect? previewMainRect() {
    final d = drag;
    if (d == null || d.handle != StructureHandle.mainPin) return null;
    final b = _c.layout[d.ownerId];
    if (b == null) return null;
    return b.rect.shift(d.pointer - d.start);
  }

  /// Beendet das Ziehen und schreibt das Ergebnis ins Modell.
  void finishDrag() {
    final d = drag;
    drag = null;
    if (d == null) return;
    if ((d.pointer - d.start).distance < 2) {
      _c.refresh();
      return;
    }
    switch (d.handle) {
      case StructureHandle.mainPin:
        _pinMainTopic(d.ownerId, d.pointer - d.start);
      case StructureHandle.control1:
      case StructureHandle.control2:
        _moveControl(d);
      case StructureHandle.start:
      case StructureHandle.end:
        _retarget(d);
    }
    _c.refresh();
  }

  void _pinMainTopic(String id, Offset delta) {
    final b = _c.layout[id];
    final root = _c.layout[_doc.map.root.id];
    final t = _doc.findById(id);
    if (b == null || root == null || t == null) return;
    final moved = b.rect.shift(delta);
    // Offset-Punkt wie die Referenz: [LayoutEngine.mainPinInsetMm] vor der
    // inneren Kante, auf der Unterkante; Seite nach Lage zur Mitte.
    final right = moved.center.dx >= root.rect.center.dx;
    final inset = LayoutEngine.mainPinInsetMm * _mm;
    final anchor = Offset(
      right ? moved.left - inset : moved.right + inset,
      moved.bottom,
    );
    final off = (anchor - root.rect.center) / _mm;
    _doc.mutate('Zweig frei positionieren', () {
      t
        ..offsetX = _round(right ? math.max(off.dx, 0.5) : math.min(off.dx, -0.5))
        ..offsetY = _round(off.dy)
        ..offsetPinned = true;
    });
  }

  void _moveControl(HandleDrag d) {
    final g = _c.layout.relationshipById(d.ownerId);
    if (g == null) return;
    final r = g.relationship;
    final c1 = d.handle == StructureHandle.control1 ? d.pointer : g.h1;
    final c2 = d.handle == StructureHandle.control2 ? d.pointer : g.h2;
    // Referenz-Design: Kontrollpunkt ab dem Endpunkt, dessen Lage von der
    // Richtung des Kontrollpunkts abhängt – zweimal nachrechnen genügt.
    Offset fromEnd(Offset h, Offset center, Offset end, String id, double gap) {
      var e = end;
      for (var i = 0; i < 2; i++) {
        e = rectEdgePoint(_rectOf(id, gap), center + (h - e));
      }
      return h - e;
    }

    final o1 = g.endRelative
        ? fromEnd(c1, g.fromCenter, g.p0, r.fromId, 0)
        : c1 - g.fromCenter;
    final o2 = g.endRelative
        ? fromEnd(c2, g.toCenter, g.p3, r.toId, 1.5)
        : c2 - g.toCenter;
    _doc.mutate('Verbindung formen', () {
      final m = _find(r.id);
      if (m == null) return;
      m
        ..control1 = _mmPoint(o1 / _mm)
        ..control2 = _mmPoint(o2 / _mm)
        ..autoRoute = false;
    });
  }

  void _retarget(HandleDrag d) {
    final target = d.retargetId;
    final g = _c.layout.relationshipById(d.ownerId);
    if (target == null || g == null) return;
    final r = g.relationship;
    final isStart = d.handle == StructureHandle.start;
    final other = isStart ? r.toId : r.fromId;
    if (target == other || target == (isStart ? r.fromId : r.toId)) return;
    _doc.mutate('Verbindung umhängen', () {
      final m = _find(r.id);
      if (m == null) return;
      if (isStart) {
        m.fromId = target;
      } else {
        m.toId = target;
      }
      // Kontrollpunkte gehören zum alten Thema – neu berechnen lassen.
      m.autoRoute = true;
    });
  }

  Relationship? _find(String id) {
    for (final r in _doc.map.relationships) {
      if (r.id == id) return r;
    }
    return null;
  }

  static double _round(double v) => (v * 10).roundToDouble() / 10;
  static MmPoint _mmPoint(Offset o) => MmPoint(_round(o.dx), _round(o.dy));

  // ------------------------------------------------------------ Beschriftung

  /// Verbindung, deren Beschriftung gerade inline bearbeitet wird.
  String? editingLabelId;

  void beginLabelEdit(String relationshipId) {
    // Die Beschriftung einer Aufgaben-Abhängigkeit ist ihr Symbol
    // (Referenz: leeres Thema mit DependencyIcon) – kein Text.
    if (_find(relationshipId)?.dependency != null) return;
    editingLabelId = relationshipId;
    _c.refresh();
  }

  void commitLabel(String text) {
    final id = editingLabelId;
    editingLabelId = null;
    final r = id == null ? null : _find(id);
    if (r != null && r.label != text.trim()) {
      _doc.mutate('Beschriftung', () => r.label = text.trim());
    }
    _c.refresh();
  }

  void cancelLabel() {
    editingLabelId = null;
    _c.refresh();
  }

  // ------------------------------------------------------------ Klick-Hook

  /// Übernimmt Klicks auf Zweige (z. B. „Format übertragen"). Liefert true,
  /// wenn der Klick verbraucht ist. Von der Format-Funktion gesetzt.
  static bool Function(MapCanvasController c, String topicId)? topicClickHook;

  /// Mauszeiger-Hinweis „Pinsel" über Zweigen.
  static bool Function(MapCanvasController c)? brushCursorHook;

  /// Esc auf der Fläche (z. B. Pinsel beenden). Liefert true, wenn verbraucht.
  static bool Function(MapCanvasController c)? escapeHook;

  bool topicClickOverride(String topicId) =>
      topicClickHook?.call(_c, topicId) ?? false;
  bool get brushCursor => brushCursorHook?.call(_c) ?? false;

  /// Kontextmenü für Verbindungen/Umrandungen (von der Struktur-Funktion
  /// gesetzt): BuildContext, globale Position, Fläche.
  static void Function(
    BuildContext context,
    Offset globalPosition,
    MapCanvasController controller,
  )? objectMenu;
}
