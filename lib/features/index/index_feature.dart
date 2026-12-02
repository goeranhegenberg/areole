// Anmeldung „Index" und „Verknüpfte Maps": zwei Dokumentansichten, Befehle
// im Menü Ansicht, „Zurück zu …"-Leiste in per Link geöffneten Maps und
// Links auf .mmap-Dateien öffnen in Areole (neuer Tab) statt extern.

import 'package:flutter/material.dart';

import '../content/content_actions.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/view_registry.dart';
import 'index_view.dart';
import 'linked_maps_view.dart';
import 'map_navigation.dart';

bool _isView(CommandContext c, String id) =>
    c.hasDoc && c.workspace.views.activeId(c.tab!) == id;

void registerIndexFeature(Workspace ws) {
  ws.views
    ..register(
      DocumentView(
        id: kIndexViewId,
        label: 'Index',
        icon: Icons.sort_by_alpha_rounded,
        order: 40,
        builder: (context, ctx, tab) => IndexView(ctx: ctx, tab: tab),
      ),
    )
    ..register(
      DocumentView(
        id: kLinkedMapsViewId,
        label: 'Verknüpfte Maps',
        icon: Icons.device_hub_rounded,
        order: 45,
        builder: (context, ctx, tab) => LinkedMapsView(ctx: ctx, tab: tab),
      ),
    )
    ..registerOverlay(
      ViewOverlay(
        id: 'linkBack',
        slot: OverlaySlot.topStart,
        order: 5,
        listenable: (tab) => MapNavigation.changes,
        builder: (context, ctx, tab) => MapNavigation.backOf(tab) == null
            ? null
            : LinkBackChip(ctx: ctx, tab: tab),
      ),
    );
  ws.commands.registerAll([
    AreoleCommand(
      id: 'view.mode.index',
      label: 'Index',
      menu: CommandMenu.view,
      group: 'Ansichten',
      icon: Icons.sort_by_alpha_rounded,
      order: 3,
      keywords: 'map-index verzeichnis alphabetisch stichwort tags '
          'ressourcen markierungen elemente',
      description: 'Alle Zweige, Tags, Ressourcen und Markierungen '
          'alphabetisch – Klick springt zum Zweig.',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => _isView(c, kIndexViewId),
      run: (c) => c.workspace.views.activate(c.tab!, kIndexViewId),
    ),
    AreoleCommand(
      id: 'view.mode.linkedMaps',
      label: 'Verknüpfte Maps',
      menu: CommandMenu.view,
      group: 'Ansichten',
      icon: Icons.device_hub_rounded,
      order: 3,
      keywords: 'links andere maps multi-map verknüpft',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => _isView(c, kLinkedMapsViewId),
      run: (c) => c.workspace.views.activate(c.tab!, kLinkedMapsViewId),
    ),
    AreoleCommand(
      id: 'nav.linkBack',
      label: 'Zurück zur verknüpfenden Map',
      menu: CommandMenu.navigate,
      order: 90,
      keywords: 'zurück link map rücksprung',
      isEnabled: (c) =>
          c.hasDoc && MapNavigation.backOf(c.tab!) != null,
      run: (c) => MapNavigation.goBack(c.workspace, c.tab!),
    ),
  ]);
  ContentActions.mapLinkOpener = MapNavigation.openLink;
}
