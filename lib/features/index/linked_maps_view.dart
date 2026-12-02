// Ansicht „Verknüpfte Maps" (Referenz 17: Ansicht → Verknüpfte Maps):
// Kacheln mit der Vorschau jeder per Link verbundenen Map, wahlweise auch
// die Maps, mit denen diese verknüpft sind. Klick öffnet die Map in einem
// neuen Tab (mit „Zurück zu …"); fehlende Dateien sind markiert.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'linked_maps.dart';
import 'map_navigation.dart';

const kLinkedMapsViewId = 'linkedMaps';

class LinkedMapsView extends StatefulWidget {
  const LinkedMapsView({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  State<LinkedMapsView> createState() => _LinkedMapsViewState();
}

class _LinkedMapsViewState extends State<LinkedMapsView> {
  int _depth = 1;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: widget.tab.document,
      builder: (context, _) {
        final doc = widget.tab.document;
        final links = LinkedMaps.collect(doc.map, doc.path, depth: _depth);
        return Container(
          key: const Key('linked-maps-view'),
          color: p.canvas,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      'Verknüpfte Maps von „${doc.title}"',
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    SegmentedButton<int>(
                      key: const Key('linked-depth'),
                      style: _segStyle(p),
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 1, label: Text('1. Ebene')),
                        ButtonSegment(value: 2, label: Text('2 Ebenen')),
                        ButtonSegment(value: 9, label: Text('Alle')),
                      ],
                      selected: {_depth},
                      onSelectionChanged: (s) => setState(() => _depth = s.first),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: links.isEmpty
                    ? _Empty(p: p)
                    : GridView.builder(
                        key: const Key('linked-grid'),
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 300,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 16,
                              childAspectRatio: 1.15,
                            ),
                        itemCount: links.length,
                        itemBuilder: (context, i) => _MapTile(
                          link: links[i],
                          onOpen: () => MapNavigation.openMap(
                            widget.ctx.workspace,
                            links[i],
                            from: widget.tab,
                          ),
                          onSource: links[i].level == 1
                              ? () => MapNavigation.reveal(
                                  widget.ctx.workspace,
                                  widget.tab,
                                  links[i].topicId,
                                )
                              : null,
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

ButtonStyle _segStyle(AreolePalette p) => ButtonStyle(
  visualDensity: VisualDensity.compact,
  backgroundColor: WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.selected) ? p.accentSoft : Colors.transparent,
  ),
  foregroundColor: WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.selected) ? p.accent : p.textBody,
  ),
  side: WidgetStatePropertyAll(BorderSide(color: p.chromeLine)),
);

class _Empty extends StatelessWidget {
  const _Empty({required this.p});
  final AreolePalette p;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: p.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.link_rounded, color: p.accent),
            ),
            const SizedBox(height: 12),
            Text(
              'Diese Map ist mit keiner anderen Map verknüpft.',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Zweig wählen → Link (${keysText('Strg+K')}) → Datei: eine .mmap. Ein Klick auf '
              'das Link-Symbol öffnet sie dann in Areole.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12.5,
                color: p.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapTile extends StatelessWidget {
  const _MapTile({required this.link, required this.onOpen, this.onSource});
  final MapLink link;
  final VoidCallback onOpen;
  final VoidCallback? onSource;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final exists = link.exists;
    final preview = exists ? link.preview : null;
    return Material(
      color: p.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.xl),
        side: BorderSide(
          color: exists ? p.chromeLine : p.warning.withValues(alpha: 0.6),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('linked-${link.path}'),
        onTap: exists ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AreoleColors.white,
                    borderRadius: BorderRadius.circular(AreoleRadius.l),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: preview != null
                      ? Image.memory(
                          preview,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const _NoPreview(),
                        )
                      : exists
                      ? const _NoPreview()
                      : Center(
                          child: Icon(
                            Icons.link_off_rounded,
                            color: p.warning,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      link.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: exists ? p.accent : p.warning,
                      ),
                    ),
                  ),
                  if (link.level > 1)
                    Text(
                      '${link.level}. Ebene',
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 11,
                        color: p.textMuted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              InkWell(
                onTap: onSource,
                child: Text(
                  exists
                      ? (link.level == 1
                            ? 'von „${link.topicText}"'
                            : 'über ${link.viaPath == null ? '' : link.viaPath!.split(RegExp(r'[\\/]')).last}')
                      : 'Datei fehlt: ${link.path}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 11.5,
                    color: exists ? p.textMuted : p.warning,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoPreview extends StatelessWidget {
  const _NoPreview();

  @override
  Widget build(BuildContext context) =>
      const Center(child: Icon(Icons.hub_outlined, color: AreoleColors.muted));
}
