// Folienansicht wie Referenz 17 (Ansicht → Präsentation → Folien): links
// der Folienbereich mit Miniaturen (ziehen = umsortieren), rechts die
// gewählte Folie als Map-Ausschnitt ihres Zweigs, oben der Folientitel mit
// Umbenennen, Löschen, „Präsentation abspielen" und „Map anzeigen". Folien
// liegen in der Datei (`ap:NamedViewGroup`), die Auswahl ist Sitzung.
// Handy: Folien als Leiste oben, darunter die Folie.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../canvas/canvas_controller.dart';
import '../../canvas/map_canvas.dart';
import '../../canvas/map_design.dart' show resolveDesign;
import '../../canvas/zoom_bar.dart';
import '../../design/areole_menu.dart';
import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../layout/layout_engine.dart';
import '../../layout/map_layout.dart';
import '../../layout/text_measurer.dart';
import '../../model/mind_map.dart';
import '../markers/panel_kit.dart' show showConfirm, showTextPrompt;
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/map_thumbnail.dart';
import '../views/map_view_state.dart';
import '../views/projection.dart';
import '../views/view_registry.dart';
import 'presentation_view.dart';
import 'slide_actions.dart';

/// ID der Folienansicht.
const kSlidesViewId = 'slides';

/// Sitzungszustand der Folienansicht je Map: gewählte Folie und die
/// Map-Fläche, die sie zeigt.
class SlidesViewState extends ChangeNotifier {
  SlidesViewState._(this.tab);

  static final Expando<SlidesViewState> _all = Expando('SlidesViewState');
  static SlidesViewState of(OpenMap tab) =>
      _all[tab] ??= SlidesViewState._(tab);

  final OpenMap tab;
  String? _selected;

  late final MapCanvasController canvas =
      MapCanvasController(document: tab.document)
        ..projection = _project
        ..opacityOf = MapViewState.of(tab).opacityOf
        ..showGrid = false;

  /// Gewählte Folie (die erste, wenn keine gewählt ist).
  MapSlide? get selected {
    final slides = tab.document.map.views.slides;
    if (slides.isEmpty) return null;
    for (final s in slides) {
      if (s.id == _selected) return s;
    }
    return slides.first;
  }

  void select(String id) {
    if (id == _selected) return;
    _selected = id;
    canvas.invalidateLayout();
    _fitSoon();
    notifyListeners();
  }

  MindMap _project(MindMap m) {
    final s = selected;
    final id = s?.topicId;
    return projectMap(
      m,
      rootId: id == null || id == m.root.id ? null : id,
      elements: m.views.visibility,
    );
  }

  void _fitSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (canvas.viewport.hasSize) canvas.fitToView();
    });
  }
}

class SlidesView extends StatefulWidget {
  const SlidesView({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  State<SlidesView> createState() => _SlidesViewState();
}

class _SlidesViewState extends State<SlidesView> {
  SlidesViewState get _state => SlidesViewState.of(widget.tab);

  /// Miniaturen: Layout je Folie. Jede Folie behält ihre LayoutEngine (der
  /// Inhalts-Cache bleibt über Änderungen erhalten), alle teilen einen
  /// Messcache. Neu gerechnet wird nach einer Dokumentänderung – beim Tippen
  /// im Editor erst, wenn die Bearbeitung übernommen ist.
  final TextMeasurer _measurer = PainterTextMeasurer();
  final Map<String, LayoutEngine> _engines = {};
  final Map<String, MapLayout> _thumbs = {};
  int _thumbRevision = -1;
  MindMap? _thumbMap;

  MapLayout _thumb(MapSlide s) {
    final doc = widget.tab.document;
    final map = doc.map;
    final changed =
        _thumbRevision != doc.revision || !identical(_thumbMap, map);
    if (changed && doc.editingId == null) {
      _thumbs.clear();
      _thumbRevision = doc.revision;
      _thumbMap = map;
      final keys = {for (final x in map.views.slides) x.topicId ?? ''};
      _engines.removeWhere((k, _) => !keys.contains(k));
    }
    final key = s.topicId ?? '';
    final hit = _thumbs[key];
    if (hit != null) return hit;
    final engine = _engines[key] ??= LayoutEngine(measurer: _measurer);
    engine.style = resolveDesign(map).layout;
    return _thumbs[key] = engine.layout(
      projectMap(
        map,
        rootId: s.topicId == null || s.topicId == map.root.id
            ? null
            : s.topicId,
        expandAll: false,
        elements: map.views.visibility,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.tab.document;
    return ListenableBuilder(
      listenable: Listenable.merge([doc, _state]),
      builder: (context, _) {
        final slides = doc.map.views.slides;
        final narrow = MediaQuery.sizeOf(context).width < 640;
        final p = context.palette;
        final list = _SlideList(
          slides: slides,
          selected: _state.selected?.id,
          horizontal: narrow,
          thumb: _thumb,
          onSelect: _state.select,
          onReorder: (a, b) => moveSlide(doc, a, b),
          onMenu: (s, pos) => _slideMenu(context, s, pos),
        );
        final body = slides.isEmpty
            ? _EmptySlides(ctx: widget.ctx, tab: widget.tab)
            : _SlideStage(
                ctx: widget.ctx,
                tab: widget.tab,
                state: _state,
                onRename: () => _rename(context, _state.selected!),
                onDelete: () => _delete(context, _state.selected!),
              );
        if (narrow) {
          return ColoredBox(
            key: const Key('slides-view'),
            color: p.canvas,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (slides.isNotEmpty) SizedBox(height: 104, child: list),
                if (slides.isNotEmpty)
                  Divider(height: 1, color: p.chromeLine),
                Expanded(child: body),
              ],
            ),
          );
        }
        return ColoredBox(
          key: const Key('slides-view'),
          color: p.canvas,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 236,
                decoration: BoxDecoration(
                  color: p.chrome,
                  border: Border(right: BorderSide(color: p.chromeLine)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ListHeader(ctx: widget.ctx, tab: widget.tab),
                    Expanded(child: list),
                  ],
                ),
              ),
              Expanded(child: body),
            ],
          ),
        );
      },
    );
  }

  Future<void> _rename(BuildContext context, MapSlide s) async {
    final name = await showTextPrompt(
      context,
      title: 'Folie umbenennen',
      initial: s.name,
      hint: 'Folienname',
    );
    if (name == null) return;
    renameSlide(widget.tab.document, s.id, name);
  }

  Future<void> _delete(BuildContext context, MapSlide s) async {
    deleteSlide(widget.tab.document, s.id);
  }

  Future<void> _slideMenu(
    BuildContext context,
    MapSlide s,
    Offset global,
  ) async {
    final v = await showAreoleMenu<String>(
      context,
      at: global,
      items: const [
        AreoleMenuItem(
          value: 'rename',
          label: 'Folie umbenennen',
          icon: Icons.edit_outlined,
        ),
        AreoleMenuItem(
          value: 'delete',
          label: 'Folie löschen',
          icon: Icons.delete_outline_rounded,
        ),
        AreoleMenuItem(
          value: 'play',
          label: 'Präsentation ab dieser Folie',
          icon: Icons.slideshow_rounded,
        ),
      ],
    );
    if (!context.mounted) return;
    switch (v) {
      case 'rename':
        await _rename(context, s);
      case 'delete':
        await _delete(context, s);
      case 'play':
        await startPresentation(
          context,
          widget.tab,
          startId: s.topicId ?? widget.tab.document.map.root.id,
        );
    }
  }
}

class _ListHeader extends StatelessWidget {
  const _ListHeader({required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = tab.document;
    return Container(
      height: 40,
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      child: Row(
        children: [
          Text(
            'Folien',
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${doc.map.views.slides.length}',
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12,
              color: p.textMuted,
              fontFeatures: kTabularFigures,
            ),
          ),
          const Spacer(),
          PopupMenuButton<String>(
            key: const Key('slides-menu'),
            tooltip: 'Folien',
            icon: Icon(Icons.more_horiz_rounded, size: 18, color: p.textBody),
            color: p.chrome,
            onSelected: (v) async {
              switch (v) {
                case 'new':
                  await ctx.workspace.commands['slides.fromTopic']?.run(ctx);
                case 'auto':
                  await ctx.workspace.commands['slides.auto']?.run(ctx);
                case 'play':
                  await ctx.workspace.commands['present.start']?.run(ctx);
                case 'clear':
                  final ok = await showConfirm(
                    context,
                    title: 'Alle Folien löschen',
                    message:
                        'Dies wird die Folien entfernen, aber nicht den '
                        'Inhalt der Map beeinflussen.',
                    confirm: 'Löschen',
                    danger: true,
                  );
                  if (ok) deleteAllSlides(doc);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'new',
                height: 34,
                enabled: doc.primary != null,
                child: const Text('Folie von Zweig erstellen'),
              ),
              const PopupMenuItem(
                value: 'auto',
                height: 34,
                child: Text('Folien automatisch erstellen'),
              ),
              const PopupMenuItem(
                value: 'play',
                height: 34,
                child: Text('Präsentation abspielen'),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'clear',
                height: 34,
                enabled: doc.map.views.slides.isNotEmpty,
                child: const Text('Alle Folien löschen'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SlideList extends StatelessWidget {
  const _SlideList({
    required this.slides,
    required this.selected,
    required this.horizontal,
    required this.thumb,
    required this.onSelect,
    required this.onReorder,
    required this.onMenu,
  });

  final List<MapSlide> slides;
  final String? selected;
  final bool horizontal;
  final MapLayout Function(MapSlide) thumb;
  final ValueChanged<String> onSelect;
  final void Function(int from, int to) onReorder;
  final void Function(MapSlide s, Offset global) onMenu;

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      key: const Key('slides-list'),
      scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
      padding: const EdgeInsets.all(10),
      buildDefaultDragHandles: false,
      itemCount: slides.length,
      onReorder: (a, b) => onReorder(a, b > a ? b - 1 : b),
      itemBuilder: (context, i) {
        final s = slides[i];
        final card = _SlideCard(
          index: i,
          slide: s,
          layout: thumb(s),
          selected: s.id == selected,
          compact: horizontal,
          onTap: () => onSelect(s.id),
          onMenu: (pos) => onMenu(s, pos),
        );
        return Padding(
          key: ValueKey(s.id),
          padding: horizontal
              ? const EdgeInsets.only(right: 8)
              : const EdgeInsets.only(bottom: 10),
          child: horizontal
              ? ReorderableDelayedDragStartListener(index: i, child: card)
              : ReorderableDragStartListener(index: i, child: card),
        );
      },
    );
  }
}

class _SlideCard extends StatelessWidget {
  const _SlideCard({
    required this.index,
    required this.slide,
    required this.layout,
    required this.selected,
    required this.compact,
    required this.onTap,
    required this.onMenu,
  });

  final int index;
  final MapSlide slide;
  final MapLayout layout;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w = compact ? 120.0 : 212.0;
    final h = compact ? 62.0 : 118.0;
    return GestureDetector(
      key: Key('slide-card-$index'),
      onTap: onTap,
      onSecondaryTapUp: (d) => onMenu(d.globalPosition),
      onLongPressStart: compact ? null : (d) => onMenu(d.globalPosition),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedContainer(
            duration: AreoleMotion.fast,
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: p.canvas,
              borderRadius: BorderRadius.circular(AreoleRadius.m),
              border: Border.all(
                color: selected ? p.accent : p.chromeLine,
                width: selected ? 2 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AreoleRadius.m - 1),
              child: CustomPaint(
                painter: MapThumbnailPainter(layout: layout, palette: p),
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: w,
            child: Row(
              children: [
                Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: selected ? p.accent : p.textMuted,
                    fontFeatures: kTabularFigures,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    slide.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: p.textBody,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SlideStage extends StatelessWidget {
  const _SlideStage({
    required this.ctx,
    required this.tab,
    required this.state,
    required this.onRename,
    required this.onDelete,
  });

  final CommandContext ctx;
  final OpenMap tab;
  final SlidesViewState state;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = state.selected!;
    final slides = tab.document.map.views.slides;
    final i = slides.indexOf(s);
    final narrow = MediaQuery.sizeOf(context).width < 640;
    Widget button(IconData icon, String tip, VoidCallback? onTap, String key) =>
        IconButton(
          key: Key(key),
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          onPressed: onTap,
          icon: Icon(icon, color: onTap == null ? p.textMuted : p.textBody),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 44,
          padding: const EdgeInsets.only(left: 16, right: 6),
          decoration: BoxDecoration(
            color: p.chrome,
            border: Border(bottom: BorderSide(color: p.chromeLine)),
          ),
          child: Row(
            children: [
              Icon(Icons.slideshow_rounded, size: 17, color: p.accent),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  narrow ? '${i + 1} · ${s.name}' : 'Folie ${i + 1} - ${s.name}',
                  key: const Key('slide-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
              ),
              const Spacer(),
              button(
                Icons.chevron_left_rounded,
                'Vorige Folie',
                i > 0 ? () => state.select(slides[i - 1].id) : null,
                'slide-prev',
              ),
              button(
                Icons.chevron_right_rounded,
                'Nächste Folie',
                i < slides.length - 1
                    ? () => state.select(slides[i + 1].id)
                    : null,
                'slide-next',
              ),
              if (!narrow) ...[
                button(Icons.edit_outlined, 'Folie umbenennen', onRename, 'slide-rename'),
                button(
                  Icons.delete_outline_rounded,
                  'Folie löschen',
                  onDelete,
                  'slide-delete',
                ),
              ],
              button(
                Icons.play_arrow_rounded,
                'Präsentation abspielen',
                () => startPresentation(
                  context,
                  tab,
                  startId: s.topicId ?? tab.document.map.root.id,
                ),
                'slide-play',
              ),
              if (narrow)
                button(
                  Icons.hub_outlined,
                  'Map anzeigen',
                  () => ctx.workspace.views.activate(tab, ViewRegistry.mapId),
                  'slide-show-map',
                )
              else
                TextButton(
                  key: const Key('slide-show-map'),
                  onPressed: () =>
                      ctx.workspace.views.activate(tab, ViewRegistry.mapId),
                  child: const Text('Map anzeigen'),
                ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: MapCanvas(
                  key: ObjectKey(state.canvas),
                  controller: state.canvas,
                  autofocus: false,
                  imageResolver: ctx.workspace.imageResolverFor?.call(tab),
                  onKeyEvent: (e) => ctx.workspace.commands.handleKey(
                    e,
                    ctx,
                    canvasFocused: true,
                  ),
                ),
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: ZoomBar(controller: state.canvas, compact: narrow),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptySlides extends StatelessWidget {
  const _EmptySlides({required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sel = tab.document.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.slideshow_outlined, size: 40, color: p.textMuted),
              const SizedBox(height: 12),
              Text(
                'In dieser Map sind keine Folien vorhanden.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Jede Folie zeigt einen Zweig der Map. Wählen Sie einen Zweig '
                'und dann „Folie von Zweig erstellen" (auch im Kontextmenü).',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 12.5,
                  color: p.textMuted,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    key: const Key('slides-empty-new'),
                    onPressed: sel == null
                        ? null
                        : () => unawaited(
                            ctx.workspace.commands['slides.fromTopic']!.run(ctx),
                          ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      sel == null
                          ? 'Folie von Zweig erstellen'
                          : 'Folie von „${sel.text}"',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  OutlinedButton(
                    key: const Key('slides-empty-auto'),
                    onPressed: () => unawaited(
                      ctx.workspace.commands['slides.auto']!.run(ctx),
                    ),
                    child: const Text('Folien automatisch erstellen'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
