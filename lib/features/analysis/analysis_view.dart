// Analyseansicht wie Referenz 17 (Erweitert → Analyse): 2×2-Diagramm mit
// Achsen, Quadranten bzw. drei Bändern; Zweige liegen als Kärtchen im
// Diagramm und lassen sich ziehen, die Markierung ihres Bereichs zeigt das
// Kärtchen. Links die „Unsortierten Zweige", oben die Register der Ansichten
// mit Neu (aus Vorlage), Konfigurieren, Löschen und „Markierungen anwenden".
// Optik INTSODE; Daten in der Datei wie das Add-in der Referenz.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'analysis_actions.dart';
import 'analysis_dialogs.dart';
import 'analysis_logic.dart';

/// ID der Dokumentansicht „Analyse".
const kAnalysisViewId = 'analysis';

/// Sitzungszustand: gewähltes Register je Map.
class AnalysisState extends ChangeNotifier {
  AnalysisState._();
  static final Expando<AnalysisState> _all = Expando('AnalysisState');
  static AnalysisState of(OpenMap tab) => _all[tab] ??= AnalysisState._();

  int _index = 0;
  int indexIn(MindMap map) =>
      map.views.analyses.isEmpty
          ? -1
          : _index.clamp(0, map.views.analyses.length - 1);
  set index(int i) {
    if (i == _index) return;
    _index = i;
    notifyListeners();
  }
}

/// Zweige für eine neue Ansicht: Auswahl (ohne Hauptthema), sonst die
/// Hauptzweige.
List<String> analysisCandidates(MapDocument doc) {
  final sel = doc.selectedTopics.where((t) => !doc.isRoot(t)).toList();
  return sel.isNotEmpty
      ? [for (final t in sel) t.id]
      : [for (final t in doc.map.root.children) t.id];
}

/// Widget der Marker-Datei (Symbol, Priorität, Fortschritt).
Widget analysisMarkerIcon(String file, {double size = 16}) =>
    switch (AnalysisMarker.parse(file)) {
      IconMarker(:final urn) => StockIconView(urn, size: size),
      PriorityMarker(:final priority) => PriorityMarkerView(priority, size: size),
      ProgressMarker(:final percent) => ProgressMarkerView(percent, size: size),
      null => SizedBox(width: size, height: size),
    };

class AnalysisDocumentView extends StatelessWidget {
  const AnalysisDocumentView({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final doc = tab.document;
    final state = AnalysisState.of(tab);
    return ListenableBuilder(
      listenable: Listenable.merge([doc, state]),
      builder: (context, _) {
        final p = context.palette;
        final analyses = doc.map.views.analyses;
        final index = state.indexIn(doc.map);
        final narrow = MediaQuery.sizeOf(context).width < 640;
        final header = _Header(
          tab: tab,
          index: index,
          onSelect: (i) => state.index = i,
        );
        if (index < 0) {
          return ColoredBox(
            key: const Key('analysis-view'),
            color: p.canvas,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [header, Expanded(child: _Empty(tab: tab))],
            ),
          );
        }
        final view = analyses[index];
        final list = _Unsorted(doc: doc, index: index, view: view);
        final chart = _Chart(doc: doc, index: index, view: view);
        return ColoredBox(
          key: const Key('analysis-view'),
          color: p.canvas,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(
                child: narrow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 3, child: chart),
                          Divider(height: 1, color: p.chromeLine),
                          Expanded(flex: 2, child: list),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            width: 240,
                            decoration: BoxDecoration(
                              color: p.chrome,
                              border: Border(
                                right: BorderSide(color: p.chromeLine),
                              ),
                            ),
                            child: list,
                          ),
                          Expanded(child: chart),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.tab, required this.index, required this.onSelect});
  final OpenMap tab;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = tab.document;
    final analyses = doc.map.views.analyses;
    final narrow = MediaQuery.sizeOf(context).width < 640;
    Widget action(IconData icon, String label, VoidCallback? onTap, String key) =>
        narrow
            ? IconButton(
                key: Key(key),
                tooltip: label,
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                onPressed: onTap,
                icon: Icon(icon),
              )
            : TextButton.icon(
                key: Key(key),
                onPressed: onTap,
                icon: Icon(icon, size: 16),
                label: Text(label),
              );
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 10, right: 6),
      decoration: BoxDecoration(
        color: p.chrome,
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      child: Row(
        children: [
          Icon(Icons.grid_view_rounded, size: 17, color: p.accent),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < analyses.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: _Tab(
                        key: Key('analysis-tab-$i'),
                        label: analyses[i].name,
                        on: i == index,
                        onTap: () => onSelect(i),
                      ),
                    ),
                  _NewButton(tab: tab, onCreated: onSelect),
                ],
              ),
            ),
          ),
          if (index >= 0) ...[
            action(
              Icons.tune_rounded,
              'Konfigurieren',
              () => showAnalysisConfigure(context, doc, index),
              'analysis-configure',
            ),
            action(
              Icons.label_important_outline_rounded,
              'Markierungen anwenden',
              analyses[index].placements.values.any((x) => x.placed)
                  ? () {
                      final n = applyAnalysisMarkers(doc, index);
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          width: 420,
                          content: Text(
                            n == 1
                                ? '1 Zweig markiert'
                                : '$n Zweige markiert',
                          ),
                        ),
                      );
                    }
                  : null,
              'analysis-apply',
            ),
            IconButton(
              key: const Key('analysis-delete'),
              tooltip: 'Ansicht löschen',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: () => deleteAnalysis(doc, index),
              icon: Icon(Icons.delete_outline_rounded, color: p.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AreoleRadius.s),
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? p.accentSoft : null,
          borderRadius: BorderRadius.circular(AreoleRadius.s),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: kAreoleFont,
            fontSize: 12.5,
            fontWeight: on ? FontWeight.w600 : FontWeight.w500,
            color: on ? p.text : p.textMuted,
          ),
        ),
      ),
    );
  }
}

class _NewButton extends StatelessWidget {
  const _NewButton({required this.tab, required this.onCreated});
  final OpenMap tab;
  final ValueChanged<int> onCreated;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<AnalysisView>(
      key: const Key('analysis-new'),
      tooltip: 'Neue Analyseansicht',
      color: p.chrome,
      position: PopupMenuPosition.under,
      onSelected: (t) {
        final doc = tab.document;
        onCreated(createAnalysis(doc, t, analysisCandidates(doc)));
      },
      itemBuilder: (_) => [
        for (final t in analysisTemplates())
          PopupMenuItem(
            value: t,
            height: 34,
            child: Row(
              children: [
                Icon(
                  t.usesBands ? Icons.signal_cellular_alt_rounded : Icons.grid_view_rounded,
                  size: 16,
                  color: p.accent,
                ),
                const SizedBox(width: 10),
                Text(t.name),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(Icons.add_rounded, size: 18, color: p.textBody),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.tab});
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = tab.document;
    final n = analysisCandidates(doc).length;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.grid_view_rounded, size: 40, color: p.textMuted),
              const SizedBox(height: 12),
              Text(
                'Zweige im 2×2-Diagramm bewerten',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Wählen Sie die Zweige in der Map und legen Sie eine '
                'Analyseansicht an. Ohne Auswahl kommen die Hauptzweige ($n) '
                'in die Liste „Unsortierte Zweige".',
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
                  for (final t in analysisTemplates())
                    OutlinedButton(
                      key: Key('analysis-empty-${t.name}'),
                      onPressed: () {
                        final i = createAnalysis(
                          doc,
                          t,
                          analysisCandidates(doc),
                        );
                        AnalysisState.of(tab).index = i;
                      },
                      child: Text(t.name),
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

class _Unsorted extends StatelessWidget {
  const _Unsorted({required this.doc, required this.index, required this.view});
  final MapDocument doc;
  final int index;
  final AnalysisView view;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final unsorted = [
      for (final e in view.placements.entries)
        if (e.value.status == AnalysisPlacement.used &&
            doc.findById(e.key) != null)
          doc.findById(e.key)!,
    ];
    final sel = doc.selectedTopics.where((t) => !doc.isRoot(t)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
          child: Row(
            children: [
              Text(
                'Unsortierte Zweige',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              const Spacer(),
              IconButton(
                key: const Key('analysis-add-selection'),
                tooltip: 'Ausgewählte Zweige hinzufügen',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                onPressed: sel.isEmpty
                    ? null
                    : () => addTopicsToAnalysis(
                        doc,
                        index,
                        sel.map((t) => t.id),
                      ),
                icon: const Icon(Icons.playlist_add_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: unsorted.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Alle Zweige sind einsortiert. Zweige in der Map wählen '
                    'und hier hinzufügen.',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 12,
                      color: p.textMuted,
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final t in unsorted)
                      _UnsortedRow(
                        key: Key('analysis-unsorted-${t.text}'),
                        topic: t,
                        onPlace: () {
                          // In die Mitte des besten Bereichs (oben rechts).
                          final c = regionCenter(view, view.usesBands ? 2 : 2);
                          placeTopic(doc, index, t.id, c.$1, c.$2);
                        },
                        onRemove: () =>
                            removeTopicFromAnalysis(doc, index, t.id),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _UnsortedRow extends StatelessWidget {
  const _UnsortedRow({
    super.key,
    required this.topic,
    required this.onPlace,
    required this.onRemove,
  });
  final Topic topic;
  final VoidCallback onPlace;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
        border: Border.all(color: p.chromeLine),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              topic.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12.5,
                color: p.textBody,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Aus der Liste entfernen',
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            onPressed: onRemove,
            icon: Icon(Icons.remove_rounded, color: p.textMuted),
          ),
          IconButton(
            tooltip: 'Zweig in Ansicht verschieben',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: onPlace,
            icon: Icon(Icons.east_rounded, color: p.accent),
          ),
        ],
      ),
    );
  }
}

/// Das Diagramm mit Achsen, Bereichen und den platzierten Zweigen.
class _Chart extends StatefulWidget {
  const _Chart({required this.doc, required this.index, required this.view});
  final MapDocument doc;
  final int index;
  final AnalysisView view;

  @override
  State<_Chart> createState() => _ChartState();
}

class _ChartState extends State<_Chart> {
  /// Laufendes Ziehen: Zweig → Lage (0…100).
  String? _dragId;
  Offset _drag = Offset.zero;
  final FocusNode _focus = FocusNode(debugLabel: 'Analyse');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  static const _pad = EdgeInsets.fromLTRB(46, 18, 18, 42);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = widget.view;
    final doc = widget.doc;
    return Focus(
      focusNode: _focus,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.delete ||
                e.logicalKey == LogicalKeyboardKey.backspace)) {
          final id = doc.primaryId;
          if (id != null && (v.placements[id]?.placed ?? false)) {
            unplaceTopic(doc, widget.index, id);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: LayoutBuilder(
        builder: (context, c) {
          final size = c.biggest;
          final plot = Rect.fromLTRB(
            _pad.left,
            _pad.top,
            size.width - _pad.right,
            size.height - _pad.bottom,
          );
          Offset toScreen(double x, double y) => Offset(
            plot.left + plot.width * x / 100,
            plot.bottom - plot.height * y / 100,
          );
          (double, double) toValue(Offset o) => (
            clampCoord((o.dx - plot.left) / plot.width * 100),
            clampCoord((plot.bottom - o.dy) / plot.height * 100),
          );
          final chips = <Widget>[];
          for (final e in v.placements.entries) {
            if (!e.value.placed) continue;
            final t = doc.findById(e.key);
            if (t == null) continue;
            final dragging = e.key == _dragId;
            final pos = dragging ? _drag : toScreen(e.value.x, e.value.y);
            final (vx, vy) = dragging ? toValue(_drag) : (e.value.x, e.value.y);
            final marker = v.icons[analysisRegion(v, vx, vy) - 1];
            // Rechte Hälfte: Kärtchen endet am Punkt (bleibt im Diagramm).
            final rightSide = pos.dx > plot.center.dx;
            chips.add(
              Positioned(
                left: rightSide ? null : pos.dx - 8,
                right: rightSide ? size.width - pos.dx - 8 : null,
                top: pos.dy - 14,
                child: GestureDetector(
                  key: Key('analysis-chip-${t.text}'),
                  onTap: () {
                    doc.select(t.id);
                    _focus.requestFocus();
                  },
                  onPanStart: (_) => setState(() {
                    _dragId = t.id;
                    _drag = pos;
                    doc.select(t.id);
                  }),
                  onPanUpdate: (d) => setState(() {
                    _drag = Offset(
                      (_drag.dx + d.delta.dx).clamp(plot.left, plot.right),
                      (_drag.dy + d.delta.dy).clamp(plot.top, plot.bottom),
                    );
                  }),
                  onPanEnd: (_) {
                    final (x, y) = toValue(_drag);
                    setState(() => _dragId = null);
                    placeTopic(doc, widget.index, t.id, x, y);
                  },
                  child: _Chip(
                    text: t.text,
                    marker: marker,
                    selected: doc.isSelected(t.id),
                    dragging: dragging,
                  ),
                ),
              ),
            );
          }
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _ChartPainter(view: v, plot: plot, palette: p),
                ),
              ),
              ..._labels(v, plot, p),
              ...chips,
            ],
          );
        },
      ),
    );
  }

  List<Widget> _labels(AnalysisView v, Rect plot, AreolePalette p) {
    TextStyle s({double size = 11.5, FontWeight w = FontWeight.w500, Color? c}) =>
        TextStyle(
          fontFamily: kAreoleFont,
          fontSize: size,
          fontWeight: w,
          color: c ?? p.textMuted,
        );
    final out = <Widget>[
      // x-Achse: niedrig links, hoch rechts, Name in der Mitte.
      Positioned(
        left: plot.left,
        top: plot.bottom + 6,
        child: Text(v.x.low, style: s()),
      ),
      Positioned(
        right: 18,
        top: plot.bottom + 6,
        child: Text(v.x.high, style: s()),
      ),
      Positioned(
        left: plot.left,
        width: plot.width,
        top: plot.bottom + 20,
        child: Text(
          v.x.name,
          textAlign: TextAlign.center,
          style: s(size: 12.5, w: FontWeight.w600, c: p.textBody),
        ),
      ),
      // y-Achse (gedreht).
      Positioned(
        left: 0,
        top: plot.top,
        width: 22,
        height: plot.height,
        child: RotatedBox(
          quarterTurns: 3,
          child: Center(
            child: Text(
              v.y.name,
              style: s(size: 12.5, w: FontWeight.w600, c: p.textBody),
            ),
          ),
        ),
      ),
      Positioned(
        left: 22,
        top: plot.top,
        width: 20,
        height: plot.height,
        child: RotatedBox(
          quarterTurns: 3,
          child: Row(
            children: [
              Text(v.y.low, style: s()),
              const Spacer(),
              Text(v.y.high, style: s()),
            ],
          ),
        ),
      ),
    ];
    // Bereichs-Beschriftungen und -Markierungen.
    final n = regionCount(v);
    for (var r = 1; r <= n; r++) {
      final (cx, cy) = v.usesBands
          ? switch (r) {
              1 => (92.0, 96.0),
              2 => (70.0, 24.0),
              _ => (2.0, 12.0),
            }
          : switch (r) {
              1 => (2.0, 98.0),
              2 => (52.0, 98.0),
              3 => (2.0, 48.0),
              _ => (52.0, 48.0),
            };
      final o = Offset(
        plot.left + plot.width * cx / 100,
        plot.bottom - plot.height * cy / 100,
      );
      final label = r - 1 < v.areas.length ? v.areas[r - 1] : '';
      out.add(
        Positioned(
          left: v.usesBands && r == 1 ? null : o.dx + 4,
          right: v.usesBands && r == 1 ? 24 : null,
          top: o.dy + 2,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              analysisMarkerIcon(v.icons[r - 1], size: 14),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 5),
                Text(
                  label,
                  style: s(size: 12, w: FontWeight.w600, c: p.textMuted),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return out;
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.text,
    required this.marker,
    required this.selected,
    required this.dragging,
  });
  final String text;
  final String marker;
  final bool selected;
  final bool dragging;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AreoleMotion.fast,
      constraints: const BoxConstraints(maxWidth: 170),
      padding: const EdgeInsets.fromLTRB(6, 4, 9, 4),
      decoration: BoxDecoration(
        color: p.chrome,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(
          color: selected ? p.accent : p.chromeLine,
          width: selected ? 2 : 1,
        ),
        boxShadow: dragging ? AreoleShadows.topic(p.brightness) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          analysisMarkerIcon(marker),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: p.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({required this.view, required this.plot, required this.palette});
  final AnalysisView view;
  final Rect plot;
  final AreolePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    Offset at(double x, double y) => Offset(
      plot.left + plot.width * x / 100,
      plot.bottom - plot.height * y / 100,
    );
    canvas.drawRect(plot, Paint()..color = p.chrome);
    final tints = [
      p.accent.withValues(alpha: 0.10),
      p.accent.withValues(alpha: 0.05),
      p.textMuted.withValues(alpha: 0.05),
      p.textMuted.withValues(alpha: 0.02),
    ];
    if (view.usesBands) {
      final b = bandPoints(view.level);
      // Band 1 (oben rechts), Band 2 (Mitte), Band 3 (unten links).
      Offset o((double, double) q) => at(q.$1, q.$2);
      final top = Path()
        ..moveTo(o(b[1]).dx, o(b[1]).dy)
        ..lineTo(at(100, 100).dx, at(100, 100).dy)
        ..lineTo(o(b[2]).dx, o(b[2]).dy)
        ..close();
      final bottom = Path()
        ..moveTo(at(0, 0).dx, at(0, 0).dy)
        ..lineTo(o(b[0]).dx, o(b[0]).dy)
        ..lineTo(o(b[3]).dx, o(b[3]).dy)
        ..close();
      canvas.drawPath(top, Paint()..color = tints[0]);
      canvas.drawPath(bottom, Paint()..color = tints[2]);
      final line = Paint()
        ..color = p.accent.withValues(alpha: 0.55)
        ..strokeWidth = 1.4;
      canvas.drawLine(o(b[1]), o(b[2]), line);
      canvas.drawLine(o(b[0]), o(b[3]), line);
    } else {
      canvas
        ..drawRect(Rect.fromPoints(at(0, 100), at(50, 50)), Paint()..color = tints[1])
        ..drawRect(Rect.fromPoints(at(50, 100), at(100, 50)), Paint()..color = tints[0])
        ..drawRect(Rect.fromPoints(at(0, 50), at(50, 0)), Paint()..color = tints[3])
        ..drawRect(Rect.fromPoints(at(50, 50), at(100, 0)), Paint()..color = tints[2]);
      final line = Paint()
        ..color = p.chromeLine
        ..strokeWidth = 1.2;
      canvas
        ..drawLine(at(50, 0), at(50, 100), line)
        ..drawLine(at(0, 50), at(100, 50), line);
    }
    canvas.drawRect(
      plot,
      Paint()
        ..color = p.chromeLine
        ..style = PaintingStyle.stroke,
    );
    // Achsenpfeile („hoch ist gut" zeigt nach rechts bzw. oben).
    final axis = Paint()
      ..color = p.textMuted
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    void arrow(Offset a, Offset b) {
      canvas.drawLine(a, b, axis);
      final d = (b - a) / (b - a).distance;
      final n = Offset(-d.dy, d.dx);
      canvas.drawPath(
        Path()
          ..moveTo(b.dx, b.dy)
          ..lineTo((b - d * 7 + n * 4).dx, (b - d * 7 + n * 4).dy)
          ..lineTo((b - d * 7 - n * 4).dx, (b - d * 7 - n * 4).dy)
          ..close(),
        Paint()..color = p.textMuted,
      );
    }

    final xa = Offset(plot.left, plot.bottom + 2);
    final xb = Offset(plot.right, plot.bottom + 2);
    view.x.highIsGood ? arrow(xa, xb) : arrow(xb, xa);
    final ya = Offset(plot.left - 2, plot.bottom);
    final yb = Offset(plot.left - 2, plot.top);
    view.y.highIsGood ? arrow(ya, yb) : arrow(yb, ya);
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.view != view || old.plot != plot || old.palette != palette;
}
