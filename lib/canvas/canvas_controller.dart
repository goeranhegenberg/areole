// Zustand einer Map-Fläche: Layout (aus dem Dokument berechnet), Sichtfenster
// und flüchtiger Interaktionszustand (Hover, Drag-Vorschau, Rahmen-Auswahl,
// Austreiben-Animation). Eine Instanz pro geöffneter Map.

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart' show BuildContext, RenderBox;

import '../design/icons/task_markers.dart';

import '../design/areole_theme.dart';
import '../document/map_document.dart';
import '../layout/layout_config.dart';
import '../layout/layout_engine.dart';
import '../layout/map_layout.dart';
import '../layout/text_measurer.dart';
import '../model/mind_map.dart';
import '../model/task_rollup.dart';
import 'drag_drop.dart';
import 'map_painter.dart' show TopicImageResolver;
import 'map_design.dart';
import 'quick_add.dart';
import 'structure_state.dart';
import 'viewport.dart';

/// Zeichnet zusätzlich über die Themen (Map-Koordinaten), z. B. Such- oder
/// Filtertreffer aus `lib/features/`.
typedef MapOverlayPainter = void Function(
  Canvas canvas,
  MapLayout layout,
  double scale,
);

class MapCanvasController extends ChangeNotifier {
  MapCanvasController({
    required this.document,
    TextMeasurer? measurer,
    LayoutConfig config = const LayoutConfig(),
  }) : engine = LayoutEngine(
         measurer: measurer ?? PainterTextMeasurer(),
         config: config,
       ) {
    document.addListener(_onDocument);
    _lastPrimary = document.primaryId;
  }

  final MapDocument document;
  final LayoutEngine engine;
  final CanvasViewport viewport = CanvasViewport();

  MapLayout _layout = MapLayout.empty;
  int _layoutRevision = -1;
  MindMapIdentity? _layoutMap;

  /// Projektion/Ansichtsfilter, mit denen das Layout berechnet wurde (eine
  /// neue Projektion = neues Layout, auch ohne Dokumentänderung).
  Object? _layoutProjection;
  Object? _layoutViewFilter;

  /// Projektion hat das Layout geändert → nach dem Bild neu einpassen, falls
  /// die Ansicht gerade eingepasst ist ([maintainFit]).
  bool _projectionChanged = false;

  /// Dauer der letzten Layout-Berechnung (Statusleiste / Tests).
  Duration lastLayoutDuration = Duration.zero;

  /// Wachstums-Animation neuer Themen (abschaltbar, Konzept §1.3).
  bool sproutEnabled = true;
  bool showGrid = true;

  /// Ein-/Ausklapp-Kreise „−" an aufgeklappten Zweigen zeichnen (Bild-Export
  /// und Vorschau: aus – wie der Referenz-Export; eingeklappte Zweige zeigen
  /// ihre Zahl immer).
  bool showCollapseButtons = true;

  /// Bildpunkte je logischem Pixel beim Zeichnen (Bild-Export mit
  /// `pixelRatio`): Haarlinien der Referenz bleiben 1 Bildpunkt breit.
  double lineDeviceScale = 1;

  /// Bildpunkte je logischem Pixel des Bildschirms (setzt [MapCanvas] aus
  /// `MediaQuery.devicePixelRatio`). Haarlinien werden beim Herauszoomen
  /// dünner, aber nie dünner als ein Bildpunkt ([hairlineWidth]).
  double screenPixelRatio = 1;

  /// Screenshot-Vergleiche: [screenPixelRatio] nicht aus dem Bildschirm
  /// übernehmen.
  bool debugKeepScreenPixelRatio = false;

  /// Breite der Haarlinien (Ränder, Linien im Referenz-Design) in
  /// Map-Einheiten bei Zoom [scale]: bei 100 % ein logisches Pixel, kleiner
  /// gezoomt mit dem Zoom schmaler, mindestens ein Bildpunkt. Bei 1 Bildpunkt
  /// je Pixel (PC, Export) also immer genau 1 Bildpunkt.
  double hairlineWidth(double scale) {
    final minLogical = 1 / screenPixelRatio;
    final logical = scale.clamp(minLogical, 1.0);
    return logical / (scale * lineDeviceScale);
  }

  /// Unterdrückt das automatische Scrollen zur Auswahl (bei Mausklicks).
  bool suppressReveal = false;

  /// Zeigt diese Fläche den Inline-Editor? Bei geteiltem Fenster (zwei
  /// Flächen derselben Map) nur die zuletzt benutzte.
  bool showsEditor = true;

  bool _fitted = false;
  String? _lastPrimary;

  // ------------------------------------------------------------ Ansichts-Hooks
  // (Filter, Drill-down, Suche, Präsentation – `lib/features/views` u. a.)

  /// Liefert die Map, die tatsächlich gelayoutet wird (gefiltert, nur ein
  /// Zweig …). null = Dokument-Map unverändert. Nach Änderung der Regeln
  /// [invalidateLayout] aufrufen.
  MindMap Function(MindMap map)? projection;

  /// Deckkraft je Thema (Abblenden), null = voll sichtbar.
  double Function(String topicId)? opacityOf;

  /// Ebenen über den Themen (Treffer-Markierungen).
  final List<MapOverlayPainter> overlays = [];

  /// Erzwingt ein neues Layout (z. B. nach Wechsel der [projection]).
  void invalidateLayout() {
    _layoutRevision = -1;
    _projectionChanged = true;
    notifyListeners();
  }

  /// Nur neu zeichnen (z. B. nach Änderung von [opacityOf] / [overlays]).
  void repaint() => notifyListeners();

  /// Wirksames Map-Design (aus der Datei bzw. Areole-Standard).
  MapDesign get design {
    final m = MindMapIdentity(document.map);
    if (_designRevision != document.revision || _designMap != m) {
      _design = resolveDesign(document.map);
      _designRevision = document.revision;
      _designMap = m;
    }
    return _design;
  }

  MapDesign _design = MapDesigns.intsode;
  int _designRevision = -1;
  MindMapIdentity? _designMap;

  /// Auswahl/Werkzeuge für Verbindungen, Umrandungen, Ziehpunkte.
  late final StructureState structure = StructureState(this);

  MapLayout get layout {
    final m = MindMapIdentity(document.map);
    if (_layoutProjection != projection || _layoutViewFilter != _viewFilter) {
      _layoutProjection = projection;
      _layoutViewFilter = _viewFilter;
      _layoutRevision = -1;
      _projectionChanged = true;
    }
    if (_layoutRevision != document.revision || _layoutMap != m) {
      final sw = Stopwatch()..start();
      engine.style = design.layout;
      // Erst Ansichts-Projektion (Filter/Drill-down), dann Abhak-Filter.
      final projected = projection?.call(document.map) ?? document.map;
      _layout = engine.layout(_viewFilter?.call(projected) ?? projected);
      lastLayoutDuration = sw.elapsed;
      _layoutRevision = document.revision;
      _layoutMap = m;
    }
    return _layout;
  }

  double get mmPerPx => 1 / engine.config.mmToPx;

  // ------------------------------------------------------------ Erweiterungen

  MindMap Function(MindMap map)? _viewFilter;

  /// Ansichtsfilter: liefert die anzuzeigende Map (z. B. Abhak-Modus „nur
  /// Offenes"), ändert nie das Dokument. null = ganze Map.
  MindMap Function(MindMap map)? get viewFilter => _viewFilter;
  set viewFilter(MindMap Function(MindMap map)? f) {
    _viewFilter = f;
    _layoutRevision = -1;
    _projectionChanged = true;
    notifyListeners();
  }

  /// Fängt Tippen/Klicken auf ein Thema ab (Abhak-Modus). Ist er gesetzt,
  /// wählt ein Tippen nicht aus, sondern ruft ihn mit der Themen-ID auf;
  /// Ziehen verschiebt weiterhin die Ansicht.
  void Function(String topicId)? tapInterceptor;

  /// Zusätzlicher Treffer-Rand in Map-Pixeln (Abhak-Modus: große Flächen).
  double extraHitSlop = 0;

  /// Zeichnet nach jedem Thema darüber (z. B. Abhak-Modus).
  void Function(Canvas canvas, TopicBox box, AreolePalette palette)?
  topicDecorator;

  /// Fortschritts-Rollup als Ring an Elternzweigen (Referenz:
  /// „Fortschritt berechnen", nur Anzeige) – in allen Designs.
  bool get showRollup => engine.showRollup;
  set showRollup(bool v) {
    if (v == engine.showRollup) return;
    engine
      ..showRollup = v
      ..clearCache();
    invalidateLayout();
  }

  TaskRollup? _rollup;
  int _rollupRevision = -1;
  MindMapIdentity? _rollupMap;

  /// Rollup der echten Map (unabhängig vom Ansichtsfilter), pro Revision.
  TaskRollup get rollup {
    final m = MindMapIdentity(document.map);
    if (_rollup == null ||
        _rollupRevision != document.revision ||
        _rollupMap != m) {
      _rollup = TaskRollup.of(document.map);
      _rollupRevision = document.revision;
      _rollupMap = m;
    }
    return _rollup!;
  }

  /// Angezeigter Fortschritt eines Themas (Rollup, sonst eigener Wert) und
  /// ob er berechnet ist.
  (int?, bool) displayedProgress(Topic t) =>
      rollup.displayed(t, show: showRollup);

  /// Neu zeichnen ohne Dokumentänderung (Struktur-Werkzeuge, Vorschau).
  void refresh() => notifyListeners();

  /// Setzt die sichtbare Fläche dieser Map (falls vorhanden).
  VoidCallback? focusRequester;

  /// Tastaturfokus zurück auf die Map (z. B. nach dem Schließen einer Leiste).
  void requestFocus() => focusRequester?.call();

  /// Render-Box der sichtbaren Fläche (für [CanvasObstacle]).
  RenderBox? Function()? canvasBox;

  void _onDocument() {
    structure.onDocumentChanged();
    if (sproutEnabled) {
      final fresh = document.takeFreshTopics();
      for (final id in fresh) {
        _sprouts[id] = 0;
      }
    } else {
      document.takeFreshTopics();
    }
    final p = document.primaryId;
    if (p != _lastPrimary) {
      _lastPrimary = p;
      if (p != null && !suppressReveal) revealTopic(p);
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ Ansicht

  /// Beim ersten bekannten Viewport-Maß einpassen.
  void ensureInitialFit() {
    if (_fitted || !viewport.hasSize) return;
    _fitted = true;
    initialView();
  }

  /// Kleinster Zoom, bei dem Zweigtexte auf dem Handy noch lesbar sind
  /// (Unterzweig 10 pt ≈ 7,5 logische px).
  static const phoneReadableScale = 0.56;

  /// Handy: schmal (hochkant) oder sehr niedrig (quer).
  bool get isPhoneViewport =>
      viewport.size.width < 600 || viewport.size.height < 420;
  bool get _phone => isPhoneViewport;

  /// Startansicht: ganze Map einpassen (wie das Referenzprogramm beim
  /// Öffnen). Auf dem Handy nur, wenn sie dabei lesbar bleibt – sonst
  /// [phoneReadableScale] und das Hauptthema samt erster Ebene im Blick
  /// ([readableView]).
  void initialView() {
    _fit();
    _userFit = false;
    if (!_phone || viewport.scale >= phoneReadableScale) return;
    readableView(document.map.root.id);
  }

  /// Lesbare Ansicht um [rootId] (Hauptthema bzw. Drill-down-Thema) mit
  /// seinen direkten Unterzweigen: je Achse die ganze Map zentrieren, wenn sie
  /// passt, sonst die erste Ebene, sonst das Thema selbst – ohne leeren Rand
  /// jenseits der Map, nichts unter schwebenden Leisten.
  void readableView(String rootId, {double scale = phoneReadableScale}) {
    final root = layout[rootId];
    if (root == null) return;
    final s = scale;
    final b = layout.bounds;
    var focus = root.rect;
    for (final box in layout.boxes.values) {
      if (box.parentId == rootId) focus = focus.expandToInclude(box.rect);
    }
    final free = fitPadding.deflateRect(Offset.zero & viewport.size);
    // Je Achse: Versatz für die Spanne [lo, hi] der ganzen Map, der ersten
    // Ebene bzw. des Themas (Map-Einheiten) im freien Bereich [fLo, fHi].
    double axis(List<(double, double)> spans, double fLo, double fHi) {
      final (bLo, bHi) = spans.first;
      double center((double, double) span) =>
          (fLo + fHi) / 2 - (span.$1 + span.$2) / 2 * s;
      final fit = spans.firstWhere(
        (sp) => (sp.$2 - sp.$1) * s <= fHi - fLo,
        orElse: () => spans.last,
      );
      var o = center(fit);
      if (fit == spans.first) return o;
      // Kein leerer Rand: die Map-Kante nicht ins Bild ziehen.
      if (bLo * s + o > fLo) o = fLo - bLo * s;
      if (bHi * s + o < fHi) o = fHi - bHi * s;
      return o;
    }

    final r = root.rect;
    final dx = axis(
      [(b.left, b.right), (focus.left, focus.right), (r.left, r.right)],
      free.left,
      free.right,
    );
    final dy = axis(
      [(b.top, b.bottom), (focus.top, focus.bottom), (r.top, r.bottom)],
      free.top,
      free.bottom,
    );
    viewport.set(s, Offset(dx, dy));
    _rememberFit();
    _userFit = false;
  }

  /// Ganze Map einpassen – frei von schwebenden Leisten ([fitPadding]).
  void fitToView() {
    _fit();
    _userFit = true;
  }

  void _fit() {
    viewport.fit(layout.bounds, padding: fitPadding, maxFitScale: 1.0);
    _rememberFit();
  }

  /// Zuletzt ausdrücklich eingepasst ([fitToView]) statt Startansicht –
  /// [maintainFit] stellt dieselbe Art wieder her.
  bool _userFit = false;

  // ------------------------------------------------------------ Schwebende Leisten

  /// Leisten über der Fläche (Filter-, Such-, Abhak-Kopfzeile, Zoom …) in
  /// Flächen-Koordinaten; Einpassen hält diese Bereiche frei.
  final Map<Object, Rect> _obstacles = {};

  /// Gemeldete Leisten (Flächen-Koordinaten).
  Iterable<Rect> get obstacles => _obstacles.values;

  /// Grundabstand beim Einpassen.
  static const fitMargin = 56.0;

  /// Grundabstand beim Einpassen auf dem Handy: die Fläche ist knapp, die Map
  /// soll sie fast ganz füllen.
  static const phoneFitMargin = 10.0;

  /// Meldet eine schwebende Leiste ([rect] in Flächen-Koordinaten, null =
  /// entfernt). Ist die Ansicht gerade eingepasst, wird neu eingepasst.
  void setObstacle(Object key, Rect? rect) {
    if (_disposed) return;
    final old = _obstacles[key];
    if (rect == null ? old == null : old == rect) return;
    final before = fitPadding;
    if (rect == null) {
      _obstacles.remove(key);
    } else {
      _obstacles[key] = rect;
    }
    if (fitPadding == before) return;
    // Erst nach dem Bild einpassen (Meldungen kommen auch beim Abbau).
    _obstaclesChanged = true;
    if (_refitScheduled) return;
    _refitScheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _refitScheduled = false;
        if (!_disposed) maintainFit();
      })
      ..ensureVisualUpdate();
  }

  bool _obstaclesChanged = false;

  /// Neue Größe der Fläche (Seitenleiste fährt ein, Fenstergröße): eine
  /// eingepasste Ansicht bleibt eingepasst.
  void setViewportSize(Size size) {
    if (viewport.size == size) return;
    // Beim Bearbeiten (Bildschirmtastatur) nicht neu einpassen.
    final wasFitted =
        viewport.hasSize && isFitted && document.editingId == null;
    viewport.size = size;
    if (wasFitted) _obstaclesChanged = true;
  }
  bool _refitScheduled = false;
  bool _disposed = false;

  /// Abstände fürs Einpassen: Grundabstand, oben/unten bzw. links/rechts
  /// zusätzlich bis hinter jede schwebende Leiste.
  EdgeInsets get fitPadding {
    if (!viewport.hasSize) return const EdgeInsets.all(fitMargin);
    final size = viewport.size;
    final m = _phone ? phoneFitMargin : fitMargin;
    var l = m, t = m, r = m, b = m;
    for (final o in _obstacles.values) {
      final rect = o.intersect(Offset.zero & size);
      if (rect.isEmpty) continue;
      const gap = 16.0;
      if (rect.height > size.height * 0.6) {
        // Hohe Leiste am Rand (Seitenliste): links oder rechts freihalten.
        if (rect.center.dx < size.width / 2) {
          l = math.max(l, rect.right + gap);
        } else {
          r = math.max(r, size.width - rect.left + gap);
        }
      } else if (rect.center.dy < size.height / 2) {
        t = math.max(t, rect.bottom + gap);
      } else {
        b = math.max(b, size.height - rect.top + gap);
      }
    }
    // Nie mehr als die halbe Fläche für Leisten opfern.
    t = math.min(t, size.height * 0.4);
    b = math.min(b, size.height * 0.4);
    l = math.min(l, size.width * 0.4);
    r = math.min(r, size.width * 0.4);
    return EdgeInsets.fromLTRB(l, t, r, b);
  }

  double? _fitScale;
  Offset? _fitOffset;
  int? _fitRevision;

  void _rememberFit() {
    _fitScale = viewport.scale;
    _fitOffset = viewport.offset;
    _fitRevision = document.revision;
  }

  /// Ansicht ist noch genau so eingepasst (weder verschoben/gezoomt noch die
  /// Map bearbeitet).
  bool get isFitted =>
      _fitScale == viewport.scale &&
      _fitOffset == viewport.offset &&
      _fitRevision == document.revision;

  /// Nach jedem Bild: hat eine Projektion (Filter aus der Datei, Drill-down,
  /// „nur Offenes") das Layout geändert, bleibt eine eingepasste Ansicht
  /// eingepasst.
  void maintainFit() {
    if (!_projectionChanged && !_obstaclesChanged) return;
    _projectionChanged = false;
    _obstaclesChanged = false;
    if (!isFitted) return;
    // Hat jemand ausdrücklich eingepasst, bleibt es dabei; die Startansicht
    // entscheidet neu (passt die Map jetzt lesbar, wird eingepasst).
    if (_userFit) {
      fitToView();
    } else {
      initialView();
    }
  }

  void zoomIn() => viewport.setScale(_nextStep(viewport.scale, up: true));
  void zoomOut() => viewport.setScale(_nextStep(viewport.scale, up: false));
  void zoomReset() => viewport.setScale(1);

  static const zoomSteps = [
    0.1,
    0.25,
    0.33,
    0.5,
    0.67,
    0.75,
    0.9,
    1.0,
    1.25,
    1.5,
    2.0,
    3.0,
    4.0,
  ];

  double _nextStep(double s, {required bool up}) {
    if (up) {
      for (final z in zoomSteps) {
        if (z > s + 0.001) return z;
      }
      return zoomSteps.last;
    }
    for (final z in zoomSteps.reversed) {
      if (z < s - 0.001) return z;
    }
    return zoomSteps.first;
  }

  void centerOnTopic(String id) {
    final b = layout[id];
    if (b != null) viewport.centerOn(b.rect.center);
  }

  void revealTopic(String id) {
    final b = layout[id];
    if (b != null) viewport.ensureVisible(b.rect);
  }

  // ------------------------------------------------------------ Interaktion

  String? hoverId;
  String? hoverToggleId;
  DropPreview? drop;
  List<String> dragging = const [];

  /// Rahmen-Auswahl in Map-Koordinaten.
  Rect? rubberBand;

  void setHover(String? topic, String? toggle) {
    if (topic == hoverId && toggle == hoverToggleId) return;
    hoverId = topic;
    hoverToggleId = toggle;
    notifyListeners();
  }

  void startDrag(List<String> ids) {
    dragging = ids;
    notifyListeners();
  }

  void updateDrag(Offset mapPoint) {
    drop = computeDrop(layout, document, mapPoint, dragging);
    notifyListeners();
  }

  /// Beendet das Ziehen. [copy] (Strg) kopiert statt zu verschieben,
  /// [detach] (Umschalt) legt als freie Anmerkung ab – wie die Referenz.
  void finishDrag({bool apply = true, bool copy = false, bool detach = false}) {
    final d = drop;
    final ids = dragging;
    drop = null;
    dragging = const [];
    if (apply && d != null && ids.isNotEmpty) {
      final target = detach
          ? DropPreview(DropKind.floating, null, d.pointer)
          : d;
      applyDrop(
        document,
        target,
        ids,
        mmPerPx,
        copy: copy,
        detach: detach,
        layout: layout,
        relayout: () => engine.layout(document.map),
      );
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ Schnell-Hinzufügen

  /// Knöpfe am einzeln ausgewählten Thema (ab 50 % Zoom, wie die Referenz).
  List<QuickAddHandle> get quickAdds {
    if (document.selection.length != 1 ||
        document.editingId != null ||
        dragging.isNotEmpty ||
        viewport.scale < 0.5) {
      return const [];
    }
    final b = layout[document.selection.single];
    return b == null ? const [] : quickAddHandles(b);
  }

  QuickAddHandle? hitQuickAdd(Offset mapPoint, {double slop = 3}) {
    for (final h in quickAdds) {
      if ((h.center - mapPoint).distance <= QuickAddHandle.radius + slop) {
        return h;
      }
    }
    return null;
  }

  /// Führt einen Schnell-Hinzufügen-Knopf aus.
  void runQuickAdd(QuickAddHandle h) {
    switch (h.kind) {
      case QuickAdd.before:
        document.insertSibling(before: true);
      case QuickAdd.after:
        document.insertSibling();
      case QuickAdd.sub:
        document.insertSubtopic();
      case QuickAdd.parent:
        document.insertParent();
    }
  }

  void setRubberBand(Rect? r) {
    rubberBand = r;
    notifyListeners();
  }

  // ------------------------------------------------------------ Inhalte am Zweig

  /// Bilder am Zweig (Inhalts-Schicht liefert dekodierte `bin/`-Bilder).
  TopicImageResolver? imageResolver;

  /// Klick auf Notiz-/Link-/Anhang-Symbol am Zweig.
  IndicatorTapHandler? onIndicatorTap;

  /// Text der Hover-Vorschau eines Symbols (Notiz, Linkziel, Anhänge).
  IndicatorPreview? indicatorPreview;

  /// Symbol unter der Maus (Thema + Art), null = keins.
  (String, TopicIndicator)? hoverIndicator;

  void setHoverIndicator((String, TopicIndicator)? v) {
    if (v == hoverIndicator) return;
    hoverIndicator = v;
    notifyListeners();
  }

  /// Bildgröße (px) während des Ziehens am Anfasser, null = keine Vorschau.
  (String, Size)? imageResizePreview;

  void setImageResizePreview((String, Size)? v) {
    imageResizePreview = v;
    notifyListeners();
  }

  /// Anfasser zum Skalieren des Bildes am einzeln ausgewählten Zweig.
  ({String id, Rect image, Offset handle})? get imageHandle {
    if (document.selection.length != 1 ||
        document.editingId != null ||
        dragging.isNotEmpty) {
      return null;
    }
    final b = layout[document.selection.single];
    final r = b?.content.imageRect;
    if (b == null || r == null) return null;
    final abs = b.abs(r);
    return (id: b.id, image: abs, handle: abs.bottomRight);
  }

  /// Trifft [mapPoint] den Bild-Anfasser? Liefert die Themen-ID.
  String? hitImageHandle(Offset mapPoint, {double slop = 3}) {
    final h = imageHandle;
    if (h == null) return null;
    final r = 5 / viewport.scale + slop;
    return (h.handle - mapPoint).distance <= r + 2 ? h.id : null;
  }

  // ------------------------------------------------------------ Austreiben

  final Map<String, double> _sprouts = {};

  bool get hasActiveSprouts => _sprouts.isNotEmpty;

  /// Fortschritt 0..1 der Wachstums-Animation, null = keine.
  double? sproutProgress(String id) => _sprouts[id];

  /// Vom Ticker der Fläche aufgerufen.
  void advanceSprouts(double dt) {
    if (_sprouts.isEmpty) return;
    _sprouts.updateAll((_, v) => v + dt);
    _sprouts.removeWhere((_, v) => v >= 1);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    document.removeListener(_onDocument);
    viewport.dispose();
    super.dispose();
  }
}

/// Klick auf ein Symbol am Zweig ([globalPosition] für Menüs).
typedef IndicatorTapHandler = void Function(
  BuildContext context,
  String topicId,
  TopicIndicator kind,
  Offset globalPosition,
);

/// Vorschau eines Symbols: Überschrift + Text, null = keine.
typedef IndicatorPreview = ({String title, String body})? Function(
  Topic topic,
  TopicIndicator kind,
);

/// Identität der Map-Instanz (Undo tauscht das Objekt aus).
class MindMapIdentity {
  MindMapIdentity(this.map);
  final Object map;

  @override
  bool operator ==(Object other) =>
      other is MindMapIdentity && identical(other.map, map);

  @override
  int get hashCode => identityHashCode(map);
}
