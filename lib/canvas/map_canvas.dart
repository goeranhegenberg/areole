// Map-Fläche als Widget: Zeichnen + Bedienung.
//
// Maus:  Klick wählt, Strg = umschalten, Umschalt = hinzufügen; Ziehen auf
//        einem Thema = Umhängen/Umsortieren; Ziehen auf leerer Fläche = Pan,
//        mit Umschalt/Strg = Rahmen-Auswahl; Mitteltaste oder Leertaste = Pan;
//        Mausrad = scrollen, Strg+Mausrad = Zoom; Doppelklick = bearbeiten,
//        Doppelklick auf leere Fläche = freies Thema; Rechtsklick = Kontextmenü.
// Touch: Tippen wählt, Doppeltippen bearbeitet, Ziehen = Pan, Langdruck +
//        Ziehen = Thema verschieben, zwei Finger = Pinch-Zoom.
// Tastatur: Befehle kommen über [MapCanvas.onKeyEvent] (Registry der Shell);
//        druckbare Zeichen starten die Bearbeitung (wie die Referenz).

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../design/areole_theme.dart';
import '../design/platform_keys.dart';
import '../design/tokens.dart';
import '../design/icons/task_markers.dart';
import '../document/map_document.dart';
import '../layout/map_layout.dart';
import '../layout/rich_text.dart';
import '../layout/text_measurer.dart';
import '../model/mind_map.dart';
import 'canvas_controller.dart';
import 'canvas_hooks.dart';
import 'inline_rich_editor.dart';
import 'map_painter.dart';
import 'structure_state.dart';
import 'topic_look.dart';

enum _Mode {
  none,
  pendingTopic,
  pendingEmpty,

  /// Abhak-Modus: Tippen auf ein Thema, beim Loslassen ohne Bewegung abhaken.
  pendingTap,
  pan,
  dragTopic,
  rubber,
  pinch,
  resizeImage,

  /// Ziehen an einem Anfasser (Verbindung, Ziehpunkt eines Hauptzweigs).
  handle,

  /// Werkzeug „Verbindung einfügen": vom ersten Zweig zum zweiten ziehen.
  relTool,
}

/// Tastenkürzel im Inline-Editor eines Zweigs ([MapCanvas.editorShortcuts]).
class EditorShortcut {
  const EditorShortcut(this.activator, this.run);
  final SingleActivator activator;
  final void Function(EditorHookContext ctx) run;
}

/// Zustand des Inline-Editors für [EditorShortcut]s.
class EditorHookContext {
  EditorHookContext({
    required this.document,
    required this.topicId,
    required this.value,
    required this.replace,
    required this.commit,
  });

  final MapDocument document;
  final String topicId;

  /// Text und Cursor im Editor.
  final TextEditingValue value;

  /// Ersetzt Text und Cursor (geht live ins Modell wie Tippen).
  final void Function(TextEditingValue value) replace;

  /// Übernimmt die Bearbeitung und schließt den Editor.
  final VoidCallback commit;
}

class MapCanvas extends StatefulWidget {
  /// Rechtschreibprüfung des Inline-Editors (gesetzt von
  /// `lib/features/search/spell`), null = keine.
  static SpellCheckConfiguration? Function(BuildContext context)?
  editorSpellCheck;

  /// Kontextmenü des Inline-Editors (z. B. mit Rechtschreib-Vorschlägen).
  static EditableTextContextMenuBuilder? editorContextMenu;

  /// Zusätzliche Tastenkürzel im Inline-Editor (z. B. Datum einfügen,
  /// Zweig am Cursor teilen); gesetzt von Features.
  static final List<EditorShortcut> editorShortcuts = [];

  const MapCanvas({
    super.key,
    required this.controller,
    this.focusNode,
    this.onKeyEvent,
    this.onContextMenu,
    this.imageResolver,
    this.autofocus = true,
  });

  final MapCanvasController controller;
  final FocusNode? focusNode;

  /// Wird zuerst gefragt (Befehls-Registry der Shell).
  final KeyEventResult Function(KeyEvent event)? onKeyEvent;

  /// Rechtsklick / Langdruck-Menü: globale Position + Thema (oder null).
  final void Function(Offset globalPosition, TopicBox? box)? onContextMenu;
  final TopicImageResolver? imageResolver;
  final bool autofocus;

  @override
  State<MapCanvas> createState() => MapCanvasState();
}

class MapCanvasState extends State<MapCanvas>
    with SingleTickerProviderStateMixin {
  late FocusNode _focus;
  bool _ownsFocus = false;
  final TextPainterCache _texts = TextPainterCache();
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  final Map<int, Offset> _pointers = {};
  _Mode _mode = _Mode.none;
  Offset _downPos = Offset.zero;
  Offset _downMap = Offset.zero;
  String? _downTopic;
  bool _downCtrl = false;
  bool _downShift = false;
  PointerDeviceKind _downKind = PointerDeviceKind.mouse;
  DateTime _lastDownTime = DateTime.fromMillisecondsSinceEpoch(0);
  Offset _lastDownPos = Offset.zero;
  String? _lastDownTopic;
  Timer? _longPress;
  bool _longPressArmed = false;
  bool _spaceDown = false;
  bool _spacePanned = false;
  double _pinchDist = 1;
  double _pinchScale = 1;
  Offset _pinchFocalMap = Offset.zero;
  double _panZoomScale = 1;
  Set<String> _bandBase = {};

  /// Klick traf eine Verbindung/Umrandung (Auswahl bleibt beim Loslassen).
  bool _downObject = false;
  MouseCursor _cursor = SystemMouseCursors.basic;
  String? _resizeId;
  Rect _resizeStart = Rect.zero;

  /// Editor + Mini-Symbolleiste: Klicks dort gehören nicht der Fläche.
  final (GlobalKey, GlobalKey) _editorChrome = (
    GlobalKey(debugLabel: 'InlineEditor'),
    GlobalKey(debugLabel: 'InlineFormatBar'),
  );

  MapCanvasController get c => widget.controller;
  MapDocument get doc => c.document;

  @override
  void initState() {
    super.initState();
    _focus = widget.focusNode ?? FocusNode(debugLabel: 'MapCanvas');
    _ownsFocus = widget.focusNode == null;
    _ticker = createTicker(_tick);
    c.addListener(_onController);
    c.focusRequester = requestFocus;
    c.canvasBox = _canvasBox;
  }

  RenderBox? _canvasBox() {
    final ro = mounted ? context.findRenderObject() : null;
    return ro is RenderBox && ro.hasSize ? ro : null;
  }

  @override
  void didUpdateWidget(MapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onController);
      if (oldWidget.controller.focusRequester == requestFocus) {
        oldWidget.controller.focusRequester = null;
      }
      widget.controller.addListener(_onController);
      widget.controller.focusRequester = requestFocus;
      widget.controller.canvasBox = _canvasBox;
    }
  }

  @override
  void dispose() {
    c.removeListener(_onController);
    if (c.focusRequester == requestFocus) c.focusRequester = null;
    if (c.canvasBox == _canvasBox) c.canvasBox = null;
    _ticker.dispose();
    _longPress?.cancel();
    _texts.clear();
    if (_ownsFocus) _focus.dispose();
    super.dispose();
  }

  void _onController() {
    if (c.hasActiveSprouts && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
    // Editor ein-/ausblenden, Fokus zurück an die Fläche.
    if (mounted) setState(() {});
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    c.advanceSprouts(dt / 0.42);
    if (!c.hasActiveSprouts) _ticker.stop();
  }

  /// Fokus auf die Fläche (z. B. nach Dialogen).
  void requestFocus() => _focus.requestFocus();

  // ------------------------------------------------------------ Zeiger

  bool get _ctrl =>
      HardwareKeyboard.instance.isControlPressed ||
      HardwareKeyboard.instance.isMetaPressed;
  bool get _shift => HardwareKeyboard.instance.isShiftPressed;

  bool _inEditorChrome(Offset global) {
    for (final key in [_editorChrome.$1, _editorChrome.$2]) {
      final ro = key.currentContext?.findRenderObject();
      if (ro is! RenderBox || !ro.hasSize) continue;
      final local = ro.globalToLocal(global);
      if ((Offset.zero & ro.size).inflate(2).contains(local)) return true;
    }
    return false;
  }

  void _onDown(PointerDownEvent e) {
    if (doc.editingId != null && _inEditorChrome(e.position)) return;
    if (!_focus.hasFocus && doc.editingId == null) _focus.requestFocus();
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2) {
      _startPinch();
      return;
    }
    if (_pointers.length > 2) return;
    _downPos = e.localPosition;
    _downMap = c.viewport.toMap(e.localPosition);
    _downKind = e.kind;
    _downCtrl = _ctrl;
    _downShift = _shift;
    _downTopic = null;
    _downObject = false;
    _longPressArmed = false;
    final layout = c.layout;
    final touch = e.kind == PointerDeviceKind.touch;

    if (e.buttons & kSecondaryMouseButton != 0) {
      c.structure.cancelTool();
      final box = layout.hitTest(_downMap);
      if (box == null && _selectObjectAt(_downMap)) {
        StructureState.objectMenu?.call(context, e.position, c);
        _mode = _Mode.none;
        return;
      }
      if (box != null && !doc.isSelected(box.id)) {
        _select(box.id, SelectMode.replace);
      }
      // Rechtsklick auf ein Marker-Symbol: eigenes Menü (wie die Referenz).
      final markerMenu = CanvasHooks.onMarkerMenu;
      final marker = box == null ? null : _markerAt(box, _downMap, any: true);
      if (markerMenu != null && box != null && marker != null) {
        markerMenu(context, c, e.position, box, marker.$1, marker.$2);
        _mode = _Mode.none;
        return;
      }
      widget.onContextMenu?.call(e.position, box);
      _mode = _Mode.none;
      return;
    }
    if (e.buttons & kMiddleMouseButton != 0 || _spaceDown) {
      _spacePanned = _spaceDown;
      _mode = _Mode.pan;
      _setCursor(SystemMouseCursors.grabbing);
      return;
    }
    if (doc.editingId != null) doc.commitEdit();

    final st = c.structure;
    if (st.toolActive) {
      final hit = layout.hitTest(_downMap, slop: touch ? 6 : 2);
      if (hit == null) {
        st.cancelTool();
        _mode = _Mode.none;
        return;
      }
      st.toolClick(hit.id);
      _mode = st.toolActive ? _Mode.relTool : _Mode.none;
      return;
    }
    final handle = st.hitHandle(_downMap, slop: touch ? 8 : 4);
    if (handle != null) {
      st.beginDrag(handle, _downMap);
      _mode = _Mode.handle;
      _setCursor(SystemMouseCursors.grabbing);
      return;
    }
    final imgHandle = c.hitImageHandle(_downMap, slop: touch ? 8 : 3);
    if (imgHandle != null) {
      final h = c.imageHandle!;
      _resizeId = imgHandle;
      _resizeStart = h.image;
      _mode = _Mode.resizeImage;
      _setCursor(SystemMouseCursors.resizeDownRight);
      return;
    }
    // Klick auf Notiz-/Link-/Anhang-Symbol öffnet es (wie die Referenz) –
    // vor den „+"-Knöpfen, die am Rand über dem Symbol liegen können.
    final indBox = layout.hitTest(_downMap);
    final ind = indBox == null ? null : _indicatorAt(indBox, _downMap);
    if (ind != null && c.onIndicatorTap != null && !_downCtrl && !_downShift) {
      c.suppressReveal = true;
      if (!doc.isSelected(indBox!.id) || doc.selection.length > 1) {
        doc.select(indBox.id);
      }
      c.suppressReveal = false;
      c.setHoverIndicator(null);
      _mode = _Mode.none;
      c.onIndicatorTap!(context, indBox.id, ind, e.position);
      return;
    }
    final quick = c.hitQuickAdd(_downMap, slop: touch ? 6 : 3);
    if (quick != null) {
      c.runQuickAdd(quick);
      _mode = _Mode.none;
      return;
    }
    final toggle = layout.hitToggle(_downMap, slop: touch ? 6 : 2);
    if (toggle != null) {
      c.suppressReveal = true;
      // Umschalt+Klick = ganzer Zweigbaum (wie die Referenz).
      if (_downShift) {
        doc.setCollapsedDeep(toggle.id, !toggle.collapsed);
      } else {
        doc.toggleCollapsed(toggle.id);
      }
      c.suppressReveal = false;
      _mode = _Mode.none;
      return;
    }
    final box = layout.hitTest(
      _downMap,
      slop: (touch ? 6 : 0) + c.extraHitSlop,
    );
    if (c.tapInterceptor != null) {
      // Abhak-Modus: kein Auswählen, Bearbeiten oder Ziehen von Themen.
      _downTopic = box?.id;
      _mode = box != null ? _Mode.pendingTap : _Mode.pendingEmpty;
      return;
    }
    final now = DateTime.now();
    final isDouble =
        now.difference(_lastDownTime).inMilliseconds < 420 &&
        (e.localPosition - _lastDownPos).distance < 10 &&
        _lastDownTopic == box?.id;
    _lastDownTime = now;
    _lastDownPos = e.localPosition;
    _lastDownTopic = box?.id;
    if (isDouble) {
      _lastDownTime = DateTime.fromMillisecondsSinceEpoch(0);
      _mode = _Mode.none;
      if (box != null) {
        doc.beginEdit(box.id);
      } else {
        final rel = layout.hitRelationship(_downMap, tolerance: touch ? 10 : 6);
        if (rel != null && !rel.partial && rel.relationship.dependency != null) {
          // Doppelklick auf eine Abhängigkeit: Menü mit ihrem Typ.
          st.selectRelationship(rel.relationship.id);
          StructureState.objectMenu?.call(context, e.position, c);
        } else if (rel != null && !rel.partial) {
          // Doppelklick auf eine Verbindung: Beschriftung bearbeiten.
          st.selectRelationship(rel.relationship.id);
          st.beginLabelEdit(rel.relationship.id);
        } else if (layout.hitBoundary(_downMap) == null) {
          // Offset = linke untere Ecke (wie die Referenz); die neue Anmerkung
          // (Standardhöhe ≈ 10,8 mm) steht mittig auf der Klickhöhe.
          doc.insertFloatingTopic(
            offsetMm: _downMap * c.mmPerPx + const Offset(0, 5.4),
          );
        }
      }
      return;
    }

    if (box != null && st.topicClickOverride(box.id)) {
      _mode = _Mode.none;
      return;
    }
    if (box != null &&
        box.kind == TopicKind.main &&
        HardwareKeyboard.instance.isAltPressed) {
      // Alt+Ziehen = Hauptzweig frei positionieren (wie die Referenz).
      _select(box.id, SelectMode.replace);
      st.beginDrag(
        HitHandleFactory.pin(box),
        _downMap,
        ownerId: box.id,
      );
      _mode = _Mode.handle;
      _setCursor(SystemMouseCursors.grabbing);
      return;
    }
    if (box != null) {
      _downTopic = box.id;
      // Klick auf ein Marker-Symbol schaltet weiter (wie die Referenz).
      if (!_downCtrl && !_downShift) {
        final marker = _markerAt(box, _downMap);
        if (marker != null) {
          c.suppressReveal = true;
          doc.select(box.id);
          doc.cycleMarker(box.id, marker.$1, urn: marker.$2);
          c.suppressReveal = false;
          _mode = _Mode.none;
          return;
        }
      }
      if (_downCtrl) {
        _select(box.id, SelectMode.toggle);
      } else if (_downShift) {
        _select(box.id, SelectMode.add);
      } else if (!doc.isSelected(box.id)) {
        _select(box.id, SelectMode.replace);
      }
      _mode = _Mode.pendingTopic;
      if (touch) {
        _longPress?.cancel();
        _longPress = Timer(const Duration(milliseconds: 450), () {
          if (_mode == _Mode.pendingTopic) {
            _longPressArmed = true;
            HapticFeedback.selectionClick();
          }
        });
      }
    } else if (!touch && (_downShift || _downCtrl)) {
      _mode = _Mode.rubber;
      _bandBase = doc.selection.toSet();
    } else {
      // Verbindung oder Umrandung auswählen (wie ein Zweig).
      _downObject = _selectObjectAt(_downMap, slop: touch ? 10 : 6);
      if (!_downObject) st.clearObject();
      _mode = _Mode.pendingEmpty;
    }
  }

  TopicIndicator? _indicatorAt(TopicBox b, Offset p) {
    for (final (k, r) in b.content.indicatorRects) {
      if (b.abs(r).inflate(2).contains(p)) return k;
    }
    return null;
  }

  /// Wählt die Verbindung bzw. Umrandung unter [p]; true bei Treffer.
  bool _selectObjectAt(Offset p, {double slop = 6}) {
    final layout = c.layout;
    final rel = layout.hitRelationship(p, tolerance: slop);
    if (rel != null) {
      c.suppressReveal = true;
      c.structure.selectRelationship(rel.relationship.id);
      c.suppressReveal = false;
      return true;
    }
    final b = layout.hitBoundary(p, tolerance: slop);
    if (b != null) {
      c.suppressReveal = true;
      c.structure.selectBoundary(b.boundary.topicId);
      c.suppressReveal = false;
      return true;
    }
    return false;
  }

  /// Marker-Symbol unter [p]. Ohne [any] nur Symbole, die weiterschalten
  /// können (Gruppe); mit [any] alle (Kontextmenü).
  (MarkerKind, String?)? _markerAt(TopicBox b, Offset p, {bool any = false}) {
    final c = b.content;
    bool hit(Rect? r) => r != null && b.abs(r).inflate(1.5).contains(p);
    if (hit(c.progressRect)) return (MarkerKind.progress, null);
    if (hit(c.priorityRect)) return (MarkerKind.priority, null);
    for (final (urn, r) in c.iconRects) {
      if (hit(r) && (any || doc.nextIconInGroup(urn) != null)) {
        return (MarkerKind.icon, urn);
      }
    }
    return null;
  }

  void _select(String id, SelectMode mode) {
    c.suppressReveal = true;
    doc.select(id, mode: mode);
    c.suppressReveal = false;
  }

  void _onMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (_mode == _Mode.pinch) {
      _updatePinch();
      return;
    }
    final slop = _downKind == PointerDeviceKind.touch ? 10.0 : 4.0;
    final moved = (e.localPosition - _downPos).distance > slop;
    final mp = c.viewport.toMap(e.localPosition);
    switch (_mode) {
      case _Mode.handle:
        c.structure.updateDrag(mp);
        _autoScroll(e.localPosition);
      case _Mode.relTool:
        c.structure.setToolPointer(mp);
        final over = c.layout.hitTest(mp, slop: 2);
        c.setHover(over?.id, null);
      case _Mode.pan:
        c.viewport.panBy(e.delta);
      case _Mode.pendingEmpty:
      case _Mode.pendingTap:
        if (moved) {
          _mode = _Mode.pan;
          _setCursor(SystemMouseCursors.grabbing);
          c.viewport.panBy(e.localPosition - _downPos);
        }
      case _Mode.pendingTopic:
        if (!moved) break;
        _longPress?.cancel();
        if (_downKind != PointerDeviceKind.touch || _longPressArmed) {
          _mode = _Mode.dragTopic;
          final ids = _dragIds();
          if (ids.isEmpty) {
            // Ziehen am Hauptthema verschiebt die ganze Map (wie die Referenz).
            _mode = _Mode.pan;
            _setCursor(SystemMouseCursors.grabbing);
            c.viewport.panBy(e.localPosition - _downPos);
            break;
          }
          c.startDrag(ids);
          c.updateDrag(mp);
          _setCursor(SystemMouseCursors.grabbing);
        } else {
          _mode = _Mode.pan;
          c.viewport.panBy(e.localPosition - _downPos);
        }
      case _Mode.dragTopic:
        c.updateDrag(mp);
        _autoScroll(e.localPosition);
      case _Mode.rubber:
        final band = Rect.fromPoints(_downMap, mp);
        c.setRubberBand(band);
      case _Mode.resizeImage:
        final r = _resizeStart;
        final aspect = r.width <= 0 ? 0.75 : r.height / r.width;
        // Seitenverhältnis bleibt; die größere Bewegung bestimmt die Größe.
        final dx = mp.dx - r.right;
        final dy = (mp.dy - r.bottom) / (aspect <= 0 ? 1 : aspect);
        final w = (r.width + (dx.abs() > dy.abs() ? dx : dy)).clamp(
          12.0,
          640.0,
        );
        c.setImageResizePreview((_resizeId!, Size(w, w * aspect)));
      case _Mode.none:
      case _Mode.pinch:
        break;
    }
  }

  List<String> _dragIds() {
    final sel = doc.selectedTopics;
    final tops = sel.where(
      (t) => !sel.any((o) => !identical(o, t) && doc.isAncestor(o, t)),
    );
    return tops.where((t) => !doc.isRoot(t)).map((t) => t.id).toList();
  }

  void _autoScroll(Offset p) {
    final s = c.viewport.size;
    const edge = 28.0;
    var dx = 0.0, dy = 0.0;
    if (p.dx < edge) dx = 8;
    if (p.dx > s.width - edge) dx = -8;
    if (p.dy < edge) dy = 8;
    if (p.dy > s.height - edge) dy = -8;
    if (dx != 0 || dy != 0) c.viewport.panBy(Offset(dx, dy));
  }

  void _onUp(PointerUpEvent e) {
    _pointers.remove(e.pointer);
    _longPress?.cancel();
    if (_mode == _Mode.pinch) {
      // Ein Finger bleibt liegen: nahtlos weiter verschieben.
      _mode = _pointers.isEmpty ? _Mode.none : _Mode.pan;
      return;
    }
    switch (_mode) {
      case _Mode.handle:
        c.suppressReveal = true;
        c.structure.finishDrag();
        c.suppressReveal = false;
      case _Mode.relTool:
        // Losgelassen über einem anderen Zweig = Verbindung fertig.
        final over = c.layout.hitTest(c.viewport.toMap(e.localPosition), slop: 2);
        final from = c.structure.toolFromId;
        if (over != null && from != null && over.id != from) {
          c.suppressReveal = true;
          c.structure.toolClick(over.id);
          c.suppressReveal = false;
        }
      case _Mode.pendingTopic:
        // Touch: Langdruck ohne Ziehen = Kontextmenü (Handy: Bottom-Sheet).
        final pressed = _downTopic == null ? null : c.layout[_downTopic!];
        if (_downKind == PointerDeviceKind.touch &&
            _longPressArmed &&
            pressed != null) {
          widget.onContextMenu?.call(e.position, pressed);
        } else if (!_downCtrl &&
            !_downShift &&
            _downTopic != null &&
            doc.selection.length > 1) {
          _select(_downTopic!, SelectMode.replace);
        }
      case _Mode.pendingEmpty:
        if (!_downObject && c.tapInterceptor == null) doc.clearSelection();
      case _Mode.pendingTap:
        final id = _downTopic;
        if (id != null) c.tapInterceptor?.call(id);
      case _Mode.dragTopic:
        c.suppressReveal = true;
        // Strg = kopieren, Umschalt = als freie Anmerkung lösen.
        c.finishDrag(copy: _ctrl, detach: _shift);
        c.suppressReveal = false;
      case _Mode.resizeImage:
        final preview = c.imageResizePreview;
        c.setImageResizePreview(null);
        final t = _resizeId == null ? null : doc.findById(_resizeId!);
        if (preview != null && t?.image != null) {
          final mm = c.mmPerPx;
          c.suppressReveal = true;
          doc.mutate('Bildgröße ändern', () {
            t!.image!
              ..width = (preview.$2.width * mm * 100).roundToDouble() / 100
              ..height = (preview.$2.height * mm * 100).roundToDouble() / 100;
          });
          c.suppressReveal = false;
        }
        _resizeId = null;
      case _Mode.rubber:
        final band = c.rubberBand;
        c.setRubberBand(null);
        if (band != null) {
          final ids = c.layout.intersecting(band).map((b) => b.id);
          c.suppressReveal = true;
          doc.setSelection({..._bandBase, ...ids});
          c.suppressReveal = false;
        }
      default:
        break;
    }
    _mode = _Mode.none;
    _setCursor(SystemMouseCursors.basic);
  }

  void _onCancel(PointerCancelEvent e) {
    _pointers.remove(e.pointer);
    _longPress?.cancel();
    if (_mode == _Mode.dragTopic) c.finishDrag(apply: false);
    if (_mode == _Mode.rubber) c.setRubberBand(null);
    if (_mode == _Mode.resizeImage) c.setImageResizePreview(null);
    if (_mode == _Mode.handle) c.structure.cancelDrag();
    _mode = _Mode.none;
  }

  void _startPinch() {
    _longPress?.cancel();
    if (_mode == _Mode.dragTopic) c.finishDrag(apply: false);
    _mode = _Mode.pinch;
    final pts = _pointers.values.take(2).toList();
    _pinchDist = math.max(1, (pts[0] - pts[1]).distance);
    _pinchScale = c.viewport.scale;
    _pinchFocalMap = c.viewport.toMap((pts[0] + pts[1]) / 2);
  }

  void _updatePinch() {
    final pts = _pointers.values.take(2).toList();
    if (pts.length < 2) return;
    final focal = (pts[0] + pts[1]) / 2;
    final dist = math.max(1, (pts[0] - pts[1]).distance);
    final s = (_pinchScale * dist / _pinchDist).clamp(0.1, 4.0);
    c.viewport.set(s, focal - _pinchFocalMap * s);
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
      final s = ev as PointerScrollEvent;
      if (_ctrl) {
        c.viewport.zoomAt(s.localPosition, math.exp(-s.scrollDelta.dy / 360));
      } else if (_shift) {
        c.viewport.panBy(Offset(-s.scrollDelta.dy, 0));
      } else {
        c.viewport.panBy(-s.scrollDelta);
      }
    });
  }

  void _onPanZoomStart(PointerPanZoomStartEvent e) => _panZoomScale = 1;

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent e) {
    c.viewport.panBy(e.localPanDelta);
    if ((e.scale - _panZoomScale).abs() > 0.0001) {
      c.viewport.zoomAt(e.localPosition, e.scale / _panZoomScale);
      _panZoomScale = e.scale;
    }
  }

  void _onHover(PointerHoverEvent e) {
    final mp = c.viewport.toMap(e.localPosition);
    final st = c.structure;
    if (st.toolActive) {
      final over = c.layout.hitTest(mp, slop: 2);
      c.setHover(over?.id, null);
      st.setToolPointer(mp);
      _setCursor(SystemMouseCursors.precise);
      return;
    }
    if (st.hitHandle(mp) != null) {
      _setCursor(SystemMouseCursors.move);
      return;
    }
    final toggle = c.layout.hitToggle(mp);
    final box = toggle == null
        ? c.layout.hitTest(mp, slop: c.extraHitSlop)
        : null;
    final quick = c.hitQuickAdd(mp);
    c.setHover(box?.id, toggle?.id);
    final ind = box == null ? null : _indicatorAt(box, mp);
    c.setHoverIndicator(ind == null ? null : (box!.id, ind));
    if (c.hitImageHandle(mp) != null) {
      _setCursor(SystemMouseCursors.resizeDownRight);
      return;
    }
    if (box != null && st.brushCursor) {
      _setCursor(SystemMouseCursors.copy);
      return;
    }
    final onObject =
        box == null && toggle == null && c.layout.hitRelationship(mp) != null;
    _setCursor(
      toggle != null ||
              quick != null ||
              (box != null && c.tapInterceptor != null) ||
              onObject ||
              (ind != null && c.onIndicatorTap != null) ||
              (box != null && _markerAt(box, mp) != null)
          ? SystemMouseCursors.click
          : _spaceDown
          ? SystemMouseCursors.grab
          : SystemMouseCursors.basic,
    );
  }

  void _setCursor(MouseCursor m) {
    if (_cursor == m) return;
    setState(() => _cursor = m);
  }

  // ------------------------------------------------------------ Tastatur

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (doc.editingId != null) return KeyEventResult.ignored;
    if (c.structure.editingLabelId != null) return KeyEventResult.ignored;
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
      final st = c.structure;
      if (st.drag != null) {
        st.cancelDrag();
        _mode = _Mode.none;
        return KeyEventResult.handled;
      }
      if (st.toolActive) {
        st.cancelTool();
        return KeyEventResult.handled;
      }
      if (StructureState.escapeHook?.call(c) ?? false) {
        return KeyEventResult.handled;
      }
      if (st.hasObjectSelection) {
        st.clearObject();
        return KeyEventResult.handled;
      }
    }
    if (_mode == _Mode.dragTopic &&
        e is KeyDownEvent &&
        e.logicalKey == LogicalKeyboardKey.escape) {
      c.finishDrag(apply: false);
      _mode = _Mode.none;
      return KeyEventResult.handled;
    }
    // Leertaste: kurz drücken = Bearbeiten am Textende (wie die Referenz),
    // gedrückt halten + ziehen = Ansicht verschieben.
    // Umschalt+Leertaste = Bearbeiten am Textanfang.
    if (e.logicalKey == LogicalKeyboardKey.space && !_ctrl) {
      if (e is KeyDownEvent) {
        if (_shift) {
          final id = doc.primaryId;
          if (id != null) doc.beginEdit(id, caret: EditCaret.start);
          return KeyEventResult.handled;
        }
        _spaceDown = true;
        _spacePanned = false;
        _setCursor(SystemMouseCursors.grab);
      } else if (e is KeyUpEvent && _spaceDown) {
        _spaceDown = false;
        _setCursor(SystemMouseCursors.basic);
        final id = doc.primaryId;
        if (!_spacePanned && id != null) {
          doc.beginEdit(id, caret: EditCaret.end);
        }
      }
      return KeyEventResult.handled;
    }
    final handled = widget.onKeyEvent?.call(e) ?? KeyEventResult.ignored;
    if (handled != KeyEventResult.ignored) return handled;
    if (e is KeyDownEvent || e is KeyRepeatEvent) {
      final ch = e.character;
      final hw = HardwareKeyboard.instance;
      if (ch != null &&
          ch.isNotEmpty &&
          ch.runes.first >= 0x20 &&
          ch.runes.first != 0x7f &&
          !hw.isControlPressed &&
          !hw.isMetaPressed &&
          !hw.isAltPressed) {
        final id = doc.primaryId;
        if (id != null) {
          doc.beginEdit(id, seed: ch);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  // ------------------------------------------------------------ Aufbau

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (!c.debugKeepScreenPixelRatio) {
      c.screenPixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        // Fläche wird niedriger (Bildschirmtastatur geht auf): Zweig im
        // Editor sichtbar halten.
        final shrunk =
            c.viewport.hasSize && size.height < c.viewport.size.height - 0.5;
        c.setViewportSize(size);
        final editing = doc.editingId;
        if (shrunk && editing != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && doc.editingId == editing) c.revealTopic(editing);
          });
        }
        if (!c.viewport.hasSize) return const SizedBox.shrink();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          c.ensureInitialFit();
          c.maintainFit();
        });
        final editingId = doc.editingId;
        return Focus(
          focusNode: _focus,
          autofocus: widget.autofocus,
          onKeyEvent: _onKey,
          child: MouseRegion(
            cursor: _cursor,
            onHover: _onHover,
            onExit: (_) {
              c.setHover(null, null);
              c.setHoverIndicator(null);
            },
            child: Listener(
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onCancel,
              onPointerSignal: _onSignal,
              onPointerPanZoomStart: _onPanZoomStart,
              onPointerPanZoomUpdate: _onPanZoomUpdate,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  // ClipRect: Der Painter zeichnet über den Rand hinaus
                  // (Stack schneidet nur überstehende Kinder ab), sonst
                  // lägen Zweige über Befehlsleiste und Seitenleiste.
                  Positioned.fill(
                    child: ClipRect(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: MapPainter(
                            controller: c,
                            palette: palette,
                            texts: _texts,
                            imageResolver: widget.imageResolver,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (c.structure.editingLabelId != null)
                    _LabelEditor(
                      key: ValueKey('label-${c.structure.editingLabelId}'),
                      controller: c,
                      palette: palette,
                      onDone: () => _focus.requestFocus(),
                    ),
                  if (editingId != null && c.showsEditor)
                    _InlineEditorPositioned(
                      key: ValueKey('edit-$editingId'),
                      controller: c,
                      topicId: editingId,
                      palette: palette,
                      chromeKeys: _editorChrome,
                      onDone: () => _focus.requestFocus(),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Inline-Editor direkt über dem Thementext. Der Text wächst live mit,
/// weil jede Eingabe als Vorschau ins Modell geht (Layout folgt).
class _InlineEditorPositioned extends StatefulWidget {
  const _InlineEditorPositioned({
    super.key,
    required this.controller,
    required this.topicId,
    required this.palette,
    required this.chromeKeys,
    required this.onDone,
  });

  final MapCanvasController controller;
  final String topicId;
  final AreolePalette palette;
  final (GlobalKey, GlobalKey) chromeKeys;
  final VoidCallback onDone;

  @override
  State<_InlineEditorPositioned> createState() =>
      _InlineEditorPositionedState();
}

class _InlineEditorPositionedState extends State<_InlineEditorPositioned> {
  late final TopicTextController _text;
  final FocusNode _focus = FocusNode(debugLabel: 'InlineEditor');
  bool _closed = false;

  /// Zeichenformate beim Start (Abbrechen stellt sie wieder her).
  late final List<FontRange> _origRanges;
  late final String _origText;

  MapDocument get doc => widget.controller.document;

  @override
  void initState() {
    super.initState();
    final topic = doc.findById(widget.topicId);
    final seed = doc.editSeed;
    final initial = seed ?? topic?.text ?? '';
    _origRanges = [
      for (final r in topic?.fontRanges ?? <FontRange>[]) r.copy(),
    ];
    _origText = topic?.text ?? '';
    final box = widget.controller.layout[widget.topicId];
    _text =
        TopicTextController(
            text: initial,
            // Tippen ersetzt den Text: alte Formate gelten nicht mehr.
            ranges: seed != null ? const [] : _origRanges,
            spec: box?.content.textStyle ?? const TopicTextStyle(fontSize: 14),
            scale: widget.controller.viewport.scale,
            adaptColor: widget.palette.adaptText,
          )
          ..onFormatChanged = _onFormat
          ..selection = seed != null || doc.editCaret == EditCaret.end
              ? TextSelection.collapsed(offset: initial.length)
              : doc.editCaret == EditCaret.start
              ? const TextSelection.collapsed(offset: 0)
              : TextSelection(baseOffset: 0, extentOffset: initial.length);
    _focus.addListener(() {
      if (!_focus.hasFocus && !_closed) _commit();
    });
    widget.controller.viewport.addListener(_onViewport);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (seed != null) doc.updateEditText(seed);
      _focus.requestFocus();
    });
  }

  void _onViewport() {
    if (mounted) setState(() => _text.scale = widget.controller.viewport.scale);
  }

  /// Formate live ins Modell (Layout wächst mit), Undo erst beim Übernehmen.
  void _syncRanges() {
    final t = doc.findById(widget.topicId);
    if (t != null) t.fontRanges = _text.fontRanges;
  }

  void _onFormat() {
    _syncRanges();
    doc.touchPreview();
  }

  void _onChanged(String text) {
    _syncRanges();
    doc.updateEditText(text);
  }

  @override
  void dispose() {
    widget.controller.viewport.removeListener(_onViewport);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// „#Tag" am Textende wird zum Tag (wie Referenz 24): nur Wörter, die
  /// mit einem Buchstaben beginnen, und nie der ganze Text.
  static final _hashTags = RegExp(
    r'(?:\s+#[\p{L}][\p{L}\p{N}_\-]*)+\s*$',
    unicode: true,
  );

  List<String> _takeHashTags() {
    final m = _hashTags.firstMatch(_text.text);
    if (m == null || m.start == 0) return const [];
    final tags = RegExp(
      r'#([\p{L}][\p{L}\p{N}_\-]*)',
      unicode: true,
    ).allMatches(m.group(0)!).map((x) => x.group(1)!).toList();
    final rest = _text.text.substring(0, m.start);
    _text.value = TextEditingValue(
      text: rest,
      selection: TextSelection.collapsed(offset: rest.length),
    );
    _syncRanges();
    doc.updateEditText(rest);
    return tags;
  }

  void _commit() {
    if (_closed) return;
    _closed = true;
    if (doc.editingId == widget.topicId) {
      final tags = _takeHashTags();
      final t = doc.findById(widget.topicId);
      final ranges = _text.fontRanges;
      final formatOnly =
          t != null &&
          t.text == _origText &&
          fontRangesKey(ranges) != fontRangesKey(_origRanges);
      if (formatOnly) {
        // commitEdit kennt nur Text: Format als eigener Undo-Schritt.
        t.fontRanges = _origRanges;
        doc.commitEdit();
        doc.mutate('Zeichenformat', () {
          doc.findById(widget.topicId)?.fontRanges = ranges;
        });
      } else {
        doc.commitEdit();
      }
      if (tags.isNotEmpty) {
        doc.mutate('Tags', () {
          final topic = doc.findById(widget.topicId);
          if (topic == null) return;
          topic.tags = [
            ...topic.tags,
            for (final g in tags.toSet())
              if (!topic.tags.contains(g)) g,
          ];
        });
      }
    }
    widget.onDone();
  }

  void _cancel() {
    if (_closed) return;
    _closed = true;
    if (doc.editingId == widget.topicId) {
      doc.findById(widget.topicId)?.fontRanges = _origRanges;
      doc.cancelEdit();
    }
    widget.onDone();
  }

  void _newline() {
    final v = _text.value;
    final sel = v.selection;
    final start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    final t = v.text.replaceRange(start, end, '\n');
    _text.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: start + 1),
    );
    doc.updateEditText(t);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final box = c.layout[widget.topicId];
    if (box == null) return const SizedBox.shrink();
    final vp = c.viewport;
    final scale = vp.scale;
    final textRect = box.abs(box.content.textRect);
    final tl = vp.toScreen(textRect.topLeft);
    final look = resolveLook(
      box,
      c.design.palette(widget.palette),
      design: c.design,
    );
    final style = box.content.textStyle
        .toTextStyle(look.text)
        .copyWith(fontSize: box.content.textStyle.fontSize * scale);
    _text.spec = box.content.textStyle;
    final width = box.content.maxTextWidth * scale + 4;
    // Mini-Symbolleiste (wie die Referenz) über dem Zweig, sonst darunter; sie
    // wächst von der Kante weg, damit der Editor exakt auf dem Text bleibt.
    final topic = Rect.fromPoints(
      vp.toScreen(box.rect.topLeft),
      vp.toScreen(box.rect.bottomRight),
    );
    final above = topic.top > 52;
    final barLeft = topic.left.clamp(4.0, vp.size.width - 340).toDouble();
    void toggle(TextToggle w) => _text.toggle(w);
    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: tl.dx,
            top: tl.dy,
            width: width,
            child: KeyedSubtree(
              key: widget.chromeKeys.$1,
              child: _editor(style, toggle),
            ),
          ),
          Positioned(
            left: barLeft,
            top: above ? null : topic.bottom + 8,
            bottom: above ? vp.size.height - topic.top + 8 : null,
            child: KeyedSubtree(
              key: widget.chromeKeys.$2,
              child: InlineFormatBar(controller: _text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _editor(TextStyle style, void Function(TextToggle) toggle) {
    return CallbackShortcuts(
      bindings: platformBindings({
        // Zeichenformat wie Referenz 24 (Strg+B/I/U) und Referenz 17 deutsch
        // (Strg+Umschalt+F/K/U), Durchgestrichen Strg+Umschalt+S.
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            toggle(TextToggle.bold),
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
            toggle(TextToggle.italic),
        const SingleActivator(LogicalKeyboardKey.keyU, control: true): () =>
            toggle(TextToggle.underline),
        const SingleActivator(
          LogicalKeyboardKey.keyF,
          control: true,
          shift: true,
        ): () =>
            toggle(TextToggle.bold),
        const SingleActivator(
          LogicalKeyboardKey.keyK,
          control: true,
          shift: true,
        ): () =>
            toggle(TextToggle.italic),
        const SingleActivator(
          LogicalKeyboardKey.keyU,
          control: true,
          shift: true,
        ): () =>
            toggle(TextToggle.underline),
        const SingleActivator(
          LogicalKeyboardKey.keyS,
          control: true,
          shift: true,
        ): () =>
            toggle(TextToggle.strike),
        const SingleActivator(LogicalKeyboardKey.space, control: true):
            _text.clearFormatting,
        const SingleActivator(LogicalKeyboardKey.enter): _commit,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): _commit,
        const SingleActivator(LogicalKeyboardKey.escape): _cancel,
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): _newline,
        const SingleActivator(LogicalKeyboardKey.enter, control: true):
            _newline,
        const SingleActivator(LogicalKeyboardKey.tab): () {
          _commit();
          doc.insertSubtopic();
        },
        for (final s in MapCanvas.editorShortcuts)
          s.activator: () => s.run(
            EditorHookContext(
              document: doc,
              topicId: widget.topicId,
              value: _text.value,
              replace: (v) {
                _text.value = v;
                _onChanged(v.text);
              },
              commit: _commit,
            ),
          ),
      }),
      child: TextField(
        controller: _text,
        focusNode: _focus,
        maxLines: null,
        style: style,
        cursorColor: widget.palette.accent,
        cursorWidth: 1.6,
        textInputAction: TextInputAction.done,
        spellCheckConfiguration: MapCanvas.editorSpellCheck?.call(context),
        contextMenuBuilder:
            MapCanvas.editorContextMenu ??
            (context, state) => AdaptiveTextSelectionToolbar.editableText(
              editableTextState: state,
            ),
        onSubmitted: (_) => _commit(),
        onChanged: _onChanged,
        // Kein Theme-Rahmen um den Text: der Zweig selbst ist der Rahmen.
        decoration: const InputDecoration.collapsed(
          hintText: null,
          filled: false,
        ).copyWith(
          isDense: true,
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }
}

/// Erzeugt den Ziehpunkt-Anfasser für Alt+Ziehen an einem Hauptzweig.
abstract final class HitHandleFactory {
  static HandleHit pin(TopicBox b) =>
      HandleHit(StructureHandle.mainPin, StructureState.mainPinCenter(b));
}

/// Inline-Feld für die Beschriftung einer Verbindung (Referenz: Feld
/// zwischen den Kontrollpunkten). Enter übernimmt, Esc verwirft.
class _LabelEditor extends StatefulWidget {
  const _LabelEditor({
    super.key,
    required this.controller,
    required this.palette,
    required this.onDone,
  });

  final MapCanvasController controller;
  final AreolePalette palette;
  final VoidCallback onDone;

  @override
  State<_LabelEditor> createState() => _LabelEditorState();
}

class _LabelEditorState extends State<_LabelEditor> {
  late final TextEditingController _text;
  final FocusNode _focus = FocusNode(debugLabel: 'LabelEditor');
  bool _closed = false;

  StructureState get st => widget.controller.structure;

  @override
  void initState() {
    super.initState();
    final r = widget.controller.layout
        .relationshipById(st.editingLabelId ?? '')
        ?.relationship;
    _text = TextEditingController(text: r?.label ?? '')
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: r?.label.length ?? 0,
      );
    _focus.addListener(() {
      if (!_focus.hasFocus && !_closed) _commit();
    });
    widget.controller.viewport.addListener(_onViewport);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _onViewport() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.viewport.removeListener(_onViewport);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    if (_closed) return;
    _closed = true;
    st.commitLabel(_text.text);
    widget.onDone();
  }

  void _cancel() {
    if (_closed) return;
    _closed = true;
    st.cancelLabel();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final g = c.layout.relationshipById(st.editingLabelId ?? '');
    if (g == null) return const SizedBox.shrink();
    final p = widget.palette;
    final at = c.viewport.toScreen(g.mid);
    const w = 180.0;
    return Positioned(
      left: at.dx - w / 2,
      top: at.dy - 15,
      width: w,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter): _commit,
          const SingleActivator(LogicalKeyboardKey.numpadEnter): _commit,
          const SingleActivator(LogicalKeyboardKey.escape): _cancel,
        },
        child: Material(
          color: p.chrome,
          elevation: 3,
          shadowColor: const Color(0x33101820),
          borderRadius: BorderRadius.circular(15),
          child: TextField(
            controller: _text,
            focusNode: _focus,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12.5,
              fontStyle: FontStyle.italic,
              color: p.text,
            ),
            cursorColor: p.accent,
            onSubmitted: (_) => _commit(),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Beschriftung',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: p.accent),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: p.accent),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: p.accent, width: 1.6),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
