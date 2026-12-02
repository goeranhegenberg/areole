// Analyseansicht in der Shell: Dokumentansicht „Analyse" und Befehle
// (Ansicht wechseln, Auswahl hinzufügen). Aufruf aus `registerViewFeatures`.

import 'package:flutter/material.dart';

import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/view_registry.dart';
import 'analysis_actions.dart';
import 'analysis_view.dart';

void registerAnalysisFeature(Workspace ws) {
  ws.views.register(
    DocumentView(
      id: kAnalysisViewId,
      label: 'Analyse',
      icon: Icons.grid_view_rounded,
      order: 14,
      builder: (context, ctx, tab) => AnalysisDocumentView(ctx: ctx, tab: tab),
    ),
  );
  ws.commands.registerAll([
    AreoleCommand(
      id: 'view.mode.analysis',
      label: 'Analyseansicht',
      menu: CommandMenu.view,
      group: 'Ansichten',
      icon: Icons.grid_view_rounded,
      order: 4,
      keywords: 'quadranten 2x2 diagramm bewerten priorisieren swot',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) =>
          c.hasDoc && c.workspace.views.activeId(c.tab!) == kAnalysisViewId,
      run: (c) {
        final on = c.workspace.views.activeId(c.tab!) == kAnalysisViewId;
        c.workspace.views.activate(
          c.tab!,
          on ? ViewRegistry.mapId : kAnalysisViewId,
        );
      },
    ),
    AreoleCommand(
      id: 'analysis.addSelection',
      label: 'Zur Analyseansicht hinzufügen',
      menu: CommandMenu.view,
      group: 'Ansichten',
      order: 4,
      inMenu: false,
      keywords: 'analyse zweige hinzufügen',
      isEnabled: (c) =>
          c.hasDoc &&
          c.doc!.map.views.analyses.isNotEmpty &&
          c.doc!.selectedTopics.any((t) => !c.doc!.isRoot(t)),
      run: (c) {
        final i = AnalysisState.of(c.tab!).indexIn(c.doc!.map);
        final n = addTopicsToAnalysis(
          c.doc!,
          i,
          c.doc!.selectedTopics.where((t) => !c.doc!.isRoot(t)).map((t) => t.id),
        );
        c.toast(
          '$n Zweig${n == 1 ? '' : 'e'} zu '
          '„${c.doc!.map.views.analyses[i].name}" hinzugefügt',
        );
      },
    ),
  ]);
}
