// Seitenleisten-Register „Notiz": Rich-Text-Editor für die Notiz des
// ausgewählten Zweigs (gleicher Editor wie das Notizenfenster, Strg+T).

import 'package:flutter/material.dart';

import '../content/content_actions.dart';
import '../content/notes/note_editor.dart';
import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import 'inspector_kit.dart';

SidebarPanel notesPanel() => SidebarPanel(
  id: SidebarPanels.notes,
  label: 'Notiz',
  icon: Icons.sticky_note_2_outlined,
  order: 10,
  builder: (context, ctx) => NotesPanel(ctx: ctx),
);

class NotesPanel extends StatelessWidget {
  const NotesPanel({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    return InspectorFrame(
      ctx: ctx,
      scroll: false,
      emptyIcon: Icons.sticky_note_2_outlined,
      builder: (context, topic) => NoteEditor(
        key: ValueKey(ctx.doc),
        doc: ctx.doc!,
        topicId: topic.id,
        onOpenLink: (url) => ContentActions.openUrl(ctx, url),
      ),
    );
  }
}
