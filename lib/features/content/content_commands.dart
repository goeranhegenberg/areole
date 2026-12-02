// Inhalte am Zweig in der Shell: Befehle (Menü „Einfügen" → Zweigelemente,
// Kontextmenü, Tastenkürzel der Referenz), Seitenleisten-Register und die
// Anschlüsse der Map-Fläche (Bilder, Klick/Hover auf Notiz-/Link-/Anhang-
// Symbole).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_menu.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/task_markers.dart';
import '../../model/mind_map.dart';
import '../files/bin_images.dart';
import '../input/input_indicators.dart';
import '../inspector/link_panel.dart';
import '../inspector/notes_panel.dart';
import '../inspector/tags_panel.dart';
import '../review/review_ids.dart';
import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import '../shell/workspace.dart';
import 'content_actions.dart';
import 'link_dialog.dart';
import 'link_target.dart';
import 'notes/note_codec.dart';
import 'notes/notes_window.dart';

abstract final class ContentCommandIds {
  static const notes = 'content.notes';
  static const notesRemove = 'content.notes.remove';
  static const link = 'content.link';
  static const linkOpen = 'content.link.open';
  static const linkRemove = 'content.link.remove';
  static const attach = 'content.attach';
  static const attachments = 'content.attachments';
  static const imageFile = 'content.image.file';
  static const imagePaste = 'content.image.paste';
  static const imageRemove = 'content.image.remove';
  static const tags = 'content.tags';
  static const properties = 'content.properties';
}

/// Führt einen Inhalts-Befehl aus der Registry aus (z. B. aus den Registern).
Future<void> runContentCommand(CommandContext ctx, String id) async =>
    ctx.workspace.commands[id]?.run(ctx);

SingleActivator _key(
  LogicalKeyboardKey k, {
  bool ctrl = false,
  bool shift = false,
}) => SingleActivator(k, control: ctrl, shift: shift);

bool _primaryHas(CommandContext c, bool Function(Topic t) f) {
  if (!c.hasSelection) return false;
  final t = c.doc!.primary;
  return t != null && f(t);
}

/// Registriert Befehle, Register und Flächen-Anschlüsse (in `createWorkspace`).
void registerContentFeature(Workspace ws) {
  ws.panels
    ..register(notesPanel())
    ..register(linkPanel())
    ..register(tagsPanel());

  void showPanel(CommandContext c, String id) => c.workspace.sidebarPanel = id;

  ws.commands.registerAll([
    AreoleCommand(
      id: ContentCommandIds.notes,
      label: 'Notizen',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.sticky_note_2_outlined,
      order: 200,
      inContextMenu: true,
      keywords: 'notiz notes anmerkung text',
      description: 'Notizenfenster des Zweigs öffnen (Strg+T)',
      shortcuts: [_key(LogicalKeyboardKey.keyT, ctrl: true)],
      isEnabled: (c) => c.hasSelection,
      run: NotesWindow.open,
    ),
    AreoleCommand(
      id: ContentCommandIds.notesRemove,
      label: 'Notizen entfernen',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      order: 205,
      isEnabled: (c) =>
          c.hasSelection && c.doc!.selectedTopics.any((t) => t.notesXhtml != null),
      run: (c) => ContentActions.removeNotes(c.doc!),
    ),
    AreoleCommand(
      id: ContentCommandIds.link,
      label: 'Link …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.link_rounded,
      order: 210,
      inContextMenu: true,
      keywords: 'hyperlink url webseite datei ordner verknüpfung',
      description: 'Link hinzufügen oder bearbeiten',
      shortcuts: [_key(LogicalKeyboardKey.keyK, ctrl: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) async {
        final doc = c.doc!;
        final r = await showLinkDialog(
          c.context,
          doc: doc,
          topicId: doc.primaryId,
        );
        if (r == null) return;
        ContentActions.setLink(doc, r.remove ? null : r.link);
      },
    ),
    AreoleCommand(
      id: ContentCommandIds.linkOpen,
      label: 'Link öffnen',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.open_in_new_rounded,
      order: 212,
      shortcuts: [_key(LogicalKeyboardKey.keyJ, ctrl: true)],
      isEnabled: (c) => _primaryHas(c, (t) => t.hyperlink != null),
      run: (c) => ContentActions.openLink(c, c.doc!.primary!),
    ),
    AreoleCommand(
      id: ContentCommandIds.linkRemove,
      label: 'Link entfernen',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      order: 214,
      isEnabled: (c) =>
          c.hasSelection && c.doc!.selectedTopics.any((t) => t.hyperlink != null),
      run: (c) => ContentActions.setLink(c.doc!, null),
    ),
    AreoleCommand(
      id: ContentCommandIds.attach,
      label: 'Dateien anhängen …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.attach_file_rounded,
      order: 220,
      inContextMenu: true,
      keywords: 'anhang datei einbetten attachment',
      shortcuts: [_key(LogicalKeyboardKey.keyH, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: ContentActions.pickAttachments,
    ),
    AreoleCommand(
      id: ContentCommandIds.attachments,
      label: 'Anhänge verwalten',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      order: 222,
      shortcuts: [_key(LogicalKeyboardKey.keyT, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => showPanel(c, SidebarPanels.link),
    ),
    AreoleCommand(
      id: ContentCommandIds.imageFile,
      label: 'Bild aus Datei …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.add_photo_alternate_outlined,
      order: 230,
      inContextMenu: true,
      keywords: 'bild foto grafik image',
      isEnabled: (c) => c.hasSelection,
      run: ContentActions.pickImage,
    ),
    AreoleCommand(
      id: ContentCommandIds.imagePaste,
      label: 'Bild aus Zwischenablage',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.content_paste_rounded,
      order: 232,
      keywords: 'bild einfügen screenshot',
      isEnabled: (c) => c.hasSelection,
      run: ContentActions.pasteImage,
    ),
    AreoleCommand(
      id: ContentCommandIds.imageRemove,
      label: 'Bild entfernen',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      order: 234,
      isEnabled: (c) =>
          c.hasSelection && c.doc!.selectedTopics.any((t) => t.image != null),
      run: (c) => ContentActions.removeImage(c.doc!),
    ),
    AreoleCommand(
      id: ContentCommandIds.tags,
      label: 'Tags …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.sell_outlined,
      order: 240,
      inContextMenu: true,
      keywords: 'tag textmarker label markierung',
      isEnabled: (c) => c.hasSelection,
      run: (c) => showPanel(c, kTagsPanelId),
    ),
    AreoleCommand(
      id: ContentCommandIds.properties,
      label: 'Zweigeigenschaften …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.tune_rounded,
      order: 245,
      keywords: 'eigenschaft property feld zahl datum währung',
      isEnabled: (c) => c.hasSelection,
      run: (c) => showPanel(c, kTagsPanelId),
    ),
  ]);

  final attached = Expando<bool>('contentAttached');
  void attach() {
    for (final tab in ws.tabs) {
      if (attached[tab] == true) continue;
      attached[tab] = true;
      tab.canvas
        // Ersatz, falls die Shell keinen Resolver übergibt (gleicher Cache
        // je Paket wie die Datei-Schicht, also kein doppeltes Dekodieren).
        ..imageResolver = binImageResolver(
          () => tab.document.map,
          tab.canvas.repaint,
        )
        ..onIndicatorTap = (context, id, kind, global) {
          _onIndicatorTap(CommandContext(ws, context), id, kind, global);
        }
        ..indicatorPreview = (t, kind) => _preview(tab.document.map, t, kind);
    }
  }

  ws.addListener(attach);
  attach();
}

Future<void> _onIndicatorTap(
  CommandContext ctx,
  String topicId,
  TopicIndicator kind,
  Offset global,
) async {
  final t = ctx.doc?.findById(topicId);
  if (t == null) return;
  switch (kind) {
    case TopicIndicator.links ||
        TopicIndicator.reminder ||
        TopicIndicator.label:
      await InputIndicators.onTap(ctx, t, kind, global);
    case TopicIndicator.note:
      NotesWindow.open(ctx);
    case TopicIndicator.link:
      await ContentActions.openLink(ctx, t);
    case TopicIndicator.attachment:
      if (t.attachments.length == 1) {
        await ContentActions.openAttachment(ctx, t.attachments.single);
        return;
      }
      final chosen = await showAreoleMenu<Attachment>(
        ctx.context,
        at: global,
        items: [
          for (final a in t.attachments)
            AreoleMenuItem(
              value: a,
              label: a.name,
              icon: Icons.attach_file_rounded,
              iconColor: ctx.context.palette.accent,
            ),
        ],
      );
      if (chosen != null) await ContentActions.openAttachment(ctx, chosen);
    case TopicIndicator.comment:
      // Register „Kommentare" (Feature `review`).
      ctx.workspace.sidebarPanel = commentsPanelId;
  }
}

({String title, String body})? _preview(
  MindMap map,
  Topic t,
  TopicIndicator kind,
) {
  switch (kind) {
    case TopicIndicator.links ||
        TopicIndicator.reminder ||
        TopicIndicator.label:
      return InputIndicators.preview(map, t, kind);
    case TopicIndicator.note:
      final text = notePreviewText(t.notesXhtml);
      return text.isEmpty ? null : (title: 'Notiz', body: text);
    case TopicIndicator.link:
      final link = t.hyperlink;
      if (link == null) return null;
      final k = LinkTarget.kindOf(link.url);
      return (
        title: 'Link · ${LinkTarget.kindLabel(k)}',
        body: '${LinkTarget.describe(link, map)}\nKlicken zum Öffnen',
      );
    case TopicIndicator.attachment:
      if (t.attachments.isEmpty) return null;
      return (
        title: t.attachments.length == 1
            ? 'Anhang'
            : '${t.attachments.length} Anhänge',
        body: t.attachments.map((a) => a.name).join('\n'),
      );
    case TopicIndicator.comment:
      if (t.comments.isEmpty) return null;
      return (
        title: t.comments.length == 1
            ? 'Kommentar'
            : '${t.comments.length} Kommentare',
        body: [
          for (final c in t.comments.take(4)) '${c.author}: ${c.text}',
          if (t.comments.length > 4) '…',
        ].join('\n'),
      );
  }
}
