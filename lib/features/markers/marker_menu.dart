// Kontextmenü am Marker-Symbol eines Zweigs (Rechtsklick), wie in der Referenz:
//  * Symbol: „Ersetzen durch" (andere Symbole der Gruppe), Weitere Symbole…,
//    Bedeutung ändern…, Entfernen, Alle Symbole entfernen.
//  * Status: 0 / 25 / 50 / 75 / 100 Prozent, Nächstes Status-Symbol, Entfernen.
//  * Priorität: 1 … 9, Entfernen.

import 'package:flutter/material.dart';

import '../../canvas/canvas_controller.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../layout/map_layout.dart';
import '../../model/mind_map.dart' show markerDisplayName;
import 'marker_actions.dart';
import 'markers_panel.dart';
import 'panel_kit.dart';

PopupMenuItem<VoidCallback> _item(
  BuildContext context,
  Widget leading,
  String label,
  VoidCallback action, {
  bool checked = false,
  bool danger = false,
}) {
  final p = context.palette;
  return PopupMenuItem<VoidCallback>(
    value: action,
    height: 34,
    child: Row(
      children: [
        SizedBox(width: 20, height: 20, child: Center(child: leading)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 13,
              fontWeight: checked ? FontWeight.w600 : FontWeight.w400,
              color: danger ? p.warning : p.text,
            ),
          ),
        ),
        if (checked) Icon(Icons.check_rounded, size: 16, color: p.accent),
      ],
    ),
  );
}

/// Schnellfilter am Marker (Referenz: „Schnellfilter ▸"): vom
/// Filter-Feature gesetzt (`registerViewFeatures`), ohne Filter-Feature null.
/// [value] = Symbol-URN, Fortschritt (0…100) bzw. Priorität (1…9).
class MarkerQuickFilter {
  const MarkerQuickFilter({
    required this.apply,
    required this.clear,
    required this.isFiltered,
  });

  /// Zweige mit dieser Markierung anzeigen ([hide] = false) bzw. ausblenden.
  final void Function(
    MapCanvasController canvas,
    MarkerKind kind,
    Object value, {
    required bool hide,
  })
  apply;
  final void Function(MapCanvasController canvas) clear;
  final bool Function(MapCanvasController canvas) isFiltered;

  static MarkerQuickFilter? instance;
}

/// Einträge „Schnellfilter" für eine Markierung.
List<PopupMenuEntry<VoidCallback>> _quickFilterItems(
  BuildContext context,
  MapCanvasController controller,
  MarkerKind kind,
  Object value,
) {
  final q = MarkerQuickFilter.instance;
  if (q == null) return const [];
  final p = context.palette;
  return [
    const PopupMenuDivider(height: 9),
    PopupMenuItem<VoidCallback>(
      enabled: false,
      height: 26,
      child: PanelCaption('Schnellfilter'),
    ),
    _item(
      context,
      Icon(Icons.filter_alt_outlined, size: 17, color: p.textMuted),
      'Zweige mit dieser Markierung anzeigen',
      () => q.apply(controller, kind, value, hide: false),
    ),
    _item(
      context,
      Icon(Icons.visibility_off_outlined, size: 17, color: p.textMuted),
      'Zweige mit dieser Markierung ausblenden',
      () => q.apply(controller, kind, value, hide: true),
    ),
    if (q.isFiltered(controller))
      _item(
        context,
        Icon(Icons.filter_alt_off_outlined, size: 17, color: p.textMuted),
        'Filter entfernen',
        () => q.clear(controller),
      ),
  ];
}

/// Öffnet das Marker-Menü (Anschluss `CanvasHooks.onMarkerMenu`).
Future<void> showMarkerMenu(
  BuildContext context,
  MapCanvasController controller,
  Offset global,
  TopicBox box,
  MarkerKind kind,
  String? urn,
) async {
  final doc = controller.document;
  final t = doc.findById(box.id);
  if (t == null) return;
  if (!doc.isSelected(t.id)) doc.select(t.id);
  final p = context.palette;
  final items = <PopupMenuEntry<VoidCallback>>[];
  switch (kind) {
    case MarkerKind.icon:
      final u = urn!;
      final list = markerListOf(doc);
      final g = list.groupOf(u);
      final name = list.iconName(u);
      items.add(
        PopupMenuItem<VoidCallback>(
          enabled: false,
          height: 30,
          child: PanelCaption(
            markerDisplayName(
              (name == null || name.isEmpty)
                  ? (StockIcons.info(u)?.label ?? 'Symbol')
                  : name,
            ),
          ),
        ),
      );
      if (g != null) {
        for (final m in g.markers) {
          if (m.urn == u) continue;
          items.add(
            _item(
              context,
              StockIconView(m.urn, size: 18),
              'Ersetzen durch ${markerDisplayName(m.name.isEmpty ? (StockIcons.info(m.urn)?.label ?? '') : m.name)}',
              () => replaceIcon(doc, t.id, u, m.urn),
            ),
          );
        }
      }
      items.add(
        _item(
          context,
          Icon(Icons.apps_rounded, size: 17, color: p.textMuted),
          'Weitere Symbole…',
          () async {
            final to = await showIconPicker(context, title: 'Ersetzen durch');
            if (to != null) replaceIcon(doc, t.id, u, to);
          },
        ),
      );
      items.add(
        _item(
          context,
          Icon(Icons.edit_outlined, size: 17, color: p.textMuted),
          'Bedeutung ändern…',
          () => _renameIcon(context, doc, u),
        ),
      );
      items.add(const PopupMenuDivider(height: 9));
      items.add(
        _item(
          context,
          Icon(
            Icons.remove_circle_outline_rounded,
            size: 17,
            color: p.textMuted,
          ),
          'Entfernen',
          () => removeIcon(doc, t.id, u),
        ),
      );
      items.add(
        _item(
          context,
          Icon(Icons.layers_clear_outlined, size: 17, color: p.textMuted),
          'Alle Symbole entfernen',
          doc.clearIcons,
        ),
      );
      items.addAll(_quickFilterItems(context, controller, kind, u));
    case MarkerKind.progress:
      final cur = t.task.percentage;
      final list = markerListOf(doc);
      for (final v in const [0, 25, 50, 75, 100]) {
        items.add(
          _item(
            context,
            ProgressMarkerView(v, size: 17),
            markerDisplayName(list.progressLabel(v) ?? '$v Prozent'),
            () => doc.setProgress(v),
            checked: cur == v,
          ),
        );
      }
      items.add(const PopupMenuDivider(height: 9));
      items.add(
        _item(
          context,
          Icon(Icons.skip_next_rounded, size: 17, color: p.textMuted),
          'Nächstes Status-Symbol',
          () => doc.cycleMarker(t.id, MarkerKind.progress),
        ),
      );
      items.add(
        _item(
          context,
          Icon(
            Icons.remove_circle_outline_rounded,
            size: 17,
            color: p.textMuted,
          ),
          'Entfernen',
          () => doc.setProgress(null),
        ),
      );
      if (cur != null) {
        items.addAll(_quickFilterItems(context, controller, kind, cur));
      }
    case MarkerKind.priority:
      final cur = t.task.priority;
      for (var v = 1; v <= 9; v++) {
        items.add(
          _item(
            context,
            PriorityMarkerView(v, size: 17),
            'Priorität $v',
            () => doc.setPriority(v),
            checked: cur == v,
          ),
        );
      }
      items.add(const PopupMenuDivider(height: 9));
      items.add(
        _item(
          context,
          Icon(
            Icons.remove_circle_outline_rounded,
            size: 17,
            color: p.textMuted,
          ),
          'Entfernen',
          () => doc.setPriority(null),
        ),
      );
      if (cur != null) {
        items.addAll(_quickFilterItems(context, controller, kind, cur));
      }
  }
  final chosen = await showMenu<VoidCallback>(
    context: context,
    position: RelativeRect.fromLTRB(global.dx, global.dy, global.dx, global.dy),
    color: p.chrome,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AreoleRadius.l),
      side: BorderSide(color: p.chromeLine),
    ),
    items: items,
  );
  chosen?.call();
}

Future<void> _renameIcon(
  BuildContext context,
  MapDocument doc,
  String urn,
) async {
  final list = markerListOf(doc);
  final cur = list.iconName(urn);
  final v = await showTextPrompt(
    context,
    title: 'Bedeutung des Symbols',
    initial: markerDisplayName(
      cur == null || cur.isEmpty ? (StockIcons.info(urn)?.label ?? '') : cur,
    ),
  );
  if (v == null || !context.mounted) return;
  // Position in der Liste suchen; ist das Symbol nicht drin, als Einzelsymbol
  // aufnehmen.
  for (var gi = 0; gi < list.groups.length; gi++) {
    final i = list.groups[gi].markers.indexWhere((m) => m.urn == urn);
    if (i >= 0) return renameIconMarker(doc, gi, i, v);
  }
  final i = list.singleIcons.indexWhere((m) => m.urn == urn);
  if (i >= 0) return renameIconMarker(doc, -1, i, v);
  addIconToGroup(doc, -1, urn, v);
}
