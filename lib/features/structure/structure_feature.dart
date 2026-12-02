// Struktur & Format: registriert Befehle, das Seitenleisten-Register
// „Format", das Kontextmenü für Verbindungen/Umrandungen und den Pinsel.
//
// Einhängen in `createWorkspace()` (lib/main.dart): `registerStructureFeature(ws)`
// nach den Platzhalter-Registern.
//
// Kürzel (Referenz 17 / neuere Versionen, docs/referenz §6, §9.2):
//   Strg+Umschalt+R   Verbindung einfügen (Werkzeug bzw. zwei Zweige verbinden)
//   Strg+Umschalt+B   Umrandung
//   Strg+Umschalt+Eingabe  Anmerkung (Kern-Befehl)
//   Strg+Alt+Leertaste     Alle Hauptzweigpositionen zurücksetzen
//   Alt+Eingabe       Formatieren (Register „Format")
//   Strg+Umschalt+: / ;    Schrift größer / kleiner
//   Strg+Leertaste    Formatierung löschen

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../canvas/canvas_controller.dart';
import '../../canvas/structure_state.dart';
import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../format/design_gallery.dart';
import '../format/format_ops.dart';
import '../format/format_panel.dart';
import '../shell/commands.dart';
import '../shell/core_commands.dart';
import '../shell/sidebar_panels.dart';
import '../shell/workspace.dart';
import 'structure_ops.dart';

typedef _K = LogicalKeyboardKey;

SingleActivator _key(
  LogicalKeyboardKey k, {
  bool ctrl = false,
  bool shift = false,
  bool alt = false,
}) => SingleActivator(k, control: ctrl, shift: shift, alt: alt);

StructureState? _st(CommandContext c) => c.canvas?.structure;

/// Ersetzt einen vorhandenen Befehl, übernimmt dessen Anzeige-Eigenschaften.
void _override(
  Workspace ws,
  String id, {
  String? label,
  IconData? icon,
  List<SingleActivator>? shortcuts,
  bool? inContextMenu,
  CommandPredicate? isEnabled,
  required Future<void> Function(CommandContext c, AreoleCommand? orig) run,
}) {
  final orig = ws.commands[id];
  ws.commands.register(
    AreoleCommand(
      id: id,
      label: label ?? orig?.label ?? id,
      menu: orig?.menu ?? CommandMenu.edit,
      icon: icon ?? orig?.icon,
      shortcuts: shortcuts ?? orig?.shortcuts ?? const [],
      scope: orig?.scope ?? CommandScope.canvas,
      isEnabled: isEnabled ?? orig?.isEnabled,
      isChecked: orig?.isChecked,
      group: orig?.group,
      order: orig?.order ?? 100,
      inPalette: orig?.inPalette ?? true,
      inContextMenu: inContextMenu ?? orig?.inContextMenu ?? false,
      inMenu: orig?.inMenu ?? true,
      keywords: orig?.keywords ?? '',
      description: orig?.description,
      run: (c) => run(c, orig),
    ),
  );
}

void registerStructureFeature(Workspace ws) {
  // ---------------------------------------------------------- Register
  ws.panels.register(
    SidebarPanel(
      id: SidebarPanels.format,
      label: 'Format',
      icon: Icons.format_paint_outlined,
      order: 50,
      builder: (context, ctx) => FormatPanel(ctx: ctx),
    ),
  );

  // ---------------------------------------------------------- Hooks der Fläche
  StructureState.objectMenu = (context, global, controller) =>
      showObjectMenu(ws, context, global, controller);
  StructureState.topicClickHook = (c, id) {
    if (!formatBrush.active) return false;
    formatBrush.applyTo(c.document, id);
    c.refresh();
    return true;
  };
  StructureState.brushCursorHook = (_) => formatBrush.active;
  StructureState.escapeHook = (c) {
    if (!formatBrush.active) return false;
    formatBrush.stop();
    c.refresh();
    return true;
  };

  // ---------------------------------------------------------- Einfügen
  _override(
    ws,
    'insert.relationship',
    label: 'Verbindung',
    icon: Icons.moving_rounded,
    shortcuts: [_key(_K.keyR, ctrl: true, shift: true)],
    inContextMenu: true,
    isEnabled: (c) => c.hasDoc,
    run: (c, _) async {
      final doc = c.doc!;
      final st = _st(c)!;
      if (doc.selection.length == 2) {
        // Zwei Zweige gewählt: direkt verbinden (erster → zweiter).
        final r = connectTopics(doc, doc.selection[0], doc.selection[1]);
        if (r != null) st.selectRelationship(r.id);
        return;
      }
      st.startTool(
        fromId: doc.selection.length == 1 ? doc.selection.single : null,
      );
      c.toast(
        doc.selection.length == 1
            ? 'Verbindung: Zielzweig anklicken – Esc bricht ab.'
            : 'Verbindung: ersten, dann zweiten Zweig anklicken – Esc bricht ab.',
      );
    },
  );

  _override(
    ws,
    'insert.boundary',
    label: 'Umrandung',
    shortcuts: [_key(_K.keyB, ctrl: true, shift: true)],
    isEnabled: (c) => c.hasSelection && c.doc!.selectedTopics.any((t) => !c.doc!.isRoot(t)),
    run: (c, _) async => toggleBoundaries(c.doc!),
  );

  _override(
    ws,
    'edit.delete',
    isEnabled: (c) =>
        (_st(c)?.hasObjectSelection ?? false) ||
        (c.hasSelection && c.doc!.selectedTopics.any((t) => !c.doc!.isRoot(t))),
    run: (c, orig) async {
      final st = _st(c);
      final doc = c.doc!;
      if (st?.selectedRelationshipId != null) {
        deleteRelationship(doc, st!.selectedRelationshipId!);
        return;
      }
      if (st?.selectedBoundaryTopicId != null) {
        deleteBoundary(doc, st!.selectedBoundaryTopicId!);
        return;
      }
      await orig?.run(c);
    },
  );

  _override(
    ws,
    'format.clear',
    label: 'Formatierung löschen',
    shortcuts: [_key(_K.space, ctrl: true)],
    // Auch im Kontextmenü (Handy: Langdruck), neben „Format übertragen".
    inContextMenu: true,
    run: (c, _) async => resetFormatting(c.doc!),
  );

  final cmds = <AreoleCommand>[
    for (final (shape, label, icon) in boundaryShapeOptions)
      AreoleCommand(
        id: 'structure.boundary.${shape.name}',
        label: 'Umrandung: $label',
        menu: CommandMenu.insert,
        group: 'Umrandung',
        icon: icon,
        order: 71 + shape.index,
        inMenu: false,
        keywords: 'umrandung boundary form klammer',
        isEnabled: (c) =>
            (_st(c)?.selectedBoundaryTopicId != null) ||
            (c.hasSelection && c.doc!.selectedTopics.any((t) => !c.doc!.isRoot(t))),
        run: (c) {
          final st = _st(c)!;
          final ids = st.selectedBoundaryTopicId != null
              ? [st.selectedBoundaryTopicId!]
              : c.doc!.selectedTopics
                  .where((t) => !c.doc!.isRoot(t))
                  .map((t) => t.id)
                  .toList();
          setBoundaryShape(c.doc!, ids, shape);
        },
      ),
    AreoleCommand(
      id: 'structure.callout.attach',
      label: 'Als Anmerkung anhängen',
      menu: CommandMenu.insert,
      icon: Icons.add_comment_outlined,
      order: 45,
      keywords: 'callout anmerkung freie anhängen',
      description: 'Freie Anmerkung an den zweiten ausgewählten Zweig hängen.',
      isEnabled: (c) => _attachPair(c) != null,
      run: (c) {
        final pair = _attachPair(c)!;
        attachAsCallout(c.doc!, pair.$1, pair.$2);
      },
    ),
    AreoleCommand(
      id: 'structure.callout.detach',
      label: 'Anmerkung lösen (frei)',
      menu: CommandMenu.insert,
      icon: Icons.open_in_full_rounded,
      order: 46,
      keywords: 'callout anmerkung freie lösen',
      isEnabled: (c) {
        final t = c.doc?.primary;
        return c.hasDoc && t != null && c.doc!.calloutOwnerOf(t) != null;
      },
      run: (c) {
        final doc = c.doc!;
        final t = doc.primary!;
        final box = c.canvas!.layout[t.id];
        detachCallout(
          doc,
          t.id,
          centerMm: box == null ? null : box.rect.center * c.canvas!.mmPerPx,
        );
      },
    ),
    AreoleCommand(
      id: 'structure.resetPosition',
      label: 'Position zurücksetzen',
      menu: CommandMenu.format,
      group: 'Layout',
      icon: Icons.restart_alt_rounded,
      order: 31,
      inContextMenu: true,
      isEnabled: (c) =>
          c.hasSelection &&
          c.doc!.selectedTopics.any((t) => hasManualPosition(c.doc!, t)),
      run: (c) => resetPositions(c.doc!, c.doc!.selectedTopics),
    ),
    AreoleCommand(
      id: 'structure.resetAllPositions',
      label: 'Alle Hauptzweigpositionen zurücksetzen',
      menu: CommandMenu.format,
      group: 'Layout',
      order: 32,
      shortcuts: [_key(_K.space, ctrl: true, alt: true)],
      isEnabled: (c) =>
          c.hasDoc && c.doc!.map.root.children.any((t) => t.offsetPinned),
      run: (c) => resetAllPositions(c.doc!),
    ),
    AreoleCommand(
      id: 'format.layoutMenu',
      label: 'Layout …',
      menu: CommandMenu.format,
      group: 'Layout',
      icon: Icons.account_tree_outlined,
      order: 9,
      inMenu: false,
      inContextMenu: true,
      keywords: 'layout anordnung organigramm baum zeitleiste',
      isEnabled: (c) => c.hasDoc,
      run: (c) => showLayoutPicker(c.context, c.doc!),
    ),
    AreoleCommand(
      id: 'format.designs',
      label: 'Map-Designs …',
      menu: CommandMenu.format,
      group: 'Map',
      icon: Icons.palette_outlined,
      order: 5,
      keywords: 'design theme vorlage formatvorlage stil',
      isEnabled: (c) => c.hasDoc,
      run: (c) => showDesignGallery(c.context, c.doc!),
    ),
    AreoleCommand(
      id: 'format.panel',
      label: 'Formatieren …',
      menu: CommandMenu.format,
      group: 'Map',
      icon: Icons.format_paint_outlined,
      order: 6,
      shortcuts: [
        _key(_K.enter, alt: true),
        _key(_K.numpadEnter, alt: true),
      ],
      keywords: 'zweig formatieren dialog',
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.workspace.sidebarPanel = SidebarPanels.format,
    ),
    AreoleCommand(
      id: 'format.painter',
      label: 'Format übertragen',
      menu: CommandMenu.format,
      group: 'Schrift',
      icon: Icons.format_paint_rounded,
      order: 76,
      inContextMenu: true,
      keywords: 'pinsel format kopieren',
      shortcuts: [
        const SingleActivator(
          LogicalKeyboardKey.space,
          control: true,
          shift: true,
        ),
      ],
      isEnabled: (c) => c.hasSelection || formatBrush.active,
      isChecked: (_) => formatBrush.active,
      run: (c) {
        if (formatBrush.active) {
          formatBrush.stop();
        } else {
          formatBrush.pick(c.doc!.primary!);
          c.toast('Format übertragen: Zielzweig anklicken – Esc beendet.');
        }
        c.canvas?.refresh();
      },
    ),
    AreoleCommand(
      id: 'format.font.grow',
      label: 'Schrift größer',
      menu: CommandMenu.format,
      group: 'Schrift',
      order: 77,
      shortcuts: [
        _key(_K.period, ctrl: true, shift: true),
        _key(_K.colon, ctrl: true, shift: true),
      ],
      isEnabled: (c) => c.hasSelection,
      run: (c) => growFont(c.doc!, larger: true),
    ),
    AreoleCommand(
      id: 'format.font.shrink',
      label: 'Schrift kleiner',
      menu: CommandMenu.format,
      group: 'Schrift',
      order: 78,
      shortcuts: [
        _key(_K.comma, ctrl: true, shift: true),
        _key(_K.semicolon, ctrl: true, shift: true),
      ],
      isEnabled: (c) => c.hasSelection,
      run: (c) => growFont(c.doc!, larger: false),
    ),
    for (final s in NumberingScheme.values)
      AreoleCommand(
        id: 'format.numbering.${s.name}',
        label: 'Nummerierung ${s.label}',
        menu: CommandMenu.format,
        group: 'Nummerierung',
        icon: Icons.format_list_numbered_rounded,
        order: 80 + s.index,
        keywords: 'nummerierung zahlen gliederung',
        isEnabled: (c) => c.hasDoc,
        run: (c) => setNumbering(c.doc!, s),
      ),
    AreoleCommand(
      id: 'format.numbering.none',
      label: 'Nummerierung entfernen',
      menu: CommandMenu.format,
      group: 'Nummerierung',
      order: 89,
      isEnabled: (c) {
        if (!c.hasDoc) return false;
        final t = c.doc!.primary ?? c.doc!.map.root;
        return numberingOwner(c.doc!, t) != null;
      },
      run: (c) {
        final doc = c.doc!;
        final owner = numberingOwner(doc, doc.primary ?? doc.map.root);
        if (owner != null) setNumbering(doc, null, topicId: owner.id);
      },
    ),
    for (final k in SortKey.values)
      AreoleCommand(
        id: 'structure.sort.${k.name}',
        label: 'Sortieren: ${k.label}',
        menu: CommandMenu.format,
        group: 'Sortieren',
        icon: Icons.sort_rounded,
        order: 90 + k.index,
        keywords: 'sortieren reihenfolge ordnen',
        isEnabled: (c) {
          if (!c.hasDoc) return false;
          final t = c.doc!.primary ?? c.doc!.map.root;
          return t.children.length > 1;
        },
        run: (c) => sortSubtopics(c.doc!, k),
      ),
    AreoleCommand(
      id: 'structure.relationship.reverse',
      label: 'Verbindung umkehren',
      menu: CommandMenu.edit,
      inMenu: false,
      isEnabled: (c) => _st(c)?.selectedRelationshipId != null,
      run: (c) =>
          reverseRelationship(c.doc!, _st(c)!.selectedRelationshipId!),
    ),
    AreoleCommand(
      id: 'structure.relationship.label',
      label: 'Beschriftung bearbeiten',
      menu: CommandMenu.edit,
      inMenu: false,
      isEnabled: (c) => _st(c)?.selectedRelationshipId != null,
      run: (c) => _st(c)!.beginLabelEdit(_st(c)!.selectedRelationshipId!),
    ),
  ];
  ws.commands.registerAll(cmds);
}

/// (freie Anmerkung, Zielzweig), wenn genau diese zwei gewählt sind.
(String, String)? _attachPair(CommandContext c) {
  if (!c.hasDoc) return null;
  final doc = c.doc!;
  final sel = doc.selectedTopics;
  if (sel.length != 2) return null;
  final floating = sel.where(doc.isFloating).toList();
  if (floating.length != 1) return null;
  final target = sel.firstWhere((t) => !identical(t, floating.single));
  if (doc.isRoot(target)) return null;
  return (floating.single.id, target.id);
}

// ---------------------------------------------------------------------------
// Layout-Auswahl (Kontextmenü „Layout …")
// ---------------------------------------------------------------------------

Future<void> showLayoutPicker(BuildContext context, MapDocument doc) async {
  final t = doc.primary ?? doc.map.root;
  final current = effectiveLayout(doc, t);
  final p = context.palette;
  final chosen = await showDialog<TopicLayout>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(doc.isRoot(t) ? 'Layout der Map' : 'Layout der Unterzweige'),
      children: [
        for (final e in layoutLabels.entries)
          SimpleDialogOption(
            key: Key('layout-pick-${e.key.name}'),
            onPressed: () => Navigator.pop(context, e.key),
            child: Row(
              children: [
                Icon(
                  layoutIcons[e.key],
                  size: 18,
                  color: e.key == current ? p.accent : p.textBody,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(e.value)),
                if (e.key == current)
                  Icon(Icons.check_rounded, size: 18, color: p.accent),
              ],
            ),
          ),
      ],
    ),
  );
  if (chosen != null) setLayoutForSelection(doc, chosen);
}

// ---------------------------------------------------------------------------
// Kontextmenü für Verbindungen und Umrandungen
// ---------------------------------------------------------------------------

/// Eintrag, den eine andere Funktion dem Kontextmenü einer Verbindung
/// beisteuert ([header] = Zwischenüberschrift ohne Aktion).
class RelationshipMenuEntry {
  const RelationshipMenuEntry(
    this.label, {
    this.icon = Icons.circle_outlined,
    this.action,
    this.checked = false,
  });
  const RelationshipMenuEntry.header(this.label)
    : icon = Icons.circle_outlined,
      action = null,
      checked = false;

  final String label;
  final IconData icon;
  final VoidCallback? action;
  final bool checked;
}

/// Zusatzeinträge im Verbindungs-Kontextmenü, z. B. Planung: Typ einer
/// Aufgaben-Abhängigkeit ändern oder sie entfernen.
final relationshipMenuExtras =
    <List<RelationshipMenuEntry> Function(MapDocument doc, Relationship rel)>[];

/// Referenz-Kontextmenü „RelationshipPopup" bzw. Umrandung.
Future<void> showObjectMenu(
  Workspace ws,
  BuildContext context,
  Offset global,
  MapCanvasController canvas,
) async {
  final doc = canvas.document;
  final st = canvas.structure;
  final p = context.palette;
  final items = <PopupMenuEntry<VoidCallback>>[];

  PopupMenuItem<VoidCallback> item(
    String label,
    IconData icon,
    VoidCallback action, {
    bool checked = false,
    String? shortcut,
  }) => PopupMenuItem<VoidCallback>(
    value: action,
    height: 34,
    child: Row(
      children: [
        Icon(checked ? Icons.check_rounded : icon,
            size: 17, color: checked ? p.accent : p.textBody),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: p.text),
          ),
        ),
        if (shortcut != null)
          Padding(
            padding: const EdgeInsets.only(left: 18),
            child: Text(
              shortcut,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11.5,
                color: p.textMuted,
              ),
            ),
          ),
      ],
    ),
  );

  PopupMenuItem<VoidCallback> header(String label) =>
      PopupMenuItem<VoidCallback>(
        enabled: false,
        height: 26,
        child: Text(
          label.toUpperCase(),
          style: TextStyle(
            fontFamily: kAreoleFont,
            fontSize: 10.5,
            letterSpacing: 0.8,
            fontWeight: FontWeight.w600,
            color: p.textMuted,
          ),
        ),
      );

  void openFormat() => ws.sidebarPanel = SidebarPanels.format;

  final rel = st.selectedRelationship;
  final bnd = st.selectedBoundary;
  if (rel != null) {
    final id = rel.id;
    final from = doc.findById(rel.fromId);
    final to = doc.findById(rel.toId);
    final design = canvas.design;
    final shape = rel.lineShape ?? design.layout.relationshipShape;
    final extras = [
      for (final f in relationshipMenuExtras) ...f(doc, rel),
    ];
    for (final e in extras) {
      items.add(e.action == null
          ? header(e.label)
          : item(e.label, e.icon, e.action!, checked: e.checked));
    }
    if (extras.isNotEmpty) items.add(const PopupMenuDivider());
    // Abhängigkeiten tragen statt der Beschriftung ihr Symbol (Referenz).
    if (rel.dependency == null) {
      items.add(item('Beschriftung bearbeiten', Icons.label_outline_rounded,
          () => st.beginLabelEdit(id)));
    }
    items
      ..add(item('Umkehren', Icons.swap_horiz_rounded,
          () => reverseRelationship(doc, id)))
      ..add(item('Automatisch anpassen', Icons.auto_fix_high_outlined,
          () => autoRouteRelationship(doc, id),
          checked: !rel.manualRoute))
      ..add(const PopupMenuDivider())
      ..add(header('Verbindungsform'));
    for (final (s, label) in const [
      (RelationshipLineShape.bezier, 'Bézier'),
      (RelationshipLineShape.straight, 'Gerade'),
      (RelationshipLineShape.curved, 'Gekrümmt'),
      (RelationshipLineShape.angled, 'Winklig'),
      (RelationshipLineShape.rightAngle, 'Rechtwinklig'),
    ]) {
      items.add(item(label, Icons.gesture_rounded,
          () => updateRelationship(doc, id, 'Verbindungsform', (r) => r.lineShape = s),
          checked: s == shape));
    }
    items.add(header('Pfeile'));
    for (final (a, b, label) in const [
      (ArrowHead.none, ArrowHead.arrow, 'Kein – Pfeil'),
      (ArrowHead.arrow, ArrowHead.arrow, 'Pfeil – Pfeil'),
      (ArrowHead.oval, ArrowHead.openArrow, 'Punkt – Offener Pfeil'),
      (ArrowHead.diamond, ArrowHead.diamond, 'Raute – Raute'),
      (ArrowHead.none, ArrowHead.none, 'Kein – Kein'),
    ]) {
      final on = (rel.startArrow ?? design.relationshipStart) == a &&
          (rel.endArrow ?? design.relationshipEnd) == b;
      items.add(item(label, Icons.arrow_right_alt_rounded,
          () => updateRelationship(doc, id, 'Pfeile', (r) {
                r
                  ..startArrow = a
                  ..endArrow = b;
              }),
          checked: on));
    }
    items.add(const PopupMenuDivider());
    if (from != null) {
      items.add(item('Springen zu „${_short(from.text)}"', Icons.north_west_rounded,
          () => _jump(canvas, from.id)));
    }
    if (to != null) {
      items.add(item('Springen zu „${_short(to.text)}"', Icons.south_east_rounded,
          () => _jump(canvas, to.id)));
    }
    items
      ..add(const PopupMenuDivider())
      ..add(item('Verbindung formatieren …', Icons.format_paint_outlined, openFormat))
      ..add(item('Löschen', Icons.delete_outline_rounded,
          () => deleteRelationship(doc, id), shortcut: 'Entf'));
  } else if (bnd != null) {
    final tid = bnd.topicId;
    items.add(header('Umrandungsform'));
    for (final (s, label, icon) in boundaryShapeOptions) {
      items.add(item(label, icon,
          () => setBoundaryShape(doc, [tid], s),
          checked: (bnd.shape ?? canvas.design.layout.boundaryShape) == s));
    }
    items
      ..add(const PopupMenuDivider())
      ..add(item('Umrandung formatieren …', Icons.format_paint_outlined, openFormat))
      ..add(item('Löschen', Icons.delete_outline_rounded,
          () => deleteBoundary(doc, tid), shortcut: 'Entf'));
  } else {
    return;
  }

  final chosen = await showMenu<VoidCallback>(
    context: context,
    position: RelativeRect.fromLTRB(global.dx, global.dy, global.dx, global.dy),
    color: p.chrome,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AreoleRadius.l),
      side: BorderSide(color: p.chromeLine),
    ),
    items: items,
  );
  chosen?.call();
}

String _short(String s) => s.length > 24 ? '${s.substring(0, 23)}…' : s;

void _jump(MapCanvasController canvas, String id) {
  canvas.document.select(id);
  canvas.centerOnTopic(id);
}
