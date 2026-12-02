// Platzhalter-Register der Seitenleiste (Notiz, Marker, Aufgabe, Link, Format).
//
// Sie zeigen bereits die Werte des ausgewählten Themas (nur lesend) und
// werden in Welle 1 durch echte Editoren ersetzt – per
// `workspace.panels.register(SidebarPanel(id: SidebarPanels.notes, …))`.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import 'commands.dart';
import 'core_commands.dart';
import 'sidebar_panels.dart';

void registerPlaceholderPanels(SidebarRegistry r) {
  r.register(
    SidebarPanel(
      id: SidebarPanels.notes,
      label: 'Notiz',
      icon: Icons.sticky_note_2_outlined,
      order: 10,
      builder: (context, ctx) => _Panel(
        ctx: ctx,
        coming: 'Notizen mit Formatierung bearbeiten.',
        body: (t) {
          final plain = (t.notesXhtml ?? '')
              .replaceAll(RegExp(r'<[^>]*>'), ' ')
              .trim();
          return [
            _value(
              context,
              plain.isEmpty ? 'Keine Notiz' : plain,
              muted: plain.isEmpty,
            ),
          ];
        },
      ),
    ),
  );
  r.register(
    SidebarPanel(
      id: SidebarPanels.markers,
      label: 'Markierungen',
      icon: Icons.flag_outlined,
      order: 20,
      builder: (context, ctx) => _Panel(
        ctx: ctx,
        coming: 'Icon-Palette, Textmarker/Tags, eigene Marker-Gruppen.',
        body: (t) => [
          if (t.icons.isEmpty)
            _value(context, 'Keine Symbole', muted: true)
          else
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final u in t.icons)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StockIconView(u, size: 18),
                      const SizedBox(width: 6),
                      Text(
                        StockIcons.info(u)?.label ?? u.split(':').last,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
              ],
            ),
          if (t.tags.isNotEmpty) ...[
            const SizedBox(height: 10),
            _value(context, t.tags.join(' · ')),
          ],
        ],
      ),
    ),
  );
  r.register(
    SidebarPanel(
      id: SidebarPanels.task,
      label: 'Aufgabe',
      icon: Icons.task_alt_rounded,
      order: 30,
      builder: (context, ctx) => _Panel(
        ctx: ctx,
        coming: 'Start/Fällig, Dauer, Aufwand, Ressourcen, Meilenstein.',
        body: (t) => [
          Row(
            children: [
              if (t.task.percentage != null) ...[
                ProgressMarkerView(t.task.percentage!, size: 20),
                const SizedBox(width: 8),
                Text(
                  '${t.task.percentage} % erledigt',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(width: 18),
              ],
              if (t.task.priority != null) ...[
                PriorityMarkerView(t.task.priority!, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Priorität ${t.task.priority}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              if (t.task.percentage == null && t.task.priority == null)
                _value(context, 'Keine Aufgabendaten', muted: true),
            ],
          ),
        ],
      ),
    ),
  );
  r.register(
    SidebarPanel(
      id: SidebarPanels.link,
      label: 'Link',
      icon: Icons.link_rounded,
      order: 40,
      builder: (context, ctx) => _Panel(
        ctx: ctx,
        coming: 'Hyperlinks, Anhänge und Querverweise auf Themen.',
        body: (t) => [
          _value(
            context,
            t.hyperlink?.url ?? 'Kein Link',
            muted: t.hyperlink == null,
          ),
          if (t.attachments.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final a in t.attachments) _value(context, '📎 ${a.name}'),
          ],
        ],
      ),
    ),
  );
  r.register(
    SidebarPanel(
      id: SidebarPanels.format,
      label: 'Format',
      icon: Icons.format_paint_outlined,
      order: 50,
      builder: (context, ctx) => _Panel(
        ctx: ctx,
        coming: 'Form, Füll-/Linienfarbe, Schrift, Layout pro Zweig.',
        body: (t) => [
          _kv(
            context,
            'Layout',
            t.layout == TopicLayout.inherit
                ? 'geerbt'
                : layoutLabels[t.layout]!,
          ),
          _kv(
            context,
            'Form',
            t.shape == TopicShape.inherit ? 'geerbt' : t.shape.name,
          ),
          _kv(
            context,
            'Füllung',
            t.fillColor == null
                ? 'Map-Design'
                : '#${t.fillColor!.toRadixString(16)}',
          ),
        ],
      ),
    ),
  );
}

Widget _value(BuildContext context, String text, {bool muted = false}) {
  final p = context.palette;
  return Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: muted ? p.textMuted : p.textBody),
  );
}

Widget _kv(BuildContext context, String k, String v) {
  final t = Theme.of(context).textTheme;
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        SizedBox(width: 84, child: Text(k, style: t.bodySmall)),
        Expanded(child: Text(v, style: t.bodyMedium)),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.ctx, required this.coming, required this.body});
  final CommandContext ctx;
  final String coming;
  final List<Widget> Function(Topic t) body;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final doc = ctx.doc;
    return ListenableBuilder(
      listenable: doc ?? ctx.workspace,
      builder: (context, _) {
        final topic = ctx.workspace.showingStart ? null : doc?.primary;
        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          children: [
            if (topic == null)
              Text(
                'Kein Zweig ausgewählt',
                style: t.bodyMedium?.copyWith(color: p.textMuted),
              )
            else ...[
              Text(
                'AUSGEWÄHLT',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 10.5,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                  color: p.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                topic.text.isEmpty ? '(ohne Text)' : topic.text,
                style: t.titleLarge,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),
              ...body(topic),
            ],
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.chromeRaised,
                borderRadius: BorderRadius.circular(AreoleRadius.l),
                border: Border.all(color: p.chromeLine),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.spa_outlined, size: 16, color: p.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bearbeitung folgt: $coming',
                      style: t.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
