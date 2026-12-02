// Befehle „Auswählen" wie Referenz 17 (Erweitert → Zweige bearbeiten →
// Auswählen): Zweige derselben Ebene, Auswahl umkehren, Spezialauswahl, Power-Auswahl. Aufruf aus
// `registerViewFeatures` (views/register_views.dart).

import 'package:flutter/material.dart';

import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'select_actions.dart';
import 'select_dialogs.dart';

void registerSelectFeature(Workspace ws) {
  ws.commands.registerAll([
    AreoleCommand(
      id: 'edit.selectSameLevel',
      label: 'Zweige derselben Ebene auswählen',
      menu: CommandMenu.edit,
      group: 'Auswählen',
      order: 89,
      keywords: 'nebenzweige ebene gleiche stufe',
      isEnabled: (c) => c.hasSelection,
      run: (c) => selectSameLevel(c.doc!),
    ),
    AreoleCommand(
      id: 'edit.invertSelection',
      label: 'Auswahl umkehren',
      menu: CommandMenu.edit,
      group: 'Auswählen',
      icon: Icons.flip_rounded,
      order: 90,
      keywords: 'invertieren alle anderen',
      isEnabled: (c) => c.hasDoc,
      run: (c) => invertSelection(c.doc!),
    ),
    AreoleCommand(
      id: 'edit.specialSelect',
      label: 'Spezialauswahl …',
      menu: CommandMenu.edit,
      group: 'Auswählen',
      order: 91,
      keywords: 'nach typ anmerkungen freie standardzweige',
      isEnabled: (c) => c.hasDoc,
      run: (c) async {
        final n = await showSpecialSelect(c.context, c.doc!);
        if (n != null) c.toast(_count(n));
      },
    ),
    AreoleCommand(
      id: 'edit.powerSelect',
      label: 'Power-Auswahl …',
      menu: CommandMenu.edit,
      group: 'Auswählen',
      icon: Icons.checklist_rounded,
      order: 92,
      keywords:
          'auswählen nach eigenschaften markierung symbol priorität '
          'gespeicherte abfrage',
      isEnabled: (c) => c.hasDoc,
      run: (c) async {
        final n = await showPowerSelect(c.context, c.doc!);
        if (n != null) c.toast(_count(n));
      },
    ),
  ]);
}

String _count(int n) => n == 1 ? '1 Zweig ausgewählt' : '$n Zweige ausgewählt';
