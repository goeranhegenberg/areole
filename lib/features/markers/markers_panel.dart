// Seitenleisten-Register „Markierungen" – Map-Index/Markierungen der Referenz
// in Areole-Optik.
//
// Aufbau wie die Markierungsliste der Referenz: Priorität · Status ·
// Ressourcen · Symbolgruppen (Flaggen, Pfeile, Smileys, eigene) · Einzelne
// Symbole · Füllfarben · Schriftfarben, darunter die Symbol-Bibliothek mit
// allen 71 Stock-Icons. Klick wendet die Markierung auf die Auswahl an bzw.
// entfernt sie; ⋯ ändert die Bedeutung (Markierungsliste der Datei).

import 'package:flutter/material.dart';

import '../../design/areole_sheet.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import 'custom_icon_actions.dart';
import '../planning/resource_actions.dart';
import 'marker_actions.dart';
import 'panel_kit.dart';

class MarkersPanel extends StatelessWidget {
  const MarkersPanel({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final ws = ctx.workspace;
    final doc = ctx.doc;
    return ListenableBuilder(
      listenable: doc ?? ws,
      builder: (context, _) {
        if (doc == null || ws.showingStart) {
          return const _Empty();
        }
        return _MarkersBody(doc: doc);
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(18),
    child: Text(
      'Keine Map geöffnet',
      style: TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 13,
        color: context.palette.textMuted,
      ),
    ),
  );
}

class _MarkersBody extends StatelessWidget {
  const _MarkersBody({required this.doc});
  final MapDocument doc;

  @override
  Widget build(BuildContext context) {
    final list = markerListOf(doc);
    final hasSel = doc.selectedTopics.isNotEmpty;
    final p = context.palette;
    return ListView(
      key: const Key('markers-panel'),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        SelectionHeader(
          doc: doc,
          emptyHint:
              'Zweig wählen, um Markierungen zu setzen. '
              'Bedeutungen lassen sich jederzeit ändern.',
        ),
        _PrioritySection(doc: doc, list: list, enabled: hasSel),
        _ProgressSection(doc: doc, list: list, enabled: hasSel),
        _ResourceSection(doc: doc, enabled: hasSel),
        for (var i = 0; i < list.groups.length; i++)
          _IconGroupSection(doc: doc, list: list, group: i, enabled: hasSel),
        _IconGroupSection(doc: doc, list: list, group: -1, enabled: hasSel),
        _ColorSection(doc: doc, list: list, fill: true, enabled: hasSel),
        _ColorSection(doc: doc, list: list, fill: false, enabled: hasSel),
        _LibrarySection(doc: doc, enabled: hasSel),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('markers-new-group'),
                onPressed: () async {
                  final name = await showTextPrompt(
                    context,
                    title: 'Neue Symbolgruppe',
                    hint: 'z. B. Ampel, Wer packt?',
                    confirm: 'Anlegen',
                  );
                  if (name != null) addGroup(doc, name);
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Neue Gruppe'),
              ),
              OutlinedButton.icon(
                key: const Key('markers-custom-icon'),
                onPressed: () => pickCustomIcon(doc, (m) {
                  ScaffoldMessenger.maybeOf(context)
                      ?.showSnackBar(SnackBar(content: Text(m)));
                }),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: const Text('Eigenes Symbol …'),
              ),
              if (hasSel)
                TextButton.icon(
                  onPressed: doc.clearIcons,
                  icon: Icon(
                    Icons.layers_clear_outlined,
                    size: 18,
                    color: p.textMuted,
                  ),
                  label: Text(
                    'Alle Symbole entfernen',
                    style: TextStyle(color: p.textBody),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Priorität

class _PrioritySection extends StatelessWidget {
  const _PrioritySection({
    required this.doc,
    required this.list,
    required this.enabled,
  });
  final MapDocument doc;
  final MarkerList list;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final sel = doc.selectedTopics;
    final p = context.palette;
    final used = [for (var v = 1; v <= 9; v++) countPriority(doc, v)];
    final title = markerDisplayName(list.priorityName ?? 'Priorität');
    return PanelSection(
      id: 'markers.priority',
      title: title,
      count: used.fold<int>(0, (a, b) => a + b),
      onTitleTap: () => _renameHeading(context, MarkerHeading.priority, title),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var v = 1; v <= 9; v++)
              _Tile(
                key: Key('prio-$v'),
                tooltip: _priorityTooltip(list, v),
                active:
                    sel.isNotEmpty && sel.every((t) => t.task.priority == v),
                partly: sel.any((t) => t.task.priority == v),
                enabled: enabled,
                badge: used[v - 1],
                onTap: () {
                  final all = sel.every((t) => t.task.priority == v);
                  doc.setPriority(all ? null : v);
                },
                onLongPress: () async {
                  final name = await showTextPrompt(
                    context,
                    title: 'Bedeutung von Priorität $v',
                    initial: markerDisplayName(
                      list.priorityLabel(v) ?? 'Priorität $v',
                    ),
                  );
                  if (name != null) renamePriorityMarker(doc, v, name);
                },
                child: PriorityMarkerView(v, size: 20),
              ),
            _Tile(
              tooltip: keysText('Priorität entfernen (Strg+Umschalt+0)'),
              enabled: enabled && sel.any((t) => t.task.priority != null),
              onTap: () => doc.setPriority(null),
              child: Icon(Icons.block_rounded, size: 17, color: p.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  static String _priorityTooltip(MarkerList l, int v) {
    final name = l.priorityLabel(v);
    final base = keysText('Priorität $v  (Strg+Umschalt+$v)');
    if (name == null || name == 'Priorität $v') return base;
    return '${markerDisplayName(name)} · $base';
  }

  void _renameHeading(BuildContext context, MarkerHeading h, String cur) async {
    final name = await showTextPrompt(
      context,
      title: 'Gruppe umbenennen',
      initial: cur,
    );
    if (name != null) renameHeading(doc, h, name);
  }
}

/// Quadratische Kachel (Priorität, Bibliothek).
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.child,
    required this.tooltip,
    this.active = false,
    this.partly = false,
    this.enabled = true,
    this.badge = 0,
    this.onTap,
    this.onLongPress,
    this.size = 38,
  });

  final Widget child;
  final String tooltip;
  final bool active;
  final bool partly;
  final bool enabled;
  final int badge;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: Material(
        color: active ? p.accentSoft : p.chromeRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          side: BorderSide(
            color: active
                ? p.accent
                : partly
                ? p.accent.withValues(alpha: 0.45)
                : Colors.transparent,
            width: active ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          onTap: enabled ? onTap : null,
          onLongPress: onLongPress,
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              children: [
                Center(
                  child: Opacity(opacity: enabled ? 1 : 0.55, child: child),
                ),
                if (badge > 0)
                  Positioned(
                    right: 2,
                    bottom: 1,
                    child: Text(
                      '$badge',
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: kTabularFigures,
                        color: p.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Status

class _ProgressSection extends StatelessWidget {
  const _ProgressSection({
    required this.doc,
    required this.list,
    required this.enabled,
  });
  final MapDocument doc;
  final MarkerList list;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final sel = doc.selectedTopics;
    final title = markerDisplayName(list.progressName ?? 'Status');
    final values = const [0, 25, 50, 75, 100];
    final counts = [for (final v in values) countProgress(doc, v)];
    return PanelSection(
      id: 'markers.progress',
      title: title,
      count: counts.fold<int>(0, (a, b) => a + b),
      onTitleTap: () async {
        final name = await showTextPrompt(
          context,
          title: 'Gruppe umbenennen',
          initial: title,
        );
        if (name != null) renameHeading(doc, MarkerHeading.progress, name);
      },
      child: Column(
        children: [
          for (var i = 0; i < values.length; i++)
            MarkerRow(
              key: Key('progress-${values[i]}'),
              leading: ProgressMarkerView(values[i], size: 18),
              label: markerDisplayName(
                list.progressLabel(values[i]) ?? '${values[i]} %',
              ),
              count: counts[i],
              enabled: enabled,
              active:
                  sel.isNotEmpty &&
                  sel.every((t) => t.task.percentage == values[i]),
              partly: sel.any((t) => t.task.percentage == values[i]),
              onTap: () {
                final all = sel.every((t) => t.task.percentage == values[i]);
                doc.setProgress(all ? null : values[i]);
              },
              menu: [
                menuItem(context, Icons.edit_outlined, 'Bedeutung ändern…', () {
                  _rename(context, values[i]);
                }),
                menuItem(
                  context,
                  Icons.remove_circle_outline_rounded,
                  'Status am Zweig entfernen',
                  () => doc.setProgress(null),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context, int v) async {
    final name = await showTextPrompt(
      context,
      title: 'Bedeutung von $v %',
      initial: markerDisplayName(list.progressLabel(v) ?? ''),
    );
    if (name != null) renameProgressMarker(doc, v, name);
  }
}

// ---------------------------------------------------------------- Ressourcen

class _ResourceSection extends StatelessWidget {
  const _ResourceSection({required this.doc, required this.enabled});
  final MapDocument doc;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final sel = doc.selectedTopics;
    final names = knownResources(doc);
    final list = markerListOf(doc);
    final title = markerDisplayName(list.resourcesName ?? 'Ressourcen');
    final p = context.palette;
    return PanelSection(
      id: 'markers.resources',
      title: title,
      count: names.length,
      initiallyExpanded: names.isNotEmpty,
      actions: [
        IconButton(
          tooltip: 'Ressource hinzufügen',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: p.textMuted,
          onPressed: enabled ? () => _add(context) : null,
          icon: const Icon(Icons.person_add_alt_rounded),
        ),
      ],
      child: names.isEmpty
          ? _hint(context, 'Noch keine Ressourcen – mit + anlegen.')
          : Column(
              children: [
                for (final n in names)
                  MarkerRow(
                    leading: const StockIconView(
                      StockIcons.resource1,
                      size: 18,
                    ),
                    label: markerDisplayName(n),
                    count: doc.map.allTopics
                        .where((t) => t.task.resources.contains(n))
                        .length,
                    enabled: enabled,
                    active:
                        sel.isNotEmpty &&
                        sel.every((t) => t.task.resources.contains(n)),
                    partly: sel.any((t) => t.task.resources.contains(n)),
                    onTap: () => toggleResource(doc, n),
                    menu: [
                      menuItem(
                        context,
                        Icons.edit_outlined,
                        'Überall umbenennen…',
                        () async {
                          final to = await showTextPrompt(
                            context,
                            title: 'Ressource umbenennen',
                            initial: n,
                          );
                          if (to != null && to != n) {
                            renameResource(doc, n, to);
                          }
                        },
                      ),
                    ],
                  ),
              ],
            ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final name = await showTextPrompt(
      context,
      title: 'Ressource zuweisen',
      hint: 'Name, z. B. Göran',
      confirm: 'Zuweisen',
    );
    if (name != null) assignResourceToSelection(doc, name);
  }
}

Widget _hint(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(36, 2, 18, 6),
  child: Text(
    text,
    style: TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 12,
      color: context.palette.textMuted,
    ),
  ),
);

// ---------------------------------------------------------------- Symbolgruppen

class _IconGroupSection extends StatelessWidget {
  const _IconGroupSection({
    required this.doc,
    required this.list,
    required this.group,
    required this.enabled,
  });
  final MapDocument doc;
  final MarkerList list;

  /// Index in `list.groups`, -1 = Einzelne Symbole.
  final int group;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final single = group < 0;
    final g = single ? null : list.groups[group];
    final markers = single ? list.singleIcons : g!.markers;
    final title = markerDisplayName(
      single ? (list.singleIconsName ?? 'Einzelne Symbole') : g!.name,
    );
    final counts = [for (final m in markers) countIcon(doc, m.urn)];
    return PanelSection(
      id: 'markers.group.${single ? 'single' : g!.name}',
      title: title,
      count: counts.fold<int>(0, (a, b) => a + b),
      onTitleTap: () => _renameGroup(context, title),
      actions: [
        MoreButton(
          items: (mc) => [
            menuItem(mc, Icons.edit_outlined, 'Gruppe umbenennen…', () {
              _renameGroup(context, title);
            }),
            menuItem(mc, Icons.add_reaction_outlined, 'Symbol hinzufügen…', () {
              _addIcon(context);
            }),
            if (!single)
              menuItem(
                mc,
                g!.exclusive
                    ? Icons.radio_button_checked_rounded
                    : Icons.check_box_outlined,
                g.exclusive
                    ? 'Mehrere Symbole je Zweig erlauben'
                    : 'Nur ein Symbol je Zweig',
                () => setGroupExclusive(doc, group, !g.exclusive),
              ),
            if (enabled && !single)
              menuItem(
                mc,
                Icons.layers_clear_outlined,
                'Gruppe am Zweig entfernen',
                () => removeGroupIcons(doc, g!),
              ),
            if (!single)
              menuItem(
                mc,
                Icons.delete_outline_rounded,
                'Gruppe aus Liste löschen',
                () => deleteGroup(doc, group),
                danger: true,
              ),
          ],
        ),
      ],
      child: markers.isEmpty
          ? _hint(context, 'Leer – über ⋯ Symbole hinzufügen.')
          : Column(
              children: [
                for (var i = 0; i < markers.length; i++)
                  _iconRow(context, markers[i], i, counts[i]),
                if (!single && !g!.exclusive)
                  _hint(context, 'Mehrere Symbole dieser Gruppe je Zweig.'),
              ],
            ),
    );
  }

  Widget _iconRow(BuildContext context, IconMarkerDef m, int i, int count) {
    final name = iconMarkerLabel(
        m, (urn) => StockIcons.info(urn)?.label ?? urn.split(':').last);
    return MarkerRow(
      key: Key('icon-row-${m.urn}'),
      leading: StockIconView(m.urn, size: 18),
      label: name,
      count: count,
      enabled: enabled,
      active: selectionHasIcon(doc, m.urn),
      partly: selectionHasIconPartly(doc, m.urn),
      onTap: () => toggleIconExclusive(doc, m.urn),
      menu: [
        menuItem(context, Icons.edit_outlined, 'Bedeutung ändern…', () async {
          final v = await showTextPrompt(
            context,
            title: 'Bedeutung des Symbols',
            initial: name,
          );
          if (v != null) renameIconMarker(doc, group, i, v);
        }),
        menuItem(
          context,
          Icons.playlist_remove_rounded,
          'Aus Gruppe entfernen',
          () => removeIconFromGroup(doc, group, i),
        ),
      ],
    );
  }

  Future<void> _renameGroup(BuildContext context, String cur) async {
    final name = await showTextPrompt(
      context,
      title: 'Gruppe umbenennen',
      initial: cur,
    );
    if (name == null) return;
    if (group < 0) {
      renameHeading(doc, MarkerHeading.singleIcons, name);
    } else {
      renameGroup(doc, group, name);
    }
  }

  Future<void> _addIcon(BuildContext context) async {
    final urn = await showIconPicker(context, title: 'Symbol hinzufügen');
    if (urn == null) return;
    addIconToGroup(doc, group, urn, StockIcons.info(urn)?.label ?? '');
  }
}

// ---------------------------------------------------------------- Farben

/// Vorschläge für neue Farbmarkierungen (Referenz-Palette, INTSODE-nah).
const _colorPresets = <int>[
  0xFFFFE0B2,
  0xFFFFF59D,
  0xFFC8E6C9,
  0xFFB3E5FC,
  0xFFE1BEE7,
  0xFFFFCDD2,
  0xFFE3E7EA,
  0xFFFF7600,
  0xFF2E9E6A,
  0xFF009FE3,
  0xFF8E5BD8,
  0xFFE5484D,
];

class _ColorSection extends StatelessWidget {
  const _ColorSection({
    required this.doc,
    required this.list,
    required this.fill,
    required this.enabled,
  });
  final MapDocument doc;
  final MarkerList list;
  final bool fill;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final sel = doc.selectedTopics;
    final colors = fill ? list.fillColors : list.textColors;
    final title = markerDisplayName(
      fill
          ? (list.fillColorsName ?? 'Füllfarben')
          : (list.textColorsName ?? 'Schriftfarben'),
    );
    bool has(Topic t, int c) => fill ? t.fillColor == c : t.font.color == c;
    final p = context.palette;
    return PanelSection(
      id: 'markers.${fill ? 'fill' : 'text'}',
      title: title,
      count: colors.length,
      initiallyExpanded: colors.isNotEmpty,
      onTitleTap: () async {
        final name = await showTextPrompt(
          context,
          title: 'Gruppe umbenennen',
          initial: title,
        );
        if (name != null) {
          renameHeading(
            doc,
            fill ? MarkerHeading.fillColors : MarkerHeading.textColors,
            name,
          );
        }
      },
      actions: [
        IconButton(
          tooltip: fill ? 'Füllfarbe benennen' : 'Schriftfarbe benennen',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: p.textMuted,
          onPressed: () => _add(context),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
      child: colors.isEmpty
          ? _hint(
              context,
              fill
                  ? 'Benannte Füllfarben, z. B. „orange = einkaufen".'
                  : 'Benannte Schriftfarben, z. B. „rot = dringend".',
            )
          : Column(
              children: [
                for (var i = 0; i < colors.length; i++)
                  MarkerRow(
                    leading: _Swatch(
                      color: Color(colors[i].color),
                      text: !fill,
                    ),
                    label: colors[i].name.isEmpty
                        ? '#${colors[i].color.toRadixString(16).substring(2)}'
                        : markerDisplayName(colors[i].name),
                    count: doc.map.allTopics
                        .where((t) => has(t, colors[i].color))
                        .length,
                    enabled: enabled,
                    active:
                        sel.isNotEmpty &&
                        sel.every((t) => has(t, colors[i].color)),
                    partly: sel.any((t) => has(t, colors[i].color)),
                    onTap: () => fill
                        ? toggleFillColor(doc, colors[i].color)
                        : toggleTextColor(doc, colors[i].color),
                    menu: [
                      menuItem(
                        context,
                        Icons.edit_outlined,
                        'Bedeutung ändern…',
                        () async {
                          final v = await showTextPrompt(
                            context,
                            title: 'Bedeutung der Farbe',
                            initial: colors[i].name,
                          );
                          if (v != null) {
                            renameColorMarker(
                              doc,
                              fill: fill,
                              index: i,
                              name: v,
                            );
                          }
                        },
                      ),
                      menuItem(
                        context,
                        Icons.delete_outline_rounded,
                        'Aus Liste löschen',
                        () => removeColorMarker(doc, fill: fill, index: i),
                        danger: true,
                      ),
                    ],
                  ),
              ],
            ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final r = await showDialog<(int, String)>(
      context: context,
      builder: (dc) => _ColorMarkerDialog(fill: fill),
    );
    if (r == null) return;
    addColorMarker(doc, fill: fill, color: r.$1, name: r.$2);
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, this.text = false});
  final Color color;
  final bool text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (text) {
      return Text(
        'A',
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: p.adaptText(color),
        ),
      );
    }
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: p.adaptFill(color),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: p.chromeLine),
      ),
    );
  }
}

class _ColorMarkerDialog extends StatefulWidget {
  const _ColorMarkerDialog({required this.fill});
  final bool fill;

  @override
  State<_ColorMarkerDialog> createState() => _ColorMarkerDialogState();
}

class _ColorMarkerDialogState extends State<_ColorMarkerDialog> {
  int _color = _colorPresets.first;
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      title: Text(widget.fill ? 'Füllfarbe benennen' : 'Schriftfarbe benennen'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in _colorPresets)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Color(c),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _color == c ? p.accent : p.chromeLine,
                          width: _color == c ? 2.4 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Bedeutung, z. B. einkaufen',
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
          onPressed: () => Navigator.pop(context, (_color, _name.text.trim())),
          child: const Text('Anlegen'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Bibliothek

class _LibrarySection extends StatelessWidget {
  const _LibrarySection({required this.doc, required this.enabled});
  final MapDocument doc;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final list = markerListOf(doc);
    return PanelSection(
      id: 'markers.library',
      title: 'Symbol-Bibliothek',
      count: StockIcons.catalog.length,
      initiallyExpanded: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 12, 4),
        child: IconLibraryGrid(
          isActive: (u) => selectionHasIcon(doc, u),
          enabled: enabled,
          onTap: (u) => toggleIconExclusive(doc, u),
          onLongPress: (u) => _assign(context, list, u),
        ),
      ),
    );
  }

  /// Langdruck: Symbol einer Gruppe der Markierungsliste zuordnen.
  Future<void> _assign(
    BuildContext context,
    MarkerList list,
    String urn,
  ) async {
    final p = context.palette;
    final choice = await showAreoleSheet<int>(
      context: context,
      builder: (sc) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: StockIconView(urn, size: 22),
            title: Text(StockIcons.info(urn)?.label ?? urn),
            subtitle: const Text('In Gruppe der Markierungsliste aufnehmen'),
          ),
          for (var i = 0; i < list.groups.length; i++)
            ListTile(
              leading: Icon(Icons.folder_outlined, color: p.textMuted),
              title: Text(markerDisplayName(list.groups[i].name)),
              onTap: () => Navigator.pop(sc, i),
            ),
          ListTile(
            leading: Icon(Icons.star_outline_rounded, color: p.textMuted),
            title: Text(
              markerDisplayName(list.singleIconsName ?? 'Einzelne Symbole'),
            ),
            onTap: () => Navigator.pop(sc, -1),
          ),
        ],
      ),
    );
    if (choice == null) return;
    addIconToGroup(doc, choice, urn, StockIcons.info(urn)?.label ?? '');
  }
}

/// Raster aller Stock-Icons, nach Bibliotheksgruppen.
class IconLibraryGrid extends StatelessWidget {
  const IconLibraryGrid({
    super.key,
    required this.onTap,
    this.onLongPress,
    this.isActive,
    this.enabled = true,
  });
  final void Function(String urn) onTap;
  final void Function(String urn)? onLongPress;
  final bool Function(String urn)? isActive;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in StockIcons.libraryGroups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 0, 6),
            child: PanelCaption(group, color: p.textMuted),
          ),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final i in StockIcons.catalog.where((x) => x.group == group))
                _Tile(
                  key: Key('lib-${i.urn}'),
                  size: 36,
                  tooltip: i.label,
                  enabled: enabled,
                  active: isActive?.call(i.urn) ?? false,
                  onTap: () => onTap(i.urn),
                  onLongPress: onLongPress == null
                      ? null
                      : () => onLongPress!(i.urn),
                  child: StockIconView(i.urn, size: 20),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Dialog mit der Symbol-Bibliothek; liefert die gewählte URN.
Future<String?> showIconPicker(BuildContext context, {required String title}) =>
    showDialog<String>(
      context: context,
      builder: (dc) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 360,
          height: 420,
          child: SingleChildScrollView(
            child: IconLibraryGrid(onTap: (u) => Navigator.pop(dc, u)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc),
            child: const Text('Abbrechen'),
          ),
        ],
      ),
    );
