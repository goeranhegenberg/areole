// Map vergleichen (Konzept §1.4): zwei Maps wählen → Unterschiede als Liste
// und farbig in beiden Maps (neu/entfernt/geändert/verschoben).

import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../format/mmap/mmap_reader.dart';
import '../../layout/map_layout.dart';
import '../../model/mind_map.dart';
import '../../render/vector/scene_builder.dart';
import '../../render/vector/scene_painter.dart';
import '../../render/vector/vector_scene.dart';
import '../export/dialog_frame.dart';
import '../export/map_exporter.dart';
import '../templates/template_logic.dart' show TripName;
import 'map_diff.dart';

Color diffColor(DiffKind k) => switch (k) {
      DiffKind.added => AreoleColors.done,
      DiffKind.removed => const Color(0xFFE5484D),
      DiffKind.changed => AreoleColors.signal,
      DiffKind.moved => const Color(0xFF8E5BD8),
    };

IconData diffIcon(DiffKind k) => switch (k) {
      DiffKind.added => Icons.add_circle_outline_rounded,
      DiffKind.removed => Icons.remove_circle_outline_rounded,
      DiffKind.changed => Icons.edit_outlined,
      DiffKind.moved => Icons.swap_horiz_rounded,
    };

/// Eine Seite des Vergleichs: Map + Anzeigename.
class CompareSide {
  CompareSide(this.map, this.name, {this.path});
  final MindMap map;
  final String name;
  final String? path;

  static Future<CompareSide> load(String path) async => CompareSide(
      MmapReader.read(await File(path).readAsBytes()),
      p.basenameWithoutExtension(path),
      path: path);
}

/// Kandidat für die Auswahl (geöffnete Map oder Datei).
class CompareCandidate {
  CompareCandidate({required this.name, this.path, this.map});
  final String name;
  final String? path;
  final MindMap? map;

  Future<CompareSide> load() async =>
      map != null ? CompareSide(map!, name, path: path) : CompareSide.load(path!);
}

/// Vorschlag für „alt": gleiche Reise ein Jahr früher im selben Ordner.
String? previousYearSibling(String path) {
  // Dokument-URIs (Android content://, Web browser://) haben keinen Ordner.
  if (path.contains('://')) return null;
  final t = TripName.parse(path);
  if (t.year == null) return null;
  final dir = Directory(p.dirname(path));
  if (!dir.existsSync()) return null;
  for (var y = t.year! - 1; y >= t.year! - 5; y--) {
    final f = File(p.join(dir.path, TripName(y, t.name).fileName()));
    if (f.existsSync()) return f.path;
  }
  return null;
}

/// Auswahl der beiden Maps.
Future<(CompareCandidate, CompareCandidate)?> showCompareSetup(
  BuildContext context, {
  required List<CompareCandidate> candidates,
  CompareCandidate? initialOld,
  CompareCandidate? initialNew,
}) =>
    showDialog<(CompareCandidate, CompareCandidate)>(
      context: context,
      // Handy: Vollbild bis unter die Systemleisten (Rahmen hält sie frei).
      useSafeArea: !isCompact(context),
      builder: (_) => _CompareSetup(
          candidates: candidates, initialOld: initialOld, initialNew: initialNew),
    );

class _CompareSetup extends StatefulWidget {
  const _CompareSetup({required this.candidates, this.initialOld, this.initialNew});
  final List<CompareCandidate> candidates;
  final CompareCandidate? initialOld;
  final CompareCandidate? initialNew;

  @override
  State<_CompareSetup> createState() => _CompareSetupState();
}

class _CompareSetupState extends State<_CompareSetup> {
  late final List<CompareCandidate> _all = [...widget.candidates];
  late CompareCandidate? _old = widget.initialOld;
  late CompareCandidate? _new = widget.initialNew;

  Future<void> _pick(bool old) async {
    try {
      final r = await FilePicker.pickFiles(
        dialogTitle: old ? 'Alte Map wählen' : 'Neue Map wählen',
        type: FileType.custom,
        allowedExtensions: const ['mmap', 'mmat'],
      );
      if (r.isEmpty) return;
      final picked = r.first;
      final path = picked.path;
      final CompareCandidate c;
      if (path != null) {
        c = CompareCandidate(name: p.basenameWithoutExtension(path), path: path);
      } else {
        // Web: kein Pfad, nur die Bytes der gewählten Datei.
        final map = MmapReader.read(await picked.readAsBytes());
        if (!mounted) return;
        c = CompareCandidate(
            name: p.basenameWithoutExtension(picked.name), map: map);
      }
      setState(() {
        _all.insert(0, c);
        if (old) {
          _old = c;
        } else {
          _new = c;
        }
      });
    } catch (_) {}
  }

  Widget _column(String title, String hint, CompareCandidate? sel, bool old) {
    final pal = context.palette;
    return OptionSection(title: title, hint: hint, children: [
      for (final c in _all.take(10))
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Material(
            color: identical(c, sel) ? pal.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            child: InkWell(
              borderRadius: BorderRadius.circular(AreoleRadius.m),
              onTap: () => setState(() => old ? _old = c : _new = c),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Row(children: [
                  Icon(identical(c, sel) ? Icons.radio_button_checked : Icons.radio_button_off,
                      size: 17, color: identical(c, sel) ? pal.accent : pal.textMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: pal.text)),
                  ),
                  if (c.map != null)
                    Text('geöffnet', style: TextStyle(fontSize: 11, color: pal.textMuted)),
                ]),
              ),
            ),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _pick(old),
          icon: const Icon(Icons.folder_open_rounded, size: 16),
          label: const Text('Datei …'),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    final ok = _old != null && _new != null && !identical(_old, _new);
    final a = _column('Alt (vorher)', 'z. B. die Packliste vom letzten Jahr', _old, true);
    final b = _column('Neu (nachher)', 'die aktuelle Map', _new, false);
    return AreoleDialogFrame(
      title: 'Maps vergleichen',
      subtitle: 'Was ist neu, was fehlt, was hat sich geändert?',
      icon: Icons.compare_arrows_rounded,
      maxWidth: 760,
      maxHeight: 620,
      actions: [
        FilledButton.icon(
          key: const ValueKey('compare.go'),
          onPressed: ok ? () => Navigator.of(context).pop((_old!, _new!)) : null,
          icon: const Icon(Icons.compare_arrows_rounded, size: 18),
          label: const Text('Vergleichen'),
        ),
      ],
      body: ListView(
        padding: const EdgeInsets.all(AreoleSpace.xl),
        children: [
          if (compact) ...[a, b]
          else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: a),
              const SizedBox(width: AreoleSpace.xl),
              Expanded(child: b),
            ]),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ Ansicht

/// Vollbild-Ansicht des Vergleichs.
class CompareView extends StatefulWidget {
  const CompareView({super.key, required this.old, required this.fresh});
  final CompareSide old;
  final CompareSide fresh;

  @override
  State<CompareView> createState() => _CompareViewState();
}

enum _Pane { both, fresh, old, list }

class _CompareViewState extends State<CompareView> {
  CompareOptions _options = const CompareOptions();
  late MapDiff _diff = compareMaps(widget.old.map, widget.fresh.map, options: _options);
  final Set<DiffKind> _filter = DiffKind.values.toSet();
  DiffEntry? _focus;
  _Pane _pane = _Pane.both;
  final _oldPane = GlobalKey<_MapPaneState>();
  final _freshPane = GlobalKey<_MapPaneState>();

  void _recompute(CompareOptions o) => setState(() {
        _options = o;
        _diff = compareMaps(widget.old.map, widget.fresh.map, options: o);
        _focus = null;
      });

  void _select(DiffEntry e) {
    setState(() => _focus = e);
    if (e.b != null) _freshPane.currentState?.reveal(e.b!.id);
    if (e.a != null) _oldPane.currentState?.reveal(e.a!.id);
    if (isCompact(context)) {
      setState(() => _pane = e.b != null ? _Pane.fresh : _Pane.old);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final compact = isCompact(context);
    final kindsA = _diff.kindsInA()..removeWhere((_, k) => !_filter.contains(k));
    final kindsB = _diff.kindsInB()..removeWhere((_, k) => !_filter.contains(k));
    final oldPane = _MapPane(
      key: _oldPane,
      side: widget.old,
      label: 'Alt',
      kinds: kindsA,
      focusId: _focus?.a?.id,
    );
    final freshPane = _MapPane(
      key: _freshPane,
      side: widget.fresh,
      label: 'Neu',
      kinds: kindsB,
      focusId: _focus?.b?.id,
    );
    final list = _DiffList(
      diff: _diff,
      filter: _filter,
      focus: _focus,
      onSelect: _select,
      onFilter: (k) => setState(() {
        if (!_filter.remove(k)) _filter.add(k);
        if (_filter.isEmpty) _filter.addAll(DiffKind.values);
      }),
    );

    final header = Container(
      padding: const EdgeInsets.fromLTRB(AreoleSpace.l, AreoleSpace.m, AreoleSpace.s, AreoleSpace.m),
      decoration: BoxDecoration(
        color: pal.chrome,
        border: Border(bottom: BorderSide(color: pal.chromeLine)),
      ),
      child: Row(children: [
        IconButton(
          tooltip: 'Zurück',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: AreoleSpace.s),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Vergleich', style: TextStyle(fontSize: 12, color: pal.textMuted)),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: widget.old.name),
                TextSpan(text: '  →  ', style: TextStyle(color: pal.textMuted)),
                TextSpan(text: widget.fresh.name),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: compact ? 14 : 16, fontWeight: FontWeight.w600, color: pal.text),
            ),
          ]),
        ),
        if (!compact) ...[
          for (final k in DiffKind.values)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _CountChip(kind: k, count: _diff.count(k)),
            ),
          const SizedBox(width: AreoleSpace.m),
        ],
        PopupMenuButton<String>(
          tooltip: 'Optionen',
          icon: const Icon(Icons.tune_rounded),
          itemBuilder: (_) => [
            CheckedPopupMenuItem(
              value: 'progress',
              checked: !_options.ignoreProgress,
              child: const Text('Haken/Fortschritt vergleichen'),
            ),
            CheckedPopupMenuItem(
              value: 'format',
              checked: !_options.ignoreFormatting,
              child: const Text('Formatierung vergleichen'),
            ),
          ],
          onSelected: (v) => _recompute(CompareOptions(
            ignoreProgress: v == 'progress' ? !_options.ignoreProgress : _options.ignoreProgress,
            ignoreFormatting: v == 'format' ? !_options.ignoreFormatting : _options.ignoreFormatting,
          )),
        ),
      ]),
    );

    Widget body;
    if (compact) {
      body = Column(children: [
        Padding(
          padding: const EdgeInsets.all(AreoleSpace.s),
          child: ChoiceRow<_Pane>(
            values: const [_Pane.list, _Pane.fresh, _Pane.old],
            selected: _pane == _Pane.both ? _Pane.list : _pane,
            label: (v) => switch (v) {
              _Pane.list => 'Liste (${_diff.entries.length})',
              _Pane.fresh => 'Neu',
              _Pane.old => 'Alt',
              _Pane.both => 'Beide',
            },
            onChanged: (v) => setState(() => _pane = v),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: switch (_pane) { _Pane.fresh => 1, _Pane.old => 2, _ => 0 },
            children: [list, freshPane, oldPane],
          ),
        ),
      ]);
    } else {
      body = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 380, child: list),
        VerticalDivider(width: 1, color: pal.chromeLine),
        Expanded(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AreoleSpace.m, AreoleSpace.s, AreoleSpace.m, 0),
              child: SizedBox(
                width: 320,
                child: ChoiceRow<_Pane>(
                  values: const [_Pane.both, _Pane.fresh, _Pane.old],
                  selected: _pane == _Pane.list ? _Pane.both : _pane,
                  label: (v) => switch (v) {
                    _Pane.both => 'Beide',
                    _Pane.fresh => 'Neu',
                    _Pane.old => 'Alt',
                    _Pane.list => 'Liste',
                  },
                  onChanged: (v) => setState(() => _pane = v),
                ),
              ),
            ),
            Expanded(
              child: switch (_pane) {
                _Pane.fresh => freshPane,
                _Pane.old => oldPane,
                _ => Column(children: [
                    Expanded(child: freshPane),
                    Divider(height: 1, color: pal.chromeLine),
                    Expanded(child: oldPane),
                  ]),
              },
            ),
          ]),
        ),
      ]);
    }
    return Scaffold(
      backgroundColor: pal.chrome,
      body: SafeArea(child: Column(children: [header, Expanded(child: body)])),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.kind, required this.count});
  final DiffKind kind;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = diffColor(kind);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Text('$count ${kind.label.toLowerCase()}',
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: c,
              fontFeatures: kTabularFigures)),
    );
  }
}

class _DiffList extends StatelessWidget {
  const _DiffList({
    required this.diff,
    required this.filter,
    required this.focus,
    required this.onSelect,
    required this.onFilter,
  });

  final MapDiff diff;
  final Set<DiffKind> filter;
  final DiffEntry? focus;
  final ValueChanged<DiffEntry> onSelect;
  final ValueChanged<DiffKind> onFilter;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final shown = diff.entries.where((e) => filter.contains(e.kind)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(AreoleSpace.m, AreoleSpace.m, AreoleSpace.m, AreoleSpace.s),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in DiffKind.values)
            FilterChip(
              key: ValueKey('compare.filter.${k.name}'),
              avatar: Icon(diffIcon(k), size: 16, color: diffColor(k)),
              label: Text('${k.label} ${diff.count(k)}'),
              selected: filter.contains(k),
              showCheckmark: false,
              labelStyle: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: filter.contains(k) ? diffColor(k) : pal.textMuted,
              ),
              backgroundColor: pal.chrome,
              selectedColor: diffColor(k).withValues(alpha: 0.12),
              side: BorderSide(color: filter.contains(k) ? diffColor(k).withValues(alpha: 0.5) : pal.chromeLine),
              onSelected: (_) => onFilter(k),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AreoleSpace.l),
        child: Text('${diff.unchanged} Zweige unverändert',
            style: TextStyle(fontSize: 12, color: pal.textMuted)),
      ),
      const SizedBox(height: AreoleSpace.s),
      Expanded(
        child: shown.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AreoleSpace.xl),
                  child: Text(
                    diff.isEmpty
                        ? 'Keine Unterschiede – beide Maps enthalten dieselben Zweige.'
                        : 'Nichts in dieser Auswahl.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: pal.textMuted),
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: AreoleSpace.l),
                itemCount: shown.length,
                itemBuilder: (context, i) {
                  final e = shown[i];
                  final c = diffColor(e.kind);
                  final sel = identical(e, focus);
                  return Material(
                    color: sel ? c.withValues(alpha: 0.10) : Colors.transparent,
                    child: InkWell(
                      onTap: () => onSelect(e),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(AreoleSpace.m, 8, AreoleSpace.m, 8),
                        decoration: BoxDecoration(
                          border: Border(left: BorderSide(color: sel ? c : Colors.transparent, width: 3)),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(diffIcon(e.kind), size: 17, color: c),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(e.text.isEmpty ? '(ohne Text)' : e.text,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: pal.text,
                                    fontWeight: FontWeight.w500,
                                    decoration: e.kind == DiffKind.removed
                                        ? TextDecoration.lineThrough
                                        : null,
                                    decorationColor: c,
                                  )),
                              if (e.parentLabel.isNotEmpty)
                                Text(e.parentLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11.5, color: pal.textMuted)),
                              for (final d in e.details)
                                Text(d, style: TextStyle(fontSize: 12, color: pal.textBody)),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  );
                },
              ),
      ),
    ]);
  }
}

/// Eine Map mit farbig markierten Unterschieden, frei zoombar.
class _MapPane extends StatefulWidget {
  const _MapPane({
    super.key,
    required this.side,
    required this.label,
    required this.kinds,
    this.focusId,
  });

  final CompareSide side;
  final String label;
  final Map<String, DiffKind> kinds;
  final String? focusId;

  @override
  State<_MapPane> createState() => _MapPaneState();
}

class _MapPaneState extends State<_MapPane> with SingleTickerProviderStateMixin {
  late final MapExporter _ex = MapExporter(widget.side.map, mapName: widget.side.name);
  final _tc = TransformationController();
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: AreoleMotion.normal * 2);
  Animation<Matrix4>? _tween;
  Size _viewport = Size.zero;
  bool _fitted = false;
  AreolePalette? _palette;
  Map<String, DiffKind>? _kinds;
  VectorScene? _scene;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      if (_tween != null) _tc.value = _tween!.value;
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _tc.dispose();
    super.dispose();
  }

  VectorScene _sceneFor(AreolePalette pal) {
    if (_scene != null && identical(_palette, pal) && _kinds == widget.kinds) {
      return _scene!;
    }
    _palette = pal;
    _kinds = widget.kinds;
    final layout = _ex.layout;
    return _scene = SceneBuilder(
      palette: pal,
      highlights: {
        for (final e in widget.kinds.entries) e.key: diffColor(e.value),
      },
    ).build(layout, widget.side.map, title: widget.side.name);
  }

  void _fit() {
    final b = _scene?.bounds;
    if (b == null || _viewport.isEmpty) return;
    final s = math.min(_viewport.width / b.width, _viewport.height / b.height)
        .clamp(0.05, 1.5);
    _tc.value = Matrix4.identity()
      ..translateByDouble(
          (_viewport.width - b.width * s) / 2, (_viewport.height - b.height * s) / 2, 0, 1)
      ..scaleByDouble(s, s, 1, 1);
  }

  /// Zentriert das Thema [id] (mit Animation).
  void reveal(String id) {
    final TopicBox? box = _ex.layout[id];
    final b = _scene?.bounds;
    if (box == null || b == null || _viewport.isEmpty) return;
    final current = _tc.value.getMaxScaleOnAxis();
    final s = math.max(current, 0.9);
    final c = box.rect.center - b.topLeft;
    final target = Matrix4.identity()
      ..translateByDouble(_viewport.width / 2 - c.dx * s, _viewport.height / 2 - c.dy * s, 0, 1)
      ..scaleByDouble(s, s, 1, 1);
    _tween = Matrix4Tween(begin: _tc.value, end: target)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final scene = _sceneFor(pal);
    final b = scene.bounds;
    return Stack(children: [
      Positioned.fill(
        child: LayoutBuilder(builder: (context, c) {
          _viewport = c.biggest;
          if (!_fitted && !_viewport.isEmpty) {
            _fitted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
            _fit();
          }
          return ColoredBox(
            color: scene.background ?? pal.canvas,
            child: InteractiveViewer(
              transformationController: _tc,
              constrained: false,
              minScale: 0.05,
              maxScale: 4,
              boundaryMargin: const EdgeInsets.all(2000),
              child: SizedBox(
                width: b.width,
                height: b.height,
                child: CustomPaint(painter: VectorScenePainter(scene)),
              ),
            ),
          );
        }),
      ),
      Positioned(
        left: AreoleSpace.m,
        top: AreoleSpace.m,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: pal.chrome.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(AreoleRadius.pill),
            border: Border.all(color: pal.chromeLine),
            boxShadow: AreoleShadows.float(pal.brightness),
          ),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '${widget.label}  ', style: TextStyle(color: pal.textMuted)),
            TextSpan(text: widget.side.name, style: TextStyle(color: pal.text, fontWeight: FontWeight.w600)),
          ]), style: const TextStyle(fontSize: 12.5)),
        ),
      ),
      Positioned(
        right: AreoleSpace.m,
        bottom: AreoleSpace.m,
        child: Material(
          color: pal.chrome,
          shape: CircleBorder(side: BorderSide(color: pal.chromeLine)),
          elevation: 0,
          child: IconButton(
            tooltip: 'Ganze Map',
            icon: Icon(Icons.fit_screen_rounded, size: 18, color: pal.textBody),
            onPressed: _fit,
          ),
        ),
      ),
    ]);
  }
}
