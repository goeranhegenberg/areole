// Bereich „Gestaltung" (Welle 3): Smart Fill, Map-Hintergrund, Design-Editor
// und eigene Map-Designs (.mmas), Legende, Bilder-Sammlung und freie Bilder.
// Eingehängt über die Registry (`registerGestaltungFeature` in main.dart).

import 'package:flutter/material.dart';

import '../../model/mind_map.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'background_dialog.dart';
import 'design_editor.dart';
import 'design_files.dart';
import 'free_images.dart';
import 'legend.dart';
import 'smart_fill_dialog.dart';

/// Zwischenablage für „Smart Fill kopieren/einfügen" (Sitzung).
List<SmartFillRule>? _smartFillClip;

void registerGestaltungFeature(Workspace ws) {
  ws.commands.registerAll([
    AreoleCommand(
      id: 'smartfill.edit',
      label: 'Smart Fill …',
      menu: CommandMenu.insert,
      group: 'Zweigdaten',
      icon: Icons.format_color_fill_rounded,
      order: 265,
      keywords: 'bedingte füllfarbe regel eigenschaft wert ampel farbe',
      description: 'Füllfarbe nach dem Wert einer Zweigeigenschaft '
          '(bis zu drei Bedingungen).',
      isEnabled: (c) => c.hasSelection,
      isChecked: (c) => c.doc?.primary?.smartFill.isNotEmpty ?? false,
      run: (c) => showSmartFillDialog(c.context, c.doc!),
    ),
    AreoleCommand(
      id: 'smartfill.copy',
      label: 'Smart Fill kopieren',
      menu: CommandMenu.insert,
      group: 'Zweigdaten',
      icon: Icons.content_copy_rounded,
      order: 266,
      // Wie das Smart-Fill-Menü der Referenz: nur in der Palette.
      inMenu: false,
      keywords: 'bedingte füllfarbe regel kopieren',
      isEnabled: (c) =>
          c.hasSelection && (c.doc!.primary?.smartFill.isNotEmpty ?? false),
      run: (c) {
        _smartFillClip = [for (final r in c.doc!.primary!.smartFill) r.copy()];
        c.toast('Smart Fill kopiert.');
      },
    ),
    AreoleCommand(
      id: 'smartfill.paste',
      label: 'Smart Fill einfügen',
      menu: CommandMenu.insert,
      group: 'Zweigdaten',
      icon: Icons.content_paste_rounded,
      order: 267,
      // Wie das Smart-Fill-Menü der Referenz: nur in der Palette.
      inMenu: false,
      keywords: 'bedingte füllfarbe regel einfügen',
      isEnabled: (c) => c.hasSelection && _smartFillClip != null,
      run: (c) => applySmartFill(c.doc!, _smartFillClip!),
    ),
    AreoleCommand(
      id: 'design.edit',
      label: 'Map-Design bearbeiten …',
      menu: CommandMenu.format,
      group: 'Map-Design',
      icon: Icons.design_services_outlined,
      order: 10,
      keywords: 'design editor zweigstil ebene schrift farbe form linie theme',
      description: 'Standardformat je Ebene, Verbindungen, Umrandungen, '
          'Hintergrund.',
      isEnabled: (c) => c.hasDoc,
      run: (c) => showDesignEditor(c.context, c.doc!,
          onSaveDesign: () =>
              saveDesignInteractive(c.context, c.doc!, toast: c.toast)),
    ),
    AreoleCommand(
      id: 'design.files',
      label: 'Map-Design aus Datei zuweisen …',
      menu: CommandMenu.format,
      group: 'Map-Design',
      icon: Icons.style_outlined,
      order: 11,
      keywords: 'mmas design theme zuweisen gespeichert vorlage',
      isEnabled: (c) => c.hasDoc,
      run: (c) => showDesignFiles(c.context, c.doc!),
    ),
    AreoleCommand(
      id: 'design.save',
      label: 'Als Map-Design speichern …',
      menu: CommandMenu.format,
      group: 'Map-Design',
      icon: Icons.save_alt_rounded,
      order: 13,
      keywords: 'mmas design theme speichern eigenes',
      isEnabled: (c) => c.hasDoc,
      run: (c) => saveDesignInteractive(c.context, c.doc!, toast: c.toast),
    ),
    AreoleCommand(
      id: 'design.takeTopicStyle',
      label: 'Als Standarddesign für diese Map speichern',
      menu: CommandMenu.format,
      group: 'Map-Design',
      icon: Icons.save_as_outlined,
      order: 14,
      keywords: 'zweigstil übernehmen zweigformat standard ebene design speichern',
      description: 'Das Format des gewählten Zweigs gilt danach für alle '
          'Zweige seiner Ebene.',
      isEnabled: (c) => c.hasSelection,
      run: (c) {
        final level = designLevelOf(c.doc!.map, c.doc!.primary!);
        takeTopicStyleToLevel(c.doc!);
        c.toast('Standard für „${level.label}" übernommen.');
      },
    ),
    AreoleCommand(
      id: 'design.resetLevel',
      label: 'Zweigstile der Ebene zurücksetzen',
      menu: CommandMenu.format,
      group: 'Map-Design',
      icon: Icons.format_color_reset_outlined,
      order: 15,
      keywords: 'zweigstil zurücksetzen ebene design formatierung löschen',
      description: 'Alle Zweige der Ebene des gewählten Zweigs folgen wieder '
          'dem Map-Design.',
      isEnabled: (c) => c.hasSelection,
      run: (c) {
        final level = designLevelOf(c.doc!.map, c.doc!.primary!);
        final n = resetLevelTopics(c.doc!, level);
        c.toast('$n ${n == 1 ? 'Zweig' : 'Zweige'} „${level.label}" '
            'zurückgesetzt.');
      },
    ),
    AreoleCommand(
      id: 'design.background',
      label: 'Map-Hintergrund …',
      menu: CommandMenu.format,
      group: 'Map-Design',
      icon: Icons.wallpaper_rounded,
      order: 12,
      keywords: 'hintergrund farbe bild wasserzeichen kacheln papier',
      description: 'Hintergrundfarbe, Hintergrundbild oder Wasserzeichen.',
      isEnabled: (c) => c.hasDoc,
      run: (c) => showBackgroundDialog(c.context, c.doc!),
    ),
    AreoleCommand(
      id: 'markers.legend',
      label: 'Legende in Map einfügen …',
      menu: CommandMenu.insert,
      group: 'Markierungen',
      icon: Icons.legend_toggle_rounded,
      order: 140,
      keywords: 'legende markierungen symbole bedeutung erklärung',
      description: 'Zweig mit allen benannten Markierungen der Map '
          '(wird nicht automatisch aktualisiert).',
      isEnabled: (c) => c.hasDoc,
      run: _insertLegend,
    ),
    AreoleCommand(
      id: 'image.freeFromFile',
      label: 'Freies Bild aus Datei …',
      menu: CommandMenu.insert,
      group: 'Bilder',
      icon: Icons.add_photo_alternate_outlined,
      order: 230,
      keywords: 'freies bild einfügen grafik foto frei verschiebbar',
      isEnabled: (c) => c.hasDoc,
      run: pickFreeImageFromFile,
    ),
    AreoleCommand(
      id: 'image.freeFromCollection',
      label: 'Freies Bild aus der Sammlung …',
      menu: CommandMenu.insert,
      group: 'Bilder',
      icon: Icons.collections_outlined,
      order: 231,
      keywords: 'freies bild sammlung bibliothek clipart motiv',
      isEnabled: (c) => c.hasDoc,
      run: pickFreeImageFromCollection,
    ),
    AreoleCommand(
      id: 'image.topicFromCollection',
      label: 'Bild aus der Sammlung …',
      menu: CommandMenu.insert,
      group: 'Bilder',
      icon: Icons.image_search_rounded,
      order: 232,
      keywords: 'bild sammlung bibliothek clipart motiv zweig',
      isEnabled: (c) => c.hasSelection,
      run: pickTopicImageFromCollection,
    ),
  ]);
}

Future<void> _insertLegend(CommandContext c) async {
  final doc = c.doc!;
  var placement = LegendPlacement.floating;
  var usedOnly = true;
  final ok = await showDialog<bool>(
    context: c.context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: const Text('Legende in Map einfügen'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final p in LegendPlacement.values)
            RadioListTile<LegendPlacement>(
              key: Key('legend-${p.name}'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: p,
              // ignore: deprecated_member_use
              groupValue: placement,
              title: Text(p.label),
              // ignore: deprecated_member_use
              onChanged: p != LegendPlacement.floating && doc.primary == null
                  ? null
                  : (v) => set(() => placement = v!),
            ),
          CheckboxListTile(
            key: const Key('legend-used'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: usedOnly,
            title: const Text('Nur Markierungen, die in der Map vorkommen'),
            onChanged: (v) => set(() => usedOnly = v ?? true),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            key: const Key('legend-ok'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Einfügen'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return;
  final bounds = c.canvas?.layout.bounds;
  final right = bounds == null ? 120.0 : bounds.right * c.canvas!.mmPerPx + 10;
  final done = insertLegend(doc,
      placement: placement, usedOnly: usedOnly, offsetXmm: right);
  if (!done) {
    c.toast(usedOnly
        ? 'Die Map hat noch keine Markierungen – nichts für die Legende.'
        : 'Die Markierungsliste ist leer.');
  }
}
