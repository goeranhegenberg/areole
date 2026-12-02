// Anmeldung des Abhak-Modus „Packen": Befehle (Befehlsleiste, Menü
// Aufgaben, Palette) und die Ebene über der Map-Fläche.

import 'package:flutter/material.dart';

import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'packing_mode.dart';
import 'packing_view.dart';

bool _active(CommandContext c) =>
    c.hasDoc && (PackingMode.peek(c.tab)?.active ?? false);

void registerPackingFeature(Workspace ws) {
  ws.canvasOverlays.add(packingOverlay);
  ws.commands.registerAll([
    AreoleCommand(
      id: 'packing.toggle',
      label: 'Abhak-Modus „Packen"',
      menu: CommandMenu.tasks,
      icon: Icons.backpack_outlined,
      group: 'Packen',
      order: 1,
      keywords: 'packen packliste checkliste abhaken haken modus',
      description: 'Tippen auf einen Zweig hakt ihn ab (0 ↔ 100 %).',
      isEnabled: (c) => c.hasDoc,
      isChecked: _active,
      run: (c) {
        final mode = PackingMode.of(c.tab!);
        setPackingActive(c, mode, !mode.active);
      },
    ),
    AreoleCommand(
      id: 'packing.onlyOpen',
      label: 'Nur Offenes zeigen',
      menu: CommandMenu.tasks,
      group: 'Packen',
      order: 2,
      keywords: 'packen filter erledigt ausblenden',
      isEnabled: _active,
      isChecked: (c) => PackingMode.peek(c.tab)?.onlyOpen ?? false,
      run: (c) {
        final mode = PackingMode.of(c.tab!);
        mode.onlyOpen = !mode.onlyOpen;
        c.workspace.refresh();
      },
    ),
    AreoleCommand(
      id: 'packing.list',
      label: 'Als Checkliste zeigen',
      menu: CommandMenu.tasks,
      group: 'Packen',
      order: 3,
      keywords: 'packen liste',
      isEnabled: _active,
      isChecked: (c) => PackingMode.peek(c.tab)?.listView ?? false,
      run: (c) {
        final mode = PackingMode.of(c.tab!);
        mode.listView = !mode.listView;
        c.workspace.refresh();
      },
    ),
    AreoleCommand(
      id: 'packing.reset',
      label: 'Alle Haken zurücksetzen…',
      menu: CommandMenu.tasks,
      icon: Icons.restart_alt_rounded,
      group: 'Packen',
      order: 4,
      keywords: 'packen zurücksetzen neue reise haken',
      isEnabled: (c) => c.hasDoc,
      run: (c) => confirmResetAll(c.context, c, PackingMode.of(c.tab!)),
    ),
  ]);
}
