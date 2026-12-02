// Symbole für Befehle, die bei der Registrierung keines mitbringen (vor allem
// Untervarianten wie „Notizen entfernen"), plus gespiegelte Layout-Symbole.
// Menüs auf dem Handy zeigen so zu jedem Eintrag ein passendes Symbol statt
// des Menü-Symbols.

import 'package:flutter/material.dart';

import 'commands.dart';

const _byId = <String, IconData>{
  // Datei
  'file.saveAs': Icons.save_as_outlined,
  // Einfügen
  'insert.siblingBefore': Icons.vertical_align_top_rounded,
  'content.notes.remove': Icons.speaker_notes_off_outlined,
  'content.link.remove': Icons.link_off_rounded,
  'content.attachments': Icons.folder_copy_outlined,
  'content.image.remove': Icons.hide_image_outlined,
  'formulas.sumBranch': Icons.functions_rounded,
  'formulas.recalc': Icons.calculate_outlined,
  // Format
  'format.balance': Icons.balance_rounded,
  'structure.resetAllPositions': Icons.restart_alt_rounded,
  'format.icons.clear': Icons.layers_clear_outlined,
  'format.font.bold': Icons.format_bold_rounded,
  'format.font.italic': Icons.format_italic_rounded,
  'format.font.underline': Icons.format_underlined_rounded,
  'format.font.strikethrough': Icons.format_strikethrough_rounded,
  'format.clear': Icons.format_clear_rounded,
  'format.font.grow': Icons.text_increase_rounded,
  'format.font.shrink': Icons.text_decrease_rounded,
  'format.numbering.none': Icons.playlist_remove_rounded,
  // Aufgaben
  'packing.onlyOpen': Icons.filter_alt_outlined,
  'packing.list': Icons.checklist_rounded,
  'task.progress.clear': Icons.remove_done_rounded,
  'task.progress.next': Icons.arrow_forward_rounded,
  'task.progress.prev': Icons.arrow_back_rounded,
  'task.priority.clear': Icons.label_off_outlined,
  'task.clearInfo': Icons.event_busy_outlined,
  // Ansicht
  'view.gantt.alone': Icons.view_timeline_outlined,
  'present.fromTopic': Icons.slideshow_outlined,
  'spell.live': Icons.spellcheck_rounded,
  'view.zoom100': Icons.aspect_ratio_rounded,
  'view.centerTopic': Icons.center_focus_strong_outlined,
  'view.branchUp': Icons.arrow_upward_rounded,
  'view.otherBranches': Icons.alt_route_rounded,
  'view.collapseTopic': Icons.unfold_less_rounded,
  'view.nextLevel': Icons.unfold_more_rounded,
  'view.collapseMap': Icons.compress_rounded,
  'view.collapseBranch': Icons.vertical_align_center_rounded,
  'view.levels.1': Icons.filter_1_outlined,
  'view.levels.2': Icons.filter_2_outlined,
  'view.levels.3': Icons.filter_3_outlined,
  'view.levels.4': Icons.filter_4_outlined,
  'filter.quick.overdue': Icons.alarm_rounded,
  'filter.quick.thisWeek': Icons.date_range_outlined,
  'filter.quick.priority1': Icons.priority_high_rounded,
  'filter.quick.sameMarkers': Icons.filter_list_rounded,
  'view.grid': Icons.grid_4x4_rounded,
  'view.sprout': Icons.spa_outlined,
  'view.nextTab': Icons.arrow_forward_rounded,
  'view.prevTab': Icons.arrow_back_rounded,
  'view.rollup': Icons.donut_large_rounded,
  'view.longText': Icons.short_text_rounded,
  'view.suggestions': Icons.lightbulb_outline_rounded,
};

/// Genauere Symbole fürs Handy, wo die Registrierung einer ganzen Gruppe
/// dasselbe Symbol gibt (alle Sortierungen = „sort").
const _preferred = <String, IconData>{
  'structure.sort.alphabetical': Icons.sort_by_alpha_rounded,
  'structure.sort.priority': Icons.low_priority_rounded,
  'structure.sort.progress': Icons.donut_large_rounded,
  'structure.sort.dueDate': Icons.event_rounded,
  'structure.sort.startDate': Icons.today_rounded,
};

/// Symbol für [c], wenn es selbst keines hat (sonst ein neutraler Punkt –
/// nie das Menü-Symbol, das bei jedem Eintrag gleich wäre).
IconData commandIconFallback(AreoleCommand c) =>
    _byId[c.id] ?? Icons.circle_outlined;

/// Layouts, deren Symbol gespiegelt gemeint ist (Baum links, Organigramm
/// aufwärts) – Material hat dafür keine eigenen Symbole.
const _flipX = {'format.layout.treeLeft'};
const _flipY = {'format.layout.orgChartUp'};

/// Symbol eines Befehls als Widget, gespiegelt wo nötig.
Widget commandIconWidget(AreoleCommand c, {double size = 22, Color? color}) {
  Widget icon = Icon(
    _preferred[c.id] ?? c.icon ?? commandIconFallback(c),
    size: size,
    color: color,
  );
  if (_flipX.contains(c.id)) {
    icon = Transform.flip(flipX: true, child: icon);
  } else if (_flipY.contains(c.id)) {
    icon = Transform.flip(flipY: true, child: icon);
  }
  return icon;
}
