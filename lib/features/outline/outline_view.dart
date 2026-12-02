// Gliederungsansicht (Referenz: „Gliederung"): dieselbe Map als
// eingerückte Liste mit Spalten Zweig · Markierungen · Priorität ·
// Fortschritt · Fällig · Ressourcen · Elemente. Arbeitet direkt auf dem
// `MapDocument` der Map – Auswahl, Undo, Filter, Drill-down und Suche sind
// dieselben wie auf der Fläche.
//
// Bedienung wie die Referenz: ↑/↓ Zeile, ← einklappen bzw. Eltern, → aufklappen
// bzw. erster Unterzweig, Bild↑/↓, alle Map-Kürzel (Enter, Einfg, F2, Entf …)
// über die Befehls-Registry. Ziehen: linke Hälfte des Ziels = Nebenzweig
// davor/danach, rechte Hälfte = Unterzweig; Strg beim Loslassen = kopieren.

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../filter/filter_controller.dart';
import '../filter/topic_filter.dart';
import '../search/search_controller.dart';
import '../search/search_engine.dart';
import '../search/spell/spell_service.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/map_view_state.dart';
import 'outline_rows.dart';

/// Breite der Spalten (Desktop).
abstract final class OutlineColumns {
  static const markers = 116.0;
  static const priority = 76.0;
  static const progress = 100.0;
  static const due = 96.0;
  static const resources = 128.0;
  static const elements = 78.0;
}

class OutlineView extends StatefulWidget {
  const OutlineView({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  State<OutlineView> createState() => OutlineViewState();
}

enum _DropKind { before, after, child }

class _Drop {
  const _Drop(this.rowId, this.kind);
  final String rowId;
  final _DropKind kind;

  @override
  bool operator ==(Object other) =>
      other is _Drop && other.rowId == rowId && other.kind == kind;

  @override
  int get hashCode => Object.hash(rowId, kind);
}

class OutlineViewState extends State<OutlineView> {
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode(debugLabel: 'Outline');
  List<OutlineRow> _rows = const [];
  String? _lastPrimary;
  String? _lastEditing;
  String? _anchor;
  _Drop? _drop;
  bool _compact = false;

  String? _lastTapId;
  DateTime? _lastTapAt;

  /// Ein Schlüssel je Zeile, um beim Ziehen die Zeilen-Geometrie zu finden.
  final Map<String, GlobalKey> _dropKeys = {};

  MapDocument get doc => widget.tab.document;
  MapViewState get view => MapViewState.of(widget.tab);

  double get _rowH => _compact ? 42 : 30;
  double get _rootH => _compact ? 54 : 48;
  double get _indent => _compact ? 18 : 22;

  /// Zeilen, wie sie gerade angezeigt werden (Tests).
  List<OutlineRow> get rows => _rows;

  @override
  void initState() {
    super.initState();
    _lastPrimary = doc.primaryId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && doc.editingId == null) _focus.requestFocus();
      _reveal(doc.primaryId, jump: true);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ Scrollen

  double _offsetOf(int index) => index <= 0 ? 0 : _rootH + (index - 1) * _rowH;

  void _reveal(String? id, {bool jump = false}) {
    if (id == null || !_scroll.hasClients) return;
    final i = _rows.indexWhere((r) => r.id == id);
    if (i < 0) return;
    final top = _offsetOf(i);
    final h = i == 0 ? _rootH : _rowH;
    final pos = _scroll.position;
    double? target;
    if (top < pos.pixels + 4) {
      target = top - _rowH;
    } else if (top + h > pos.pixels + pos.viewportDimension - 4) {
      target = top + h - pos.viewportDimension + _rowH;
    }
    if (target == null) return;
    target = target.clamp(0, pos.maxScrollExtent);
    if (jump) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: AreoleMotion.normal,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _afterBuild() {
    final p = doc.primaryId;
    final editing = doc.editingId;
    if (p != _lastPrimary || editing != _lastEditing) {
      _lastPrimary = p;
      if (_lastEditing != null && editing == null && mounted) {
        _focus.requestFocus();
      }
      _lastEditing = editing;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reveal(p);
      });
    }
  }

  // ------------------------------------------------------------ Auswahl

  void _selectRow(String id, {bool shift = false, bool ctrl = false}) {
    if (ctrl) {
      doc.select(id, mode: SelectMode.toggle);
      _anchor = id;
      return;
    }
    if (shift && _anchor != null) {
      final a = _rows.indexWhere((r) => r.id == _anchor);
      final b = _rows.indexWhere((r) => r.id == id);
      if (a >= 0 && b >= 0) {
        final lo = a < b ? a : b, hi = a < b ? b : a;
        doc.setSelection([
          for (var i = lo; i <= hi; i++)
            if (i != b) _rows[i].id,
          id,
        ]);
        return;
      }
    }
    _anchor = id;
    doc.select(id);
  }

  void _moveBy(int delta, {bool extend = false}) {
    if (_rows.isEmpty) return;
    final cur = _rows.indexWhere((r) => r.id == doc.primaryId);
    final next = cur < 0 ? 0 : (cur + delta).clamp(0, _rows.length - 1);
    final id = _rows[next].id;
    if (extend) {
      _anchor ??= cur < 0 ? id : _rows[cur].id;
      doc.select(id, mode: SelectMode.add);
    } else {
      _anchor = id;
      doc.select(id);
    }
  }

  // ------------------------------------------------------------ Tastatur

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (doc.editingId != null) return KeyEventResult.ignored;
    final hw = HardwareKeyboard.instance;
    final ctrl = hw.isControlPressed || hw.isMetaPressed;
    final alt = hw.isAltPressed;
    final shift = hw.isShiftPressed;
    final down = e is KeyDownEvent || e is KeyRepeatEvent;
    final k = e.logicalKey;
    if (down && !ctrl && !alt) {
      final row = _rows.where((r) => r.id == doc.primaryId).firstOrNull;
      if (k == LogicalKeyboardKey.arrowDown) {
        _moveBy(1, extend: shift);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowUp) {
        _moveBy(-1, extend: shift);
        return KeyEventResult.handled;
      }
      final page = _scroll.hasClients
          ? (_scroll.position.viewportDimension / _rowH).floor() - 1
          : 10;
      if (k == LogicalKeyboardKey.pageDown) {
        _moveBy(page < 1 ? 1 : page, extend: shift);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.pageUp) {
        _moveBy(-(page < 1 ? 1 : page), extend: shift);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowLeft && !shift) {
        if (row == null) return KeyEventResult.handled;
        if (row.hasChildren && !row.collapsed) {
          doc.setCollapsed(row.id, true);
        } else if (row.parentId != null) {
          doc.select(row.parentId!);
        }
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowRight && !shift) {
        if (row == null) return KeyEventResult.handled;
        if (row.collapsed) {
          doc.setCollapsed(row.id, false);
        } else if (row.hasChildren) {
          doc.select(row.topic.children.first.id);
        }
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.space && e is KeyDownEvent) {
        final id = doc.primaryId;
        if (id != null) {
          doc.beginEdit(id, caret: shift ? EditCaret.start : EditCaret.end);
        }
        return KeyEventResult.handled;
      }
    }
    final ctx = CommandContext(widget.ctx.workspace, context);
    final r = widget.ctx.workspace.commands.handleKey(
      e,
      ctx,
      canvasFocused: true,
    );
    if (r != KeyEventResult.ignored) return r;
    if (down && !ctrl && !alt) {
      final ch = e.character;
      if (ch != null &&
          ch.isNotEmpty &&
          ch.runes.first >= 0x20 &&
          ch.runes.first != 0x7f) {
        final id = doc.primaryId;
        if (id != null) {
          doc.beginEdit(id, seed: ch);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  // ------------------------------------------------------------ Ziehen

  List<String> _dragIds(String id) =>
      doc.isSelected(id) ? doc.selection.toList() : [id];

  bool _canDrop(List<String> ids, OutlineRow target, _DropKind kind) {
    final t = doc.findById(target.id);
    if (t == null) return false;
    final parent = kind == _DropKind.child
        ? t
        : (target.parentId == null ? null : doc.findById(target.parentId!));
    if (parent == null) return false;
    for (final id in ids) {
      final m = doc.findById(id);
      if (m == null || !doc.canMove(m, parent)) return false;
      if (kind != _DropKind.child && id == target.id) return false;
    }
    return true;
  }

  _DropKind _dropKindAt(OutlineRow row, Offset local, double width) {
    if (row.kind == OutlineKind.central ||
        row.kind == OutlineKind.callout ||
        row.parentId == null) {
      return _DropKind.child;
    }
    final textStart = 16 + row.depth * _indent;
    final textWidth = (_compact ? width : _branchWidth(width)) - textStart;
    if (local.dx > textStart + textWidth / 2) return _DropKind.child;
    final h = row.kind == OutlineKind.central ? _rootH : _rowH;
    return local.dy < h / 2 ? _DropKind.before : _DropKind.after;
  }

  double _branchWidth(double total) =>
      total -
      OutlineColumns.markers -
      OutlineColumns.priority -
      OutlineColumns.progress -
      OutlineColumns.due -
      OutlineColumns.resources -
      OutlineColumns.elements;

  void _applyDrop(List<String> ids, _Drop d) {
    final target = _rows.firstWhere((r) => r.id == d.rowId);
    final copy = HardwareKeyboard.instance.isControlPressed;
    String parentId;
    int? index;
    if (d.kind == _DropKind.child) {
      parentId = target.id;
    } else {
      parentId = target.parentId!;
      final parent = doc.findById(parentId)!;
      final i = parent.children.indexWhere((c) => c.id == target.id);
      index = d.kind == _DropKind.before ? i : i + 1;
    }
    if (copy) {
      doc.duplicateTopics(ids, parentId, index: index);
    } else {
      doc.moveTopics(ids, parentId, index: index);
      doc.setSelection(ids);
    }
  }

  // ------------------------------------------------------------ Kontextmenü

  Future<void> _contextMenu(Offset global) async {
    final ws = widget.ctx.workspace;
    final ctx = CommandContext(ws, context);
    final p = context.palette;
    final chosen = await showMenu<AreoleCommand>(
      context: context,
      position: RelativeRect.fromLTRB(
        global.dx,
        global.dy,
        global.dx,
        global.dy,
      ),
      color: p.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        side: BorderSide(color: p.chromeLine),
      ),
      items: [
        for (final c in ws.commands.contextMenu)
          PopupMenuItem<AreoleCommand>(
            value: c,
            enabled: c.enabled(ctx),
            height: 36,
            child: Row(
              children: [
                Icon(c.icon ?? c.menu.icon, size: 17, color: p.textBody),
                const SizedBox(width: 12),
                Expanded(child: Text(c.label)),
                if (c.shortcutLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 18),
                    child: Text(
                      c.shortcutLabel!,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 11.5,
                        color: p.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
    if (chosen != null) await chosen.run(ctx);
    if (mounted && doc.editingId == null) _focus.requestFocus();
  }

  // ------------------------------------------------------------ Aufbau

  @override
  Widget build(BuildContext context) {
    final search = MapSearchController.of(widget.tab);
    final filter = FilterController.of(widget.tab);
    return ListenableBuilder(
      listenable: Listenable.merge([doc, view, search, filter]),
      builder: (context, _) {
        _rows = outlineRows(view.projected);
        if (_dropKeys.length > _rows.length * 2) {
          final ids = _rows.map((r) => r.id).toSet();
          _dropKeys.removeWhere((id, _) => !ids.contains(id));
        }
        _afterBuild();
        final p = context.palette;
        return LayoutBuilder(
          builder: (context, c) {
            _compact = c.maxWidth < 640;
            final width = c.maxWidth;
            return Container(
              key: const Key('outline-view'),
              color: p.canvas,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_compact) _Header(palette: p, topPad: _topPad),
                  Expanded(
                    child: Focus(
                      focusNode: _focus,
                      onKeyEvent: _onKey,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => _focus.requestFocus(),
                        child: ListView.builder(
                          key: const Key('outline-list'),
                          controller: _scroll,
                          padding: EdgeInsets.only(
                            top: _compact ? _topPad : 0,
                            bottom: 96,
                          ),
                          itemExtentBuilder: (i, _) => i == 0 ? _rootH : _rowH,
                          itemCount: _rows.length,
                          itemBuilder: (context, i) =>
                              _buildRow(context, _rows[i], width, search),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// Platz oben für schwebende Leisten (Filter, Suche, Brotkrumen).
  double get _topPad {
    // Die Suchleiste schwebt rechts über den Spalten, Filterleiste und
    // Brotkrumen brauchen Platz oben.
    final f = FilterController.of(widget.tab);
    final filtered = f.isFiltered || !f.criteria.isEmpty || view.isDrilled;
    if (!filtered) return 0;
    return _compact ? 64 : 52;
  }

  Widget _buildRow(
    BuildContext context,
    OutlineRow row,
    double width,
    MapSearchController search,
  ) {
    final selected = doc.isSelected(row.id);
    final editing = doc.editingId == row.id;
    final drop = _drop?.rowId == row.id ? _drop!.kind : null;
    final h = row.kind == OutlineKind.central ? _rootH : _rowH;
    Widget content = _OutlineRowView(
      key: ValueKey('outline-row-${row.id}'),
      row: row,
      doc: doc,
      compact: _compact,
      indent: _indent,
      height: h,
      selected: selected,
      primary: doc.primaryId == row.id,
      editing: editing,
      drop: drop,
      filterMatch: view.filterMatches.contains(row.id),
      searchHits: search.isOpen
          ? search.hitsIn(row.id, SearchField.text).toList()
          : const [],
      searchCurrent: search.isOpen && search.currentId == row.id,
      onTapDown: (d) {
        final hw = HardwareKeyboard.instance;
        if (doc.editingId != null && doc.editingId != row.id) {
          doc.commitEdit();
        }
        // Doppelklick selbst erkennen: ein DoubleTap-Erkenner würde jeden
        // Einzelklick (z. B. auf Marker) um 300 ms verzögern.
        final now = DateTime.now();
        final dbl =
            _lastTapId == row.id &&
            _lastTapAt != null &&
            now.difference(_lastTapAt!) < kDoubleTapTimeout &&
            !hw.isShiftPressed &&
            !hw.isControlPressed;
        _lastTapId = row.id;
        _lastTapAt = dbl ? null : now;
        if (dbl) {
          doc.beginEdit(row.id);
          return;
        }
        _selectRow(
          row.id,
          shift: hw.isShiftPressed,
          ctrl: hw.isControlPressed || hw.isMetaPressed,
        );
        if (doc.editingId == null) _focus.requestFocus();
      },
      onToggle: () {
        if (HardwareKeyboard.instance.isShiftPressed) {
          doc.setCollapsedDeep(row.id, !row.collapsed);
        } else {
          doc.toggleCollapsed(row.id);
        }
      },
      onContextMenu: (g) {
        if (!doc.isSelected(row.id)) doc.select(row.id);
        _contextMenu(g);
      },
      onEditDone: () => _focus.requestFocus(),
    );
    if (editing) return content;
    if (row.kind != OutlineKind.central) {
      final ids = _dragIds(row.id);
      final feedback = _DragFeedback(text: row.topic.text, count: ids.length);
      void end(DraggableDetails _) => setState(() => _drop = null);
      // Handy/Tablet: erst nach langem Drücken ziehen (Wischen scrollt),
      // Desktop: sofort.
      final touch =
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;
      content = touch
          ? LongPressDraggable<List<String>>(
              data: ids,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: feedback,
              onDragEnd: end,
              child: content,
            )
          : Draggable<List<String>>(
              data: ids,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: feedback,
              onDragEnd: end,
              child: content,
            );
    }
    final rowKey = _dropKeys.putIfAbsent(row.id, GlobalKey.new);
    return DragTarget<List<String>>(
      key: rowKey,
      onWillAcceptWithDetails: (d) => true,
      onMove: (d) {
        final box = rowKey.currentContext?.findRenderObject();
        if (box is! RenderBox) return;
        final local = box.globalToLocal(d.offset);
        final kind = _dropKindAt(row, local, width);
        final next = _canDrop(d.data, row, kind) ? _Drop(row.id, kind) : null;
        if (next != _drop) setState(() => _drop = next);
      },
      onLeave: (_) {
        if (_drop?.rowId == row.id) setState(() => _drop = null);
      },
      onAcceptWithDetails: (d) {
        final target = _drop;
        setState(() => _drop = null);
        if (target != null && target.rowId == row.id) {
          _applyDrop(d.data, target);
        }
      },
      builder: (context, _, _) => content,
    );
  }
}

// ------------------------------------------------------------ Kopfzeile

class _Header extends StatelessWidget {
  const _Header({required this.palette, required this.topPad});
  final AreolePalette palette;
  final double topPad;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final style = TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 10.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.5,
      color: p.textMuted,
    );
    Widget col(String label, double w, {TextAlign align = TextAlign.left}) =>
        SizedBox(
          width: w,
          child: Text(
            label.toUpperCase(),
            style: style,
            textAlign: align,
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
          ),
        );
    return Container(
      height: 32 + topPad,
      padding: EdgeInsets.only(left: 16, right: 8, top: topPad),
      decoration: BoxDecoration(
        color: p.chrome,
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      child: Row(
        children: [
          Expanded(child: Text('ZWEIG', style: style)),
          col('Markierungen', OutlineColumns.markers),
          col('Priorität', OutlineColumns.priority),
          col('Fortschritt', OutlineColumns.progress),
          col('Fällig', OutlineColumns.due),
          col('Ressourcen', OutlineColumns.resources),
          col('Elemente', OutlineColumns.elements),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ Zeile

class _OutlineRowView extends StatefulWidget {
  const _OutlineRowView({
    super.key,
    required this.row,
    required this.doc,
    required this.compact,
    required this.indent,
    required this.height,
    required this.selected,
    required this.primary,
    required this.editing,
    required this.drop,
    required this.filterMatch,
    required this.searchHits,
    required this.searchCurrent,
    required this.onTapDown,
    required this.onToggle,
    required this.onContextMenu,
    required this.onEditDone,
  });

  final OutlineRow row;
  final MapDocument doc;
  final bool compact;
  final double indent;
  final double height;
  final bool selected;
  final bool primary;
  final bool editing;
  final _DropKind? drop;
  final bool filterMatch;
  final List<SearchHit> searchHits;
  final bool searchCurrent;
  final void Function(TapDownDetails d) onTapDown;
  final VoidCallback onToggle;
  final void Function(Offset global) onContextMenu;
  final VoidCallback onEditDone;

  @override
  State<_OutlineRowView> createState() => _OutlineRowViewState();
}

class _OutlineRowViewState extends State<_OutlineRowView> {
  bool _hover = false;

  OutlineRow get row => widget.row;
  Topic get t => row.topic;

  TextStyle _textStyle(AreolePalette p) {
    final base = widget.compact ? 15.0 : 13.5;
    final (size, weight, color) = switch (row.kind) {
      OutlineKind.central => (
        widget.compact ? 19.0 : 17.0,
        FontWeight.w700,
        p.text,
      ),
      OutlineKind.main => (base + 0.5, FontWeight.w600, p.text),
      OutlineKind.floating => (base, FontWeight.w500, p.text),
      _ => (base, FontWeight.w400, p.textBody),
    };
    final fileColor = t.font.color == null
        ? null
        : p.adaptText(Color(t.font.color!));
    return TextStyle(
      fontFamily: kAreoleFont,
      fontSize: size,
      height: 1.25,
      fontWeight: t.font.bold == true ? FontWeight.w700 : weight,
      fontStyle: t.font.italic == true || row.kind == OutlineKind.callout
          ? FontStyle.italic
          : FontStyle.normal,
      decoration: TextDecoration.combine([
        if (t.font.underline == true) TextDecoration.underline,
        if (t.font.strikethrough == true) TextDecoration.lineThrough,
      ]),
      color: fileColor ?? color,
    );
  }

  Color _branchColor(AreolePalette p) {
    if (t.lineColor != null) return p.adaptText(Color(t.lineColor!));
    if (row.branchIndex < 0) return p.accent;
    return p.branch(row.branchIndex);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final selected = widget.selected;
    final central = row.kind == OutlineKind.central;
    Color? bg;
    if (central) bg = p.chromeRaised;
    if (_hover && !selected) bg = p.accentSoft.withValues(alpha: 0.45);
    if (selected) bg = p.accentSoft;
    if (widget.drop == _DropKind.child) bg = p.accentSoft;

    final branch = _branchColor(p);
    final textStart = 16 + row.depth * widget.indent;

    final rowContent = Row(
      children: [
        Expanded(child: _branchCell(p, branch, textStart)),
        if (!widget.compact) ...[
          SizedBox(width: OutlineColumns.markers, child: _markers(p)),
          SizedBox(
            width: OutlineColumns.priority,
            child: Align(
              alignment: Alignment.centerLeft,
              child: t.task.priority == null
                  ? null
                  : _clickable(
                      key: Key('outline-prio-${t.id}'),
                      onTap: () =>
                          widget.doc.cycleMarker(t.id, MarkerKind.priority),
                      child: PriorityMarkerView(t.task.priority!, size: 17),
                    ),
            ),
          ),
          SizedBox(width: OutlineColumns.progress, child: _progress(p)),
          SizedBox(width: OutlineColumns.due, child: _due(p)),
          SizedBox(
            width: OutlineColumns.resources,
            child: Text(
              t.task.resources.join(', '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                color: p.textMuted,
              ),
            ),
          ),
          SizedBox(width: OutlineColumns.elements, child: _elements(p)),
        ],
        const SizedBox(width: 8),
      ],
    );

    Widget result = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTapDown,
        onSecondaryTapDown: (d) => widget.onContextMenu(d.globalPosition),
        child: CustomPaint(
          foregroundPainter: _RowDecorPainter(
            depth: row.depth,
            indent: widget.indent,
            guide: p.chromeLine,
            accent: p.accent,
            selected: selected,
            primary: widget.primary,
            drop: widget.drop,
            textStart: textStart,
            central: central,
          ),
          child: AnimatedContainer(
            duration: AreoleMotion.fast,
            height: widget.height,
            decoration: BoxDecoration(
              color: bg,
              border: central
                  ? Border(bottom: BorderSide(color: p.chromeLine))
                  : null,
            ),
            child: rowContent,
          ),
        ),
      ),
    );
    if (t.faded) {
      result = Opacity(opacity: kFadedOpacity + 0.12, child: result);
    }
    return result;
  }

  Widget _clickable({
    required Widget child,
    required VoidCallback onTap,
    Key? key,
  }) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(3), child: child),
    ),
  );

  Widget _branchCell(AreolePalette p, Color branch, double textStart) {
    final central = row.kind == OutlineKind.central;
    final toggle = row.hasChildren && !central;
    final lead = SizedBox(
      width: 22,
      child: toggle
          ? _clickable(
              key: Key('outline-toggle-${t.id}'),
              onTap: widget.onToggle,
              child: AnimatedRotation(
                turns: row.collapsed ? 0 : 0.25,
                duration: AreoleMotion.normal,
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: row.collapsed ? p.accent : p.textMuted,
                ),
              ),
            )
          : central
          ? null
          : Center(child: _bullet(p, branch)),
    );
    final style = _textStyle(p);
    final children = <Widget>[
      SizedBox(width: textStart - (central ? 0 : 22)),
      if (!central) lead,
      if (widget.filterMatch)
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
          ),
        ),
      if (widget.compact) ..._inlineMarkers(p),
      Flexible(
        child: widget.editing
            ? _OutlineEditor(
                key: ValueKey('outline-editor-${t.id}'),
                doc: widget.doc,
                topicId: t.id,
                style: style,
                palette: p,
                onDone: widget.onEditDone,
              )
            : _text(p, style),
      ),
      if (row.collapsed)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: _countPill(p, t.children.length),
        ),
      if (widget.compact && t.tags.isNotEmpty) ...[
        const SizedBox(width: 6),
        Flexible(child: _tags(p, max: 2)),
      ],
      const SizedBox(width: 8),
    ];
    return Row(children: children);
  }

  Widget _bullet(AreolePalette p, Color branch) {
    switch (row.kind) {
      case OutlineKind.main:
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: branch, shape: BoxShape.circle),
        );
      case OutlineKind.callout:
        return Icon(
          Icons.chat_bubble_outline_rounded,
          size: 13,
          color: p.textMuted,
        );
      case OutlineKind.floating:
        return Icon(Icons.crop_square_rounded, size: 13, color: p.textMuted);
      default:
        return Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: branch.withValues(alpha: 0.7),
            shape: BoxShape.circle,
          ),
        );
    }
  }

  Widget _text(AreolePalette p, TextStyle style) {
    final hits = widget.searchHits;
    final text = t.text.isEmpty ? ' ' : t.text.replaceAll('\n', ' ⏎ ');
    if (hits.isEmpty || text != t.text) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final spans = <TextSpan>[];
    var at = 0;
    final mark = style.copyWith(
      backgroundColor: p.accent.withValues(
        alpha: widget.searchCurrent ? 0.42 : 0.2,
      ),
    );
    for (final h in hits) {
      if (h.start < at || h.start + h.length > text.length) continue;
      if (h.start > at) spans.add(TextSpan(text: text.substring(at, h.start)));
      spans.add(
        TextSpan(
          text: text.substring(h.start, h.start + h.length),
          style: mark,
        ),
      );
      at = h.start + h.length;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _countPill(AreolePalette p, int n) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: p.accentSoft,
      borderRadius: BorderRadius.circular(AreoleRadius.pill),
    ),
    child: Text(
      '+$n',
      style: TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: p.accent,
        fontFeatures: kTabularFigures,
      ),
    ),
  );

  List<Widget> _inlineMarkers(AreolePalette p) => [
    if (t.task.percentage != null)
      Padding(
        padding: const EdgeInsets.only(right: 5),
        child: _clickable(
          onTap: () => widget.doc.cycleMarker(t.id, MarkerKind.progress),
          child: ProgressMarkerView(t.task.percentage!, size: 17),
        ),
      ),
    if (t.task.priority != null)
      Padding(
        padding: const EdgeInsets.only(right: 5),
        child: PriorityMarkerView(t.task.priority!, size: 17),
      ),
    for (final u in t.icons.take(3))
      Padding(
        padding: const EdgeInsets.only(right: 5),
        child: StockIconView(u, size: 17),
      ),
  ];

  Widget _markers(AreolePalette p) {
    if (t.icons.isEmpty && t.tags.isEmpty) return const SizedBox.shrink();
    return ClipRect(
      child: Row(
        children: [
          for (final u in t.icons.take(4))
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Tooltip(
                message: StockIcons.info(u)?.label ?? u,
                child: StockIconView(u, size: 16),
              ),
            ),
          if (t.tags.isNotEmpty) Flexible(child: _tags(p, max: 2)),
        ],
      ),
    );
  }

  Widget _tags(AreolePalette p, {int max = 2}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final tag in t.tags.take(max))
        Flexible(
          child: Container(
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: p.chromeRaised,
              border: Border.all(color: p.chromeLine),
              borderRadius: BorderRadius.circular(AreoleRadius.pill),
            ),
            child: Text(
              tag,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 10.5,
                color: p.textBody,
              ),
            ),
          ),
        ),
    ],
  );

  Widget _progress(AreolePalette p) {
    final pct = t.task.percentage;
    if (pct == null) return const SizedBox.shrink();
    return Row(
      children: [
        _clickable(
          key: Key('outline-progress-${t.id}'),
          onTap: () => widget.doc.cycleMarker(t.id, MarkerKind.progress),
          child: ProgressMarkerView(pct, size: 17),
        ),
        const SizedBox(width: 4),
        // Nur Zwischenstände als Zahl – 0 % und erledigt sagt das Symbol.
        if (pct > 0 && pct < 100)
          Text(
            '$pct %',
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12,
              color: p.textMuted,
              fontFeatures: kTabularFigures,
            ),
          ),
      ],
    );
  }

  Widget _due(AreolePalette p) {
    final d = t.task.dueDate;
    if (d == null) return const SizedBox.shrink();
    final overdue =
        dueBucket(d, DateTime.now()) == DueFilter.overdue &&
        (t.task.percentage ?? 0) < 100;
    String two(int v) => v.toString().padLeft(2, '0');
    return Text(
      '${two(d.day)}.${two(d.month)}.${d.year}',
      style: TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 12,
        fontWeight: overdue ? FontWeight.w600 : FontWeight.w400,
        color: overdue ? p.warning : p.textBody,
        fontFeatures: kTabularFigures,
      ),
    );
  }

  Widget _elements(AreolePalette p) {
    final kinds = [
      if (t.notesXhtml != null && t.notesXhtml!.isNotEmpty) TopicIndicator.note,
      if (t.hyperlink != null) TopicIndicator.link,
      if (t.attachments.isNotEmpty) TopicIndicator.attachment,
      if (t.comments.isNotEmpty) TopicIndicator.comment,
    ];
    if (kinds.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        for (final k in kinds)
          Padding(
            padding: const EdgeInsets.only(right: 5),
            child: CustomPaint(
              size: const Size.square(14),
              painter: _IndicatorPainter(k, p.textMuted),
            ),
          ),
      ],
    );
  }
}

class _IndicatorPainter extends CustomPainter {
  _IndicatorPainter(this.kind, this.color);
  final TopicIndicator kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      TaskMarkers.paintIndicator(canvas, Offset.zero & size, kind, color);

  @override
  bool shouldRepaint(_IndicatorPainter old) =>
      old.kind != kind || old.color != color;
}

/// Einrückungs-Hilfslinien, Auswahlbalken und Drop-Anzeige.
class _RowDecorPainter extends CustomPainter {
  _RowDecorPainter({
    required this.depth,
    required this.indent,
    required this.guide,
    required this.accent,
    required this.selected,
    required this.primary,
    required this.drop,
    required this.textStart,
    required this.central,
  });

  final int depth;
  final double indent;
  final Color guide;
  final Color accent;
  final bool selected;
  final bool primary;
  final _DropKind? drop;
  final double textStart;
  final bool central;

  @override
  void paint(Canvas canvas, Size size) {
    final g = Paint()
      ..color = guide
      ..strokeWidth = 1;
    for (var i = 1; i < depth; i++) {
      final x = 16 + i * indent - indent / 2 + 0.5;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), g);
    }
    if (selected) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 3, 3, size.height - 6),
          const Radius.circular(2),
        ),
        Paint()..color = primary ? accent : accent.withValues(alpha: 0.5),
      );
    }
    final a = Paint()
      ..color = accent
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final x0 = central ? 16.0 : textStart - 22;
    switch (drop) {
      case _DropKind.before:
        canvas.drawLine(Offset(x0, 1), Offset(size.width - 8, 1), a);
        canvas.drawCircle(Offset(x0, 1), 3.5, Paint()..color = accent);
      case _DropKind.after:
        final y = size.height - 1;
        canvas.drawLine(Offset(x0, y), Offset(size.width - 8, y), a);
        canvas.drawCircle(Offset(x0, y), 3.5, Paint()..color = accent);
      case _DropKind.child:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x0, 2, size.width - x0 - 8, size.height - 4),
            const Radius.circular(AreoleRadius.m),
          ),
          Paint()
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      case null:
        break;
    }
  }

  @override
  bool shouldRepaint(_RowDecorPainter old) =>
      old.depth != depth ||
      old.selected != selected ||
      old.primary != primary ||
      old.drop != drop ||
      old.guide != guide ||
      old.indent != indent;
}

class _DragFeedback extends StatelessWidget {
  const _DragFeedback({required this.text, required this.count});
  final String text;
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Transform.translate(
      offset: const Offset(14, 8),
      child: Material(
        color: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 260),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.chrome,
            borderRadius: BorderRadius.circular(AreoleRadius.pill),
            border: Border.all(color: p.accent),
            boxShadow: AreoleShadows.float(p.brightness),
          ),
          child: Text(
            count > 1 ? '$text  +${count - 1}' : text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: p.text,
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Inline-Editor

class _OutlineEditor extends StatefulWidget {
  const _OutlineEditor({
    super.key,
    required this.doc,
    required this.topicId,
    required this.style,
    required this.palette,
    required this.onDone,
  });

  final MapDocument doc;
  final String topicId;
  final TextStyle style;
  final AreolePalette palette;
  final VoidCallback onDone;

  @override
  State<_OutlineEditor> createState() => _OutlineEditorState();
}

class _OutlineEditorState extends State<_OutlineEditor> {
  late final TextEditingController _text;
  final FocusNode _focus = FocusNode(debugLabel: 'OutlineEditor');
  bool _closed = false;

  MapDocument get doc => widget.doc;

  @override
  void initState() {
    super.initState();
    final seed = doc.editSeed;
    final initial = seed ?? doc.findById(widget.topicId)?.text ?? '';
    _text = TextEditingController(text: initial)
      ..selection = seed != null || doc.editCaret == EditCaret.end
          ? TextSelection.collapsed(offset: initial.length)
          : doc.editCaret == EditCaret.start
          ? const TextSelection.collapsed(offset: 0)
          : TextSelection(baseOffset: 0, extentOffset: initial.length);
    _focus.addListener(() {
      if (!_focus.hasFocus && !_closed) _commit();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (seed != null) doc.updateEditText(seed);
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    if (_closed) return;
    _closed = true;
    if (doc.editingId == widget.topicId) doc.commitEdit();
    widget.onDone();
  }

  void _cancel() {
    if (_closed) return;
    _closed = true;
    if (doc.editingId == widget.topicId) doc.cancelEdit();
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
    return CallbackShortcuts(
      bindings: platformBindings({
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
      }),
      child: TextField(
        key: const Key('outline-editor'),
        controller: _text,
        focusNode: _focus,
        maxLines: 1,
        style: widget.style,
        cursorColor: widget.palette.accent,
        cursorWidth: 1.6,
        spellCheckConfiguration: AreoleSpelling.configuration(context),
        contextMenuBuilder: AreoleSpelling.buildContextMenu,
        onSubmitted: (_) => _commit(),
        onChanged: doc.updateEditText,
        decoration: const InputDecoration(
          isCollapsed: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}
