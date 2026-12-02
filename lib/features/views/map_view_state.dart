// Ansichtszustand einer geöffneten Map: „Zweig allein einblenden"
// (Drill-down mit Brotkrumen) und die Treffer-Markierungen von Filter und
// Suche. Hängt sich über die Hooks des `MapCanvasController` in die Fläche
// (Projektion, Deckkraft, Overlay) und wird von der Gliederung genauso
// gelesen. Eine Instanz pro `OpenMap` ([MapViewState.of]).

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../canvas/canvas_controller.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../layout/map_layout.dart';
import '../../model/mind_map.dart';
import '../shell/workspace.dart';
import 'projection.dart';

/// Deckkraft abgeblendeter Zweige (Filter „Abblenden").
const kFadedOpacity = 0.26;

class MapViewState extends ChangeNotifier {
  MapViewState._(this.tab) {
    canvas
      ..projection = project
      ..opacityOf = opacityOf
      ..overlays.add(_paintMarks)
      ..overlays.add(_paintSlideIcons);
    doc.addListener(_onDocument);
  }

  static final Expando<MapViewState> _states = Expando('MapViewState');

  /// Zustand der Map [tab] (wird beim ersten Zugriff angelegt).
  static MapViewState of(OpenMap tab) => _states[tab] ??= MapViewState._(tab);

  final OpenMap tab;
  MapDocument get doc => tab.document;
  MapCanvasController get canvas => tab.canvas;

  // ------------------------------------------------------------ Drill-down

  final List<String> _drill = [];

  /// Thema, das gerade allein eingeblendet ist (F4), sonst null.
  String? get drillRootId {
    while (_drill.isNotEmpty && doc.findById(_drill.last) == null) {
      _drill.removeLast();
    }
    return _drill.isEmpty ? null : _drill.last;
  }

  bool get isDrilled => drillRootId != null;

  /// Weg Hauptthema → allein eingeblendeter Zweig (für die Brotkrumen).
  List<Topic> get breadcrumb {
    final id = drillRootId;
    return id == null ? const [] : pathTo(doc.map, id);
  }

  /// „Zweig allein einblenden": [id] wird zum Hauptthema der Ansicht.
  void showBranchAlone(String id) {
    final t = doc.findById(id);
    if (t == null || doc.isRoot(t) || drillRootId == id) return;
    _drill.add(id);
    _afterDrill(select: id);
  }

  /// „Eine Ebene höher einblenden".
  void showLevelUp() {
    final id = drillRootId;
    if (id == null) return;
    final t = doc.findById(id)!;
    final parent = doc.parentOf(t) ?? doc.calloutOwnerOf(t);
    _drill.clear();
    if (parent != null && !doc.isRoot(parent)) _drill.add(parent.id);
    _afterDrill(select: id);
  }

  /// „Andere Zweige einblenden" (Drill-down beenden).
  void showOtherBranches() {
    if (_drill.isEmpty) return;
    final last = drillRootId;
    _drill.clear();
    _afterDrill(select: last);
  }

  /// Springt in den Brotkrumen auf [id] (Hauptthema = alles zeigen).
  void drillTo(String id) {
    final t = doc.findById(id);
    if (t == null) return;
    _drill.clear();
    if (!doc.isRoot(t)) _drill.add(id);
    _afterDrill(select: id);
  }

  void _afterDrill({String? select}) {
    canvas.invalidateLayout();
    if (select != null && doc.findById(select) != null) {
      canvas.suppressReveal = true;
      doc.select(select);
      canvas.suppressReveal = false;
    }
    if (canvas.viewport.hasSize) _fitReadable();
    notifyListeners();
  }

  /// Einpassen, aber lesbar bleiben (Handy): wäre die Ansicht dafür zu
  /// klein, lesbar zoomen und auf das (neue) Hauptthema zentrieren.
  void _fitReadable() {
    canvas.fitToView();
    final readable = canvas.isPhoneViewport
        ? MapCanvasController.phoneReadableScale
        : 0.7;
    if (canvas.viewport.scale >= readable) return;
    canvas.readableView(drillRootId ?? doc.map.root.id, scale: readable);
  }

  // ------------------------------------------------------------ Projektion

  /// Map, wie die Map-Fläche sie zeigt (Filter + Drill-down + ausgeblendete
  /// Elementklassen aus „Ein-/Ausblenden").
  MindMap project(MindMap map) =>
      projectMap(map, rootId: drillRootId, elements: map.views.visibility);

  /// Map der aktuellen Ansicht (für Gliederung und Planung – dort gilt
  /// „Ein-/Ausblenden" der Map-Ansicht nicht, wie in der Referenz).
  MindMap get projected => projectMap(doc.map, rootId: drillRootId);

  double opacityOf(String id) {
    if (presentationOpacity != null) return presentationOpacity!(id);
    final t = doc.findById(id);
    return t != null && t.faded ? kFadedOpacity : 1;
  }

  /// Von der Präsentation gesetzt (Fokus auf einen Zweig), sonst null.
  double Function(String id)? presentationOpacity;

  // ------------------------------------------------------------ Markierungen

  Set<String> _filterMatches = const {};
  Set<String> _searchHits = const {};
  String? _searchCurrent;

  /// Treffer des aktiven Filters (hervorgehoben).
  Set<String> get filterMatches => _filterMatches;
  Set<String> get searchHits => _searchHits;
  String? get searchCurrent => _searchCurrent;

  void setFilterMatches(Set<String> ids) {
    if (setEquals(ids, _filterMatches)) return;
    _filterMatches = ids;
    canvas.repaint();
    notifyListeners();
  }

  void setSearchMarks(Set<String> hits, String? current) {
    if (setEquals(hits, _searchHits) && current == _searchCurrent) return;
    _searchHits = hits;
    _searchCurrent = current;
    canvas.repaint();
    notifyListeners();
  }

  void _paintMarks(Canvas canvas, MapLayout layout, double scale) {
    if (_filterMatches.isEmpty && _searchHits.isEmpty) return;
    const accent = AreoleColors.signal;
    // Filtertreffer: dezenter Punkt an der Ecke (wie ein Badge), damit
    // viele Treffer die Map nicht mit Rahmen überladen.
    final dotR = math.max(3.2, 2.6 / scale);
    for (final id in _filterMatches) {
      final b = layout[id];
      if (b == null || _searchHits.contains(id)) continue;
      final c = b.rect.topRight + Offset(-dotR * 0.2, dotR * 0.2);
      canvas.drawCircle(
        c,
        dotR + 1.4,
        Paint()..color = const Color(0xFFFFFFFF),
      );
      canvas.drawCircle(c, dotR, Paint()..color = accent);
    }
    for (final id in _searchHits) {
      final b = layout[id];
      if (b == null) continue;
      final current = id == _searchCurrent;
      final r = _ring(b, current ? 6 : 5);
      if (current) {
        canvas.drawRRect(
          r.inflate(3),
          Paint()
            ..color = accent.withValues(alpha: 0.22)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6,
        );
      }
      canvas.drawRRect(
        r,
        Paint()
          ..color = accent.withValues(alpha: current ? 1 : 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = current
              ? math.max(2.4, 2 / scale)
              : math.max(1.2, 1 / scale),
      );
    }
  }

  /// Folien-Symbol an Zweigen mit Folien (Referenz 17: kleines
  /// Präsentations-Symbol, bei mehreren Folien gestapelt). Ausblendbar über
  /// „Ein-/Ausblenden ▸ Folien-Symbole".
  void _paintSlideIcons(Canvas canvas, MapLayout layout, double scale) {
    final map = doc.map;
    final slides = map.views.slides;
    if (slides.isEmpty ||
        map.views.visibility.isHidden(MapElementClass.slideIcons)) {
      return;
    }
    final counts = <String, int>{};
    for (final s in slides) {
      final id = s.topicId ?? map.root.id;
      counts[id] = (counts[id] ?? 0) + 1;
    }
    for (final e in counts.entries) {
      final b = layout[e.key];
      if (b == null) continue;
      final r = b.shapeRect;
      const w = 13.0, h = 9.5;
      final origin = Offset(r.left - w * 0.35, r.top - h * 0.7);
      for (var i = math.min(e.value, 2) - 1; i >= 0; i--) {
        final o = origin + Offset(i * 2.5, -i * 2.5);
        final rect = RRect.fromRectAndRadius(
          o & const Size(w, h),
          const Radius.circular(1.6),
        );
        canvas.drawRRect(rect, Paint()..color = const Color(0xFFFFFFFF));
        canvas.drawRRect(
          rect,
          Paint()
            ..color = AreoleColors.signal
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1,
        );
      }
      // Bildschirm-Symbol: kleines Dreieck („abspielen").
      final c = origin + const Offset(w / 2, h / 2);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx - 2, c.dy - 2.6)
          ..lineTo(c.dx + 2.8, c.dy)
          ..lineTo(c.dx - 2, c.dy + 2.6)
          ..close(),
        Paint()..color = AreoleColors.signal,
      );
    }
  }

  static RRect _ring(TopicBox b, double pad) {
    final r = b.rect.inflate(pad);
    return RRect.fromRectAndRadius(
      r,
      Radius.circular(math.min(12, r.height / 2)),
    );
  }

  // ------------------------------------------------------------ Dokument

  void _onDocument() {
    // Gelöschte Themen aus Markierungen und Drill-down entfernen.
    final before = _drill.length;
    drillRootId;
    if (_drill.length != before) {
      canvas.invalidateLayout();
      notifyListeners();
    }
  }
}
