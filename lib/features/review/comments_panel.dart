// Seitenleisten-Register „Kommentare" (Referenz 17: Register „Überprüfen",
// Gruppe Kommentare): Kommentare des gewählten Zweigs lesen, schreiben,
// beantworten, ändern, löschen; zum vorigen/nächsten kommentierten Zweig.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../input/input_actions.dart' show DateTimeStyle, formatDateTime;
import '../inspector/inspector_kit.dart';
import '../markers/panel_kit.dart' show showTextPrompt;
import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import 'review_actions.dart';
import 'review_ids.dart';

SidebarPanel commentsPanel() => SidebarPanel(
  id: commentsPanelId,
  label: 'Kommentare',
  icon: Icons.mode_comment_outlined,
  order: 47,
  builder: (context, ctx) => CommentsPanel(ctx: ctx),
);

/// Zählt hoch, wenn „Neuer Kommentar" (Strg+F11) das Eingabefeld will.
final commentInputRequest = ValueNotifier<int>(0);

class CommentsPanel extends StatelessWidget {
  const CommentsPanel({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    return InspectorFrame(
      ctx: ctx,
      emptyIcon: Icons.mode_comment_outlined,
      builder: (context, topic) => _CommentsSection(
        key: ValueKey('comments-${topic.id}'),
        doc: ctx.doc!,
        topic: topic,
      ),
    );
  }
}

class _CommentsSection extends StatefulWidget {
  const _CommentsSection({super.key, required this.doc, required this.topic});
  final MapDocument doc;
  final Topic topic;

  @override
  State<_CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<_CommentsSection> {
  final _input = TextEditingController();
  final _focus = FocusNode(debugLabel: 'CommentInput');
  final _edit = TextEditingController();

  /// Kommentar, der gerade beantwortet bzw. geändert wird (Index), sonst null.
  int? _replyTo;
  int? _editing;

  @override
  void initState() {
    super.initState();
    commentInputRequest.addListener(_focusInput);
  }

  @override
  void dispose() {
    commentInputRequest.removeListener(_focusInput);
    _input.dispose();
    _edit.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _focusInput() {
    if (!mounted) return;
    setState(() => _replyTo = null);
    _focus.requestFocus();
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    final r = _replyTo;
    if (r != null) {
      CommentActions.reply(widget.doc, widget.topic.id, r, text);
    } else {
      CommentActions.add(widget.doc, widget.topic.id, text);
    }
    _input.clear();
    setState(() => _replyTo = null);
  }

  void _step(bool forward) {
    final t = CommentActions.step(widget.doc, forward: forward);
    if (t != null) widget.doc.select(t.id);
  }

  /// Hat ein Thema Kommentare? Gleiche Themen wie
  /// [CommentActions.commented], aber Abbruch beim ersten Treffer statt Liste.
  static bool _anyCommented(MindMap map) {
    bool has(Topic t) =>
        t.comments.isNotEmpty || t.children.any(has) || t.callouts.any(has);
    return has(map.root) ||
        map.floatingTopics.any(has) ||
        map.boundaries.any((b) => b.summary != null && has(b.summary!));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final comments = widget.topic.comments;
    final any = _anyCommented(widget.doc.map);
    return InspectorSection(
      title: 'Kommentare',
      icon: Icons.mode_comment_outlined,
      count: comments.length,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniIconButton(
            key: const Key('comment-prev'),
            icon: Icons.keyboard_arrow_up_rounded,
            tooltip: 'Vorheriger Kommentar',
            onPressed: any ? () => _step(false) : null,
          ),
          MiniIconButton(
            key: const Key('comment-next'),
            icon: Icons.keyboard_arrow_down_rounded,
            tooltip: 'Nächster Kommentar',
            onPressed: any ? () => _step(true) : null,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (comments.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Noch keine Kommentare an diesem Zweig.',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 12.5,
                  color: p.textMuted,
                ),
              ),
            ),
          for (var i = 0; i < comments.length; i++)
            _editing == i
                ? _editCard(p, i)
                : _CommentCard(
                    key: Key('comment-$i'),
                    comment: comments[i],
                    replying: _replyTo == i,
                    onReply: () {
                      setState(() => _replyTo = i);
                      _focus.requestFocus();
                    },
                    onEdit: () {
                      _edit.text = comments[i].text;
                      setState(() => _editing = i);
                    },
                    onDelete: () =>
                        CommentActions.delete(widget.doc, widget.topic.id, i),
                  ),
          const SizedBox(height: 6),
          if (_replyTo != null && _replyTo! < comments.length)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(Icons.reply_rounded, size: 14, color: p.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Antwort an ${comments[_replyTo!].author}',
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 12,
                        color: p.accent,
                      ),
                    ),
                  ),
                  MiniIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Antwort abbrechen',
                    onPressed: () => setState(() => _replyTo = null),
                  ),
                ],
              ),
            ),
          CallbackShortcuts(
            bindings: platformBindings({
              const SingleActivator(LogicalKeyboardKey.enter, control: true):
                  _send,
            }),
            child: TextField(
              key: const Key('comment-input'),
              controller: _input,
              focusNode: _focus,
              minLines: 2,
              maxLines: 6,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: _replyTo != null
                    ? 'Antwort schreiben …'
                    : 'Kommentar schreiben …',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _AuthorLine()),
              PanelButton(
                key: const Key('comment-send'),
                icon: _replyTo != null
                    ? Icons.reply_rounded
                    : Icons.add_comment_outlined,
                label: _replyTo != null ? 'Antworten' : 'Kommentieren',
                primary: true,
                onPressed: _input.text.trim().isEmpty ? null : _send,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _editCard(AreolePalette p, int i) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('comment-edit'),
          controller: _edit,
          autofocus: true,
          minLines: 2,
          maxLines: 6,
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            PanelButton(
              icon: Icons.close_rounded,
              label: 'Abbrechen',
              onPressed: () => setState(() => _editing = null),
            ),
            const SizedBox(width: 6),
            PanelButton(
              key: const Key('comment-edit-save'),
              icon: Icons.check_rounded,
              label: 'Übernehmen',
              primary: true,
              onPressed: () {
                CommentActions.edit(widget.doc, widget.topic.id, i, _edit.text);
                setState(() => _editing = null);
              },
            ),
          ],
        ),
      ],
    ),
  );
}

class _CommentCard extends StatelessWidget {
  const _CommentCard({
    super.key,
    required this.comment,
    required this.replying,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
  });

  final TopicComment comment;
  final bool replying;
  final VoidCallback onReply;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initials = comment.author.trim().isEmpty
        ? '?'
        : comment.author
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((w) => w.characters.first.toUpperCase())
              .join();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 4, 2, 6),
      decoration: BoxDecoration(
        color: replying ? p.accentSoft : p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(
          color: replying ? p.accent.withValues(alpha: 0.45) : p.chromeLine,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: CircleAvatar(
              radius: 12,
              backgroundColor: p.accentSoft,
              child: Text(
                initials,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: p.accent,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 28,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          comment.author.isEmpty ? 'Unbekannt' : comment.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                      ),
                      MiniIconButton(
                        icon: Icons.reply_rounded,
                        tooltip: 'Antworten',
                        onPressed: onReply,
                      ),
                      MiniIconButton(
                        icon: Icons.edit_outlined,
                        tooltip: 'Ändern',
                        onPressed: onEdit,
                      ),
                      MiniIconButton(
                        icon: Icons.delete_outline_rounded,
                        tooltip: 'Löschen',
                        danger: true,
                        onPressed: onDelete,
                      ),
                    ],
                  ),
                ),
                Text(
                  formatDateTime(comment.dateTime, DateTimeStyle.dateTime),
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 11,
                    color: p.textMuted,
                    fontFeatures: kTabularFigures,
                  ),
                ),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.only(right: 6, bottom: 2),
                  child: SelectableText(
                    comment.text,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13,
                      height: 1.35,
                      color: p.textBody,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// „als Name" mit Ändern-Knopf (Name für neue Kommentare).
class _AuthorLine extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ValueListenableBuilder<String>(
      valueListenable: CommentAuthor.name,
      builder: (context, name, _) => InkWell(
        key: const Key('comment-author'),
        borderRadius: BorderRadius.circular(AreoleRadius.s),
        onTap: () async {
          final v = await showTextPrompt(
            context,
            title: 'Name für Kommentare',
            initial: name,
          );
          if (v != null) await CommentAuthor.set(v);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Text(
            'als $name',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12,
              color: p.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
