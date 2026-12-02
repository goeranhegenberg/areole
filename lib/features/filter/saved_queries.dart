// Gespeicherte Abfragen wie Referenz 17: Übereinstimmungskriterien von
// Power-Filter und Power-Auswahl benennen, mit der Map speichern
// (`MindMap.views.queries`, Datei: `ap:FiltersGroup/ap:NamedTopicFilterGroup`)
// und wieder anwenden. Anlegen, Umbenennen, Löschen = je ein Undo-Schritt.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';
import '../markers/panel_kit.dart' show showConfirm, showTextPrompt;

/// Speichert [query] unter [name]; eine gleichnamige Abfrage wird ersetzt
/// (die Referenz fragt vorher: „Bestehende Abfrage … ersetzen?").
SavedQuery saveQuery(MapDocument doc, String name, TopicQuery query) {
  final list = doc.map.views.queries;
  final i = list.indexWhere((q) => q.name == name);
  late SavedQuery saved;
  doc.mutate('Abfrage speichern', () {
    final queries = doc.map.views.queries;
    if (i >= 0) {
      saved = queries[i]..query = query.copy();
    } else {
      saved = SavedQuery(id: newMmapId(), name: name, query: query.copy());
      queries.add(saved);
    }
  });
  return saved;
}

void renameQuery(MapDocument doc, String id, String name) {
  final q = _byId(doc, id);
  if (q == null || q.name == name) return;
  doc.mutate('Abfrage umbenennen', () => _byId(doc, id)?.name = name);
}

void deleteQuery(MapDocument doc, String id) {
  if (_byId(doc, id) == null) return;
  doc.mutate(
    'Abfrage löschen',
    () => doc.map.views.queries.removeWhere((q) => q.id == id),
  );
}

SavedQuery? _byId(MapDocument doc, String id) {
  for (final q in doc.map.views.queries) {
    if (q.id == id) return q;
  }
  return null;
}

/// Name der nächsten Abfrage („Abfrage 1" wie die Referenz).
String nextQueryName(MapDocument doc) {
  final names = doc.map.views.queries.map((q) => q.name).toSet();
  var n = 1;
  while (names.contains('Abfrage $n')) {
    n++;
  }
  return 'Abfrage $n';
}

/// „Abfrage speichern …": fragt den Namen (und ob ersetzt werden soll).
Future<SavedQuery?> promptSaveQuery(
  BuildContext context,
  MapDocument doc,
  TopicQuery query,
) async {
  final name = await showTextPrompt(
    context,
    title: 'Abfrage speichern',
    initial: nextQueryName(doc),
    hint: 'Diese Abfrage in der aktuellen Map speichern unter:',
    confirm: 'Speichern',
  );
  if (name == null || !context.mounted) return null;
  if (doc.map.views.queries.any((q) => q.name == name)) {
    final ok = await showConfirm(
      context,
      title: 'Abfrage ersetzen',
      message: 'Bestehende Abfrage „$name" ersetzen?',
      confirm: 'Ersetzen',
    );
    if (!ok) return null;
  }
  return saveQuery(doc, name, query);
}

/// Knopf „Gespeicherte Abfragen ▾": Liste zum Anwenden, darunter
/// „Abfrage speichern …" und „Gespeicherte Abfragen verwalten …".
class SavedQueriesButton extends StatelessWidget {
  const SavedQueriesButton({
    super.key,
    required this.doc,
    required this.onApply,
    required this.current,
    this.canSave = true,
  });

  final MapDocument doc;
  final ValueChanged<SavedQuery> onApply;

  /// Aktuelle Kriterien (zum Speichern).
  final TopicQuery Function() current;
  final bool canSave;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final queries = doc.map.views.queries;
    return PopupMenuButton<Object>(
      key: const Key('saved-queries'),
      tooltip: 'Gespeicherte Abfragen',
      position: PopupMenuPosition.under,
      color: p.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        side: BorderSide(color: p.chromeLine),
      ),
      onSelected: (v) async {
        if (v is SavedQuery) {
          onApply(v);
        } else if (v == 'save') {
          await promptSaveQuery(context, doc, current());
        } else if (v == 'manage') {
          await showManageQueries(context, doc);
        }
      },
      itemBuilder: (_) => [
        if (queries.isEmpty)
          PopupMenuItem<Object>(
            enabled: false,
            height: 34,
            child: Text(
              'In dieser Map sind keine gespeicherten Abfragen vorhanden.',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                color: p.textMuted,
              ),
            ),
          ),
        for (final q in queries)
          PopupMenuItem<Object>(
            key: Key('saved-query-${q.name}'),
            value: q,
            height: 34,
            child: Row(
              children: [
                Icon(Icons.manage_search_rounded, size: 16, color: p.accent),
                const SizedBox(width: 10),
                Flexible(child: Text(q.name, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<Object>(
          key: const Key('saved-query-save'),
          value: 'save',
          enabled: canSave,
          height: 34,
          child: const Text('Abfrage speichern …'),
        ),
        PopupMenuItem<Object>(
          key: const Key('saved-query-manage'),
          value: 'manage',
          enabled: queries.isNotEmpty,
          height: 34,
          child: const Text('Gespeicherte Abfragen verwalten …'),
        ),
      ],
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: p.chromeRaised,
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          border: Border.all(color: p.chromeLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bookmarks_outlined, size: 15, color: p.textBody),
            const SizedBox(width: 6),
            Text(
              queries.isEmpty
                  ? 'Gespeicherte Abfragen'
                  : 'Gespeicherte Abfragen (${queries.length})',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: p.textBody,
              ),
            ),
            Icon(Icons.expand_more_rounded, size: 16, color: p.textMuted),
          ],
        ),
      ),
    );
  }
}

/// „Gespeicherte Abfragen verwalten …": Umbenennen und Löschen.
Future<void> showManageQueries(BuildContext context, MapDocument doc) =>
    showDialog<void>(
      context: context,
      builder: (dc) => AlertDialog(
        title: const Text('Gespeicherte Abfragen'),
        content: SizedBox(
          width: 380,
          child: ListenableBuilder(
            listenable: doc,
            builder: (context, _) {
              final p = context.palette;
              final queries = doc.map.views.queries;
              if (queries.isEmpty) {
                return Text(
                  'In dieser Map sind keine gespeicherten Abfragen vorhanden.',
                  style: TextStyle(color: p.textMuted),
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final q in queries)
                    ListTile(
                      key: Key('manage-query-${q.name}'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.manage_search_rounded,
                        size: 18,
                        color: p.accent,
                      ),
                      title: Text(q.name),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Umbenennen',
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () async {
                              final name = await showTextPrompt(
                                context,
                                title: 'Abfrage umbenennen',
                                initial: q.name,
                              );
                              if (name == null) return;
                              if (queries.any(
                                (o) => o.name == name && o.id != q.id,
                              )) {
                                if (context.mounted) {
                                  await showConfirm(
                                    context,
                                    title: 'Abfrage umbenennen',
                                    message:
                                        'Eine Abfrage mit diesem Namen '
                                        'existiert bereits.',
                                    confirm: 'OK',
                                  );
                                }
                                return;
                              }
                              renameQuery(doc, q.id, name);
                            },
                          ),
                          IconButton(
                            tooltip: 'Löschen',
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: p.warning,
                            ),
                            onPressed: () => deleteQuery(doc, q.id),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
