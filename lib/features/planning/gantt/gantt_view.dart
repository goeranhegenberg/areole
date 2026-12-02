// Gantt-Ansicht wie in Referenz 17: links die Zweig-Gliederung (Aufgabe ·
// Start · Fällig · Dauer · % · Ressourcen, eingeklappt synchron mit der Map),
// rechts die Zeitachse (Tag/Woche/Monat, Wochenenden grau, Heute-Linie),
// Balken mit Fortschritt, Sammelbalken, Meilenstein-Rauten und
// Abhängigkeitspfeile. Standard ist wie in der Referenz die geteilte Ansicht:
// Map oben, Gantt unten (Trenner ziehbar); wie in der Referenz lässt sich das
// Gantt auch oben, links oder rechts andocken, „Gantt allein" füllt das
// Fenster. Drucken/Exportieren und „Gantt-Diagramm kopieren" in der Leiste
// (`gantt_print_dialog.dart`).
//
// Bedienung: Balken ziehen = verschieben (Mehrfachauswahl zieht mit,
// Sammelbalken ziehen ihre Unterzweige), Rand ziehen = Start/Ende, Kreis am
// Balkenende auf einen anderen Balken ziehen = Abhängigkeit „Ende → Anfang",
// in einer Zeile ohne Termin ziehen = Termin aufziehen, Pfeil anklicken +
// Entf = Abhängigkeit entfernen, Rechtsklick = Menü, leere Fläche ziehen =
// verschieben, Umschalt+Mausrad = waagerecht, Strg+Mausrad = Zeitachse.
// Jede Änderung ist ein Undo-Schritt im selben `MapDocument`.

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design/areole_theme.dart';
import '../../../design/icons/task_markers.dart';
import '../../../design/tokens.dart';
import '../../../document/map_document.dart';
import '../../../document/revision_memo.dart';
import '../../../model/mind_map.dart';
import '../../shell/commands.dart';
import '../../shell/workspace.dart';
import '../../views/map_view_state.dart';
import '../plan_actions.dart';
import '../plan_dates.dart';
import '../plan_model.dart';
import '../plan_widgets.dart';
import '../planning_state.dart';
import '../resource_model.dart';
import 'gantt_geometry.dart';
import 'gantt_painter.dart';
import 'gantt_print_dialog.dart';

/// Geteilte Ansicht: Map und Gantt nebeneinander bzw. übereinander (Lage
/// [PlanningState.dock], Standard Gantt unten); Handy und „Gantt allein":
/// nur das Gantt-Diagramm.
class GanttSplitView extends StatelessWidget {
  const GanttSplitView({
    super.key,
    required this.ctx,
    required this.tab,
    required this.mapView,
  });

  final CommandContext ctx;
  final OpenMap tab;
  final Widget mapView;

  @override
  Widget build(BuildContext context) {
    final st = PlanningState.of(tab);
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) => LayoutBuilder(
        builder: (context, c) {
          final mobile = c.maxWidth < 600;
          final panel = GanttPanel(ctx: ctx, tab: tab, split: !mobile && !st.ganttAlone);
          if (mobile || st.ganttAlone) return panel;
          final dock = st.dock;
          if (dock.vertical) {
            final ganttH = (c.maxHeight * st.split).clamp(160.0, c.maxHeight - 120);
            // Ziehen nach unten verkleinert ein unteres Gantt, vergrößert ein oberes.
            final sign = dock == GanttDock.bottom ? -1 : 1;
            final handle = _SplitHandle(
              vertical: false,
              onDrag: (dy) => st.split = (ganttH + sign * dy) / c.maxHeight,
            );
            final gantt = SizedBox(height: ganttH - 7, child: panel);
            return Column(
              children: dock == GanttDock.bottom
                  ? [Expanded(child: mapView), handle, gantt]
                  : [gantt, handle, Expanded(child: mapView)],
            );
          }
          final ganttW = (c.maxWidth * st.split).clamp(320.0, c.maxWidth - 200);
          final sign = dock == GanttDock.right ? -1 : 1;
          final handle = _SplitHandle(
            vertical: true,
            onDrag: (dx) => st.split = (ganttW + sign * dx) / c.maxWidth,
          );
          final gantt = SizedBox(width: ganttW - 7, child: panel);
          return Row(
            children: dock == GanttDock.right
                ? [Expanded(child: mapView), handle, gantt]
                : [gantt, handle, Expanded(child: mapView)],
          );
        },
      ),
    );
  }
}

/// Verstellbarer Teiler zwischen Map und Gantt ([vertical] = senkrechter
/// Balken für Gantt links/rechts).
class _SplitHandle extends StatelessWidget {
  const _SplitHandle({required this.onDrag, this.vertical = false});
  final ValueChanged<double> onDrag;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      cursor: vertical
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      child: GestureDetector(
        key: const Key('gantt-split-handle'),
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: vertical ? null : (d) => onDrag(d.delta.dy),
        onHorizontalDragUpdate: vertical ? (d) => onDrag(d.delta.dx) : null,
        child: Container(
          height: vertical ? null : 7,
          width: vertical ? 7 : null,
          decoration: BoxDecoration(
            color: p.chromeRaised,
            border: vertical
                ? Border(
                    left: BorderSide(color: p.chromeLine),
                    right: BorderSide(color: p.chromeLine),
                  )
                : Border(
                    top: BorderSide(color: p.chromeLine),
                    bottom: BorderSide(color: p.chromeLine),
                  ),
          ),
          alignment: Alignment.center,
          child: Container(
            width: vertical ? 3 : 36,
            height: vertical ? 36 : 3,
            decoration: BoxDecoration(
              color: p.textMuted.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

/// Spalten der Aufgabenliste links (je nach Breite).
enum _Cols { name, compact, full }

class GanttPanel extends StatefulWidget {
  const GanttPanel({
    super.key,
    required this.ctx,
    required this.tab,
    this.split = false,
  });

  final CommandContext ctx;
  final OpenMap tab;

  /// Unter der Map angedockt (kleinere Werkzeugleiste).
  final bool split;

  @override
  State<GanttPanel> createState() => GanttPanelState();
}

class _Drag {
  _Drag(this.zone, this.row, this.origin, this.scrollDay, this.scrollY)
    : current = origin;
  final GanttZone zone;
  final int row;
  final Offset origin;
  final double scrollDay;
  final double scrollY;
  Offset current;
  List<String> ids = const [];
}

class GanttPanelState extends State<GanttPanel> {
  final ScrollController _vScroll = ScrollController();
  final FocusNode _focus = FocusNode(debugLabel: 'Gantt');
  double? _scrollDay;
  double _timelineW = 600;
  int? _hoverRow;
  GanttZone _hoverZone = GanttZone.none;
  _Drag? _drag;
  String? _lastPrimary;
  GanttGeometry? _g;
  List<GanttDependency> _deps = const [];
  bool _touch = false;

  MapDocument get doc => widget.tab.document;
  PlanningState get st => PlanningState.of(widget.tab);

  /// Map-Kalender (Werktage, freie Tage).
  MapCalendar get _cal => doc.map.workCalendar;

  /// Überlastete Wochen je Dokumentstand und Kalender: die Auslastung rechnet
  /// jede Aufgabe Tag für Tag durch, gebaut wird bei jedem Ziehen/Überfahren.
  final RevisionMemo<Set<DateTime>> _overload = RevisionMemo();
  Set<DateTime> get _overloadedWeeks =>
      _overload.of(doc, () => overloadedWeeks(doc.map), key: _cal);

  /// Für Tests: aktuelle Geometrie der Zeitachse.
  GanttGeometry? get geometry => _g;
  double get rowHeight => _rowH;

  double get _rowH => 32;

  @override
  void initState() {
    super.initState();
    _lastPrimary = doc.primaryId;
    st.pendingFit = true;
  }

  @override
  void dispose() {
    _vScroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ Zeitachse

  (double, double) _range(List<GanttRow> rows, double visibleDays) {
    final span = projectSpan(rows);
    final today = dayNumber(PlanningClock.today()).toDouble();
    final pad = switch (st.zoom) {
      GanttZoom.day => 14.0,
      GanttZoom.week => 35.0,
      GanttZoom.month => 120.0,
    };
    var a = math.min(today, span == null ? today : dayNumber(span.start).toDouble()) - pad;
    var b = math.max(today, span == null ? today : dayNumber(span.end).toDouble()) + pad;
    if (b - a < visibleDays) b = a + visibleDays;
    return (a, b);
  }

  double _clampScroll(double v, List<GanttRow> rows, double visibleDays) {
    final (a, b) = _range(rows, visibleDays);
    return v.clamp(a, math.max(a, b - visibleDays + 1));
  }

  void _fit(List<GanttRow> rows, double width) {
    final span = projectSpan(rows);
    st.pendingFit = false;
    if (span == null) {
      _scrollDay = dayNumber(PlanningClock.today()) - width / st.zoom.dayWidth * 0.2;
      return;
    }
    final days = span.days + 2;
    var z = GanttZoom.month;
    for (final candidate in GanttZoom.values) {
      if (days * candidate.dayWidth <= width * 0.92) {
        z = candidate;
        break;
      }
    }
    // Schmal (Handy): lieber lesbar und waagerecht blättern als quetschen.
    if (width < 360 && z == GanttZoom.month) z = GanttZoom.week;
    st.applyZoomSilently(z);
    final visible = width / z.dayWidth;
    final slack = math.max(1.0, (visible - span.days) / 2);
    _scrollDay = dayNumber(span.start) - math.min(slack, visible * 0.25);
  }

  void setZoom(GanttZoom z) {
    final old = st.zoom.dayWidth;
    final center = (_scrollDay ?? 0) + _timelineW / old / 2;
    _scrollDay = center - _timelineW / z.dayWidth / 2;
    st.zoom = z;
  }

  void _scrollBy(double dxPixels) {
    final g = _g;
    if (g == null) return;
    setState(() {
      _scrollDay = _clampScroll(
        (_scrollDay ?? 0) + dxPixels / g.dayWidth,
        g.rows,
        g.visibleDays,
      );
    });
  }

  // ------------------------------------------------------------ Auswahl

  void _reveal(String id) {
    final g = _g;
    if (g == null) return;
    final i = g.indexOf(id);
    if (i == null) return;
    if (_vScroll.hasClients) {
      final pos = _vScroll.position;
      final top = g.rowTop(i);
      double? target;
      if (top < pos.pixels) target = top - _rowH;
      if (top + _rowH > pos.pixels + pos.viewportDimension) {
        target = top + 2 * _rowH - pos.viewportDimension;
      }
      if (target != null) {
        _vScroll.animateTo(
          target.clamp(0, pos.maxScrollExtent),
          duration: AreoleMotion.normal,
          curve: Curves.easeOutCubic,
        );
      }
    }
    final bar = g.rowBar(i);
    if (bar != null && (bar.right < 0 || bar.left > g.width)) {
      setState(() {
        _scrollDay = _clampScroll(
          dayNumber(g.rows[i].bar!.start) - g.visibleDays * 0.25,
          g.rows,
          g.visibleDays,
        );
      });
    }
  }

  void _afterBuild() {
    final p = doc.primaryId;
    if (p != _lastPrimary) {
      _lastPrimary = p;
      if (p != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _reveal(p);
        });
      }
    }
  }

  // ------------------------------------------------------------ Tastatur

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (doc.editingId != null) return KeyEventResult.ignored;
    final down = e is KeyDownEvent || e is KeyRepeatEvent;
    final hw = HardwareKeyboard.instance;
    final plain = !hw.isControlPressed && !hw.isAltPressed && !hw.isMetaPressed;
    final g = _g;
    if (down && plain && g != null) {
      final k = e.logicalKey;
      final i = doc.primaryId == null ? null : g.indexOf(doc.primaryId!);
      if (k == LogicalKeyboardKey.delete && st.selectedDependency != null) {
        removeDependencies(doc, [st.selectedDependency!]);
        st.selectedDependency = null;
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape && st.selectedDependency != null) {
        st.selectedDependency = null;
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
        if (g.rows.isEmpty) return KeyEventResult.handled;
        final next = i == null
            ? 0
            : (i + (k == LogicalKeyboardKey.arrowDown ? 1 : -1)).clamp(0, g.rows.length - 1);
        doc.select(
          g.rows[next].id,
          mode: hw.isShiftPressed ? SelectMode.add : SelectMode.replace,
        );
        return KeyEventResult.handled;
      }
      if (i != null && !hw.isShiftPressed) {
        final row = g.rows[i];
        if (k == LogicalKeyboardKey.arrowLeft) {
          if (row.hasChildRows && !row.collapsed) {
            doc.setCollapsed(row.id, true);
          } else if (row.parentId != null && g.indexOf(row.parentId!) != null) {
            doc.select(row.parentId!);
          }
          return KeyEventResult.handled;
        }
        if (k == LogicalKeyboardKey.arrowRight) {
          if (row.collapsed) {
            doc.setCollapsed(row.id, false);
          } else if (row.hasChildRows && i + 1 < g.rows.length) {
            doc.select(g.rows[i + 1].id);
          }
          return KeyEventResult.handled;
        }
      }
    }
    final ctx = CommandContext(widget.ctx.workspace, context);
    return widget.ctx.workspace.commands.handleKey(e, ctx, canvasFocused: true);
  }

  // ------------------------------------------------------------ Ziehen

  Set<int> _handles(GanttGeometry g) {
    final out = <int>{};
    if (_hoverRow != null && _hoverRow! < g.rows.length && g.rows[_hoverRow!].bar != null) {
      out.add(_hoverRow!);
    }
    final p = doc.primaryId;
    final i = p == null ? null : g.indexOf(p);
    if (i != null && g.rows[i].bar != null && doc.selection.length == 1) out.add(i);
    if (_drag?.zone == GanttZone.link) out.add(_drag!.row);
    return out;
  }

  GanttHit _hitAt(Offset p) {
    final g = _g;
    if (g == null) return GanttHit.none;
    return g.hit(
      p,
      handles: _handles(g),
      deps: [for (final d in _deps) (d.id, d.path)],
      touch: _touch,
    );
  }

  /// IDs, die beim Ziehen der Zeile [i] mitwandern.
  List<String> _moveIds(GanttGeometry g, int i) {
    final row = g.rows[i];
    if (row.isSummary) {
      final real = doc.findById(row.id);
      if (real == null) return const [];
      return [
        if (taskSpan(real.task, _cal) != null) real.id,
        for (final d in real.descendants)
          if (taskSpan(d.task, _cal) != null) d.id,
      ];
    }
    if (doc.isSelected(row.id) && doc.selection.length > 1) {
      return [
        for (final id in doc.selection)
          if (doc.findById(id) case final t? when taskSpan(t.task, _cal) != null) id,
      ];
    }
    return [row.id];
  }

  void _panStart(DragStartDetails d) {
    _focus.requestFocus();
    _touch = d.kind == PointerDeviceKind.touch;
    final hit = _hitAt(d.localPosition);
    final g = _g!;
    var zone = hit.zone;
    if (zone == GanttZone.row && g.rows[hit.row].bar == null) {
      zone = GanttZone.row; // Termin aufziehen
    } else if (zone == GanttZone.row || zone == GanttZone.none || zone == GanttZone.dependency) {
      zone = GanttZone.none; // Fläche verschieben
    }
    final drag = _Drag(
      zone,
      hit.row,
      d.localPosition,
      _scrollDay ?? 0,
      _vScroll.hasClients ? _vScroll.offset : 0,
    );
    if (zone == GanttZone.move) drag.ids = _moveIds(g, hit.row);
    if (zone != GanttZone.none && hit.row >= 0) {
      final id = g.rows[hit.row].id;
      if (!doc.isSelected(id)) doc.select(id);
      st.selectedDependency = null;
    }
    setState(() => _drag = drag);
  }

  void _panUpdate(DragUpdateDetails d) {
    final drag = _drag;
    if (drag == null) return;
    if (drag.zone == GanttZone.none) {
      final g = _g!;
      final dx = d.localPosition.dx - drag.origin.dx;
      setState(() {
        _scrollDay = _clampScroll(
          drag.scrollDay - dx / g.dayWidth,
          g.rows,
          g.visibleDays,
        );
      });
      if (_vScroll.hasClients && d.delta.dy != 0) {
        final pos = _vScroll.position;
        _vScroll.jumpTo(
          (_vScroll.offset - d.delta.dy).clamp(0, pos.maxScrollExtent),
        );
      }
      return;
    }
    setState(() => drag.current = d.localPosition);
  }

  int _deltaDays(_Drag drag) =>
      ((drag.current.dx - drag.origin.dx) / _g!.dayWidth).round();

  (DateTime, DateTime)? _resized(_Drag drag) {
    final g = _g!;
    final row = g.rows[drag.row];
    final own = row.own;
    if (drag.zone == GanttZone.row) {
      final a = g.dayAt(drag.origin.dx), b = g.dayAt(drag.current.dx);
      return a.isAfter(b) ? (b, a) : (a, b);
    }
    if (own == null) return null;
    final delta = _deltaDays(drag);
    if (drag.zone == GanttZone.resizeStart) {
      var s = shiftDays(own.start, delta);
      if (s.isAfter(own.end)) s = own.end;
      return (s, own.end);
    }
    var e = shiftDays(own.end, delta);
    if (e.isBefore(own.start)) e = own.start;
    return (own.start, e);
  }

  GanttPreview? _preview() {
    final drag = _drag;
    final g = _g;
    if (drag == null || g == null) return null;
    switch (drag.zone) {
      case GanttZone.move:
        final delta = _deltaDays(drag);
        final spans = <int, PlanSpan>{};
        for (final id in drag.ids) {
          final i = g.indexOf(id);
          final t = doc.findById(id);
          final s = t == null ? null : taskSpan(t.task, _cal);
          if (i == null || s == null) continue;
          spans[i] = PlanSpan(shiftDays(s.start, delta), shiftDays(s.end, delta), _cal);
        }
        final main = g.rows[drag.row];
        final ms = main.bar;
        if (ms == null) return GanttPreview(spans);
        final moved = PlanSpan(shiftDays(ms.start, delta), shiftDays(ms.end, delta), _cal);
        spans.putIfAbsent(drag.row, () => moved);
        final sign = delta > 0 ? '+' : '';
        return GanttPreview(
          spans,
          label: '${_spanLabel(moved)}  ($sign$delta T.)',
          labelRow: drag.row,
        );
      case GanttZone.resizeStart:
      case GanttZone.resizeEnd:
      case GanttZone.row:
        final r = _resized(drag);
        if (r == null) return null;
        final s = PlanSpan(r.$1, r.$2, _cal);
        return GanttPreview(
          {drag.row: s},
          label: '${_spanLabel(s)} · ${s.workdays} Wt.',
          labelRow: drag.row,
        );
      default:
        return null;
    }
  }

  String _spanLabel(PlanSpan s) => s.start == s.end
      ? formatDay(s.start)
      : '${formatDay(s.start)} – ${formatDay(s.end)}';

  GanttLinkPreview? _linkPreview() {
    final drag = _drag;
    final g = _g;
    if (drag == null || g == null || drag.zone != GanttZone.link) return null;
    final from = g.handleCenter(drag.row);
    final i = g.rowAt(drag.current.dy);
    int? target;
    var valid = true;
    if (i >= 0 && i < g.rows.length && i != drag.row && g.rowBar(i) != null) {
      target = i;
      valid = canAddDependency(doc.map, g.rows[drag.row].id, g.rows[i].id);
    }
    return GanttLinkPreview(from, drag.current, targetRow: target, valid: valid);
  }

  void _panEnd(DragEndDetails _) {
    final drag = _drag;
    final g = _g;
    final link = _linkPreview();
    setState(() => _drag = null);
    if (drag == null || g == null) return;
    switch (drag.zone) {
      case GanttZone.move:
        moveTasks(doc, drag.ids, _deltaDays(drag));
      case GanttZone.resizeStart:
      case GanttZone.resizeEnd:
      case GanttZone.row:
        final r = _resized(drag);
        if (r != null) setTaskSpan(doc, g.rows[drag.row].id, r.$1, r.$2);
      case GanttZone.link:
        if (link?.targetRow == null) return;
        final from = g.rows[drag.row].id;
        final to = g.rows[link!.targetRow!].id;
        final rel = addDependency(doc, from, to);
        if (rel == null) {
          widget.ctx.toast('Diese Abhängigkeit würde einen Kreis bilden.');
        } else {
          st.selectedDependency = rel.id;
        }
      default:
        break;
    }
  }

  // ------------------------------------------------------------ Klicks

  void _tapUp(TapUpDetails d) {
    _focus.requestFocus();
    _touch = d.kind == PointerDeviceKind.touch;
    final hit = _hitAt(d.localPosition);
    final g = _g!;
    if (hit.zone == GanttZone.dependency) {
      st.selectedDependency = hit.dependencyId;
      return;
    }
    st.selectedDependency = null;
    if (hit.row >= 0 && hit.row < g.rows.length) {
      selectFromView(doc, g.rows[hit.row].id);
    }
  }

  Future<void> _menu(Offset global, Offset local) async {
    final g = _g;
    if (g == null) return;
    final hit = _hitAt(local);
    if (hit.zone == GanttZone.dependency) {
      st.selectedDependency = hit.dependencyId;
      await _dependencyMenu(global, hit.dependencyId!);
      return;
    }
    if (hit.row < 0 || hit.row >= g.rows.length) return;
    final row = g.rows[hit.row];
    if (!doc.isSelected(row.id)) doc.select(row.id);
    await _rowMenu(global, row);
  }

  Future<void> _dependencyMenu(Offset global, String relId) async {
    final rel = doc.map.relationships.where((r) => r.id == relId).firstOrNull;
    if (rel == null) return;
    final pick = await showMenu<Object>(
      context: context,
      position: RelativeRect.fromLTRB(global.dx, global.dy, global.dx, global.dy),
      items: [
        for (final t in TaskDependency.values)
          CheckedPopupMenuItem<Object>(
            value: t,
            checked: rel.dependency == t,
            child: Text(dependencyLabel(t)),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem<Object>(
          value: 'remove',
          child: Text('Abhängigkeit entfernen'),
        ),
      ],
    );
    if (!mounted || pick == null) return;
    if (pick is TaskDependency) {
      setDependencyType(doc, relId, pick);
    } else if (pick == 'remove') {
      removeDependencies(doc, [relId]);
      st.selectedDependency = null;
    }
  }

  Future<void> _rowMenu(Offset global, GanttRow row) async {
    final t = doc.findById(row.id);
    if (t == null) return;
    final sel = doc.selection;
    final pick = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(global.dx, global.dy, global.dx, global.dy),
      items: [
        const PopupMenuItem(value: 'map', child: Text('In der Map zeigen')),
        if (sel.length == 2)
          const PopupMenuItem(
            value: 'link',
            child: Text('Abhängigkeit einfügen (Ende → Anfang)'),
          ),
        if (dependenciesOf(doc.map, [row.id]).isNotEmpty)
          const PopupMenuItem(
            value: 'unlink',
            child: Text('Abhängigkeiten entfernen'),
          ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          value: 'milestone',
          checked: t.task.milestone,
          child: const Text('Meilenstein'),
        ),
        if (taskSpan(t.task, _cal) != null)
          const PopupMenuItem(value: 'clear', child: Text('Termin entfernen')),
      ],
    );
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'map':
        showInMap(widget.ctx.workspace, widget.tab, row.id);
      case 'link':
        linkSelection(widget.ctx);
      case 'unlink':
        removeDependencies(doc, [
          for (final r in dependenciesOf(doc.map, [row.id])) r.id,
        ]);
      case 'milestone':
        doc.mutate('Meilenstein', () {
          t.task.milestone = !t.task.milestone;
          if (t.task.milestone && t.task.startDate != null) {
            t.task.dueDate = t.task.startDate;
          }
        });
      case 'clear':
        clearSchedule(doc, row.id);
    }
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final hw = HardwareKeyboard.instance;
    if (hw.isControlPressed) {
      GestureBinding.instance.pointerSignalResolver.register(e, (_) {
        final i = GanttZoom.values.indexOf(st.zoom);
        final next = (i + (e.scrollDelta.dy > 0 ? 1 : -1)).clamp(0, GanttZoom.values.length - 1);
        setZoom(GanttZoom.values[next]);
      });
      return;
    }
    final dx = hw.isShiftPressed ? e.scrollDelta.dy : e.scrollDelta.dx;
    if (dx == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) => _scrollBy(dx));
  }

  MouseCursor get _cursor {
    if (_drag != null) {
      return switch (_drag!.zone) {
        GanttZone.move => SystemMouseCursors.grabbing,
        GanttZone.resizeStart || GanttZone.resizeEnd => SystemMouseCursors.resizeLeftRight,
        GanttZone.link => SystemMouseCursors.precise,
        GanttZone.row => SystemMouseCursors.precise,
        _ => SystemMouseCursors.grabbing,
      };
    }
    return switch (_hoverZone) {
      GanttZone.move => SystemMouseCursors.grab,
      GanttZone.resizeStart || GanttZone.resizeEnd => SystemMouseCursors.resizeLeftRight,
      GanttZone.link => SystemMouseCursors.precise,
      GanttZone.dependency => SystemMouseCursors.click,
      _ => SystemMouseCursors.basic,
    };
  }

  void _hover(Offset p) {
    final g = _g;
    if (g == null) return;
    final hit = _hitAt(p);
    final row = g.rowAt(p.dy);
    final newRow = row >= 0 && row < g.rows.length ? row : null;
    if (newRow != _hoverRow || hit.zone != _hoverZone) {
      setState(() {
        _hoverRow = newRow;
        _hoverZone = hit.zone;
      });
    }
  }

  // ------------------------------------------------------------ Aufbau

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: planningListenable(widget.tab),
      builder: (context, _) {
        _afterBuild();
        return Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          child: LayoutBuilder(
            builder: (context, c) {
              // Erst die Zeitachse (sie passt beim ersten Mal den Zoom an),
              // dann die Leiste, die den Zoom anzeigt.
              final chart = _chart(context, c.maxWidth);
              return Column(
                children: [
                  _toolbar(context, c.maxWidth),
                  Expanded(child: chart),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _toolbar(BuildContext context, double width) {
    // Beschriftungen nur, wenn genug Platz ist (neben der Map oft schmal).
    final mobile = width < 900;
    final phone = width < 600;
    final sel = doc.selection;
    return PlanToolbar(
      icon: Icons.view_timeline_outlined,
      title: 'Gantt',
      actions: [
        PlanSegmented<GanttZoom>(
          keyPrefix: 'gantt-zoom',
          values: GanttZoom.values,
          selected: st.zoom,
          label: (z) => z.label,
          onChanged: setZoom,
        ),
        PlanToolButton(
          key: const Key('gantt-today'),
          icon: Icons.today_rounded,
          label: mobile ? null : 'Heute',
          tooltip: 'Zu heute springen',
          onTap: () => st.revealDay(PlanningClock.today()),
        ),
        PlanToolButton(
          key: const Key('gantt-fit'),
          icon: Icons.fit_screen_rounded,
          tooltip: 'Gantt anpassen (ganzes Projekt zeigen)',
          onTap: st.fit,
        ),
      ],
      trailing: [
        PlanToolButton(
          key: const Key('gantt-link'),
          icon: Icons.link_rounded,
          label: mobile ? null : 'Abhängigkeit',
          tooltip: 'Abhängigkeit einfügen: erster gewählter Zweig → zweiter '
              '(Ende → Anfang). Oder Kreis am Balken auf einen anderen ziehen.',
          onTap: sel.length == 2 ? () => linkSelection(widget.ctx) : null,
        ),
        PlanToolButton(
          key: const Key('gantt-undated'),
          icon: Icons.event_busy_outlined,
          label: mobile ? null : 'Ohne Termin',
          tooltip: 'Zweige ohne Termine zeigen (Termin in der Zeile aufziehen)',
          selected: st.showUndated,
          onTap: () => st.showUndated = !st.showUndated,
        ),
        PlanToolButton(
          key: const Key('gantt-copy'),
          icon: Icons.content_copy_rounded,
          tooltip: 'Gantt-Diagramm kopieren (als Bild in die Zwischenablage)',
          onTap: () async => widget.ctx.toast(await copyGanttImage(widget.tab)),
        ),
        PlanToolButton(
          key: const Key('gantt-print'),
          icon: Icons.print_outlined,
          tooltip: 'Gantt-Diagramm drucken oder als PDF/PNG/SVG exportieren',
          onTap: () => showGanttExportDialog(
            context,
            tab: widget.tab,
            toast: widget.ctx.toast,
          ),
        ),
        if (!phone) _dockMenu(context),
        if (!phone)
          PlanToolButton(
            key: const Key('gantt-alone'),
            icon: st.ganttAlone
                ? Icons.vertical_split_outlined
                : Icons.open_in_full_rounded,
            tooltip: st.ganttAlone
                ? 'Map wieder neben dem Gantt zeigen'
                : 'Gantt-Diagramm allein zeigen',
            onTap: () => st.ganttAlone = !st.ganttAlone,
          ),
      ],
    );
  }

  /// Lage des Gantt (oben/unten/links/rechts/allein) und Anzeige-Optionen.
  Widget _dockMenu(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<Object>(
      key: const Key('gantt-dock'),
      tooltip: 'Lage des Gantt-Diagramms',
      position: PopupMenuPosition.under,
      onSelected: (v) {
        if (v is GanttDock) {
          st.dock = v;
        } else if (v == 'alone') {
          st.ganttAlone = !st.ganttAlone;
        } else if (v == 'overload') {
          st.showOverload = !st.showOverload;
        }
      },
      itemBuilder: (_) => [
        for (final d in GanttDock.values)
          CheckedPopupMenuItem<Object>(
            key: Key('gantt-dock-${d.name}'),
            value: d,
            checked: !st.ganttAlone && st.dock == d,
            child: Text('Gantt ${d.label.toLowerCase()}'),
          ),
        CheckedPopupMenuItem<Object>(
          key: const Key('gantt-dock-alone'),
          value: 'alone',
          checked: st.ganttAlone,
          child: const Text('Gantt allein'),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem<Object>(
          key: const Key('gantt-overload'),
          value: 'overload',
          checked: st.showOverload,
          child: const Text('Überausgelastete Wochen anzeigen'),
        ),
      ],
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          border: Border.all(color: p.chromeLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              st.ganttAlone
                  ? Icons.open_in_full_rounded
                  : switch (st.dock) {
                      GanttDock.bottom => Icons.horizontal_split_outlined,
                      GanttDock.top => Icons.horizontal_split_outlined,
                      GanttDock.left => Icons.vertical_split_outlined,
                      GanttDock.right => Icons.vertical_split_outlined,
                    },
              size: 16,
              color: p.textBody,
            ),
            Icon(Icons.expand_more_rounded, size: 14, color: p.textMuted),
          ],
        ),
      ),
    );
  }

  _Cols _colsFor(double width) => width >= 1180
      ? _Cols.full
      : width >= 780
      ? _Cols.compact
      : _Cols.name;

  double _tableWidth(_Cols cols, double width) => switch (cols) {
    _Cols.full => 600,
    _Cols.compact => 400,
    _Cols.name => width < 600 ? 158 : 220,
  };

  Widget _chart(BuildContext context, double width) {
    final p = context.palette;
    final map = MapViewState.of(widget.tab).projected;
    final rows = ganttRows(map, showUndated: st.showUndated);
    if (rows.isEmpty) {
      _g = null;
      return Container(
        color: p.canvas,
        child: PlanEmptyHint(
          icon: Icons.view_timeline_outlined,
          title: 'Noch keine Termine',
          text: 'Gib Zweigen Start und Fälligkeit im Register „Aufgabe" – '
              'oder blende alle Zweige ein und ziehe Termine direkt in der '
              'Zeitachse auf.',
          action: FilledButton.tonalIcon(
            onPressed: () => st.showUndated = true,
            icon: const Icon(Icons.event_busy_outlined, size: 18),
            label: const Text('Zweige ohne Termin zeigen'),
          ),
        ),
      );
    }
    final cols = _colsFor(width);
    final tableW = _tableWidth(cols, width);
    final timelineW = math.max(80.0, width - tableW - 1);
    _timelineW = timelineW;
    if (st.pendingFit || _scrollDay == null) _fit(rows, timelineW);
    final reveal = st.pendingReveal;
    if (reveal != null) {
      st.pendingReveal = null;
      _scrollDay = dayNumber(reveal) - timelineW / st.zoom.dayWidth * 0.3;
    }
    final visible = timelineW / st.zoom.dayWidth;
    _scrollDay = _clampScroll(_scrollDay!, rows, visible);
    final g = GanttGeometry(
      rows: rows,
      dayWidth: st.zoom.dayWidth,
      scrollDay: _scrollDay!,
      width: timelineW,
      rowHeight: _rowH,
    );
    _g = g;
    if (_hoverRow != null && _hoverRow! >= rows.length) _hoverRow = null;

    // Astfarben je Hauptzweig.
    final branchOf = <String, int>{};
    for (var i = 0; i < map.root.children.length; i++) {
      final b = map.root.children[i];
      branchOf[b.id] = i;
      for (final d in b.descendants) {
        branchOf[d.id] = i;
      }
    }
    Color branchColor(int row) {
      final b = branchOf[rows[row].id];
      return b == null ? p.accent : p.branch(b);
    }

    final selected = doc.selection.toSet();
    final selDep = st.selectedDependency;
    _deps = [
      for (final r in taskDependencies(doc.map))
        if (g.indexOf(r.fromId) case final a?)
          if (g.indexOf(r.toId) case final b?)
            if (g.dependencyPath(a, b, r.dependency!) case final path?)
              GanttDependency(
                id: r.id,
                type: r.dependency!,
                path: path,
                selected: r.id == selDep,
                highlighted: selected.contains(r.fromId) || selected.contains(r.toId),
              ),
    ];
    final today = PlanningClock.today();

    return Container(
      color: p.canvas,
      child: Column(
        children: [
          SizedBox(
            height: 46,
            child: Row(
              children: [
                SizedBox(width: tableW, child: _tableHeader(context, cols)),
                Container(width: 1, color: p.chromeLine),
                Expanded(
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => _scrollBy(-d.delta.dx),
                    child: CustomPaint(
                      key: const Key('gantt-header'),
                      painter: GanttHeaderPainter(
                        dayWidth: g.dayWidth,
                        scrollDay: g.scrollDay,
                        zoom: st.zoom,
                        palette: p,
                        today: today,
                        calendar: _cal,
                      ),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final h = math.max(g.height, c.maxHeight);
                return Scrollbar(
                  controller: _vScroll,
                  child: SingleChildScrollView(
                    controller: _vScroll,
                    child: SizedBox(
                      height: h,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: tableW,
                            height: h,
                            child: _table(context, g, cols),
                          ),
                          Container(width: 1, height: h, color: p.chromeLine),
                          Expanded(child: _timeline(context, g, h, branchColor, today)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _hScrollbar(context, g, tableW),
        ],
      ),
    );
  }

  Widget _timeline(
    BuildContext context,
    GanttGeometry g,
    double h,
    Color Function(int) branchColor,
    DateTime today,
  ) {
    final p = context.palette;
    return Listener(
      onPointerSignal: _onSignal,
      onPointerDown: (e) => _touch = e.kind == PointerDeviceKind.touch,
      child: MouseRegion(
        cursor: _cursor,
        onHover: (e) => _hover(e.localPosition),
        onExit: (_) => setState(() {
          _hoverRow = null;
          _hoverZone = GanttZone.none;
        }),
        child: GestureDetector(
          key: const Key('gantt-timeline'),
          // Ziehen beginnt dort, wo gedrückt wurde (Anfasser treffen).
          dragStartBehavior: DragStartBehavior.down,
          behavior: HitTestBehavior.opaque,
          onTapUp: _tapUp,
          onSecondaryTapUp: (d) => _menu(d.globalPosition, d.localPosition),
          onLongPressStart: (d) => _menu(d.globalPosition, d.localPosition),
          onPanStart: _panStart,
          onPanUpdate: _panUpdate,
          onPanEnd: _panEnd,
          onPanCancel: () => setState(() => _drag = null),
          child: CustomPaint(
            size: Size(g.width, h),
            painter: GanttBodyPainter(
              g: g,
              zoom: st.zoom,
              palette: p,
              today: today,
              selected: doc.selection.toSet(),
              branchColor: branchColor,
              dependencies: _deps,
              handles: _drag == null || _drag!.zone == GanttZone.link ? _handles(g) : const {},
              revision: doc.revision,
              hoverRow: _hoverRow,
              preview: _preview(),
              link: _linkPreview(),
              calendar: _cal,
              overloadedWeeks: st.showOverload ? _overloadedWeeks : const {},
            ),
          ),
        ),
      ),
    );
  }

  Widget _hScrollbar(BuildContext context, GanttGeometry g, double tableW) {
    final p = context.palette;
    final (a, b) = _range(g.rows, g.visibleDays);
    final total = math.max(b - a, g.visibleDays);
    return Container(
      height: 12,
      decoration: BoxDecoration(
        color: p.chrome,
        border: Border(top: BorderSide(color: p.chromeLine)),
      ),
      child: Row(
        children: [
          SizedBox(width: tableW + 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                final thumbW = math.max(28.0, w * g.visibleDays / total);
                final left = ((g.scrollDay - a) / math.max(1, total - g.visibleDays))
                        .clamp(0.0, 1.0) *
                    (w - thumbW);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (d) =>
                      _scrollBy(d.delta.dx * total / w * g.dayWidth),
                  child: Stack(
                    children: [
                      Positioned(
                        left: left,
                        top: 3,
                        width: thumbW,
                        height: 6,
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.textMuted.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ Tabelle

  static const _wStart = 66.0, _wDue = 66.0, _wDur = 58.0, _wPct = 48.0;

  Widget _tableHeader(BuildContext context, _Cols cols) {
    final p = context.palette;
    final style = planText(context, size: 11.5, weight: FontWeight.w600, color: p.textMuted);
    Widget cell(String t, double w, {TextAlign align = TextAlign.left}) => SizedBox(
      width: w,
      child: Text(t, style: style, textAlign: align),
    );
    return Container(
      color: p.chrome,
      padding: const EdgeInsets.only(left: 14, right: 8),
      alignment: Alignment.bottomLeft,
      child: Container(
        height: 46,
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.chromeLine))),
        child: Row(
          children: [
            Expanded(child: Text('Aufgabe', style: style)),
            if (cols != _Cols.name) ...[
              cell('Start', _wStart),
              cell('Fällig', _wDue),
            ],
            if (cols == _Cols.full) cell('Dauer', _wDur, align: TextAlign.right),
            if (cols != _Cols.name) cell('%', _wPct, align: TextAlign.right),
            if (cols == _Cols.full) ...[
              const SizedBox(width: 12),
              cell('Ressourcen', 120),
            ],
          ],
        ),
      ),
    );
  }

  Widget _table(BuildContext context, GanttGeometry g, _Cols cols) {
    final p = context.palette;
    final selected = doc.selection.toSet();
    return ColoredBox(
      color: p.chrome,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < g.rows.length; i++)
            _tableRow(context, g.rows[i], i, cols, selected.contains(g.rows[i].id)),
        ],
      ),
    );
  }

  Widget _tableRow(
    BuildContext context,
    GanttRow row,
    int i,
    _Cols cols,
    bool selected,
  ) {
    final p = context.palette;
    final t = row.topic.task;
    final bar = row.bar;
    final computed = row.isSummary;
    final valueStyle = planText(
      context,
      tabular: true,
      size: 12,
      color: computed ? p.textMuted : p.textBody,
    );
    final text = row.topic.text.replaceAll('\n', ' ').trim();
    final done = (row.progress ?? 0) >= 100;
    final overdue = bar != null && !done && bar.end.isBefore(PlanningClock.today());
    Widget cell(String v, double w, {TextAlign align = TextAlign.left, Color? color}) =>
        SizedBox(
          width: w,
          child: Text(
            v,
            maxLines: 1,
            overflow: TextOverflow.clip,
            textAlign: align,
            style: color == null ? valueStyle : valueStyle.copyWith(color: color),
          ),
        );
    return GestureDetector(
      key: Key('gantt-row-${row.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _focus.requestFocus();
        st.selectedDependency = null;
        selectFromView(doc, row.id);
      },
      onDoubleTap: () => showInMap(widget.ctx.workspace, widget.tab, row.id),
      onSecondaryTapUp: (d) {
        if (!doc.isSelected(row.id)) doc.select(row.id);
        _rowMenu(d.globalPosition, row);
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hoverRow = i),
        child: Container(
          height: _rowH,
          decoration: BoxDecoration(
            color: selected
                ? p.accentSoft.withValues(alpha: p.isDark ? 0.55 : 0.6)
                : _hoverRow == i
                ? p.chromeRaised.withValues(alpha: 0.6)
                : null,
            border: Border(
              bottom: BorderSide(color: p.chromeLine.withValues(alpha: 0.75)),
              left: BorderSide(color: selected ? p.accent : Colors.transparent, width: 3),
            ),
          ),
          padding: const EdgeInsets.only(left: 11, right: 8),
          child: Row(
            children: [
              SizedBox(width: row.depth * (cols == _Cols.name ? 10.0 : 16.0)),
              SizedBox(
                width: 20,
                child: row.hasChildRows
                    ? InkResponse(
                        key: Key('gantt-toggle-${row.id}'),
                        radius: 12,
                        onTap: () => doc.setCollapsed(row.id, !row.collapsed),
                        child: AnimatedRotation(
                          turns: row.collapsed ? -0.25 : 0,
                          duration: AreoleMotion.fast,
                          child: Icon(Icons.expand_more_rounded, size: 18, color: p.textMuted),
                        ),
                      )
                    : null,
              ),
              if (t.priority != null) ...[
                PriorityMarkerView(t.priority!, size: 14),
                const SizedBox(width: 4),
              ],
              if (row.progress != null) ...[
                ProgressMarkerView(row.progress!, size: 14, computed: row.computedProgress),
                const SizedBox(width: 5),
              ],
              if (row.isMilestone) ...[
                MilestoneGlyph(size: 13, color: p.text),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  text.isEmpty ? 'Ohne Titel' : text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: planText(
                    context,
                    size: 12.5,
                    weight: row.hasChildRows || row.isSummary ? FontWeight.w600 : FontWeight.w400,
                    color: bar == null ? p.textMuted : p.text,
                  ),
                ),
              ),
              if (cols != _Cols.name) ...[
                const SizedBox(width: 6),
                cell(bar == null ? '' : formatDay(bar.start), _wStart),
                cell(
                  bar == null ? '' : formatDay(bar.end),
                  _wDue,
                  color: overdue ? p.warning : null,
                ),
              ],
              if (cols == _Cols.full)
                cell(
                  bar == null ? '' : row.isMilestone ? '◆' : '${bar.workdays} Wt.',
                  _wDur,
                  align: TextAlign.right,
                ),
              if (cols != _Cols.name)
                cell(
                  row.progress == null ? '' : '${row.progress} %',
                  _wPct,
                  align: TextAlign.right,
                ),
              if (cols == _Cols.full) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 120,
                  child: Text(
                    t.resources.join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: valueStyle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// „Abhängigkeit einfügen" für genau zwei gewählte Zweige (Reihenfolge der
/// Auswahl: erster = Vorgänger) wie in der Referenz.
void linkSelection(CommandContext c, {TaskDependency type = TaskDependency.finishToStart}) {
  final doc = c.doc;
  if (doc == null || doc.selection.length != 2) return;
  final [from, to] = doc.selection;
  if (addDependency(doc, from, to, type: type) == null) {
    c.toast('Diese Abhängigkeit würde einen Kreis bilden.');
  }
}
