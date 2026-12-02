// „Legende in Map einfügen" wie die Referenz 17 (Map-Index → „+"): ein
// Zweigbaum „Legende" mit den Gruppen der Markierungsliste als Unterzweigen
// und je benannter Markierung einem Zweig, der die Markierung selbst trägt
// (Symbol, Priorität, Fortschritt, Füll-/Schriftfarbe, Tag). Die Legende ist
// eine Momentaufnahme und wird nicht automatisch aktualisiert.

import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';

/// Wohin die Legende kommt.
enum LegendPlacement {
  floating('Als freie Anmerkung'),
  subtopic('Als Unterzweig des gewählten Zweigs'),
  callout('Als Anmerkung am gewählten Zweig');

  const LegendPlacement(this.label);
  final String label;
}

Topic _t(String text) => Topic(id: newMmapId(), text: text);

/// Baut den Legenden-Zweig für [map]. [usedOnly] = nur Markierungen, die in
/// der Map vorkommen (wie „Nicht verwendete Markierungen ausblenden").
Topic buildLegend(MindMap map, {bool usedOnly = true}) {
  final list = map.markerList ?? MarkerList.standard();
  final std = MarkerList.standard();
  final topics = map.allTopics.toList();
  final icons = {for (final t in topics) ...t.icons};
  final prios = {for (final t in topics) ?t.task.priority};
  final progress = {for (final t in topics) ?t.task.percentage};
  final fills = {for (final t in topics) ?t.fillColor};
  final textColors = {for (final t in topics) ?t.font.color};
  final tags = <String>{for (final t in topics) ...t.tags};

  final legend = _t('Legende');
  void group(String name, List<Topic> items) {
    if (items.isEmpty) return;
    legend.children.add(_t(markerDisplayName(name))..children.addAll(items));
  }

  String nameOr(String n, String fallback) =>
      n.trim().isEmpty ? fallback : markerDisplayName(n);

  group(list.priorityName ?? std.priorityName!, [
    for (final m in list.priorities.isEmpty ? std.priorities : list.priorities)
      if (!usedOnly || prios.contains(m.value))
        _t(nameOr(m.name, 'Priorität ${m.value}'))..task.priority = m.value,
  ]);
  group(list.progressName ?? std.progressName!, [
    for (final m in list.progress.isEmpty ? std.progress : list.progress)
      if (!usedOnly || progress.contains(m.value))
        _t(nameOr(m.name, '${m.value} %'))..task.percentage = m.value,
  ]);
  for (final g in list.groups) {
    group(g.name, [
      for (final m in g.markers)
        if (!usedOnly || icons.contains(m.urn))
          _t(nameOr(m.name, g.name))..icons = [m.urn],
    ]);
  }
  group(list.singleIconsName ?? std.singleIconsName!, [
    for (final m in list.singleIcons)
      if (!usedOnly || icons.contains(m.urn))
        _t(nameOr(m.name, 'Symbol'))..icons = [m.urn],
  ]);
  group(list.fillColorsName ?? std.fillColorsName!, [
    for (final m in list.fillColors)
      if (m.name.trim().isNotEmpty && (!usedOnly || fills.contains(m.color)))
        _t(markerDisplayName(m.name))..fillColor = m.color,
  ]);
  group(list.textColorsName ?? std.textColorsName!, [
    for (final m in list.textColors)
      if (m.name.trim().isNotEmpty &&
          (!usedOnly || textColors.contains(m.color)))
        _t(markerDisplayName(m.name))..font.color = m.color,
  ]);
  group('Allgemeine Tags', [
    for (final tag in tags.toList()..sort()) _t(tag)..tags = [tag],
  ]);
  return legend;
}

/// Fügt die Legende ein (ein Undo-Schritt) und wählt sie aus. Liefert false,
/// wenn die Map keine (verwendeten) Markierungen hat.
bool insertLegend(
  MapDocument doc, {
  LegendPlacement placement = LegendPlacement.floating,
  bool usedOnly = true,
  double offsetXmm = 120,
}) {
  final legend = buildLegend(doc.map, usedOnly: usedOnly);
  if (legend.children.isEmpty) return false;
  final at = doc.primary;
  doc.mutate('Legende einfügen', () {
    switch (placement) {
      case LegendPlacement.subtopic when at != null:
        at.children.add(legend);
      case LegendPlacement.callout when at != null && at != doc.map.root:
        at.callouts.add(legend);
      default:
        // Rechts neben der Map, mit der linken unteren Ecke am Offset (mm).
        legend
          ..offsetX = offsetXmm
          ..offsetY = 0;
        doc.map.floatingTopics.add(legend);
    }
  });
  doc.select(legend.id);
  return true;
}
