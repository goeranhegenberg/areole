// Klick und Hover auf die Symbole der Eingabe-Elemente am Zweig: mehrere
// Links (Auswahlliste wie die Referenz), Erinnerung, Beschriftung.
// Aufgerufen aus den Flächen-Anschlüssen der Inhalte (content_commands.dart).

import 'package:flutter/material.dart';

import '../../design/areole_menu.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/task_markers.dart';
import '../../model/mind_map.dart';
import '../content/content_actions.dart';
import '../content/link_target.dart';
import '../shell/commands.dart';
import 'input_actions.dart';
import 'input_ids.dart';

abstract final class InputIndicators {
  /// Klick auf das Symbol [kind] am Zweig [t].
  static Future<void> onTap(
    CommandContext ctx,
    Topic t,
    TopicIndicator kind,
    Offset global,
  ) async {
    final doc = ctx.doc;
    if (doc == null) return;
    switch (kind) {
      case TopicIndicator.links:
        await _linkMenu(ctx, t, global);
      case TopicIndicator.reminder:
        doc.select(t.id);
        await ctx.workspace.commands[InputIds.reminder]?.run(ctx);
      case TopicIndicator.label:
        doc.select(t.id);
        await ctx.workspace.commands[InputIds.label]?.run(ctx);
      case TopicIndicator.note:
      case TopicIndicator.link:
      case TopicIndicator.attachment:
      case TopicIndicator.comment:
        break;
    }
  }

  /// Hover-Karte für [kind].
  static ({String title, String body})? preview(
    MindMap map,
    Topic t,
    TopicIndicator kind,
  ) {
    switch (kind) {
      case TopicIndicator.links:
        return (
          title: '${t.allLinks.length} Links',
          body: [for (final l in t.allLinks) LinkTarget.describe(l, map)]
              .join('\n'),
        );
      case TopicIndicator.reminder:
        final r = t.reminder;
        if (r == null) return null;
        return (
          title: 'Erinnerung',
          body:
              '${r.subject.isEmpty ? t.text : r.subject}\n'
              '${formatDateTime(r.due, DateTimeStyle.dateTime)}',
        );
      case TopicIndicator.label:
        return t.label == null ? null : (title: 'Beschriftung', body: t.label!);
      case TopicIndicator.note:
      case TopicIndicator.link:
      case TopicIndicator.attachment:
      case TopicIndicator.comment:
        return null;
    }
  }

  /// Auswahlliste der Links (Referenz: Link-Symbol mit Pfeil).
  static Future<void> _linkMenu(
    CommandContext ctx,
    Topic t,
    Offset global,
  ) async {
    final p = ctx.context.palette;
    final doc = ctx.doc!;
    final links = t.allLinks;
    // Knopf rechts in der Zeile: wählt (Aktion, Link-Nummer).
    Widget action(String a, int i, IconData icon, String tip) => IconButton(
      key: Key('link-menu-$a-$i'),
      tooltip: tip,
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      padding: EdgeInsets.zero,
      iconSize: 16,
      color: p.textMuted,
      icon: Icon(icon),
      onPressed: () => Navigator.of(ctx.context).pop((a, i)),
    );
    final chosen = await showAreoleMenu<(String, int)>(
      ctx.context,
      at: global,
      items: [
        for (var i = 0; i < links.length; i++)
          AreoleMenuItem(
            key: Key('link-menu-$i'),
            value: ('open', i),
            label: LinkTarget.describe(links[i], doc.map),
            icon: _icon(LinkTarget.kindOf(links[i].url)),
            iconColor: p.accent,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (i > 0)
                  action('up', i, Icons.arrow_upward_rounded, 'Nach oben'),
                action('remove', i, Icons.close_rounded, 'Link entfernen'),
              ],
            ),
          ),
      ],
    );
    if (chosen == null) return;
    final (what, index) = chosen;
    if (what == 'up') return InputActions.moveLinkUp(doc, t.id, index);
    if (what == 'remove') return InputActions.removeLink(doc, t.id, index);
    final url = links[index].url;
    final opener = ContentActions.mapLinkOpener;
    if (opener != null && await opener(ctx, url, t.id)) return;
    await ContentActions.openUrl(ctx, url);
  }

  static IconData _icon(LinkKind k) => switch (k) {
    LinkKind.web => Icons.public_rounded,
    LinkKind.file => Icons.description_outlined,
    LinkKind.folder => Icons.folder_outlined,
    LinkKind.topic => Icons.call_made_rounded,
    LinkKind.email => Icons.mail_outline_rounded,
  };
}
