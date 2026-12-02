// Grundbefehle der App mit den Tastenkürzeln der Referenz.
//
// Quelle der Kürzel: docs/referenz/referenzprogramm.md §6 (CHM der Referenz
// 17 deutsch). Begriffe der Referenz: Hauptthema, Hauptzweig, Unterzweig,
// Nebenzweig, Anmerkung, freie Anmerkung, Verbindung, Umrandung.
// Abweichungen bewusst:
//  * Befehlspalette = Strg+Umschalt+P (Strg+K bleibt frei für „Link einfügen").
//  * Zusätzlich: Alt+0…4 = Fortschritt 0/25/50/75/100 %, Strg+Alt+K =
//    Abhaken (Areole-Ergänzungen ohne Gegenstück in der Referenz).
//  * Tab = Unterzweig (Konzept §2); die Referenz springt mit Tab zum nächsten
//    Zweig – das bleibt „Nächster Zweig“ in der Palette.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/icons/stock_icons.dart';
import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../../document/outline_text.dart';
import '../../layout/map_layout.dart';
import '../../layout/navigation.dart';
import '../../model/mind_map.dart';
import 'command_palette.dart';
import 'commands.dart';
import 'workspace.dart';

typedef _K = LogicalKeyboardKey;

const _digits = [
  _K.digit0,
  _K.digit1,
  _K.digit2,
  _K.digit3,
  _K.digit4,
  _K.digit5,
  _K.digit6,
  _K.digit7,
  _K.digit8,
  _K.digit9,
];

SingleActivator _key(
  LogicalKeyboardKey k, {
  bool ctrl = false,
  bool shift = false,
  bool alt = false,
}) => SingleActivator(k, control: ctrl, shift: shift, alt: alt);

/// Bezeichnungen der Layouts (auch für Statusleiste und Menüs).
const layoutLabels = <TopicLayout, String>{
  TopicLayout.map: 'Map',
  TopicLayout.right: 'Rechts',
  TopicLayout.left: 'Links',
  TopicLayout.treeRight: 'Baum rechts',
  TopicLayout.treeLeft: 'Baum links',
  TopicLayout.orgChartDown: 'Organigramm abwärts',
  TopicLayout.orgChartUp: 'Organigramm aufwärts',
  TopicLayout.timeline: 'Zeitleiste',
};

const layoutIcons = <TopicLayout, IconData>{
  TopicLayout.map: Icons.hub_outlined,
  TopicLayout.right: Icons.east_rounded,
  TopicLayout.left: Icons.west_rounded,
  TopicLayout.treeRight: Icons.account_tree_outlined,
  TopicLayout.treeLeft: Icons.account_tree_outlined,
  TopicLayout.orgChartDown: Icons.lan_outlined,
  TopicLayout.orgChartUp: Icons.lan_outlined,
  TopicLayout.timeline: Icons.timeline_rounded,
};

void registerCoreCommands(Workspace ws) {
  final cmds = <AreoleCommand>[
    // ---------------------------------------------------------- Datei
    AreoleCommand(
      id: 'file.new',
      label: 'Neue Map',
      menu: CommandMenu.file,
      icon: Icons.add_rounded,
      order: 10,
      scope: CommandScope.global,
      shortcuts: [_key(_K.keyN, ctrl: true)],
      run: (c) => c.workspace.newMap(),
    ),
    AreoleCommand(
      id: 'file.open',
      label: 'Öffnen …',
      menu: CommandMenu.file,
      icon: Icons.folder_open_rounded,
      order: 20,
      scope: CommandScope.global,
      shortcuts: [
        _key(_K.keyO, ctrl: true),
        _key(_K.f12, ctrl: true),
        // Referenz: „Suche nach Map“ (Durchsuchen).
        _key(_K.keyF, ctrl: true, alt: true, shift: true),
      ],
      run: (c) => openFileDialog(c.workspace),
    ),
    AreoleCommand(
      id: 'file.sample',
      label: 'Beispiel-Map öffnen',
      menu: CommandMenu.file,
      icon: Icons.luggage_outlined,
      order: 25,
      keywords: 'packliste winter schweden demo',
      run: (c) => c.workspace.openSample(),
      scope: CommandScope.global,
    ),
    AreoleCommand(
      id: 'file.save',
      label: 'Speichern',
      menu: CommandMenu.file,
      icon: Icons.save_outlined,
      order: 30,
      scope: CommandScope.global,
      shortcuts: [_key(_K.keyS, ctrl: true), _key(_K.f12, shift: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => saveCurrent(c, saveAs: false),
    ),
    AreoleCommand(
      id: 'file.saveAs',
      label: 'Speichern unter …',
      menu: CommandMenu.file,
      order: 40,
      scope: CommandScope.global,
      shortcuts: [_key(_K.f12)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => saveCurrent(c, saveAs: true),
    ),
    AreoleCommand(
      id: 'file.close',
      label: 'Map schließen',
      menu: CommandMenu.file,
      icon: Icons.close_rounded,
      order: 50,
      scope: CommandScope.global,
      shortcuts: [
        _key(_K.keyW, ctrl: true),
        _key(_K.f4, ctrl: true, shift: true),
      ],
      isEnabled: (c) => c.hasDoc,
      run: (c) => closeTabWithConfirm(c, c.workspace.activeIndex),
    ),
    AreoleCommand(
      id: 'file.start',
      label: 'Startseite',
      menu: CommandMenu.file,
      icon: Icons.home_outlined,
      order: 60,
      scope: CommandScope.global,
      run: (c) => c.workspace.showStart(),
    ),

    // ---------------------------------------------------------- Bearbeiten
    AreoleCommand(
      id: 'edit.undo',
      label: 'Rückgängig',
      menu: CommandMenu.edit,
      icon: Icons.undo_rounded,
      order: 10,
      shortcuts: [_key(_K.keyZ, ctrl: true), _key(_K.backspace, alt: true)],
      isEnabled: (c) => c.hasDoc && c.doc!.canUndo,
      run: (c) => c.doc!.undo(),
    ),
    AreoleCommand(
      id: 'edit.redo',
      label: 'Wiederholen',
      menu: CommandMenu.edit,
      icon: Icons.redo_rounded,
      order: 20,
      shortcuts: [
        _key(_K.keyY, ctrl: true),
        _key(_K.keyZ, ctrl: true, shift: true),
      ],
      isEnabled: (c) => c.hasDoc && c.doc!.canRedo,
      run: (c) => c.doc!.redo(),
    ),
    AreoleCommand(
      id: 'edit.cut',
      label: 'Ausschneiden',
      menu: CommandMenu.edit,
      icon: Icons.content_cut_rounded,
      order: 30,
      inContextMenu: true,
      shortcuts: [_key(_K.keyX, ctrl: true), _key(_K.delete, shift: true)],
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => c.doc!.cutSelection(),
    ),
    AreoleCommand(
      id: 'edit.copy',
      label: 'Kopieren',
      menu: CommandMenu.edit,
      icon: Icons.content_copy_rounded,
      order: 40,
      inContextMenu: true,
      shortcuts: [_key(_K.keyC, ctrl: true), _key(_K.insert, ctrl: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.copySelection(),
    ),
    AreoleCommand(
      id: 'edit.paste',
      label: 'Einfügen',
      menu: CommandMenu.edit,
      icon: Icons.content_paste_rounded,
      order: 50,
      inContextMenu: true,
      shortcuts: [_key(_K.keyV, ctrl: true), _key(_K.insert, shift: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.paste(),
    ),
    AreoleCommand(
      id: 'edit.delete',
      label: 'Löschen',
      menu: CommandMenu.edit,
      icon: Icons.delete_outline_rounded,
      order: 60,
      inContextMenu: true,
      shortcuts: [_key(_K.delete)],
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => c.doc!.deleteSelection(),
    ),
    AreoleCommand(
      id: 'edit.deleteKeepChildren',
      label: 'Nur Zweig löschen (Unterzweige behalten)',
      menu: CommandMenu.edit,
      order: 65,
      shortcuts: [_key(_K.delete, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => c.doc!.deleteKeepChildren(),
    ),
    AreoleCommand(
      id: 'edit.rename',
      label: 'Text bearbeiten',
      menu: CommandMenu.edit,
      icon: Icons.edit_outlined,
      order: 70,
      inContextMenu: true,
      shortcuts: [_key(_K.f2)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.beginEdit(c.doc!.primaryId!),
    ),
    AreoleCommand(
      id: 'edit.selectAll',
      label: 'Alles auswählen',
      menu: CommandMenu.edit,
      order: 80,
      shortcuts: [_key(_K.keyA, ctrl: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.selectAll(),
    ),
    AreoleCommand(
      id: 'edit.selectSiblings',
      label: 'Alle Nebenzweige auswählen',
      menu: CommandMenu.edit,
      order: 85,
      shortcuts: [_key(_K.keyA, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.selectSiblings(),
    ),
    AreoleCommand(
      id: 'edit.escape',
      label: 'Auswahl aufheben',
      menu: CommandMenu.edit,
      order: 90,
      inPalette: false,
      shortcuts: [_key(_K.escape)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.clearSelection(),
    ),
    AreoleCommand(
      id: 'edit.moveUp',
      label: 'Nach oben verschieben',
      menu: CommandMenu.edit,
      order: 100,
      shortcuts: [_key(_K.arrowUp, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => c.doc!.moveWithinSiblings(-1),
    ),
    AreoleCommand(
      id: 'edit.moveDown',
      label: 'Nach unten verschieben',
      menu: CommandMenu.edit,
      order: 101,
      shortcuts: [_key(_K.arrowDown, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => c.doc!.moveWithinSiblings(1),
    ),
    AreoleCommand(
      id: 'edit.moveTop',
      label: 'An den Anfang verschieben',
      menu: CommandMenu.edit,
      order: 102,
      shortcuts: [_key(_K.home, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => c.doc!.moveWithinSiblings(-1, toEnd: true),
    ),
    AreoleCommand(
      id: 'edit.moveBottom',
      label: 'Ans Ende verschieben',
      menu: CommandMenu.edit,
      order: 103,
      shortcuts: [_key(_K.end, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => c.doc!.moveWithinSiblings(1, toEnd: true),
    ),

    // ---------------------------------------------------------- Einfügen
    AreoleCommand(
      id: 'insert.subtopic',
      label: 'Unterzweig',
      menu: CommandMenu.insert,
      icon: Icons.subdirectory_arrow_right_rounded,
      order: 10,
      inContextMenu: true,
      keywords: 'kind neu',
      shortcuts: [_key(_K.insert), _key(_K.tab), _key(_K.enter, ctrl: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.insertSubtopic(),
    ),
    AreoleCommand(
      id: 'insert.sibling',
      label: 'Zweig (Nebenzweig)',
      menu: CommandMenu.insert,
      icon: Icons.playlist_add_rounded,
      order: 20,
      inContextMenu: true,
      keywords: 'neu geschwister',
      shortcuts: [_key(_K.enter), _key(_K.numpadEnter)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.insertSibling(),
    ),
    AreoleCommand(
      id: 'insert.siblingBefore',
      label: 'Zweig davor',
      menu: CommandMenu.insert,
      order: 25,
      shortcuts: [_key(_K.enter, shift: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.insertSibling(before: true),
    ),
    AreoleCommand(
      id: 'insert.parent',
      label: 'Übergeordneter Zweig',
      menu: CommandMenu.insert,
      icon: Icons.north_west_rounded,
      order: 30,
      inContextMenu: true,
      shortcuts: [_key(_K.insert, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => c.doc!.insertParent(),
    ),
    AreoleCommand(
      id: 'insert.callout',
      label: 'Anmerkung (Callout)',
      menu: CommandMenu.insert,
      icon: Icons.chat_bubble_outline_rounded,
      order: 40,
      shortcuts: [_key(_K.enter, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.insertCallout(),
    ),
    AreoleCommand(
      id: 'insert.floating',
      label: 'Freie Anmerkung',
      menu: CommandMenu.insert,
      icon: Icons.crop_square_rounded,
      order: 50,
      keywords: 'floating',
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        final cv = c.canvas!;
        final vp = cv.viewport;
        final center = vp.toMap(
          Offset(vp.size.width * 0.5, vp.size.height * 0.2),
        );
        c.doc!.insertFloatingTopic(offsetMm: center * cv.mmPerPx);
      },
    ),
    AreoleCommand(
      id: 'insert.relationship',
      label: 'Verbindung (zwei ausgewählte Zweige)',
      menu: CommandMenu.insert,
      icon: Icons.moving_rounded,
      order: 60,
      keywords: 'pfeil relationship verbindung',
      isEnabled: (c) => c.hasDoc && c.doc!.selection.length == 2,
      run: (c) =>
          c.doc!.addRelationship(c.doc!.selection[0], c.doc!.selection[1]),
    ),
    AreoleCommand(
      id: 'insert.boundary',
      label: 'Umrandung',
      menu: CommandMenu.insert,
      icon: Icons.highlight_alt_rounded,
      order: 70,
      inContextMenu: true,
      keywords: 'boundary',
      shortcuts: [_key(_K.keyB, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.toggleBoundary(),
    ),

    // ---------------------------------------------------------- Format
    for (final e in layoutLabels.entries)
      AreoleCommand(
        id: 'format.layout.${e.key.name}',
        label: e.value,
        menu: CommandMenu.format,
        group: 'Layout',
        icon: layoutIcons[e.key],
        order: 10 + e.key.index,
        keywords: 'layout anordnung',
        isEnabled: (c) => c.hasDoc,
        isChecked: (c) {
          if (!c.hasDoc) return false;
          final d = c.doc!;
          final t = d.primary ?? d.map.root;
          final l = t.layout == TopicLayout.inherit && d.isRoot(t)
              ? TopicLayout.map
              : t.layout;
          return l == e.key;
        },
        run: (c) => c.doc!.setLayout(e.key),
      ),
    for (var i = 0; i < StockIcons.quickKeys.length; i++)
      AreoleCommand(
        id: 'format.icon.${i + 1}',
        label:
            StockIcons.info(StockIcons.quickKeys[i])?.label ??
            'Symbol ${i + 1}',
        menu: CommandMenu.format,
        group: 'Symbole',
        order: 40 + i,
        keywords: 'icon marker',
        shortcuts: [_key(_digits[i + 1], ctrl: true)],
        isEnabled: (c) => c.hasSelection,
        run: (c) => c.doc!.toggleIcon(StockIcons.quickKeys[i]),
      ),
    AreoleCommand(
      id: 'format.icons.clear',
      label: 'Alle Symbole entfernen',
      menu: CommandMenu.format,
      group: 'Symbole',
      order: 60,
      shortcuts: [_key(_K.digit0, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.clearIcons(),
    ),

    // ---------------------------------------------------------- Aufgaben
    for (final (i, pct) in const [(0, 0), (1, 25), (2, 50), (3, 75), (4, 100)])
      AreoleCommand(
        id: 'task.progress.$pct',
        label: 'Fortschritt $pct %',
        menu: CommandMenu.tasks,
        group: 'Fortschritt',
        order: 10 + i,
        keywords: 'erledigt gepackt prozent',
        shortcuts: [_key(_digits[i], alt: true)],
        isEnabled: (c) => c.hasSelection,
        run: (c) => c.doc!.setProgress(pct),
      ),
    AreoleCommand(
      id: 'task.progress.clear',
      label: 'Fortschritt entfernen',
      menu: CommandMenu.tasks,
      group: 'Fortschritt',
      order: 16,
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.setProgress(null),
    ),
    AreoleCommand(
      id: 'task.toggleDone',
      label: 'Abhaken (0 ↔ 100 %)',
      menu: CommandMenu.tasks,
      group: 'Fortschritt',
      icon: Icons.check_circle_outline_rounded,
      order: 17,
      inContextMenu: true,
      keywords: 'packen erledigt',
      // Strg+Umschalt+Leertaste ist in der Referenz „Format übertragen“.
      shortcuts: [_key(_K.keyK, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) {
        final d = c.doc!;
        final allDone = d.selectedTopics.every(
          (t) => (t.task.percentage ?? 0) >= 100,
        );
        d.setProgress(allDone ? 0 : 100);
      },
    ),
    for (var p = 1; p <= 9; p++)
      AreoleCommand(
        id: 'task.priority.$p',
        label: 'Priorität $p',
        menu: CommandMenu.tasks,
        group: 'Priorität',
        order: 20 + p,
        keywords: 'prio wichtig',
        shortcuts: [_key(_digits[p], ctrl: true, shift: true)],
        isEnabled: (c) => c.hasSelection,
        run: (c) => c.doc!.setPriority(p),
      ),
    AreoleCommand(
      id: 'task.priority.clear',
      label: 'Priorität entfernen',
      menu: CommandMenu.tasks,
      group: 'Priorität',
      order: 30,
      shortcuts: [_key(_K.digit0, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.setPriority(null),
    ),

    // ---------------------------------------------------------- Ansicht
    AreoleCommand(
      id: 'view.palette',
      label: 'Befehlspalette',
      menu: CommandMenu.view,
      icon: Icons.search_rounded,
      order: 1,
      inPalette: false,
      scope: CommandScope.global,
      shortcuts: [_key(_K.keyP, ctrl: true, shift: true)],
      run: (c) => showCommandPalette(c),
    ),
    AreoleCommand(
      id: 'view.zoomIn',
      label: 'Vergrößern',
      menu: CommandMenu.view,
      group: 'Zoom',
      icon: Icons.zoom_in_rounded,
      order: 10,
      shortcuts: [
        _key(_K.equal, ctrl: true),
        _key(_K.add, ctrl: true),
        _key(_K.numpadAdd, ctrl: true),
        _key(_K.bracketRight, ctrl: true),
      ],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.canvas!.zoomIn(),
    ),
    AreoleCommand(
      id: 'view.zoomOut',
      label: 'Verkleinern',
      menu: CommandMenu.view,
      group: 'Zoom',
      icon: Icons.zoom_out_rounded,
      order: 11,
      shortcuts: [
        _key(_K.minus, ctrl: true),
        _key(_K.numpadSubtract, ctrl: true),
      ],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.canvas!.zoomOut(),
    ),
    AreoleCommand(
      id: 'view.fit',
      label: 'Einpassen',
      menu: CommandMenu.view,
      group: 'Zoom',
      icon: Icons.fit_screen_rounded,
      order: 12,
      shortcuts: [_key(_K.f5, ctrl: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.canvas!.fitToView(),
    ),
    AreoleCommand(
      id: 'view.zoom100',
      label: 'Originalgröße (100 %)',
      shortcuts: [_key(_K.digit0, ctrl: true)],
      menu: CommandMenu.view,
      group: 'Zoom',
      order: 13,
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.canvas!.zoomReset(),
    ),
    AreoleCommand(
      id: 'view.toggleCollapse',
      label: 'Ein-/Ausklappen',
      menu: CommandMenu.view,
      group: 'Ebenen',
      icon: Icons.unfold_less_rounded,
      order: 20,
      inContextMenu: true,
      shortcuts: [_key(_K.numpadSubtract), _key(_K.numpadAdd)],
      isEnabled: (c) => c.hasSelection && c.doc!.primary!.children.isNotEmpty,
      run: (c) => c.doc!.toggleCollapsed(c.doc!.primaryId!),
    ),
    AreoleCommand(
      id: 'view.collapseTopic',
      label: 'Zweig reduzieren',
      menu: CommandMenu.view,
      group: 'Ebenen',
      order: 21,
      shortcuts: [
        _key(_K.digit0, alt: true, shift: true),
        _key(_K.minus, alt: true, shift: true),
      ],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.setCollapsed(c.doc!.primaryId!, true),
    ),
    AreoleCommand(
      id: 'view.nextLevel',
      label: 'Nächste Detailebene',
      menu: CommandMenu.view,
      group: 'Ebenen',
      order: 22,
      shortcuts: [_key(_K.keyD, ctrl: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.showNextLevel(),
    ),
    for (var n = 1; n <= 9; n++)
      AreoleCommand(
        id: 'view.levels.$n',
        label: n == 1 ? '1 Ebene anzeigen' : '$n Ebenen anzeigen',
        menu: CommandMenu.view,
        group: 'Ebenen',
        order: 30 + n,
        inMenu: n <= 4,
        keywords: 'einklappen ausklappen ebenen',
        shortcuts: [_key(_digits[n], alt: true, shift: true)],
        isEnabled: (c) => c.hasDoc,
        run: (c) => c.doc!.showLevels(n),
      ),
    AreoleCommand(
      id: 'view.levels.all',
      label: 'Alle Ebenen anzeigen',
      menu: CommandMenu.view,
      group: 'Ebenen',
      icon: Icons.unfold_more_rounded,
      order: 40,
      shortcuts: [
        _key(_K.period, alt: true, shift: true),
        _key(_K.keyA, alt: true, shift: true),
      ],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.expandAll(),
    ),
    AreoleCommand(
      id: 'view.sidebar',
      label: 'Seitenleiste',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.view_sidebar_outlined,
      order: 50,
      scope: CommandScope.global,
      shortcuts: [_key(_K.f1, ctrl: true, shift: true)],
      isChecked: (c) => c.workspace.sidebarOpen,
      run: (c) => c.workspace.sidebarOpen = !c.workspace.sidebarOpen,
    ),
    AreoleCommand(
      id: 'view.dark',
      label: 'Dunkelmodus',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.dark_mode_outlined,
      order: 51,
      scope: CommandScope.global,
      isChecked: (c) => Theme.of(c.context).brightness == Brightness.dark,
      run: (c) => c.workspace.themeMode =
          Theme.of(c.context).brightness == Brightness.dark
          ? ThemeMode.light
          : ThemeMode.dark,
    ),
    AreoleCommand(
      id: 'view.grid',
      label: 'Punktraster',
      menu: CommandMenu.view,
      group: 'Fenster',
      order: 52,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => c.canvas?.showGrid ?? true,
      run: (c) {
        final cv = c.canvas!;
        cv.showGrid = !cv.showGrid;
        cv.viewport.panBy(const Offset(0.001, 0));
      },
    ),
    AreoleCommand(
      id: 'view.sprout',
      label: 'Austreiben-Animation',
      menu: CommandMenu.view,
      group: 'Fenster',
      order: 53,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => c.canvas?.sproutEnabled ?? true,
      run: (c) => c.canvas!.sproutEnabled = !c.canvas!.sproutEnabled,
    ),
    AreoleCommand(
      id: 'view.nextTab',
      label: 'Nächste Map',
      menu: CommandMenu.view,
      group: 'Fenster',
      order: 60,
      scope: CommandScope.global,
      shortcuts: [_key(_K.tab, ctrl: true), _key(_K.f6, ctrl: true)],
      isEnabled: (c) => c.workspace.tabs.length > 1,
      run: (c) => c.workspace.cycleTab(1),
    ),
    AreoleCommand(
      id: 'view.prevTab',
      label: 'Vorige Map',
      menu: CommandMenu.view,
      group: 'Fenster',
      order: 61,
      scope: CommandScope.global,
      shortcuts: [
        _key(_K.tab, ctrl: true, shift: true),
        _key(_K.f6, ctrl: true, shift: true),
      ],
      isEnabled: (c) => c.workspace.tabs.length > 1,
      run: (c) => c.workspace.cycleTab(-1),
    ),

    // ---------------------------------------------------------- Navigation
    for (final (key, dir, label) in const [
      (_K.arrowUp, NavDirection.up, 'oben'),
      (_K.arrowDown, NavDirection.down, 'unten'),
      (_K.arrowLeft, NavDirection.left, 'links'),
      (_K.arrowRight, NavDirection.right, 'rechts'),
    ]) ...[
      AreoleCommand(
        id: 'nav.${dir.name}',
        label: 'Zweig $label wählen',
        menu: CommandMenu.navigate,
        inPalette: false,
        shortcuts: [_key(key)],
        isEnabled: (c) => c.hasDoc,
        run: (c) => _navigate(c, dir, extend: false),
      ),
      AreoleCommand(
        id: 'nav.${dir.name}.extend',
        label: 'Auswahl nach $label erweitern',
        menu: CommandMenu.navigate,
        inPalette: false,
        shortcuts: [_key(key, shift: true)],
        isEnabled: (c) => c.hasDoc,
        run: (c) => _navigate(c, dir, extend: true),
      ),
    ],
    AreoleCommand(
      id: 'nav.firstSibling',
      label: 'Oberster Nebenzweig',
      menu: CommandMenu.navigate,
      inPalette: false,
      shortcuts: [_key(_K.home)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => _siblingEdge(c, first: true),
    ),
    AreoleCommand(
      id: 'nav.lastSibling',
      label: 'Unterster Nebenzweig',
      menu: CommandMenu.navigate,
      inPalette: false,
      shortcuts: [_key(_K.end)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => _siblingEdge(c, first: false),
    ),
    AreoleCommand(
      id: 'nav.root',
      label: 'Hauptthema wählen',
      menu: CommandMenu.navigate,
      shortcuts: [_key(_K.home, ctrl: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.select(c.doc!.map.root.id),
    ),

    // ---------------------------------------------------------- Ergänzungen nach der Referenz
    AreoleCommand(
      id: 'view.centerTopic',
      label: 'Objekt zentrieren',
      menu: CommandMenu.view,
      group: 'Zoom',
      order: 15,
      shortcuts: [_key(_K.f3, alt: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.canvas!.centerOnTopic(c.doc!.primaryId!),
    ),
    AreoleCommand(
      id: 'view.collapseMap',
      label: 'Map reduzieren',
      menu: CommandMenu.view,
      group: 'Ebenen',
      order: 23,
      shortcuts: [_key(_K.f3, ctrl: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        c.doc!.showLevels(1);
        c.canvas!.fitToView();
      },
    ),
    AreoleCommand(
      id: 'view.collapseBranch',
      label: 'Gesamten Zweig reduzieren',
      menu: CommandMenu.view,
      group: 'Ebenen',
      order: 24,
      shortcuts: [_key(_K.comma, alt: true, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.setCollapsedDeep(c.doc!.primaryId!, true),
    ),
    AreoleCommand(
      id: 'format.balance',
      label: 'Map ausgleichen',
      menu: CommandMenu.format,
      group: 'Layout',
      order: 30,
      shortcuts: [_key(_K.keyB, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.doc!.balanceMap(),
    ),
    for (final (i, what, label, keys) in [
      (
        0,
        FontToggle.bold,
        'Fett',
        [_key(_K.keyB, ctrl: true), _key(_K.keyF, ctrl: true, shift: true)],
      ),
      (
        1,
        FontToggle.italic,
        'Kursiv',
        [_key(_K.keyI, ctrl: true), _key(_K.keyK, ctrl: true, shift: true)],
      ),
      (
        2,
        FontToggle.underline,
        'Unterstrichen',
        [_key(_K.keyU, ctrl: true), _key(_K.keyU, ctrl: true, shift: true)],
      ),
      (
        3,
        FontToggle.strikethrough,
        'Durchgestrichen',
        [_key(_K.keyS, ctrl: true, shift: true)],
      ),
    ])
      AreoleCommand(
        id: 'format.font.${what.name}',
        label: label,
        menu: CommandMenu.format,
        group: 'Schrift',
        order: 70 + i,
        shortcuts: keys,
        isEnabled: (c) => c.hasSelection,
        run: (c) => c.doc!.toggleFont(what),
      ),
    AreoleCommand(
      id: 'format.clear',
      label: 'Formatierung löschen',
      menu: CommandMenu.format,
      group: 'Schrift',
      order: 75,
      shortcuts: [_key(_K.space, ctrl: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.clearFormatting(),
    ),
    AreoleCommand(
      id: 'task.progress.next',
      label: 'Nächstes Status-Symbol',
      menu: CommandMenu.tasks,
      group: 'Fortschritt',
      order: 18,
      shortcuts: [_key(_K.keyP, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.cycleProgress(),
    ),
    AreoleCommand(
      id: 'task.progress.prev',
      label: 'Voriges Status-Symbol',
      menu: CommandMenu.tasks,
      group: 'Fortschritt',
      order: 19,
      shortcuts: [_key(_K.keyP, ctrl: true, alt: true, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.cycleProgress(forward: false),
    ),
    AreoleCommand(
      id: 'nav.next',
      label: 'Nächster Zweig',
      menu: CommandMenu.navigate,
      inPalette: true,
      // Tab ist laut Konzept „Unterzweig"; Weiterspringen per Palette.
      isEnabled: (c) => c.hasDoc,
      run: (c) => stepDocumentOrder(c, 1),
    ),
    AreoleCommand(
      id: 'nav.prev',
      label: 'Vorheriger Zweig',
      menu: CommandMenu.navigate,
      inPalette: true,
      // Referenz: Umschalt+Tab (Tab bleibt laut Konzept „Unterzweig“).
      shortcuts: [_key(_K.tab, shift: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => stepDocumentOrder(c, -1),
    ),
    AreoleCommand(
      id: 'nav.parent',
      label: 'Übergeordneten Zweig auswählen',
      menu: CommandMenu.navigate,
      shortcuts: [_key(_K.backspace, ctrl: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.selectParent(),
    ),
    AreoleCommand(
      id: 'edit.selectBelow',
      label: 'Nebenzweige unterhalb auswählen',
      menu: CommandMenu.edit,
      order: 86,
      shortcuts: [_key(_K.end, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.selectSiblingsFrom(below: true),
    ),
    AreoleCommand(
      id: 'edit.selectAbove',
      label: 'Nebenzweige oberhalb auswählen',
      menu: CommandMenu.edit,
      order: 87,
      shortcuts: [_key(_K.home, shift: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.doc!.selectSiblingsFrom(below: false),
    ),

    // ---------------------------------------------------------- Export
    AreoleCommand(
      id: 'export.outlineText',
      label: 'Als Gliederungstext kopieren',
      menu: CommandMenu.export,
      icon: Icons.notes_rounded,
      order: 10,
      keywords: 'text zwischenablage outline',
      isEnabled: (c) => c.hasDoc,
      run: (c) async {
        final d = c.doc!;
        final text = topicsToOutline([d.map.root]);
        await Clipboard.setData(ClipboardData(text: text));
        c.toast(
          'Gliederung (${d.topicCount} Themen) in die Zwischenablage kopiert.',
        );
      },
    ),
    for (final (i, label) in const [
      (0, 'Bild (PNG)'),
      (1, 'PDF'),
      (2, 'Markdown'),
      (3, 'OPML'),
    ])
      AreoleCommand(
        id: 'export.planned.$i',
        label: '$label – folgt',
        menu: CommandMenu.export,
        order: 20 + i,
        inPalette: false,
        isEnabled: (_) => false,
        run: (_) {},
      ),
  ];
  ws.commands.registerAll(cmds);
}

void _navigate(CommandContext c, NavDirection dir, {required bool extend}) {
  final d = c.doc!;
  final from = d.primaryId;
  if (from == null) {
    d.select(d.map.root.id);
    return;
  }
  final next = navigate(c.canvas!.layout, from, dir);
  if (next == null) return;
  d.select(next, mode: extend ? SelectMode.add : SelectMode.replace);
}

/// Sichtbare Zweige in Dokumentreihenfolge (ohne Anmerkungen), wie die
/// Fläche sie zeichnet.
List<String> visibleDocumentOrder(CommandContext c) => c.canvas!.layout
    .paintOrder
    .where((b) => b.kind != TopicKind.callout)
    .map((b) => b.id)
    .toList();

/// Nächster ([delta] 1) bzw. vorheriger (-1) Zweig in
/// [visibleDocumentOrder]; [reveal] holt ihn ins Bild.
void stepDocumentOrder(CommandContext c, int delta, {bool reveal = false}) {
  final d = c.doc!;
  final order = visibleDocumentOrder(c);
  if (order.isEmpty) return;
  final i = d.primaryId == null ? -1 : order.indexOf(d.primaryId!);
  final next = order[(i + delta) % order.length];
  d.select(next);
  if (reveal) c.canvas?.revealTopic(next);
}

void _siblingEdge(CommandContext c, {required bool first}) {
  final d = c.doc!;
  final t = d.primary;
  if (t == null) return;
  final p = d.parentOf(t);
  if (p == null || p.children.isEmpty) return;
  d.select((first ? p.children.first : p.children.last).id);
}

// ------------------------------------------------------------ Datei-Abläufe

Future<void> openFileDialog(Workspace ws, {String? initialDirectory}) async {
  if (MapFileHooks.onOpenRequested == null) {
    ws.toast(HookMissingException('Öffnen von .mmap-Dateien').toString());
    return;
  }
  try {
    final pick = MapFileHooks.onPickOpenPath;
    if (pick != null) {
      final path = await pick(initialDirectory: initialDirectory);
      if (path != null) await ws.openPath(path);
      return;
    }
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Map öffnen',
      type: FileType.custom,
      allowedExtensions: MapFileHooks.openExtensions,
      initialDirectory: initialDirectory,
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path != null) await ws.openPath(path);
  } catch (e) {
    ws.toast('Dateiauswahl nicht möglich: $e');
  }
}

Future<void> saveCurrent(CommandContext c, {required bool saveAs}) async {
  final tab = c.tab;
  if (tab == null) return;
  final doc = tab.document;
  if (MapFileHooks.onSaveRequested == null) {
    c.toast(HookMissingException('Speichern').toString());
    return;
  }
  await saveDocument(c.workspace, doc, c.context, saveAs: saveAs);
}

/// Speichert [doc] (ohne Pfad oder mit [saveAs] über „Speichern unter").
/// Liefert true, wenn gespeichert wurde.
///
/// Ablauf: „Speichern unter" fragt zuerst nach dem Format (mit den Verlusten
/// je Format), dann nach dem Ort. Strg+S schreibt eine geöffnete Datei in ihr
/// Format zurück; ginge dabei etwas verloren, fragt der Verlust-Dialog
/// („Trotzdem speichern · Als .areole speichern · Abbrechen"). Neue Maps
/// speichern standardmäßig im eigenen Format (.areole). [extension] erzwingt
/// eine Endung (ohne Format-Dialog), z. B. aus dem Verlust-Dialog.
Future<bool> saveDocument(
  Workspace ws,
  MapDocument doc,
  BuildContext context, {
  bool saveAs = false,
  String? extension,
}) async {
  if (MapFileHooks.onSaveRequested == null) {
    ws.toast(HookMissingException('Speichern').toString());
    return false;
  }
  var path = doc.path;
  var confirmed = false;
  if (saveAs || path == null || extension != null) {
    var ext = extension ??
        MapFileHooks.defaultSaveExtension?.call(doc) ??
        MapFileHooks.nativeExtensions.first;
    final pickFormat = MapFileHooks.onPickSaveFormat;
    if (saveAs && extension == null && pickFormat != null) {
      final chosen = await pickFormat(context, doc);
      if (chosen == null) return false;
      ext = chosen;
      // Der Format-Dialog hat die Verluste schon gezeigt.
      confirmed = true;
    }
    final name = '${doc.title}.$ext';
    final pick = MapFileHooks.onPickSavePath;
    try {
      path = pick != null
          ? await pick(doc, name)
          : context.mounted
              ? await _askSavePath(context, doc.path ?? name)
              : null;
    } catch (e) {
      ws.toast('Speichern-Dialog nicht möglich: $e');
      return false;
    }
    if (path == null || path.isEmpty) return false;
    // Das eigene Format verliert nichts.
    if (MapFileHooks.fileExtension(path) == MapFileHooks.ownExtension) {
      confirmed = true;
    } else if (MapFileHooks.fileExtension(path) != ext) {
      confirmed = false;
    }
  }
  // Datei seit dem Öffnen von außen geändert (z. B. im Referenzprogramm)?
  // Dann nicht still überschreiben: Überschreiben · Als Kopie · Abbrechen.
  final conflict = MapFileHooks.onResolveSaveConflict;
  if (path == doc.path && conflict != null && context.mounted) {
    final target = await conflict(context, doc, path);
    if (target == null) return false;
    path = target;
  }
  final confirm = MapFileHooks.onConfirmSave;
  if (!confirmed && confirm != null && context.mounted) {
    final answer = await confirm(context, doc, path);
    if (answer == SaveConfirmation.cancel) return false;
    if (answer == SaveConfirmation.saveAsNative) {
      if (!context.mounted) return false;
      return saveDocument(ws, doc, context,
          extension: MapFileHooks.ownExtension);
    }
  }
  try {
    await doc.save(asPath: path);
    await ws.recent.add(path);
    ws.toast('Gespeichert: ${doc.title}.${MapFileHooks.fileExtension(path)}');
    return true;
  } catch (e) {
    ws.toast('Speichern fehlgeschlagen: $e');
    return false;
  }
}

/// Einfache Pfadabfrage (der native Speichern-Dialog von file_picker schreibt
/// selbst Bytes und passt nicht zum Hook-Ablauf).
Future<String?> _askSavePath(BuildContext context, String suggestion) {
  final ctrl = TextEditingController(text: suggestion);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Speichern unter'),
      content: SizedBox(
        width: 480,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: r'D:\Allgemein\Packlisten\2026_Name.mmap',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: const Text('Speichern'),
        ),
      ],
    ),
  );
}

Future<void> closeTabWithConfirm(CommandContext c, int index) async {
  final ws = c.workspace;
  if (index < 0 || index >= ws.tabs.length) return;
  final doc = ws.tabs[index].document;
  // Offene Eingaben (Notiz, Inline-Bearbeitung) zählen als Änderung.
  doc.flushPendingEdits();
  if (doc.dirty) {
    final choice = await askUnsaved(c.context, [doc]);
    if (choice == UnsavedChoice.cancel) return;
    if (choice == UnsavedChoice.save) {
      if (!c.context.mounted) return;
      if (!await saveDocument(ws, doc, c.context)) return;
    }
  }
  final i = ws.tabs.indexWhere((t) => t.document == doc);
  if (i >= 0) ws.closeTab(i);
}

/// Antwort auf „Änderungen speichern?".
enum UnsavedChoice { save, discard, cancel }

/// Fragt wie die Referenz: Speichern · Nicht speichern · Abbrechen.
Future<UnsavedChoice> askUnsaved(
  BuildContext context,
  List<MapDocument> docs,
) async {
  final one = docs.length == 1;
  final names = docs.map((d) => '„${d.title}"').join(', ');
  final r = await showDialog<UnsavedChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('unsaved-dialog'),
      title: Text(
        one ? 'Änderungen an $names speichern?' : 'Änderungen speichern?',
      ),
      content: Text(
        one
            ? 'Die Map hat ungespeicherte Änderungen.'
            : 'Diese Maps haben ungespeicherte Änderungen: $names.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, UnsavedChoice.cancel),
          child: const Text('Abbrechen'),
        ),
        TextButton(
          key: const Key('unsaved-discard'),
          onPressed: () => Navigator.pop(ctx, UnsavedChoice.discard),
          child: const Text('Nicht speichern'),
        ),
        FilledButton(
          key: const Key('unsaved-save'),
          onPressed: () => Navigator.pop(ctx, UnsavedChoice.save),
          child: const Text('Speichern'),
        ),
      ],
    ),
  );
  return r ?? UnsavedChoice.cancel;
}
