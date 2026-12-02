// Präsentationsmodus (Referenz: „Walk-Through"), eigenes ruhiges Design:
// Vollbild, die Map ohne Raster und ohne Bedien-Chrome, Zweig für Zweig mit
// sanfter Kamerafahrt (heraus- und wieder hineinzoomen). Der Zweig im Fokus
// ist voll sichtbar, der Weg dorthin halb, alles andere tritt zurück.
//
// Tasten: →/↓/Leertaste/Bild↓/Enter = weiter, ←/↑/Bild↑/Rück = zurück,
// Pos1/Ende = erste/letzte Folie, Ü/O = Übersicht, Esc = beenden.
// Klick auf ein Thema springt zu dessen Zweig, Klick daneben = weiter.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../canvas/canvas_controller.dart';
import '../../canvas/map_painter.dart';
import '../../design/areole_theme.dart';
import '../../design/brand_mark.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../layout/map_layout.dart';
import '../../model/mind_map.dart';
import '../shell/workspace.dart';
import '../views/map_view_state.dart';
import '../views/projection.dart';
import 'fullscreen.dart';
import 'slides.dart';

/// Startet die Präsentation der Map [tab] (ab [startId], sonst Übersicht).
Future<void> startPresentation(
  BuildContext context,
  OpenMap tab, {
  String? startId,
}) async {
  final doc = tab.document;
  final saved = doc.selection.toList();
  final result = PresentationResult();
  final fullscreen = await PresentationFullscreen.enter();
  if (!context.mounted) return;
  // Auswahlrahmen gehören nicht in die Präsentation.
  doc.clearSelection();
  await Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) =>
          PresentationPage(tab: tab, startId: startId, result: result),
      transitionsBuilder: (_, a, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
        child: child,
      ),
    ),
  );
  if (fullscreen) await PresentationFullscreen.exit();
  // Danach steht die Auswahl auf dem zuletzt gezeigten Zweig.
  final last = result.lastTopicId;
  if (last != null && doc.findById(last) != null) {
    doc.select(last);
  } else {
    doc.setSelection(saved.where((id) => doc.findById(id) != null));
  }
}

/// Ergebnis der Präsentation (zuletzt gezeigter Zweig).
class PresentationResult {
  String? lastTopicId;
}

class PresentationPage extends StatefulWidget {
  const PresentationPage({
    super.key,
    required this.tab,
    this.startId,
    this.result,
  });
  final OpenMap tab;
  final String? startId;
  final PresentationResult? result;

  @override
  State<PresentationPage> createState() => PresentationPageState();
}

class PresentationPageState extends State<PresentationPage>
    with SingleTickerProviderStateMixin {
  late final MapCanvasController _canvas;
  late final AnimationController _anim;
  final TextPainterCache _texts = TextPainterCache();
  final FocusNode _focus = FocusNode(debugLabel: 'Presentation');

  List<PresentationSlide> _slides = const [];
  int _index = 0;

  /// Fokus-Mengen der vorigen und aktuellen Folie (für weiche Übergänge).
  Set<String> _fromFocus = const {};
  Set<String> _toFocus = const {};
  Set<String> _fromPath = const {};
  Set<String> _toPath = const {};
  CameraPath? _path;
  Size _size = Size.zero;
  bool _controlsVisible = true;
  Timer? _idle;

  MapDocument get doc => widget.tab.document;

  /// Aktuelle Folie (Tests).
  int get index => _index;
  List<PresentationSlide> get slides => _slides;

  @override
  void initState() {
    super.initState();
    final view = MapViewState.of(widget.tab);
    _canvas = MapCanvasController(document: doc)
      ..suppressReveal = true
      ..showGrid = false
      ..sproutEnabled = false
      ..projection = ((m) =>
          projectMap(m, rootId: view.drillRootId, expandAll: true))
      ..opacityOf = _opacity;
    _canvas.overlays.add(_paintFocus);
    _anim = AnimationController(vsync: this, duration: AreoleMotion.normal)
      ..addListener(_tick);
    final shown = projectMap(
      doc.map,
      rootId: view.drillRootId,
      expandAll: true,
    );
    // Eigene Folien der Map (Folienansicht) haben Vorrang.
    final own = slidesFromMap(shown, doc.map.views.slides);
    _slides = own.isNotEmpty ? own : buildSlides(shown);
    final start = widget.startId == null
        ? 0
        : _slides.indexWhere((s) => s.topicId == widget.startId && !s.overview);
    _index = start < 0 ? 0 : start;
    _toFocus = _focusSet(_slides[_index]);
    _toPath = _pathSet(_slides[_index]);
    _fromFocus = _toFocus;
    _fromPath = _toPath;
    _poke();
  }

  @override
  void dispose() {
    _idle?.cancel();
    _anim.dispose();
    _focus.dispose();
    _texts.clear();
    _canvas.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ Fokus

  Set<String> _focusSet(PresentationSlide s) {
    if (s.overview) return const {};
    final t = doc.findById(s.topicId);
    if (t == null) return const {};
    Iterable<String> sub(Topic x) sync* {
      yield x.id;
      for (final c in x.callouts) {
        yield* sub(c);
      }
      for (final c in x.children) {
        yield* sub(c);
      }
    }

    return sub(t).toSet();
  }

  Set<String> _pathSet(PresentationSlide s) {
    if (s.overview) return const {};
    return pathTo(doc.map, s.topicId).map((t) => t.id).toSet()
      ..remove(s.topicId);
  }

  double _opacityFor(String id, Set<String> focus, Set<String> path) {
    if (focus.isEmpty) return 1;
    if (focus.contains(id)) return 1;
    if (path.contains(id)) return 0.62;
    return 0.13;
  }

  double _opacity(String id) {
    final t = Curves.easeInOutCubic.transform(_anim.value);
    final a = _opacityFor(id, _fromFocus, _fromPath);
    final b = _opacityFor(id, _toFocus, _toPath);
    return a + (b - a) * (_anim.isAnimating ? t : 1);
  }

  void _paintFocus(Canvas canvas, MapLayout layout, double scale) {
    final s = _slides.isEmpty ? null : _slides[_index];
    if (s == null || s.overview) return;
    final b = layout[s.topicId];
    if (b == null) return;
    final t = _anim.isAnimating
        ? Curves.easeOutCubic.transform(_anim.value)
        : 1.0;
    final r = b.rect.inflate(7 + 4 * (1 - t));
    final rr = RRect.fromRectAndRadius(
      r,
      Radius.circular(math.min(14, r.height / 2)),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..color = AreoleColors.signal.withValues(alpha: 0.18 * t)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8 / scale,
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..color = AreoleColors.signal.withValues(alpha: 0.9 * t)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 / scale,
    );
  }

  // ------------------------------------------------------------ Kamera

  static const _topBar = 76.0;
  static const _bottomBar = 92.0;

  Rect _targetRect(PresentationSlide s) {
    final layout = _canvas.layout;
    if (s.overview) return layout.bounds;
    Rect? r;
    for (final id in _focusSet(s)) {
      final b = layout[id];
      if (b == null) continue;
      r = r == null ? b.rect : r.expandToInclude(b.rect);
    }
    return r ?? layout.bounds;
  }

  /// Kamera (Mittelpunkt in Map-Koordinaten, sichtbare Breite) für [rect].
  ((double, double), double) _cameraFor(Rect rect) {
    final w = math.max(1.0, _size.width - 96);
    final h = math.max(1.0, _size.height - _topBar - _bottomBar - 40);
    final r = rect.inflate(28);
    var scale = math.min(w / r.width, h / r.height);
    scale = scale.clamp(0.12, 2.4);
    return ((r.center.dx, r.center.dy), _size.width / scale);
  }

  ((double, double), double) _currentCamera() {
    final vp = _canvas.viewport;
    final center = vp.toMap(_screenCenter);
    return ((center.dx, center.dy), _size.width / vp.scale);
  }

  Offset get _screenCenter =>
      Offset(_size.width / 2, (_size.height + _topBar - _bottomBar) / 2);

  void _apply(((double, double), double) cam) {
    final ((cx, cy), w) = cam;
    final scale = _size.width / w;
    _canvas.viewport.set(scale, _screenCenter - Offset(cx, cy) * scale);
  }

  void _goTo(int i, {bool animate = true}) {
    if (_slides.isEmpty || _size == Size.zero) return;
    i = i.clamp(0, _slides.length - 1);
    final s = _slides[i];
    widget.result?.lastTopicId = s.overview ? null : s.topicId;
    final from = _currentCamera();
    final to = _cameraFor(_targetRect(_slides[i]));
    _fromFocus = _toFocus;
    _fromPath = _toPath;
    setState(() => _index = i);
    _toFocus = _focusSet(_slides[i]);
    _toPath = _pathSet(_slides[i]);
    if (!animate) {
      _apply(to);
      _canvas.repaint();
      return;
    }
    _path = CameraPath(from.$1, from.$2, to.$1, to.$2);
    final ms = (520 + _path!.length * 260).clamp(520.0, 1500.0);
    _anim
      ..duration = Duration(milliseconds: ms.round())
      ..forward(from: 0);
  }

  void _tick() {
    final p = _path;
    if (p == null) return;
    _apply(p.at(Curves.easeInOutCubic.transform(_anim.value)));
    _canvas.repaint();
  }

  void next() => _index < _slides.length - 1 ? _goTo(_index + 1) : null;
  void previous() => _index > 0 ? _goTo(_index - 1) : null;
  void overview() => _goTo(0);

  // ------------------------------------------------------------ Bedienung

  void _poke() {
    _idle?.cancel();
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _idle = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _end() => Navigator.of(context).maybePop();

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      _end();
    } else if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.pageDown ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter) {
      next();
    } else if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.pageUp ||
        k == LogicalKeyboardKey.backspace) {
      previous();
    } else if (k == LogicalKeyboardKey.home) {
      _goTo(0);
    } else if (k == LogicalKeyboardKey.end) {
      _goTo(_slides.length - 1);
    } else if (k == LogicalKeyboardKey.keyO || e.character == 'ü') {
      overview();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _onTapUp(TapUpDetails d) {
    _poke();
    final p = _canvas.viewport.toMap(d.localPosition);
    final hit = _canvas.layout.hitTest(p);
    if (hit != null) {
      // Tiefste Folie, deren Zweig das Thema enthält.
      final chain = pathTo(doc.map, hit.id).map((t) => t.id).toList();
      for (final id in chain.reversed) {
        final i = _slides.indexWhere((s) => !s.overview && s.topicId == id);
        if (i >= 0) {
          if (i != _index) _goTo(i);
          return;
        }
      }
    }
    next();
  }

  // ------------------------------------------------------------ Aufbau

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final slide = _slides.isEmpty ? null : _slides[_index];
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: p.canvas,
        body: MouseRegion(
          onHover: (_) => _poke(),
          cursor: _controlsVisible
              ? MouseCursor.defer
              : SystemMouseCursors.none,
          child: LayoutBuilder(
            builder: (context, c) {
              final size = c.biggest;
              if (size != _size) {
                final first = _size == Size.zero;
                _size = size;
                _canvas.viewport.size = size;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _goTo(_index, animate: !first);
                });
              }
              return Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      key: const Key('presentation-surface'),
                      onTapUp: _onTapUp,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: MapPainter(
                            controller: _canvas,
                            palette: p,
                            texts: _texts,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Sanfte Vignette – lenkt den Blick zur Mitte.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 1.05,
                            colors: [
                              p.canvas.withValues(alpha: 0),
                              p.canvas.withValues(alpha: 0),
                              (p.isDark ? Colors.black : AreoleColors.ink)
                                  .withValues(alpha: p.isDark ? 0.35 : 0.06),
                            ],
                            stops: const [0, 0.62, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (slide != null) _header(p, slide),
                  _progress(p),
                  _controls(p, slide),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _progress(AreolePalette p) {
    final f = _slides.length <= 1 ? 1.0 : _index / (_slides.length - 1);
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: 3,
      child: Align(
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
          widthFactor: math.max(0.004, f),
          child: Container(color: p.accent),
        ),
      ),
    );
  }

  Widget _header(AreolePalette p, PresentationSlide s) {
    final kicker = s.overview
        ? (_index == 0 ? 'ÜBERSICHT' : 'ZUSAMMENFASSUNG')
        : s.path.map((x) => x.toUpperCase()).join('  ›  ');
    return Positioned(
      left: 40,
      top: 26,
      right: 40,
      child: IgnorePointer(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.25),
                end: Offset.zero,
              ).animate(a),
              child: child,
            ),
          ),
          child: Column(
            key: ValueKey('header-$_index'),
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                kicker,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4,
                  color: p.accent,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                s.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 26,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: p.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(AreolePalette p, PresentationSlide? s) {
    Widget btn(IconData icon, String tip, VoidCallback? onTap, {Key? key}) =>
        Tooltip(
          message: tip,
          child: InkResponse(
            key: key,
            onTap: onTap == null
                ? null
                : () {
                    _poke();
                    onTap();
                  },
            radius: 20,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                icon,
                size: 22,
                color: onTap == null
                    ? p.textMuted.withValues(alpha: 0.4)
                    : p.text,
              ),
            ),
          ),
        );
    return Positioned(
      left: 0,
      right: 0,
      bottom: 22,
      child: Center(
        child: AnimatedOpacity(
          opacity: _controlsVisible ? 1 : 0,
          duration: const Duration(milliseconds: 300),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AreoleRadius.pill),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                key: const Key('presentation-controls'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: p.chrome.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(AreoleRadius.pill),
                  border: Border.all(color: p.chromeLine),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 6, right: 8),
                        child: AreoleMark(size: 20),
                      ),
                      btn(
                        Icons.arrow_back_rounded,
                        'Zurück (←)',
                        _index > 0 ? previous : null,
                        key: const Key('presentation-prev'),
                      ),
                      SizedBox(
                        width: 72,
                        child: Text(
                          '${_index + 1} / ${_slides.length}',
                          key: const Key('presentation-counter'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ),
                      btn(
                        Icons.arrow_forward_rounded,
                        'Weiter (→, Leertaste)',
                        _index < _slides.length - 1 ? next : null,
                        key: const Key('presentation-next'),
                      ),
                      Container(
                        width: 1,
                        height: 22,
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        color: p.chromeLine,
                      ),
                      btn(
                        Icons.zoom_out_map_rounded,
                        'Übersicht (O)',
                        overview,
                        key: const Key('presentation-overview'),
                      ),
                      btn(
                        Icons.close_rounded,
                        'Präsentation beenden (Esc)',
                        _end,
                        key: const Key('presentation-end'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
