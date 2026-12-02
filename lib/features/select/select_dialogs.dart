// Dialoge „Spezialauswahl" und „Power-Auswahl" (Referenz 17,
// Erweitert → Auswählen), Optik INTSODE. Die Power-Auswahl nutzt denselben
// Kriterien-Editor wie der Power-Filter und dieselben gespeicherten
// Abfragen.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../export/dialog_frame.dart';
import '../filter/criteria_editor.dart';
import '../filter/saved_queries.dart';
import '../filter/topic_filter.dart';
import 'select_actions.dart';

/// „Spezialauswahl …": Bereich (ganze Map / gewählter Zweig) und Arten.
Future<int?> showSpecialSelect(BuildContext context, MapDocument doc) =>
    showDialog<int>(
      context: context,
      builder: (_) => _SpecialSelectDialog(doc: doc),
    );

class _SpecialSelectDialog extends StatefulWidget {
  const _SpecialSelectDialog({required this.doc});
  final MapDocument doc;

  @override
  State<_SpecialSelectDialog> createState() => _SpecialSelectDialogState();
}

class _SpecialSelectDialogState extends State<_SpecialSelectDialog> {
  late bool _branch = widget.doc.selectedTopics.any(
    (t) => !widget.doc.isRoot(t),
  );
  bool _standard = true;
  bool _notes = true;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasBranch = widget.doc.selectedTopics.any(
      (t) => !widget.doc.isRoot(t),
    );
    return AlertDialog(
      title: const Text('Spezialauswahl'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Bereich auswählen', style: criteriaLabelStyle(p)),
            const SizedBox(height: 6),
            SegmentSwitch(
              labels: const ['Ganze Map', 'Ausgewählter Zweig'],
              index: _branch ? 1 : 0,
              expand: true,
              keyPrefix: 'special-scope',
              onTap: (i) => setState(() => _branch = i == 1 && hasBranch),
            ),
            const SizedBox(height: 12),
            CriteriaCheck(
              key: const Key('special-standard'),
              label: 'Standardzweige auswählen',
              on: _standard,
              onTap: () => setState(() => _standard = !_standard),
            ),
            CriteriaCheck(
              key: const Key('special-callouts'),
              label: 'Freie und normale Anmerkungen auswählen',
              on: _notes,
              onTap: () => setState(() => _notes = !_notes),
            ),
            const SizedBox(height: 8),
            Text(
              'Verbindungen und Umrandungen wählt Areole einzeln auf der Map '
              'aus.',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11.5,
                color: p.textMuted,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('special-ok'),
          onPressed: !_standard && !_notes
              ? null
              : () {
                  final n = specialSelect(
                    widget.doc,
                    kinds: {
                      if (_standard) TopicKindFilter.standard,
                      if (_notes) ...{
                        TopicKindFilter.callout,
                        TopicKindFilter.floating,
                      },
                    },
                    branchOnly: _branch,
                  );
                  Navigator.pop(context, n);
                },
          child: const Text('OK'),
        ),
      ],
    );
  }
}

/// „Power-Auswahl …": Kriterien wählen, dann übereinstimmende bzw. nicht
/// übereinstimmende Zweige auswählen. Liefert die Anzahl (null = Abbruch).
Future<int?> showPowerSelect(
  BuildContext context,
  MapDocument doc, {
  TopicFilter? initial,
  DateTime? now,
}) => showDialog<int>(
  context: context,
  builder: (_) => _PowerSelectDialog(doc: doc, initial: initial, now: now),
);

class _PowerSelectDialog extends StatefulWidget {
  const _PowerSelectDialog({required this.doc, this.initial, this.now});
  final MapDocument doc;
  final TopicFilter? initial;
  final DateTime? now;

  @override
  State<_PowerSelectDialog> createState() => _PowerSelectDialogState();
}

class _PowerSelectDialogState extends State<_PowerSelectDialog> {
  late final TopicFilter _f = widget.initial?.copy() ?? TopicFilter();

  void _select(bool matching) {
    final n = powerSelect(widget.doc, _f, matching: matching, now: widget.now);
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final count = _f.isEmpty
        ? null
        : visibleTopics(
            widget.doc,
          ).where((t) => _f.matches(t, now: widget.now)).length;
    return AreoleDialogFrame(
      title: 'Power-Auswahl',
      subtitle: 'Zweige anhand ihrer Eigenschaften auswählen',
      icon: Icons.checklist_rounded,
      maxWidth: 600,
      maxHeight: 760,
      body: ListView(
        key: const Key('power-select'),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        children: [
          Row(
            children: [
              SavedQueriesButton(
                doc: widget.doc,
                current: _f.toQuery,
                canSave: !_f.isEmpty,
                onApply: (q) => setState(() => _f.loadQuery(q.query)),
              ),
              const Spacer(),
              if (count != null)
                Text(
                  count == 1 ? '1 Treffer' : '$count Treffer',
                  key: const Key('power-count'),
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 12.5,
                    color: p.textMuted,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              TextButton(
                onPressed: _f.isEmpty ? null : () => setState(_f.clear),
                child: const Text('Löschen'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          CriteriaEditor(
            criteria: _f,
            map: widget.doc.map,
            now: widget.now,
            keyPrefix: 'power',
            onChange: (change, {debounce = false}) => setState(() => change(_f)),
          ),
        ],
      ),
      // Schließen über das × oben (wie die übrigen Areole-Dialoge).
      actions: [
        OutlinedButton(
          key: const Key('power-select-nonmatching'),
          onPressed: _f.isEmpty ? null : () => _select(false),
          child: const Text('Nicht übereinstimmende'),
        ),
        FilledButton(
          key: const Key('power-select-matching'),
          onPressed: _f.isEmpty ? null : () => _select(true),
          child: const Text('Übereinstimmende'),
        ),
      ],
    );
  }
}
