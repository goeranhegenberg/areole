// Anmeldung des Bereichs „Markierungen" bei der Shell: Register, Befehle
// (Strg+1…9 mit Gruppen-Logik) und das Kontextmenü an Marker-Symbolen.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../canvas/canvas_hooks.dart';
import '../../design/icons/stock_icons.dart';
import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import '../shell/workspace.dart';
import 'custom_icon_actions.dart';
import 'marker_actions.dart';
import 'marker_menu.dart';
import 'markers_panel.dart';

const _digitKeys = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

void registerMarkersFeature(Workspace ws) {
  ws.panels.register(
    SidebarPanel(
      id: SidebarPanels.markers,
      label: 'Markierungen',
      icon: Icons.flag_outlined,
      order: 20,
      builder: (context, ctx) => MarkersPanel(ctx: ctx),
    ),
  );
  ws.commands.registerAll([
    // Strg+1…9: Symbol umschalten, in exklusiven Gruppen ersetzen.
    for (var i = 0; i < StockIcons.quickKeys.length; i++)
      AreoleCommand(
        id: 'format.icon.${i + 1}',
        label:
            StockIcons.info(StockIcons.quickKeys[i])?.label ??
            'Symbol ${i + 1}',
        menu: CommandMenu.format,
        group: 'Symbole',
        order: 40 + i,
        keywords: 'icon marker symbol markierung',
        shortcuts: [SingleActivator(_digitKeys[i], control: true)],
        isEnabled: (c) => c.hasSelection,
        run: (c) => toggleIconExclusive(c.doc!, StockIcons.quickKeys[i]),
      ),
    AreoleCommand(
      id: 'insert.icons',
      label: 'Symbole…',
      menu: CommandMenu.insert,
      icon: Icons.emoji_flags_outlined,
      group: 'Markierungen',
      order: 70,
      inContextMenu: true,
      keywords: 'markierungen marker flagge symbol icon legende',
      isEnabled: (c) => c.doc != null && !c.workspace.showingStart,
      run: (c) => c.workspace.sidebarPanel = SidebarPanels.markers,
    ),
    AreoleCommand(
      id: 'insert.customIcon',
      label: 'Eigenes Symbol …',
      menu: CommandMenu.insert,
      icon: Icons.add_photo_alternate_outlined,
      group: 'Markierungen',
      order: 71,
      keywords: 'eigenes symbol bild icon benutzerdefiniert markierung',
      description: 'Bilddatei als Symbol in die Markierungsliste (und an die Auswahl)',
      isEnabled: (c) => c.doc != null && !c.workspace.showingStart,
      run: (c) => pickCustomIcon(c.doc!, c.toast),
    ),
  ]);
  CanvasHooks.onMarkerMenu = showMarkerMenu;
}
