// Leiste „Vorschläge aus früheren Maps" unten über der Map: erscheint, wenn
// der einzeln gewählte Zweig in anderen Maps desselben Ordners gleichnamig
// mit Unterzweigen vorkommt. Klick auf „+ Text" legt den Unterzweig an
// (Undo-fähig), „Alle" übernimmt alle Vorschläge in einem Schritt.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';
import '../brainstorm/brainstorm_mode.dart';
import '../packing/packing_mode.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'branch_suggestions.dart';

/// Vorschläge ein/aus (Sitzung, für alle Maps).
final suggestionsEnabled = ValueNotifier<bool>(true);

/// Legt [texts] als Unterzweige von [parentId] an (ein Undo-Schritt).
void addSuggestedChildren(OpenMap tab, String parentId, List<String> texts) {
  final doc = tab.document;
  final parent = doc.findById(parentId);
  if (parent == null || texts.isEmpty) return;
  doc.mutate(
    texts.length == 1 ? 'Vorschlag übernehmen' : 'Vorschläge übernehmen',
    () {
      parent.collapsed = false;
      for (final t in texts) {
        final topic = Topic(id: newMmapId(), text: t);
        // Packlisten: neue Einträge wie die anderen mit offenem Haken.
        if (parent.children.isNotEmpty &&
            parent.children.every((c) => c.task.percentage != null)) {
          topic.task.percentage = 0;
        }
        parent.children.add(topic);
      }
    },
  );
}

Widget suggestionsOverlay(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  bool mobile,
) => _SuggestionsBar(key: ObjectKey(tab), tab: tab, mobile: mobile);

class _SuggestionsBar extends StatefulWidget {
  const _SuggestionsBar({super.key, required this.tab, required this.mobile});
  final OpenMap tab;
  final bool mobile;

  @override
  State<_SuggestionsBar> createState() => _SuggestionsBarState();
}

class _SuggestionsBarState extends State<_SuggestionsBar> {
  String? _loadingFor;

  OpenMap get tab => widget.tab;

  void _ensureLoaded(String path) {
    if (_loadingFor == path) return;
    _loadingFor = path;
    SuggestionStore.instance.load(path).then((_) {
      if (mounted) setState(() {});
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        tab.document,
        suggestionsEnabled,
        BrainstormMode.of(tab),
        PackingMode.of(tab),
      ]),
      builder: (context, _) {
        final none = Positioned(left: 0, top: 0, child: const SizedBox.shrink());
        final doc = tab.document;
        final path = doc.path;
        if (!suggestionsEnabled.value ||
            path == null ||
            doc.selection.length != 1 ||
            doc.editingId != null ||
            BrainstormMode.of(tab).active ||
            PackingMode.of(tab).active) {
          return none;
        }
        final topic = doc.primary;
        if (topic == null || topic.text.trim().isEmpty) return none;
        final index = SuggestionStore.instance.peek(path);
        _ensureLoaded(path);
        if (index == null) return none;
        final list = index.suggestionsFor(topic, max: widget.mobile ? 6 : 12);
        if (list.isEmpty) return none;
        return Positioned(
          left: widget.mobile ? 8 : 16,
          right: widget.mobile ? 8 : null,
          bottom: widget.mobile ? 70 : 64,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: _Bar(
              tab: tab,
              topic: topic,
              list: list,
              maps: index.maps,
            ),
          ),
        );
      },
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.tab,
    required this.topic,
    required this.list,
    required this.maps,
  });
  final OpenMap tab;
  final Topic topic;
  final List<BranchSuggestion> list;
  final int maps;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      key: const Key('suggestions-bar'),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: p.chrome,
        borderRadius: BorderRadius.circular(AreoleRadius.xl),
        border: Border.all(color: p.chromeLine),
        boxShadow: AreoleShadows.float(p.brightness),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_outlined, size: 15, color: p.accent),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Vorschläge für „${topic.text}" aus früheren Maps',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                key: const Key('suggestions-all'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => addSuggestedChildren(
                  tab,
                  topic.id,
                  [for (final s in list) s.text],
                ),
                child: Text('Alle ${list.length}'),
              ),
              IconButton(
                tooltip: 'Vorschläge ausblenden (Ansicht → Zweig-Vorschläge)',
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                icon: Icon(Icons.close_rounded, color: p.textMuted),
                onPressed: () => suggestionsEnabled.value = false,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in list)
                Tooltip(
                  message: 'In ${s.count} von $maps Maps · zuletzt '
                      '„${s.lastSeen}"',
                  waitDuration: const Duration(milliseconds: 500),
                  child: InkWell(
                    key: ValueKey('suggestion-${s.text}'),
                    borderRadius: BorderRadius.circular(AreoleRadius.pill),
                    onTap: () => addSuggestedChildren(tab, topic.id, [s.text]),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(AreoleRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 14, color: p.accent),
                          const SizedBox(width: 3),
                          Text(
                            s.text,
                            style: TextStyle(
                              fontFamily: kAreoleFont,
                              fontSize: 12.5,
                              color: p.text,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${s.count}×',
                            style: TextStyle(
                              fontFamily: kAreoleFont,
                              fontSize: 11,
                              fontFeatures: kTabularFigures,
                              color: p.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

void registerSuggestionsFeature(Workspace ws) {
  ws.canvasOverlays.add(suggestionsOverlay);
  ws.commands.register(
    AreoleCommand(
      id: 'view.suggestions',
      label: 'Zweig-Vorschläge aus früheren Maps',
      menu: CommandMenu.view,
      group: 'Anzeigen',
      order: 96,
      keywords: 'zweig vorschläge packliste früher ergänzen',
      description: 'Unterzweige gleichnamiger Zweige aus den anderen Maps '
          'im selben Ordner anbieten (lokal).',
      isEnabled: (c) => c.tab != null && !c.workspace.showingStart,
      isChecked: (c) => suggestionsEnabled.value,
      run: (c) {
        suggestionsEnabled.value = !suggestionsEnabled.value;
        c.workspace.refresh();
      },
    ),
  );
}
