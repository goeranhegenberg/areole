// Bereich „Eingabe“: Befehle und Tastenkürzel der Referenz 17, die in den
// übrigen Features fehlten – Zweig aufteilen, Datum/Uhrzeit, Beschriftung,
// Erinnerung, Einfügen-Sonderformen, weitere Links, Farben,
// Notizenfenster per Tastatur, Auswahl- und Map-Verlauf, Bildlauf,
// Kontextmenü per Tastatur, Tastenkürzel-Hilfe – plus Kontextleiste am Zweig.
//
// Einstieg: `registerInputFeature(ws)` in `createWorkspace()`.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../canvas/map_canvas.dart';
import '../../design/areole_menu.dart';
import '../../design/areole_theme.dart';
import '../../design/color_swatches.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../content/content_actions.dart';
import '../content/link_dialog.dart';
import '../content/notes/notes_window.dart';
import '../format/format_ops.dart';
import '../shell/commands.dart';
import '../shell/core_commands.dart'
    show stepDocumentOrder, visibleDocumentOrder;
import '../shell/workspace.dart';
import 'context_bar.dart';
import 'input_actions.dart';
import 'input_dialogs.dart';
import 'input_ids.dart';
import 'shortcut_help.dart';

typedef _K = LogicalKeyboardKey;

SingleActivator _key(
  LogicalKeyboardKey k, {
  bool ctrl = false,
  bool shift = false,
  bool alt = false,
}) => SingleActivator(k, control: ctrl, shift: shift, alt: alt);

/// Verlauf der Auswahl je Dokument (Referenz: Rücktaste / Umschalt+Rücktaste)
/// und der angezeigten Maps (Alt+← / Alt+→).
class _History<T> {
  final List<T> items = [];
  int index = -1;
  bool navigating = false;

  void push(T v) {
    if (navigating) return;
    if (index >= 0 && items[index] == v) return;
    items
      ..removeRange(index + 1, items.length)
      ..add(v);
    if (items.length > 200) items.removeAt(0);
    index = items.length - 1;
  }

  /// Entfernt alle Einträge, die [keep] nicht mehr gelten lässt (z. B.
  /// geschlossene Maps); der Zeiger bleibt auf demselben bzw. dem letzten
  /// davor liegenden Eintrag.
  void retainWhere(bool Function(T) keep) {
    var newIndex = -1;
    final kept = <T>[];
    for (var i = 0; i < items.length; i++) {
      if (!keep(items[i])) continue;
      kept.add(items[i]);
      if (i <= index) newIndex = kept.length - 1;
    }
    if (kept.length == items.length) return;
    items
      ..clear()
      ..addAll(kept);
    index = newIndex < 0 && kept.isNotEmpty ? 0 : newIndex;
  }

  T? step(int delta, bool Function(T) valid) {
    var i = index + delta;
    while (i >= 0 && i < items.length) {
      if (valid(items[i])) {
        index = i;
        return items[i];
      }
      i += delta;
    }
    return null;
  }
}

final _selectionHistory = Expando<_History<String>>('Auswahlverlauf');
final _mapHistory = Expando<_History<MapDocument>>('Map-Verlauf');

/// Maps im Verlauf Alt+← / Alt+→ von [ws] (nur für Tests).
@visibleForTesting
List<MapDocument> mapHistoryOf(Workspace ws) =>
    List.unmodifiable(_mapHistory[ws]?.items ?? const <MapDocument>[]);

_History<String> _selHistory(MapDocument d) =>
    _selectionHistory[d] ??= _History<String>();

/// Registriert Befehle, Kontextleiste und Erinnerungen.
void registerInputFeature(Workspace ws) {
  ws.canvasOverlays.add(contextBarOverlay);
  ContextBarSettings.load();
  _registerEditorShortcuts();
  final reminders = ReminderWatcher.of(ws);
  final maps = _mapHistory[ws] ??= _History<MapDocument>();
  MapDocument? lastDoc;
  int? lastRevision;
  ws.addListener(() {
    // Geschlossene Maps (samt Undo-Verlauf) nicht festhalten.
    final open = {for (final t in ws.tabs) t.document};
    maps.retainWhere(open.contains);
    if (lastDoc != null && !open.contains(lastDoc)) lastDoc = null;
    final d = ws.current?.document;
    if (d == null || ws.showingStart) return;
    maps.push(d);
    final id = d.primaryId;
    if (id != null) _selHistory(d).push(id);
    // Erinnerungen nur nach echten Änderungen neu planen (nicht je Tastendruck
    // im Editor – große Maps bleiben flüssig).
    if (d.editingId == null && (d != lastDoc || d.revision != lastRevision)) {
      lastDoc = d;
      lastRevision = d.revision;
      reminders.reschedule();
    }
  });

  void selectStep(CommandContext c, int delta) {
    final d = c.doc!;
    final h = _selHistory(d);
    final id = h.step(delta, (id) => d.findById(id) != null);
    if (id == null) return;
    h.navigating = true;
    try {
      d.select(id);
      c.canvas?.revealTopic(id);
    } finally {
      h.navigating = false;
    }
  }

  void mapStep(CommandContext c, int delta) {
    final ws = c.workspace;
    final docs = ws.tabs.map((t) => t.document).toSet();
    final d = maps.step(delta, docs.contains);
    if (d == null) return;
    maps.navigating = true;
    try {
      ws.activate(ws.tabs.indexWhere((t) => t.document == d));
    } finally {
      maps.navigating = false;
    }
  }

  void scroll(CommandContext c, Offset screenDelta) =>
      c.canvas?.viewport.panBy(screenDelta);

  Future<void> paste(
    CommandContext c,
    Future<bool> Function(MapDocument) op,
    String empty,
  ) async {
    if (!await op(c.doc!)) c.toast(empty);
  }

  const clipboardEmpty = 'Die Zwischenablage enthält nichts Passendes.';

  ws.commands.registerAll([
    // ---------------------------------------------------- Zweig aufteilen
    AreoleCommand(
      id: InputIds.splitTopics,
      label: 'Zweig aufteilen: als mehrere Zweige',
      menu: CommandMenu.insert,
      group: 'Zweig bearbeiten',
      icon: Icons.call_split_rounded,
      order: 300,
      keywords: 'teilen wörter leerzeichen nebenzweige aufteilen',
      description:
          'Erstes Wort bleibt, jedes weitere Wort wird ein Zweig '
          'danach (Alt+Umschalt+↓ im Text teilt am Cursor).',
      shortcuts: [_key(_K.enter, ctrl: true, alt: true)],
      isEnabled: (c) =>
          c.hasPrimary && c.doc!.selectedTopics.any(InputActions.canSplit),
      run: (c) => InputActions.splitSelection(c.doc!, asSubtopics: false),
    ),
    AreoleCommand(
      id: InputIds.splitSubtopics,
      label: 'Zweig aufteilen: als mehrere Unterzweige',
      menu: CommandMenu.insert,
      group: 'Zweig bearbeiten',
      icon: Icons.account_tree_outlined,
      order: 301,
      keywords: 'teilen wörter leerzeichen unterzweige aufteilen',
      description:
          'Erstes Wort bleibt, die weiteren Wörter werden '
          'Unterzweige (Alt+Umschalt+→ im Text teilt am Cursor).',
      shortcuts: [_key(_K.insert, ctrl: true, alt: true)],
      isEnabled: (c) =>
          c.hasPrimary && c.doc!.selectedTopics.any(InputActions.canSplit),
      run: (c) => InputActions.splitSelection(c.doc!, asSubtopics: true),
    ),

    // ---------------------------------------------------- Zweigelemente
    AreoleCommand(
      id: InputIds.dateTimeNow,
      label: 'Aktuelles Datum und Uhrzeit einfügen',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.today_outlined,
      order: 250,
      keywords: 'datum uhrzeit heute zeitstempel',
      shortcuts: [_key(_K.keyD, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) => InputActions.insertDateTime(
        c.doc!,
        DateTime.now(),
        DateTimeStyle.dateTime,
      ),
    ),
    AreoleCommand(
      id: InputIds.dateTime,
      label: 'Datum und Uhrzeit einfügen …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.event_note_outlined,
      order: 251,
      keywords: 'datum uhrzeit format',
      shortcuts: [_key(_K.keyD, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) async {
        final r = await showDateTimeDialog(c.context);
        if (r != null) InputActions.insertDateTime(c.doc!, r.when, r.style);
      },
    ),
    AreoleCommand(
      id: InputIds.label,
      label: 'Beschriftung …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.label_outline_rounded,
      order: 252,
      keywords: 'label anker sprungziel bookmark',
      shortcuts: [_key(_K.f5, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) async {
        final t = c.doc!.primary!;
        final name = await showLabelDialog(
          c.context,
          initial: t.label ?? t.text.split('\n').first,
          exists: t.label != null,
        );
        if (name == null) return;
        InputActions.setLabel(c.doc!, t.id, name.trim().isEmpty ? null : name);
      },
    ),
    AreoleCommand(
      id: InputIds.reminder,
      label: 'Erinnerung …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.alarm_rounded,
      order: 255,
      keywords: 'erinnerung wecker termin alarm benachrichtigung',
      isEnabled: (c) => c.hasPrimary,
      run: (c) async {
        final doc = c.doc!;
        final t = doc.primary!;
        final r = await showReminderDialog(
          c.context,
          subject: t.text.split('\n').first,
          existing: t.reminder,
        );
        if (r == null) return;
        InputActions.setReminder(doc, t.id, r.remove ? null : r.reminder);
        reminders.reschedule();
      },
    ),
    AreoleCommand(
      id: InputIds.reminderRemove,
      label: 'Erinnerung entfernen',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.alarm_off_rounded,
      order: 256,
      isEnabled: (c) => c.hasPrimary && c.doc!.primary!.reminder != null,
      run: (c) => InputActions.setReminder(c.doc!, c.doc!.primaryId!, null),
    ),
    AreoleCommand(
      id: InputIds.linkAdd,
      label: 'Weiteren Link hinzufügen …',
      menu: CommandMenu.insert,
      group: 'Zweigelemente',
      icon: Icons.add_link_rounded,
      order: 211,
      keywords: 'link hinzufügen mehrere links hyperlink',
      shortcuts: [_key(_K.keyY, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) async {
        final doc = c.doc!;
        final r = await showLinkDialog(c.context, doc: doc);
        final link = r?.link;
        if (link != null) InputActions.addLink(doc, link);
      },
    ),

    // ---------------------------------------------------- Zwischenablage
    AreoleCommand(
      id: InputIds.copyAsLink,
      label: 'Als Link kopieren',
      // Kontextmenü wie die Referenz: neben Kopieren bzw. Einfügen.
      menu: CommandMenu.edit,
      icon: Icons.link_rounded,
      order: 45,
      inContextMenu: true,
      keywords: 'kopieren link verknüpfung zweig',
      shortcuts: [_key(_K.keyC, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) async {
        await InputActions.copyAsLink(c.doc!);
        c.toast(
          'Link auf „${c.doc!.primary!.text}“ kopiert – mit '
          '„Inhalte einfügen → Link einfügen“ an einem anderen Zweig.',
        );
      },
    ),
    AreoleCommand(
      id: InputIds.pasteSpecial,
      label: 'Inhalte einfügen …',
      // Kontextmenü wie die Referenz: neben Kopieren bzw. Einfügen.
      menu: CommandMenu.edit,
      icon: Icons.content_paste_go_rounded,
      order: 55,
      inContextMenu: true,
      keywords: 'einfügen spezial format zwischenablage',
      isEnabled: (c) => c.hasDoc,
      run: (c) async {
        final doc = c.doc!;
        final sel = doc.primary != null;
        final root = sel && doc.isRoot(doc.primary!);
        final k = await showPasteSpecialDialog(
          c.context,
          available: {
            PasteSpecial.normal,
            PasteSpecial.plainText,
            if (sel) ...{
              PasteSpecial.inside,
              PasteSpecial.image,
              PasteSpecial.link,
              PasteSpecial.notes,
              PasteSpecial.nextTopic,
              if (!root) PasteSpecial.callout,
            },
          },
        );
        if (k == null || !c.context.mounted) return;
        switch (k) {
          case PasteSpecial.normal:
            await doc.paste();
          case PasteSpecial.inside:
            await paste(c, InputActions.pasteInside, clipboardEmpty);
          case PasteSpecial.plainText:
            await paste(c, InputActions.pastePlainText, clipboardEmpty);
          case PasteSpecial.image:
            await ContentActions.pasteImage(c);
          case PasteSpecial.link:
            await paste(
              c,
              InputActions.pasteAsLink,
              'Die Zwischenablage enthält keine Webadresse, E-Mail-Adresse '
              'oder Dateipfad.',
            );
          case PasteSpecial.notes:
            await paste(c, InputActions.pasteAsNotes, clipboardEmpty);
          case PasteSpecial.callout:
            await paste(c, InputActions.pasteAsCallout, clipboardEmpty);
          case PasteSpecial.nextTopic:
            await paste(c, InputActions.pasteAsNextTopic, clipboardEmpty);
        }
      },
    ),
    AreoleCommand(
      id: InputIds.pasteCallout,
      label: 'Als Anmerkung einfügen',
      menu: CommandMenu.insert,
      group: 'Zwischenablage',
      icon: Icons.add_comment_outlined,
      order: 402,
      shortcuts: [_key(_K.keyV, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasNonRootPrimary,
      run: (c) => paste(c, InputActions.pasteAsCallout, clipboardEmpty),
    ),
    AreoleCommand(
      id: InputIds.pasteNext,
      label: 'Als nächsten Zweig einfügen',
      menu: CommandMenu.insert,
      group: 'Zwischenablage',
      icon: Icons.playlist_add_rounded,
      order: 403,
      shortcuts: [_key(_K.keyV, ctrl: true, alt: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) => paste(c, InputActions.pasteAsNextTopic, clipboardEmpty),
    ),
    AreoleCommand(
      id: InputIds.pasteInside,
      label: 'Innerhalb einfügen',
      menu: CommandMenu.insert,
      group: 'Zwischenablage',
      icon: Icons.text_increase_rounded,
      order: 404,
      keywords: 'text anhängen',
      shortcuts: [_key(_K.keyV, ctrl: true, alt: true, shift: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) => paste(c, InputActions.pasteInside, clipboardEmpty),
    ),
    AreoleCommand(
      id: InputIds.pastePlain,
      label: 'Unformatierten Text einfügen',
      menu: CommandMenu.insert,
      group: 'Zwischenablage',
      order: 405,
      inMenu: false,
      isEnabled: (c) => c.hasDoc,
      run: (c) => paste(c, InputActions.pastePlainText, clipboardEmpty),
    ),
    AreoleCommand(
      id: InputIds.pasteLink,
      label: 'Link einfügen',
      menu: CommandMenu.insert,
      group: 'Zwischenablage',
      order: 406,
      inMenu: false,
      isEnabled: (c) => c.hasPrimary,
      run: (c) => paste(
        c,
        InputActions.pasteAsLink,
        'Die Zwischenablage enthält keine Webadresse, E-Mail-Adresse oder '
        'Dateipfad.',
      ),
    ),
    AreoleCommand(
      id: InputIds.pasteNotes,
      label: 'Notizen einfügen',
      menu: CommandMenu.insert,
      group: 'Zwischenablage',
      order: 407,
      inMenu: false,
      isEnabled: (c) => c.hasPrimary,
      run: (c) => paste(c, InputActions.pasteAsNotes, clipboardEmpty),
    ),

    // ---------------------------------------------------- Farben
    AreoleCommand(
      id: InputIds.fillColor,
      label: 'Füllfarbe …',
      menu: CommandMenu.format,
      group: 'Schrift',
      icon: Icons.format_color_fill_rounded,
      order: 78,
      keywords: 'hintergrund farbe hervorhebung',
      shortcuts: [_key(_K.keyC, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) async {
        final pick = await showColorMenu(c, title: 'Füllfarbe');
        if (pick != null) setFillColor(c.doc!, pick.$1 ? null : pick.$2);
      },
    ),
    AreoleCommand(
      id: InputIds.fontColor,
      label: 'Schriftfarbe …',
      menu: CommandMenu.format,
      group: 'Schrift',
      icon: Icons.format_color_text_rounded,
      order: 79,
      keywords: 'textfarbe farbe',
      shortcuts: [_key(_K.keyG, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) async {
        final pick = await showColorMenu(c, title: 'Schriftfarbe');
        if (pick != null) setFontColor(c.doc!, pick.$1 ? null : pick.$2);
      },
    ),

    // ---------------------------------------------------- Notizenfenster
    AreoleCommand(
      id: InputIds.notesWindow,
      label: 'Notizenfenster ein/aus',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.sticky_note_2_outlined,
      order: 55,
      scope: CommandScope.global,
      keywords: 'notizen fenster anzeigen',
      shortcuts: [_key(_K.f11)],
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => NotesWindow.isOpen(c.workspace),
      run: NotesWindow.toggle,
    ),
    AreoleCommand(
      id: InputIds.notesNext,
      label: 'Notizen des nächsten Zweigs',
      menu: CommandMenu.navigate,
      scope: CommandScope.global,
      shortcuts: [_key(_K.pageDown, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => stepDocumentOrder(c, 1, reveal: true),
    ),
    AreoleCommand(
      id: InputIds.notesPrev,
      label: 'Notizen des vorherigen Zweigs',
      menu: CommandMenu.navigate,
      scope: CommandScope.global,
      shortcuts: [_key(_K.pageUp, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => stepDocumentOrder(c, -1, reveal: true),
    ),

    // ---------------------------------------------------- Auswahl
    AreoleCommand(
      id: InputIds.selectBack,
      label: 'Auswählen zurück',
      menu: CommandMenu.navigate,
      keywords: 'auswahlverlauf vorherige auswahl',
      shortcuts: [_key(_K.backspace)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => selectStep(c, -1),
    ),
    AreoleCommand(
      id: InputIds.selectForward,
      label: 'Auswählen vorwärts',
      menu: CommandMenu.navigate,
      keywords: 'auswahlverlauf',
      shortcuts: [_key(_K.backspace, shift: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => selectStep(c, 1),
    ),
    AreoleCommand(
      id: InputIds.selectLast,
      label: 'Letzten Zweig auswählen',
      menu: CommandMenu.navigate,
      shortcuts: [_key(_K.end, ctrl: true)],
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        final last = visibleDocumentOrder(c).lastOrNull;
        if (last == null) return;
        c.doc!.select(last);
        c.canvas?.revealTopic(last);
      },
    ),
    AreoleCommand(
      id: InputIds.selectSubtopics,
      label: 'Unterzweige auswählen',
      menu: CommandMenu.edit,
      order: 88,
      keywords: 'zweigbaum unterzweige auswahl',
      shortcuts: [_key(_K.f3, shift: true)],
      isEnabled: (c) =>
          c.hasPrimary &&
          c.doc!.selectedTopics.any((t) => t.children.isNotEmpty),
      run: (c) {
        final d = c.doc!;
        d.setSelection({
          for (final t in d.selectedTopics) ...[
            t.id,
            ...t.descendants.map((x) => x.id),
          ],
        });
      },
    ),
    AreoleCommand(
      id: InputIds.selectNextLevel,
      label: 'Nächste Unterzweigebene auswählen',
      menu: CommandMenu.edit,
      order: 89,
      shortcuts: [_key(_K.arrowRight, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasPrimary,
      run: (c) {
        final d = c.doc!;
        final next = [
          for (final t in d.selectedTopics)
            for (final ch in t.children)
              if (!d.isSelected(ch.id)) ch.id,
        ];
        if (next.isEmpty) return;
        d.setSelection({...d.selection, ...next});
      },
    ),
    AreoleCommand(
      id: InputIds.selectUpLevel,
      label: 'Neben- und Oberzweige auswählen',
      menu: CommandMenu.edit,
      order: 90,
      shortcuts: [_key(_K.arrowLeft, ctrl: true, shift: true)],
      isEnabled: (c) => c.hasNonRootPrimary,
      run: (c) {
        final d = c.doc!;
        final add = <String>{};
        for (final t in d.selectedTopics) {
          final p = d.parentOf(t);
          if (p == null) continue;
          add
            ..addAll(p.children.map((x) => x.id))
            ..add(p.id);
        }
        d.setSelection({...d.selection, ...add});
      },
    ),

    // ---------------------------------------------------- Ansicht
    for (final (name, key, ctrl, delta)
        in <(String, LogicalKeyboardKey, bool, Offset)>[
          ('left', _K.arrowLeft, true, const Offset(60, 0)),
          ('right', _K.arrowRight, true, const Offset(-60, 0)),
          ('up', _K.arrowUp, true, const Offset(0, 60)),
          ('down', _K.arrowDown, true, const Offset(0, -60)),
        ])
      AreoleCommand(
        id: '${InputIds.scrollPrefix}$name',
        label: 'Bildlauf ($name)',
        menu: CommandMenu.navigate,
        inPalette: false,
        shortcuts: [_key(key, ctrl: ctrl)],
        isEnabled: (c) => c.hasDoc,
        run: (c) => scroll(c, delta),
      ),
    for (final (name, key, ctrl, horizontal, sign)
        in <(String, LogicalKeyboardKey, bool, bool, double)>[
          ('pageUp', _K.pageUp, false, false, 1),
          ('pageDown', _K.pageDown, false, false, -1),
          ('pageLeft', _K.pageUp, true, true, 1),
          ('pageRight', _K.pageDown, true, true, -1),
        ])
      AreoleCommand(
        id: '${InputIds.scrollPrefix}$name',
        label: 'Bildlauf seitenweise ($name)',
        menu: CommandMenu.navigate,
        inPalette: false,
        shortcuts: [_key(key, ctrl: ctrl)],
        isEnabled: (c) => c.hasDoc,
        run: (c) {
          final s = c.canvas!.viewport.size;
          scroll(
            c,
            horizontal
                ? Offset(sign * s.width * 0.8, 0)
                : Offset(0, sign * s.height * 0.8),
          );
        },
      ),
    AreoleCommand(
      id: InputIds.mapBack,
      label: 'Vorige angezeigte Map',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.arrow_back_rounded,
      order: 62,
      scope: CommandScope.global,
      shortcuts: [_key(_K.arrowLeft, alt: true)],
      isEnabled: (c) => c.workspace.tabs.length > 1,
      run: (c) => mapStep(c, -1),
    ),
    AreoleCommand(
      id: InputIds.mapForward,
      label: 'Nächste angezeigte Map',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.arrow_forward_rounded,
      order: 63,
      scope: CommandScope.global,
      shortcuts: [_key(_K.arrowRight, alt: true)],
      isEnabled: (c) => c.workspace.tabs.length > 1,
      run: (c) => mapStep(c, 1),
    ),
    AreoleCommand(
      id: InputIds.contextBar,
      label: 'Kontextleiste am Zweig',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.space_bar_rounded,
      order: 54,
      scope: CommandScope.global,
      keywords: 'schwebende leiste werkzeugleiste auswahl',
      isChecked: (_) => ContextBarSettings.enabled.value,
      run: (c) {
        ContextBarSettings.enabled.value = !ContextBarSettings.enabled.value;
        c.workspace.refresh();
      },
    ),
    AreoleCommand(
      id: InputIds.contextMenu,
      label: 'Kontextmenü',
      menu: CommandMenu.edit,
      order: 95,
      inPalette: false,
      shortcuts: [_key(_K.f10, shift: true), _key(_K.contextMenu)],
      isEnabled: (c) => c.hasDoc,
      run: (c) => c.workspace.showContextMenuAtSelection?.call(c.context),
    ),
    AreoleCommand(
      id: InputIds.shortcutsHelp,
      label: 'Tastenkürzel …',
      menu: CommandMenu.file,
      group: 'Hilfe',
      icon: Icons.keyboard_outlined,
      order: 890,
      scope: CommandScope.global,
      keywords: 'hilfe tastatur kürzel shortcuts tasten',
      shortcuts: [_key(_K.f1)],
      run: showShortcutHelp,
    ),
  ]);
}

/// Kürzel im Inline-Editor: Datum am Cursor, Zweig am Cursor teilen. Sie
/// hängen an keinem Workspace; [MapCanvas.editorShortcuts] bekommt jede
/// nur einmal, auch wenn mehrere Workspaces das Feature registrieren.
void _registerEditorShortcuts() {
  final list = MapCanvas.editorShortcuts;
  list.addAll(_editorShortcuts.where((s) => !list.contains(s)));
}

final List<EditorShortcut> _editorShortcuts = [
  EditorShortcut(_key(_K.keyD, ctrl: true, shift: true), (e) {
    final v = e.value;
    final stamp = formatDateTime(DateTime.now(), DateTimeStyle.dateTime);
    final sel = v.selection.isValid
        ? v.selection
        : TextSelection.collapsed(offset: v.text.length);
    final text = v.text.replaceRange(sel.start, sel.end, stamp);
    e.replace(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: sel.start + stamp.length),
      ),
    );
  }),
  for (final (key, sub) in [(_K.arrowDown, false), (_K.arrowRight, true)])
    EditorShortcut(_key(key, alt: true, shift: true), (e) {
      final text = e.value.text;
      final caret = e.value.selection.isValid
          ? e.value.selection.baseOffset
          : text.length;
      final doc = e.document;
      final id = e.topicId;
      e.commit();
      final fresh = InputActions.splitAtCaret(
        doc,
        id,
        text,
        caret,
        asSubtopic: sub,
      );
      if (fresh != null) doc.select(fresh.id);
    }),
];

/// Farbauswahl als Menü am gewählten Zweig. Ergebnis: (Standard?, Farbe).
Future<(bool, Argb)?> showColorMenu(
  CommandContext c, {
  required String title,
}) async {
  final p = c.context.palette;
  final at =
      contextBarAnchor(c) ?? (MediaQuery.sizeOf(c.context).center(Offset.zero));
  return showAreoleMenu<(bool, Argb)>(
    c.context,
    at: at,
    title: title,
    items: [
      const AreoleMenuItem(
        key: Key('color-default'),
        value: (true, 0),
        label: 'Automatisch (Map-Design)',
        icon: Icons.format_color_reset_outlined,
      ),
      AreoleMenuItem.custom(
        height: 64,
        SizedBox(
          width: 7 * 30,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final (name, argb) in kQuickColors)
                Tooltip(
                  message: name,
                  child: InkWell(
                    key: Key('color-$argb'),
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => Navigator.of(c.context).pop((false, argb)),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: p.chromeLine),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Meldet fällige Zweig-Erinnerungen der offenen Maps (Referenz: Dialog
/// „Zweig-Erinnerung“). Ein Timer läuft nur, solange eine offene Map eine
/// aktive Erinnerung hat.
class ReminderWatcher {
  ReminderWatcher._(this.ws);

  static final _all = Expando<ReminderWatcher>('Erinnerungen');

  /// Wächter des Arbeitsbereichs (einer je [Workspace]).
  static ReminderWatcher of(Workspace ws) => _all[ws] ??= ReminderWatcher._(ws);

  final Workspace ws;
  Timer? _timer;
  bool _showing = false;

  /// Für Tests: aktuelle Zeit.
  static DateTime Function() clock = DateTime.now;

  /// Für Tests: keine Timer anlegen.
  static bool timersEnabled = true;

  /// Zweige mit Erinnerung je Dokument und Stand: Planen und Prüfen
  /// durchsuchen nur geänderte Maps neu, nicht jedes Mal alle offenen.
  static final _withReminder = Expando<(int, MindMap, List<Topic>)>(
    'Erinnerungszweige',
  );

  static List<Topic> _reminderTopics(MapDocument doc) {
    final hit = _withReminder[doc];
    if (hit != null && hit.$1 == doc.revision && identical(hit.$2, doc.map)) {
      return hit.$3;
    }
    final list = [
      for (final t in doc.map.allTopics)
        if (t.reminder != null) t,
    ];
    _withReminder[doc] = (doc.revision, doc.map, list);
    return list;
  }

  Iterable<(OpenMap, Topic)> _active() sync* {
    for (final tab in ws.tabs) {
      for (final t in _reminderTopics(tab.document)) {
        final r = t.reminder;
        if (r != null && !r.dismissed) yield (tab, t);
      }
    }
  }

  /// Plant die nächste Prüfung (spätestens in einer Minute, damit Ruhezustand
  /// und Uhrumstellung nichts verschlucken).
  void reschedule() {
    _timer?.cancel();
    _timer = null;
    if (!timersEnabled) return;
    final now = clock();
    DateTime? next;
    for (final (_, t) in _active()) {
      final at = t.reminder!.alertAt;
      if (next == null || at.isBefore(next)) next = at;
    }
    if (next == null) return;
    var wait = next.difference(now);
    if (wait.isNegative) wait = Duration.zero;
    if (wait > const Duration(minutes: 1)) wait = const Duration(minutes: 1);
    _timer = Timer(wait, () {
      _timer = null;
      check();
    });
  }

  /// Fällige Erinnerungen jetzt melden (nacheinander).
  Future<void> check() async {
    if (_showing) return;
    final now = clock();
    final due = [
      for (final (tab, t) in _active())
        if (t.reminder!.isDue(now)) (tab, t),
    ];
    final context = ws.navigatorKey.currentContext;
    if (due.isEmpty || context == null) {
      reschedule();
      return;
    }
    _showing = true;
    try {
      for (final (tab, t) in due) {
        if (!context.mounted) break;
        final answer = await showReminderAlert(
          context,
          DueReminder(
            mapTitle: tab.document.title,
            topicId: t.id,
            topicText: t.text,
            reminder: t.reminder!,
          ),
          now: now,
        );
        final doc = tab.document;
        switch (answer?.$1) {
          case ReminderAnswer.open:
            final i = ws.tabs.indexOf(tab);
            if (i >= 0) ws.activate(i);
            doc.select(t.id);
            tab.canvas.revealTopic(t.id);
            InputActions.snoozeReminder(
              doc,
              t.id,
              const Duration(minutes: 5),
              now: now,
            );
          case ReminderAnswer.dismiss:
            InputActions.dismissReminder(doc, t.id);
          case ReminderAnswer.snooze:
            InputActions.snoozeReminder(doc, t.id, answer!.$2, now: now);
          case null:
            break;
        }
      }
    } finally {
      _showing = false;
      reschedule();
    }
  }
}
