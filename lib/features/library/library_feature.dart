// Anmeldung der Map-Teile-Bibliothek: Befehle (Einfügen → Map-Teile,
// „Als Map-Teil speichern" im Kontextmenü) und der schwebende Bereich.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'library_view.dart';

void registerLibraryFeature(Workspace ws) {
  ws.canvasOverlays.add(libraryOverlay);
  ws.commands.registerAll([
    AreoleCommand(
      id: 'library.toggle',
      label: 'Map-Teile …',
      menu: CommandMenu.insert,
      group: 'Zweig',
      icon: Icons.widgets_outlined,
      order: 280,
      keywords: 'map parts bibliothek baustein vorlage teil einfügen',
      // Referenz: „Map Part hinzufügen“ öffnet den Aufgabenbereich.
      shortcuts: [
        const SingleActivator(LogicalKeyboardKey.keyN, control: true, shift: true),
      ],
      description: 'Bibliothek wiederverwendbarer Zweige (eigene und '
          'installierte Map-Teile) – klicken oder auf die Map ziehen.',
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => LibraryState.instance.open,
      run: (c) {
        LibraryState.instance.toggle();
        c.workspace.refresh();
      },
    ),
    AreoleCommand(
      id: 'library.saveTopic',
      label: 'Als Map-Teil speichern …',
      menu: CommandMenu.insert,
      group: 'Zweig',
      icon: Icons.bookmark_add_outlined,
      order: 281,
      inContextMenu: true,
      keywords: 'map part bibliothek speichern wiederverwenden',
      isEnabled: (c) => c.hasPrimary,
      run: saveSelectionAsPart,
    ),
  ]);
}
