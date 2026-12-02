// Anmeldung des Bereichs „Aufgaben": Register „Aufgabe" und Befehle
// (Aufgabeninfo, Fortschritt berechnen, berechneten Fortschritt anzeigen).

import 'package:flutter/material.dart';

import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import '../shell/workspace.dart';
import 'task_actions.dart';
import 'task_panel.dart';

void registerTasksFeature(Workspace ws) {
  // Aufgerollte Zweige rechnet MapDocument zentral nach (Öffnen, mutate).
  ws.panels.register(
    SidebarPanel(
      id: SidebarPanels.task,
      label: 'Aufgabe',
      icon: Icons.task_alt_rounded,
      order: 30,
      builder: (context, ctx) => TaskPanel(ctx: ctx),
    ),
  );
  ws.commands.registerAll([
    AreoleCommand(
      id: 'task.info',
      label: 'Aufgabeninfo…',
      menu: CommandMenu.tasks,
      icon: Icons.event_note_outlined,
      group: 'Aufgabeninfo',
      order: 40,
      keywords: 'start fällig termin dauer aufwand ressourcen meilenstein',
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.workspace.sidebarPanel = SidebarPanels.task,
    ),
    AreoleCommand(
      id: 'task.clearInfo',
      label: 'Termine & Ressourcen entfernen',
      menu: CommandMenu.tasks,
      group: 'Aufgabeninfo',
      order: 41,
      keywords: 'aufgabeninfo textelemente entfernen',
      isEnabled: (c) => c.hasSelection,
      run: (c) => clearTaskInfo(c.doc!),
    ),
    AreoleCommand(
      id: 'task.computeProgress',
      label: 'Fortschritt berechnen',
      menu: CommandMenu.tasks,
      icon: Icons.donut_large_rounded,
      group: 'Fortschritt',
      order: 19,
      keywords: 'rollup oberzweige durchschnitt aufrollen',
      description:
          'Schreibt den Durchschnitt der Unterzweige als Fortschritt in die '
          'Oberzweige.',
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        final n = writeRollupToFile(c.doc!);
        c.toast(
          n == 0
              ? 'Fortschritt der Oberzweige ist schon aktuell.'
              : 'Fortschritt in $n ${n == 1 ? 'Oberzweig' : 'Oberzweige'} '
                    'geschrieben.',
        );
      },
    ),
    AreoleCommand(
      id: 'task.rollupHere',
      label: 'Aufgabeninfo bis hierhin aufrollen',
      menu: CommandMenu.tasks,
      icon: Icons.publish_rounded,
      group: 'Fortschritt',
      order: 18,
      keywords: 'rollup aufrollen oberzweig fortschritt termine berechnet',
      description:
          'Fortschritt und Termine dieses Zweigs kommen aus den Unterzweigen '
          '(schreibgeschützt, wie in der Referenz).',
      isEnabled: (c) =>
          c.hasSelection && c.doc!.selectedTopics.any((t) => t.children.isNotEmpty),
      isChecked: (c) {
        final sel = c.doc?.selectedTopics ?? const [];
        return sel.isNotEmpty && sel.every((t) => t.task.rollup);
      },
      run: (c) => toggleTaskRollup(c.doc!),
    ),
    AreoleCommand(
      id: 'view.rollup',
      label: 'Berechneten Fortschritt anzeigen',
      menu: CommandMenu.view,
      group: 'Anzeigen',
      order: 90,
      keywords: 'rollup ring oberzweige',
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => c.canvas?.showRollup ?? true,
      run: (c) {
        final canvas = c.canvas!;
        canvas
          ..showRollup = !canvas.showRollup
          ..refresh();
        c.workspace.refresh();
      },
    ),
  ]);
}
