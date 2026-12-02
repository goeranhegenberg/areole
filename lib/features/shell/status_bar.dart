// Statusleiste: Datei · Themen · Auswahl · Layout · gespeichert · Zoom.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/mac_chrome.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import 'commands.dart';
import 'core_commands.dart';

class StatusBar extends StatelessWidget {
  const StatusBar({super.key, required this.ctx});
  final CommandContext ctx;

  /// Anzeige des Dateipfads (Web: „Im Browser · Name" statt `browser://…`);
  /// null = Pfad wie er ist.
  static String? Function(String path)? describePath;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tab = ctx.tab;
    final style = TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 11.5,
      color: p.textMuted,
      fontFeatures: kTabularFigures,
    );
    Widget sep() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Container(
        width: 3,
        height: 3,
        decoration: BoxDecoration(color: p.chromeLine, shape: BoxShape.circle),
      ),
    );
    if (tab == null || ctx.workspace.showingStart) {
      return Container(
        height: 28,
        decoration: BoxDecoration(
          color: chromeFill(p),
          border: Border(top: BorderSide(color: p.chromeLine)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.centerLeft,
        child: Text('Bereit', style: style),
      );
    }
    final doc = tab.document;
    final root = doc.map.root;
    final layout = root.layout == TopicLayout.inherit
        ? TopicLayout.map
        : root.layout;
    return Container(
      key: const Key('status-bar'),
      height: 28,
      decoration: BoxDecoration(
        color: chromeFill(p),
        border: Border(top: BorderSide(color: p.chromeLine)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Icon(Icons.description_outlined, size: 14, color: p.textMuted),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              doc.path == null
                  ? 'Noch nicht gespeichert'
                  : describePath?.call(doc.path!) ?? doc.path!,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          sep(),
          Text(
            '${doc.topicCount} Zweige',
            key: const Key('status-count'),
            style: style,
          ),
          if (doc.selection.length > 1) ...[
            sep(),
            Text('${doc.selection.length} ausgewählt', style: style),
          ],
          sep(),
          Text('Layout: ${layoutLabels[layout]}', style: style),
          const Spacer(),
          // Ansichts-Umschalter, Filteranzeige … (Registry).
          for (final w in ctx.workspace.views.buildStatusItems(
            context,
            ctx,
            tab,
          )) ...[w, sep()],
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: doc.dirty ? p.accent : p.done,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            doc.dirty
                ? 'Ungespeichert'
                : (doc.path == null ? 'Unverändert' : 'Gespeichert'),
            key: const Key('status-dirty'),
            style: style,
          ),
          sep(),
          ListenableBuilder(
            listenable: tab.canvas.viewport,
            builder: (context, _) => Text(
              '${(tab.canvas.viewport.scale * 100).round()} %',
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}
