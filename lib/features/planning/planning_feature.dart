// Anmeldung der Planungsansichten (Gantt, Zeitplan, Kanban, Aufgaben) über
// die Ansichts-Registry `ws.views` und der zugehörigen Befehle.
// Aufruf in `createWorkspace()` (lib/main.dart): `registerPlanningFeature(ws)`.
//
// Kürzel: Strg+Alt+G Gantt (Areole-Ergänzung; Strg+Umschalt+G ist in der
// Referenz „Schriftfarbe“).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import '../structure/structure_feature.dart';
import '../shell/workspace.dart';
import '../tasks/task_panel.dart';
import '../views/view_registry.dart';
import 'calendar_dialog.dart';
import 'gantt/gantt_print_dialog.dart';
import 'gantt/gantt_view.dart';
import 'highlight_actions.dart';
import 'kanban_view.dart';
import 'plan_actions.dart';
import 'plan_model.dart';
import 'planning_state.dart';
import 'resource_dialog.dart';
import 'schedule_view.dart';
import 'task_list_view.dart';

const kGanttViewId = 'gantt';
const kScheduleViewId = 'schedule';
const kKanbanViewId = 'kanban';
const kTaskListViewId = 'tasks';

bool _isView(CommandContext c, String id) =>
    c.hasDoc && c.workspace.views.activeId(c.tab!) == id;

void registerPlanningFeature(Workspace ws) {
  // Kontextmenü einer Abhängigkeit auf der Map: Typ ändern, entfernen.
  if (!relationshipMenuExtras.contains(dependencyMenu)) {
    relationshipMenuExtras.add(dependencyMenu);
  }
  // „Map-Kalender …" im Register „Aufgabe".
  TaskPanelHooks.openCalendar = showMapCalendarDialog;

  ws.views
    ..register(
      DocumentView(
        id: kGanttViewId,
        label: 'Gantt',
        icon: Icons.view_timeline_outlined,
        order: 20,
        shortcut: keysText('Strg+Alt+G'),
        withMap: (context, ctx, tab, mapView) =>
            GanttSplitView(ctx: ctx, tab: tab, mapView: mapView),
      ),
    )
    ..register(
      DocumentView(
        id: kScheduleViewId,
        label: 'Zeitplan',
        icon: Icons.calendar_month_outlined,
        order: 30,
        builder: (context, ctx, tab) => ScheduleView(ctx: ctx, tab: tab),
      ),
    )
    ..register(
      DocumentView(
        id: kKanbanViewId,
        label: 'Kanban',
        icon: Icons.view_kanban_outlined,
        order: 40,
        builder: (context, ctx, tab) => KanbanView(ctx: ctx, tab: tab),
      ),
    )
    ..register(
      DocumentView(
        id: kTaskListViewId,
        label: 'Aufgaben',
        icon: Icons.checklist_rounded,
        order: 50,
        builder: (context, ctx, tab) => TaskListView(ctx: ctx, tab: tab),
      ),
    );

  AreoleCommand view(
    String id,
    String viewId,
    String label,
    IconData icon,
    int order, {
    String keywords = '',
    List<SingleActivator> shortcuts = const [],
  }) => AreoleCommand(
    id: id,
    label: label,
    menu: CommandMenu.view,
    group: 'Ansichten',
    icon: icon,
    order: order,
    keywords: keywords,
    shortcuts: shortcuts,
    scope: CommandScope.global,
    isEnabled: (c) => c.hasDoc,
    isChecked: (c) => _isView(c, viewId),
    run: (c) => c.workspace.views.activate(c.tab!, viewId),
  );

  bool twoSelected(CommandContext c) =>
      c.hasDoc && c.doc!.selection.length == 2;

  ws.commands.registerAll([
    view(
      'view.mode.gantt',
      kGanttViewId,
      'Gantt',
      Icons.view_timeline_outlined,
      3,
      keywords: 'gantt-diagramm balken zeitachse projekt termine',
      shortcuts: [
        // Strg+Umschalt+G ist in der Referenz „Schriftfarbe“.
        const SingleActivator(LogicalKeyboardKey.keyG, control: true, alt: true),
      ],
    ),
    view(
      'view.mode.schedule',
      kScheduleViewId,
      'Zeitplan',
      Icons.calendar_month_outlined,
      3,
      keywords: 'schedule kalender woche monat termine',
    ),
    view(
      'view.mode.kanban',
      kKanbanViewId,
      'Kanban',
      Icons.view_kanban_outlined,
      3,
      keywords: 'tag-ansicht board spalten fortschritt priorität ressource',
    ),
    view(
      'view.mode.tasks',
      kTaskListViewId,
      'Aufgabenliste',
      Icons.checklist_rounded,
      3,
      keywords: 'tabelle ressourcen auslastung sortieren',
    ),
    AreoleCommand(
      id: 'view.gantt.alone',
      label: 'Gantt-Diagramm allein zeigen',
      menu: CommandMenu.view,
      group: 'Ansichten',
      order: 4,
      keywords: 'gantt position geteilt map oben',
      isEnabled: (c) => _isView(c, kGanttViewId),
      isChecked: (c) => c.hasDoc && PlanningState.of(c.tab!).ganttAlone,
      run: (c) {
        final st = PlanningState.of(c.tab!);
        st.ganttAlone = !st.ganttAlone;
      },
    ),
    for (final t in TaskDependency.values)
      AreoleCommand(
        id: 'task.dependency.${t.name}',
        label: 'Abhängigkeit einfügen (${dependencyLabel(t)})',
        menu: CommandMenu.tasks,
        group: 'Abhängigkeiten',
        icon: t == TaskDependency.finishToStart ? Icons.link_rounded : null,
        order: 60 + t.index,
        inMenu: t == TaskDependency.finishToStart,
        inContextMenu: t == TaskDependency.finishToStart,
        keywords: 'verknüpfen vorgänger nachfolger gantt ${dependencyShort(t)}',
        description:
            'Zwei Zweige wählen: der zuerst gewählte ist der Vorgänger.',
        isEnabled: twoSelected,
        run: (c) => linkSelection(c, type: t),
      ),
    AreoleCommand(
      id: 'task.calendar',
      label: 'Map-Kalender …',
      menu: CommandMenu.tasks,
      group: 'Zeitplanung',
      icon: Icons.event_available_outlined,
      order: 70,
      keywords:
          'kalender- und anzeigeoptionen werktage arbeitstage arbeitsstunden '
          'arbeitszeit feiertage freie tage bundesland aufgabenanzeige '
          'hervorheben überfällig gefährdet abgeschlossen farbe',
      description: 'Werktage, Arbeitsstunden pro Tag, Feiertage und '
          'Aufgabenanzeige der Map.',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: (c) => showMapCalendarDialog(c.context, c.doc!),
    ),
    AreoleCommand(
      id: 'task.highlight',
      label: 'Aufgaben hervorheben',
      menu: CommandMenu.tasks,
      group: 'Zeitplanung',
      icon: Icons.format_color_fill_rounded,
      order: 71,
      keywords: 'hervorhebung grün erledigt abgeschlossen überfällig rosa '
          'gefährdet gelb hinterlegen nur aufgerollte zweige',
      description: 'Überfällige, gefährdete und abgeschlossene Aufgaben in '
          'allen Zweigen farbig hinterlegen (aus: nur aufgerollte Zweige). '
          'Farben im Map-Kalender.',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => c.doc?.map.taskHighlights ?? false,
      run: (c) => setTaskHighlights(c.doc!, all: !c.doc!.map.taskHighlights),
    ),
    AreoleCommand(
      id: 'task.resources.manage',
      label: 'Ressourcen verwalten …',
      menu: CommandMenu.tasks,
      group: 'Zeitplanung',
      icon: Icons.manage_accounts_outlined,
      order: 72,
      keywords:
          'ressource anlegen umbenennen löschen zusammenführen duplizieren '
          'verfügbarkeit auslastung überausgelastet',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: (c) => showResourceDialog(c.context, c.doc!),
    ),
    AreoleCommand(
      id: 'view.gantt.copy',
      label: 'Gantt-Diagramm kopieren',
      menu: CommandMenu.view,
      group: 'Gantt',
      icon: Icons.content_copy_rounded,
      order: 5,
      keywords: 'gantt bild zwischenablage kopieren',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: (c) async => c.toast(await copyGanttImage(c.tab!)),
    ),
    AreoleCommand(
      id: 'view.gantt.print',
      label: 'Gantt-Diagramm drucken …',
      menu: CommandMenu.file,
      group: 'Drucken',
      icon: Icons.print_outlined,
      order: 61,
      keywords: 'gantt drucken pdf seitenansicht',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: (c) => showGanttExportDialog(c.context, tab: c.tab!, toast: c.toast),
    ),
    AreoleCommand(
      id: 'export.gantt',
      label: 'Gantt-Diagramm exportieren …',
      menu: CommandMenu.export,
      group: 'Gantt',
      icon: Icons.view_timeline_outlined,
      order: 80,
      keywords: 'gantt export pdf png svg bild',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: (c) => showGanttExportDialog(
        c.context,
        tab: c.tab!,
        initial: GanttOutput.pdf,
        toast: c.toast,
      ),
    ),
    for (final d in GanttDock.values)
      AreoleCommand(
        id: 'view.gantt.dock.${d.name}',
        label: 'Gantt ${d.label.toLowerCase()}',
        menu: CommandMenu.view,
        group: 'Gantt',
        icon: switch (d) {
          GanttDock.bottom => Icons.vertical_align_bottom_rounded,
          GanttDock.top => Icons.vertical_align_top_rounded,
          GanttDock.left => Icons.align_horizontal_left_rounded,
          GanttDock.right => Icons.align_horizontal_right_rounded,
        },
        order: 6 + d.index,
        keywords: 'gantt position lage andocken neben map',
        scope: CommandScope.global,
        isEnabled: (c) => c.hasDoc,
        isChecked: (c) =>
            _isView(c, kGanttViewId) &&
            !PlanningState.of(c.tab!).ganttAlone &&
            PlanningState.of(c.tab!).dock == d,
        run: (c) {
          PlanningState.of(c.tab!).dock = d;
          c.workspace.views.activate(c.tab!, kGanttViewId);
        },
      ),
    AreoleCommand(
      id: 'view.gantt.overload',
      label: 'Überausgelastete Wochen in Gantt-Diagramm anzeigen',
      menu: CommandMenu.view,
      group: 'Gantt',
      icon: Icons.warning_amber_rounded,
      order: 11,
      keywords: 'ressourcen auslastung überausgelastet rosa',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => c.hasDoc && PlanningState.of(c.tab!).showOverload,
      run: (c) {
        final st = PlanningState.of(c.tab!);
        st.showOverload = !st.showOverload;
      },
    ),
    AreoleCommand(
      id: 'task.dependency.remove',
      label: 'Abhängigkeiten entfernen',
      menu: CommandMenu.tasks,
      group: 'Abhängigkeiten',
      icon: Icons.link_off_rounded,
      order: 65,
      keywords: 'verknüpfung lösen gantt',
      isEnabled: (c) =>
          c.hasDoc &&
          dependenciesOf(c.doc!.map, c.doc!.selection).isNotEmpty,
      run: (c) {
        final sel = c.doc!.selection.toSet();
        // Zwei gewählte Zweige: nur die Abhängigkeit zwischen beiden.
        final deps = dependenciesOf(c.doc!.map, sel).where(
          (r) => sel.length != 2 || (sel.contains(r.fromId) && sel.contains(r.toId)),
        );
        removeDependencies(c.doc!, [for (final r in deps) r.id]);
      },
    ),
  ]);
}

/// Einträge „Abhängigkeit" im Verbindungs-Kontextmenü der Map.
List<RelationshipMenuEntry> dependencyMenu(MapDocument doc, Relationship rel) {
  final dep = rel.dependency;
  if (dep == null) return const [];
  return [
    const RelationshipMenuEntry.header('Abhängigkeit'),
    for (final t in TaskDependency.values)
      RelationshipMenuEntry(
        dependencyLabel(t),
        icon: Icons.link_rounded,
        checked: t == dep,
        action: () => setDependencyType(doc, rel.id, t),
      ),
    RelationshipMenuEntry(
      'Abhängigkeit entfernen',
      icon: Icons.link_off_rounded,
      action: () => removeDependencies(doc, [rel.id]),
    ),
  ];
}
