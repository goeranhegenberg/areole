// Anmeldung des Brainstorming-Modus: Befehl (Ansicht und Einfügen, Palette)
// und die Ebene über der Map-Fläche.

import 'package:flutter/material.dart';

import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'brainstorm_mode.dart';
import 'brainstorm_view.dart';

bool _active(CommandContext c) =>
    c.hasDoc && (BrainstormMode.peek(c.tab)?.active ?? false);

void registerBrainstormFeature(Workspace ws) {
  ws.canvasOverlays.add(brainstormOverlay);
  ws.commands.registerAll([
    AreoleCommand(
      id: 'brainstorm.toggle',
      label: 'Brainstorming',
      menu: CommandMenu.view,
      icon: Icons.lightbulb_outline_rounded,
      group: 'Modi',
      order: 5,
      keywords: 'brainstorm ideen sammeln ideenwolke timer kreativ',
      description: 'Ideen schnell eintippen; sie sammeln sich als freie '
          'Anmerkungen und lassen sich auf Zweige ziehen.',
      isEnabled: (c) => c.hasDoc,
      isChecked: _active,
      run: (c) {
        final mode = BrainstormMode.of(c.tab!);
        mode.active ? mode.stop() : mode.start();
        c.workspace.refresh();
      },
    ),
    AreoleCommand(
      id: 'brainstorm.toMain',
      label: 'Ideengruppen als Hauptzweige',
      menu: CommandMenu.insert,
      group: 'Brainstorming',
      order: 300,
      inMenu: false,
      keywords: 'brainstorm kategorisieren gruppen',
      isEnabled: (c) =>
          c.hasDoc && BrainstormMode.of(c.tab!).groups.isNotEmpty,
      run: (c) => BrainstormMode.of(c.tab!).groupsToMainTopics(),
    ),
  ]);
}
