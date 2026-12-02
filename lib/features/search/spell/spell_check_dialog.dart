// Rechtschreibprüfung der ganzen Map (F7, Referenz: „Überprüfen ›
// Rechtschreibung"): geht alle sichtbaren Zweigtexte durch und bietet je
// Fehler Vorschläge, Ändern / Alle ändern / Ignorieren / Alle ignorieren /
// Zum Wörterbuch hinzufügen. Änderungen sind normale Undo-Schritte.

import 'package:flutter/material.dart';

import '../../../design/areole_theme.dart';
import '../../../design/tokens.dart';
import '../../../document/map_document.dart';
import '../../../model/mind_map.dart';
import '../../shell/commands.dart';
import '../search_engine.dart';
import 'spell_backend.dart';
import 'spell_service.dart';

class SpellIssue {
  const SpellIssue(this.topicId, this.error, this.word);
  final String topicId;
  final SpellError error;
  final String word;
}

/// Fehler aller sichtbaren Zweige in Dokumentreihenfolge.
List<SpellIssue> collectSpellIssues(MindMap map) {
  final out = <SpellIssue>[];
  void walk(Topic t) {
    if (t.hidden && !identical(t, map.root)) return;
    for (final e in AreoleSpelling.misspelled(t.text)) {
      out.add(SpellIssue(t.id, e, t.text.substring(e.start, e.end)));
    }
    t.callouts.forEach(walk);
    t.children.forEach(walk);
  }

  walk(map.root);
  map.floatingTopics.forEach(walk);
  return out;
}

Future<void> runSpellCheck(CommandContext c) async {
  final doc = c.doc;
  if (doc == null) return;
  if (AreoleSpelling.backend == null) {
    c.toast(
      'Rechtschreibprüfung ist hier nicht verfügbar – unter Windows wird die '
      'System-Rechtschreibung genutzt (Sprachpaket Deutsch/Englisch).',
    );
    return;
  }
  if (collectSpellIssues(doc.map).isEmpty) {
    c.toast('Keine Rechtschreibfehler gefunden.');
    return;
  }
  await showDialog<void>(
    context: c.context,
    barrierColor: Colors.black.withValues(alpha: 0.18),
    builder: (_) => SpellCheckDialog(ctx: c, doc: doc),
  );
}

class SpellCheckDialog extends StatefulWidget {
  const SpellCheckDialog({super.key, required this.ctx, required this.doc});
  final CommandContext ctx;
  final MapDocument doc;

  @override
  State<SpellCheckDialog> createState() => _SpellCheckDialogState();
}

class _SpellCheckDialogState extends State<SpellCheckDialog> {
  List<SpellIssue> _issues = const [];
  int _i = 0;
  List<String> _suggestions = const [];
  int _choice = 0;
  int _fixed = 0;

  MapDocument get doc => widget.doc;
  SpellIssue? get _cur => _i < _issues.length ? _issues[_i] : null;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh({String? fromTopic}) {
    _issues = collectSpellIssues(doc.map);
    if (fromTopic != null) {
      final k = _issues.indexWhere((x) => x.topicId == fromTopic);
      _i = k < 0 ? _i.clamp(0, _issues.length) : k;
    }
    final cur = _cur;
    _suggestions = cur == null || cur.error.repeated
        ? const []
        : AreoleSpelling.suggestions(cur.word);
    _choice = 0;
    if (cur != null) {
      doc.select(cur.topicId);
      widget.ctx.canvas?.centerOnTopic(cur.topicId);
    }
  }

  void _skip() => setState(() {
    _i++;
    _refresh();
  });

  void _change({bool all = false}) {
    final cur = _cur;
    if (cur == null) return;
    final rep = cur.error.repeated
        ? ''
        : (_suggestions.isEmpty ? null : _suggestions[_choice]);
    if (rep == null) return;
    if (all) {
      final q = SearchQuery(
        cur.word,
        matchCase: true,
        wholeWord: true,
        fields: const {SearchField.text},
      );
      doc.mutate('Rechtschreibung: alle ändern', () {
        for (final t in doc.map.allTopics) {
          _fixed += replaceInTopic(t, q, rep);
        }
      });
    } else {
      final t = doc.findById(cur.topicId);
      if (t == null) return;
      var start = cur.error.start, end = cur.error.end;
      // Doppeltes Wort: samt Leerzeichen davor entfernen.
      if (cur.error.repeated && start > 0 && t.text[start - 1] == ' ') start--;
      end = end.clamp(0, t.text.length);
      doc.mutate('Rechtschreibung', () {
        t.text = t.text.replaceRange(start, end, rep);
      });
      _fixed++;
    }
    setState(() => _refresh(fromTopic: cur.topicId));
  }

  void _ignore({bool all = false, bool add = false}) {
    final cur = _cur;
    if (cur == null) return;
    if (add) {
      AreoleSpelling.addToDictionary(cur.word);
    } else if (all) {
      AreoleSpelling.ignore(cur.word);
    }
    setState(() {
      if (!all && !add) {
        _i++;
        _refresh();
      } else {
        _refresh(fromTopic: cur.topicId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cur = _cur;
    final t = cur == null ? null : doc.findById(cur.topicId);
    final body = TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 14,
      color: p.text,
    );
    return AlertDialog(
      key: const Key('spell-dialog'),
      title: Row(
        children: [
          Icon(Icons.spellcheck_rounded, color: p.accent),
          const SizedBox(width: 10),
          const Text('Rechtschreibung'),
          const Spacer(),
          if (cur != null)
            Text(
              '${_i + 1} von ${_issues.length}',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                color: p.textMuted,
                fontFeatures: kTabularFigures,
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: cur == null || t == null
            ? Text(
                _fixed == 0
                    ? 'Die Prüfung ist abgeschlossen.'
                    : 'Die Prüfung ist abgeschlossen – $_fixed '
                          '${_fixed == 1 ? 'Stelle' : 'Stellen'} korrigiert.',
                key: const Key('spell-done'),
                style: body,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cur.error.repeated
                        ? 'Doppeltes Wort'
                        : 'Nicht im Wörterbuch',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: p.textMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.chromeRaised,
                      borderRadius: BorderRadius.circular(AreoleRadius.m),
                      border: Border.all(color: p.chromeLine),
                    ),
                    child: Text.rich(
                      TextSpan(
                        style: body,
                        children: [
                          TextSpan(text: t.text.substring(0, cur.error.start)),
                          TextSpan(
                            text: cur.word,
                            style: AreoleSpelling.misspelledStyle.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(text: t.text.substring(cur.error.end)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Vorschläge',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: p.textMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (cur.error.repeated)
                    Text('Zweites „${cur.word}" löschen', style: body)
                  else if (_suggestions.isEmpty)
                    Text(
                      'Keine Vorschläge',
                      style: body.copyWith(color: p.textMuted),
                    )
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var k = 0; k < _suggestions.length; k++)
                          ChoiceChip(
                            key: Key('spell-suggestion-$k'),
                            label: Text(_suggestions[k]),
                            selected: k == _choice,
                            onSelected: (_) => setState(() => _choice = k),
                          ),
                      ],
                    ),
                ],
              ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: cur == null
          ? [
              FilledButton(
                key: const Key('spell-close'),
                onPressed: () => Navigator.pop(context),
                child: const Text('Schließen'),
              ),
            ]
          : [
              Wrap(
                spacing: 4,
                children: [
                  TextButton(
                    key: const Key('spell-ignore'),
                    onPressed: () => _ignore(),
                    child: const Text('Ignorieren'),
                  ),
                  TextButton(
                    key: const Key('spell-ignore-all'),
                    onPressed: () => _ignore(all: true),
                    child: const Text('Alle ignorieren'),
                  ),
                  TextButton(
                    key: const Key('spell-add'),
                    onPressed: () => _ignore(add: true),
                    child: const Text('Hinzufügen'),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                children: [
                  OutlinedButton(
                    key: const Key('spell-change-all'),
                    onPressed: cur.error.repeated || _suggestions.isEmpty
                        ? null
                        : () => _change(all: true),
                    child: const Text('Alle ändern'),
                  ),
                  FilledButton(
                    key: const Key('spell-change'),
                    onPressed: cur.error.repeated || _suggestions.isNotEmpty
                        ? _change
                        : _skip,
                    child: Text(
                      cur.error.repeated || _suggestions.isNotEmpty
                          ? 'Ändern'
                          : 'Weiter',
                    ),
                  ),
                ],
              ),
            ],
    );
  }
}
