// Befehls-Registry der Shell.
//
// Jede Aktion der App ist ein [AreoleCommand] mit ID, Menü, Tastenkürzeln,
// Aktivierungs-Bedingung und Ausführung. Befehlsleiste, mobile Leiste,
// Kontextmenü, Befehlspalette (Strg+Umschalt+P) und Tastatur lesen alle aus der
// Registry – neue Funktionen (Welle 1 ff.) registrieren nur Befehle, ohne die
// Shell umzubauen:
//
//   workspace.commands.register(AreoleCommand(
//     id: 'notes.edit', label: 'Notiz bearbeiten', menu: CommandMenu.insert,
//     shortcuts: [SingleActivator(LogicalKeyboardKey.keyT, control: true)],
//     run: (ctx) => ...,
//   ));

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../canvas/canvas_controller.dart';
import '../../design/platform_keys.dart';
import '../../document/map_document.dart';
import 'workspace.dart';

export '../../design/platform_keys.dart';

/// Menüs der Befehlsleiste (Reihenfolge = Anzeige). [edit] und [navigate]
/// erscheinen nicht als eigene Menüs, nur in Palette, Kontextmenü, Tastatur.
enum CommandMenu {
  file('Datei', Icons.folder_open_rounded),
  insert('Einfügen', Icons.add_box_outlined),
  format('Format', Icons.palette_outlined),
  tasks('Aufgaben', Icons.task_alt_rounded),
  view('Ansicht', Icons.visibility_outlined),
  export('Export', Icons.ios_share_rounded),
  edit('Bearbeiten', Icons.edit_outlined),
  navigate('Navigation', Icons.open_with_rounded);

  const CommandMenu(this.label, this.icon);
  final String label;
  final IconData icon;

  static const bar = [file, insert, format, tasks, view, export];
}

/// Wo ein Kürzel gilt: [canvas] nur mit Fokus auf der Map-Fläche (damit
/// Entf/Strg+C in Textfeldern nicht die Map treffen), [global] überall.
enum CommandScope { canvas, global }

/// Kontext, in dem ein Befehl läuft.
class CommandContext {
  CommandContext(this.workspace, this.context);
  final Workspace workspace;
  final BuildContext context;

  OpenMap? get tab => workspace.current;
  MapDocument? get doc => tab?.document;
  MapCanvasController? get canvas => tab?.canvas;

  /// Eine Map ist offen (nicht die Startseite).
  bool get hasDoc => doc != null && !workspace.showingStart;

  /// Map offen und mindestens ein Zweig gewählt.
  bool get hasSelection => hasDoc && doc!.selection.isNotEmpty;

  /// Map offen und ein Fokus-Zweig (zuletzt gewählter) vorhanden.
  bool get hasPrimary => hasDoc && doc!.primary != null;

  /// Unter den gewählten Zweigen ist einer, der nicht das Hauptthema ist.
  bool get hasNonRootSelection =>
      hasSelection && doc!.selectedTopics.any((t) => !doc!.isRoot(t));

  /// Der Fokus-Zweig ist nicht das Hauptthema.
  bool get hasNonRootPrimary => hasPrimary && !doc!.isRoot(doc!.primary!);

  /// Kurzmeldung unten (SnackBar).
  void toast(String message) => workspace.toast(message);
}

typedef CommandPredicate = bool Function(CommandContext ctx);

class AreoleCommand {
  AreoleCommand({
    required this.id,
    required this.label,
    required this.menu,
    required this._run,
    this.icon,
    this.shortcuts = const [],
    this.scope = CommandScope.canvas,
    this.isEnabled,
    this.isChecked,
    this.group,
    this.order = 100,
    this.inPalette = true,
    this.inContextMenu = false,
    this.inMenu = true,
    this.keywords = '',
    this.description,
  });

  /// Eindeutig, Punkt-Notation (`insert.subtopic`).
  final String id;
  final String label;
  final CommandMenu menu;
  final IconData? icon;

  /// Erstes Kürzel wird angezeigt, alle lösen aus.
  final List<SingleActivator> shortcuts;
  final CommandScope scope;
  final CommandPredicate? isEnabled;

  /// Für Schalter (Häkchen im Menü), null = kein Schalter.
  final CommandPredicate? isChecked;

  /// Untergruppe im Menü (Trenner + Überschrift), z. B. „Layout".
  final String? group;
  final int order;
  final bool inPalette;
  final bool inContextMenu;
  final bool inMenu;

  /// Zusätzliche Suchbegriffe für die Palette.
  final String keywords;
  final String? description;
  final FutureOr<void> Function(CommandContext ctx) _run;

  bool enabled(CommandContext ctx) => isEnabled?.call(ctx) ?? true;

  Future<void> run(CommandContext ctx) async {
    if (!enabled(ctx)) return;
    await _run(ctx);
  }

  /// Angezeigtes Kürzel: das erste – auf dem Mac das erste, das es auf der
  /// Mac-Tastatur gibt (keine Einfg-Taste).
  String? get shortcutLabel {
    final shown = macShortcuts
        ? shortcuts.where((s) => s.trigger != LogicalKeyboardKey.insert)
        : shortcuts;
    return shown.isEmpty ? null : formatShortcut(shown.first);
  }
}

class CommandRegistry extends ChangeNotifier {
  final Map<String, AreoleCommand> _commands = {};

  Iterable<AreoleCommand> get all => _commands.values;

  AreoleCommand? operator [](String id) => _commands[id];

  /// Registriert (oder ersetzt) einen Befehl.
  void register(AreoleCommand c) {
    _commands[c.id] = c;
    notifyListeners();
  }

  void registerAll(Iterable<AreoleCommand> cs) {
    for (final c in cs) {
      _commands[c.id] = c;
    }
    notifyListeners();
  }

  void unregister(String id) {
    if (_commands.remove(id) != null) notifyListeners();
  }

  /// Befehle eines Menüs, sortiert nach Gruppe/Reihenfolge.
  List<AreoleCommand> forMenu(CommandMenu m) =>
      _commands.values.where((c) => c.menu == m && c.inMenu).toList()
        ..sort((a, b) => a.order.compareTo(b.order));

  List<AreoleCommand> get contextMenu =>
      _commands.values.where((c) => c.inContextMenu).toList()..sort((a, b) {
        final m = a.menu.index.compareTo(b.menu.index);
        return m != 0 ? m : a.order.compareTo(b.order);
      });

  /// Führt den ersten passenden Befehl aus. [canvasFocused] schaltet die
  /// Map-Kürzel frei.
  KeyEventResult handleKey(
    KeyEvent event,
    CommandContext ctx, {
    required bool canvasFocused,
  }) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    for (final c in _commands.values) {
      if (c.scope == CommandScope.canvas && !canvasFocused) continue;
      for (final s in c.shortcuts) {
        if (s.accepts(event, HardwareKeyboard.instance) ||
            (macShortcuts &&
                (macCommandVariant(s)?.accepts(
                      event,
                      HardwareKeyboard.instance,
                    ) ??
                    false))) {
          if (!c.enabled(ctx)) return KeyEventResult.handled;
          c.run(ctx);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  /// Suche für die Befehlspalette: Teilwort-Treffer zuerst, dann
  /// Buchstabenfolge („usth" → „Unterthema").
  List<AreoleCommand> search(String query) {
    final q = query.trim().toLowerCase();
    final items = _commands.values.where((c) => c.inPalette).toList();
    if (q.isEmpty) {
      return items..sort((a, b) {
        final m = a.menu.index.compareTo(b.menu.index);
        return m != 0 ? m : a.order.compareTo(b.order);
      });
    }
    int score(AreoleCommand c) {
      final hay = '${c.label} ${c.menu.label} ${c.group ?? ''} ${c.keywords}'
          .toLowerCase();
      final label = c.label.toLowerCase();
      if (label.startsWith(q)) return 0;
      if (label.contains(q)) return 1;
      if (hay.contains(q)) return 2;
      var i = 0;
      for (final ch in q.split('')) {
        i = hay.indexOf(ch, i);
        if (i < 0) return -1;
        i++;
      }
      return 3;
    }

    final scored = <(int, AreoleCommand)>[];
    for (final c in items) {
      final s = score(c);
      if (s >= 0) scored.add((s, c));
    }
    scored.sort(
      (a, b) => a.$1 != b.$1
          ? a.$1.compareTo(b.$1)
          : a.$2.label.compareTo(b.$2.label),
    );
    return scored.map((e) => e.$2).toList();
  }
}

/// Deutsche Anzeige eines Kürzels (`Strg+Umschalt+Einfg`, Mac: `⇧⌘S`).
String formatShortcut(SingleActivator a) {
  if (macShortcuts) {
    final m = macCommandVariant(a) ?? a;
    final mods = [
      if (m.control) '⌃',
      if (m.alt) '⌥',
      if (m.shift) '⇧',
      if (m.meta) '⌘',
    ].join();
    return '$mods${_macKeyNames[m.trigger] ?? _keyName(m.trigger)}';
  }
  final parts = <String>[
    if (a.control) 'Strg',
    if (a.meta) 'Cmd',
    if (a.alt) 'Alt',
    if (a.shift) 'Umschalt',
    _keyName(a.trigger),
  ];
  return parts.join('+');
}

/// Mac-Tastensymbole (wie im Menü von Mac-Programmen).
final _macKeyNames = <LogicalKeyboardKey, String>{
  LogicalKeyboardKey.enter: '↩',
  LogicalKeyboardKey.numpadEnter: '⌤',
  LogicalKeyboardKey.delete: '⌦',
  LogicalKeyboardKey.backspace: '⌫',
  LogicalKeyboardKey.tab: '⇥',
  LogicalKeyboardKey.escape: '⎋',
  LogicalKeyboardKey.home: '↖',
  LogicalKeyboardKey.end: '↘',
  LogicalKeyboardKey.pageUp: '⇞',
  LogicalKeyboardKey.pageDown: '⇟',
};

String _keyName(LogicalKeyboardKey k) {
  final names = <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.enter: 'Eingabe',
    LogicalKeyboardKey.numpadEnter: 'Eingabe',
    LogicalKeyboardKey.insert: 'Einfg',
    LogicalKeyboardKey.delete: 'Entf',
    LogicalKeyboardKey.backspace: 'Rück',
    LogicalKeyboardKey.tab: 'Tab',
    LogicalKeyboardKey.escape: 'Esc',
    LogicalKeyboardKey.space: 'Leertaste',
    LogicalKeyboardKey.arrowUp: '↑',
    LogicalKeyboardKey.arrowDown: '↓',
    LogicalKeyboardKey.arrowLeft: '←',
    LogicalKeyboardKey.arrowRight: '→',
    LogicalKeyboardKey.home: 'Pos1',
    LogicalKeyboardKey.end: 'Ende',
    LogicalKeyboardKey.pageUp: 'Bild↑',
    LogicalKeyboardKey.pageDown: 'Bild↓',
    LogicalKeyboardKey.equal: '=',
    LogicalKeyboardKey.minus: '−',
    LogicalKeyboardKey.add: '+',
    LogicalKeyboardKey.numpadAdd: '+',
    LogicalKeyboardKey.numpadSubtract: '−',
  };
  final n = names[k];
  if (n != null) return n;
  final label = k.keyLabel;
  return label.length == 1 ? label.toUpperCase() : label;
}
