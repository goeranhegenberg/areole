// Ansicht „Index": alphabetisches Verzeichnis aller Zweige, Tags,
// Ressourcen, Markierungen und Zweigelemente (Referenz: Map-Index
// „Markierungen/Elemente", ergänzt um ein Stichwortverzeichnis der Zweige).
// Klick springt zum Zweig in der Map (klappt auf, wählt aus, zentriert);
// Einträge mit mehreren Fundstellen klappen ihre Liste auf.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'map_index.dart';
import 'map_navigation.dart';

const kIndexViewId = 'index';

class IndexView extends StatefulWidget {
  const IndexView({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  State<IndexView> createState() => _IndexViewState();
}

class _IndexViewState extends State<IndexView> {
  IndexKind? _kind;
  String _query = '';
  final Set<String> _open = {};
  final _scroll = ScrollController();
  final _letterKeys = <String, GlobalKey>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: widget.tab.document,
      builder: (context, _) {
        final map = widget.tab.document.map;
        final all = MapIndex.build(map);
        final counts = <IndexKind, int>{
          for (final k in IndexKind.values)
            k: all.where((e) => e.kind == k).length,
        };
        final q = indexSortKey(_query);
        final items = [
          for (final e in all)
            if ((_kind == null || e.kind == _kind) &&
                (q.isEmpty || e.sortKey.contains(q)))
              e,
        ];
        // Ohne Filter: Zweige alphabetisch zuerst, dann die anderen Arten.
        final rows = <Widget>[];
        IndexKind? lastKind;
        String? lastLetter;
        _letterKeys.clear();
        for (final e in items) {
          if (e.kind != lastKind) {
            lastKind = e.kind;
            lastLetter = null;
            if (_kind == null) rows.add(_KindHeader(kind: e.kind));
          }
          if (e.kind == IndexKind.topic && e.letter != lastLetter) {
            lastLetter = e.letter;
            final key = _letterKeys.putIfAbsent(e.letter, GlobalKey.new);
            rows.add(_LetterHeader(key: key, letter: e.letter));
          }
          rows.add(
            _EntryRow(
              entry: e,
              open: _open.contains('${e.kind.index}|${e.label}'),
              map: map,
              onTap: (id) => MapNavigation.reveal(
                widget.ctx.workspace,
                widget.tab,
                id,
              ),
              onToggle: () => setState(() {
                final k = '${e.kind.index}|${e.label}';
                if (!_open.remove(k)) _open.add(k);
              }),
            ),
          );
        }
        final letters = _letterKeys.keys.toList();
        return Container(
          key: const Key('index-view'),
          color: p.canvas,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: TextField(
                      key: const Key('index-search'),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                        hintText: 'Im Index suchen',
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        _KindChip(
                          label: 'Alle',
                          count: all.length,
                          selected: _kind == null,
                          onTap: () => setState(() => _kind = null),
                        ),
                        for (final k in IndexKind.values)
                          if (counts[k]! > 0)
                            _KindChip(
                              key: Key('index-kind-${k.name}'),
                              label: k.label,
                              count: counts[k]!,
                              selected: _kind == k,
                              onTap: () => setState(() => _kind = k),
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: rows.isEmpty
                              ? Center(
                                  child: Text(
                                    'Nichts gefunden.',
                                    style: TextStyle(
                                      fontFamily: kAreoleFont,
                                      color: p.textMuted,
                                    ),
                                  ),
                                )
                              : SingleChildScrollView(
                                  controller: _scroll,
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    4,
                                    8,
                                    32,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: rows,
                                  ),
                                ),
                        ),
                        if (letters.length > 3)
                          _AlphabetStrip(
                            letters: letters,
                            onLetter: (l) {
                              final c = _letterKeys[l]?.currentContext;
                              if (c != null) {
                                Scrollable.ensureVisible(
                                  c,
                                  duration: AreoleMotion.normal,
                                );
                              }
                            },
                          ),
                      ],
                    ),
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

class _KindChip extends StatelessWidget {
  const _KindChip({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text('$label  $count'),
        selected: selected,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        labelStyle: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 12.5,
          fontFeatures: kTabularFigures,
          color: selected ? p.accent : p.textBody,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _KindHeader extends StatelessWidget {
  const _KindHeader({required this.kind});
  final IndexKind kind;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Text(
        kind.label.toUpperCase(),
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 11,
          letterSpacing: 0.9,
          fontWeight: FontWeight.w700,
          color: p.textMuted,
        ),
      ),
    );
  }
}

class _LetterHeader extends StatelessWidget {
  const _LetterHeader({super.key, required this.letter});
  final String letter;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 2),
      padding: const EdgeInsets.only(left: 4, bottom: 3),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      child: Text(
        letter,
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: p.accent,
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.open,
    required this.map,
    required this.onTap,
    required this.onToggle,
  });
  final IndexEntry entry;
  final bool open;
  final MindMap map;
  final void Function(String id) onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final many = entry.topicIds.length > 1;
    final first = entry.topicIds.first;
    final path = entry.kind == IndexKind.topic && !many
        ? MapIndex.pathOf(map, first)
        : '';
    final head = InkWell(
      key: ValueKey('index-${entry.kind.name}-${entry.label}'),
      borderRadius: BorderRadius.circular(AreoleRadius.m),
      onTap: many ? onToggle : () => onTap(first),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            SizedBox(width: 18, height: 18, child: _EntryIcon(entry: entry)),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: entry.label,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 13.5,
                        color: p.text,
                      ),
                    ),
                    if (path.isNotEmpty)
                      TextSpan(
                        text: '   $path',
                        style: TextStyle(
                          fontFamily: kAreoleFont,
                          fontSize: 12,
                          color: p.textMuted,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (many) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(AreoleRadius.pill),
                ),
                child: Text(
                  '${entry.topicIds.length}',
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: kTabularFigures,
                    color: p.accent,
                  ),
                ),
              ),
              Icon(
                open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 18,
                color: p.textMuted,
              ),
            ],
          ],
        ),
      ),
    );
    if (!many || !open) return head;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        for (final id in entry.topicIds)
          InkWell(
            key: ValueKey('index-hit-$id-${entry.label}'),
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            onTap: () => onTap(id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 4, 4, 4),
              child: Text(
                _hitLabel(id),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 12.5,
                  color: p.textBody,
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _hitLabel(String id) {
    final t = map.findById(id);
    final path = MapIndex.pathOf(map, id);
    final text = t?.text ?? '';
    if (entry.kind == IndexKind.topic) return path.isEmpty ? text : path;
    return path.isEmpty ? text : '$path › $text';
  }
}

class _EntryIcon extends StatelessWidget {
  const _EntryIcon({required this.entry});
  final IndexEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (entry.iconUrn != null) {
      return CustomPaint(painter: _IconPainter((c, r) {
        StockIcons.paint(c, r, entry.iconUrn!);
      }));
    }
    if (entry.priority != null) {
      return CustomPaint(painter: _IconPainter((c, r) {
        TaskMarkers.paintPriority(c, r, entry.priority!, dark: p.isDark);
      }));
    }
    if (entry.progress != null) {
      return CustomPaint(painter: _IconPainter((c, r) {
        TaskMarkers.paintProgress(
          c,
          r,
          entry.progress!,
          track: p.chromeLine,
          accent: p.accent,
          done: p.done,
        );
      }));
    }
    final icon = switch (entry.kind) {
      IndexKind.topic => Icons.subdirectory_arrow_right_rounded,
      IndexKind.tag => Icons.sell_outlined,
      IndexKind.resource => Icons.person_outline_rounded,
      IndexKind.marker => Icons.flag_outlined,
      IndexKind.element => switch (entry.label) {
        'Notizen' => Icons.sticky_note_2_outlined,
        'Links' => Icons.link_rounded,
        'Anhänge' => Icons.attach_file_rounded,
        'Bilder' => Icons.image_outlined,
        'Formeln' => Icons.functions_rounded,
        _ => Icons.tune_rounded,
      },
    };
    return Icon(icon, size: 17, color: p.textMuted);
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.draw);
  final void Function(Canvas c, Rect r) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(covariant _IconPainter old) => true;
}

class _AlphabetStrip extends StatelessWidget {
  const _AlphabetStrip({required this.letters, required this.onLetter});
  final List<String> letters;
  final void Function(String) onLetter;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 28,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (final l in letters)
              InkWell(
                onTap: () => onLetter(l),
                child: SizedBox(
                  height: 20,
                  width: 28,
                  child: Center(
                    child: Text(
                      l,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: p.accent,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
