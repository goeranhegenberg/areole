// „Alle Tastenkürzel der Referenz gelten“ (CLAUDE.md §2) – geprüft gegen die
// Doku: Jede Taste aus den Tabellen von Kapitel 6 in
// `docs/referenz/referenzprogramm.md` muss in der Befehls-Registry belegt sein
// (bzw. im Inline-Editor), außer sie steht in Tabelle 6.2 „Abweichungen in
// Areole“. Dazu: keine Taste doppelt belegt, Kollisionen wie die Referenz.

import 'dart:io';

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/features/input/input_ids.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SingleActivator;
import 'package:flutter_test/flutter_test.dart';

typedef _K = LogicalKeyboardKey;

/// Eine Taste aus der Doku: Modifikatoren + mögliche Tasten (z. B. „+“ =
/// Plus, Ziffernblock-Plus oder „=“).
class DocKey {
  DocKey(
    this.text,
    this.keys, {
    this.ctrl = false,
    this.shift = false,
    this.alt = false,
  });
  final String text;
  final Set<LogicalKeyboardKey> keys;
  final bool ctrl, shift, alt;

  bool matches(SingleActivator a) =>
      keys.contains(a.trigger) &&
      a.control == ctrl &&
      a.shift == shift &&
      a.alt == alt &&
      !a.meta;

  @override
  String toString() => text;
}

final _named = <String, Set<LogicalKeyboardKey>>{
  'enter': {_K.enter, _K.numpadEnter},
  'eingabe': {_K.enter, _K.numpadEnter},
  'einfg': {_K.insert},
  'entf': {_K.delete},
  'rücktaste': {_K.backspace},
  'tab': {_K.tab},
  'esc': {_K.escape},
  'leertaste': {_K.space},
  'pos1': {_K.home},
  'ende': {_K.end},
  'bild↑': {_K.pageUp},
  'bild↓': {_K.pageDown},
  '↑': {_K.arrowUp},
  '↓': {_K.arrowDown},
  '←': {_K.arrowLeft},
  '→': {_K.arrowRight},
  '+': {_K.add, _K.numpadAdd, _K.equal, _K.bracketRight},
  '-': {_K.minus, _K.numpadSubtract},
  '=': {_K.equal},
  '.': {_K.period},
  ',': {_K.comma},
  'komma': {_K.comma},
  ':': {_K.colon, _K.period},
  ';': {_K.semicolon, _K.comma},
  'menü': {_K.contextMenu},
  'alt': {_K.altLeft},
};

/// Liest eine Taste wie „Alt+Strg+Umschalt+V“ oder „Strg++“.
DocKey? parseKey(String raw) {
  var t = raw.trim();
  if (t.isEmpty || t == '…') return null;
  var ctrl = false, shift = false, alt = false;
  while (true) {
    final m = RegExp(r'^(Strg|Umschalt|Alt)\+(.+)$').firstMatch(t);
    if (m == null) break;
    switch (m.group(1)) {
      case 'Strg':
        ctrl = true;
      case 'Umschalt':
        shift = true;
      case 'Alt':
        alt = true;
    }
    t = m.group(2)!;
  }
  final name = t.toLowerCase();
  Set<LogicalKeyboardKey>? keys = _named[name];
  if (keys == null && RegExp(r'^f([1-9]|1[0-2])$').hasMatch(name)) {
    keys = {
      [
        _K.f1,
        _K.f2,
        _K.f3,
        _K.f4,
        _K.f5,
        _K.f6,
        _K.f7,
        _K.f8,
        _K.f9,
        _K.f10,
        _K.f11,
        _K.f12,
      ][int.parse(name.substring(1)) - 1],
    };
  }
  if (keys == null && RegExp(r'^[0-9]$').hasMatch(name)) {
    keys = {
      [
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
      ][int.parse(name)],
    };
  }
  if (keys == null && RegExp(r'^[a-z]$').hasMatch(name)) {
    keys = {
      LogicalKeyboardKey(
        LogicalKeyboardKey.keyA.keyId + name.codeUnitAt(0) - 97,
      ),
    };
  }
  if (keys == null) throw FormatException('Unbekannte Taste „$raw“');
  return DocKey(raw.trim(), keys, ctrl: ctrl, shift: shift, alt: alt);
}

/// Alle Tasten einer Tabellenzelle („**Strg+Z**, Alt+Rücktaste“,
/// „Alt+Umschalt+1 … 9“, „Strg+Pfeiltasten“, „Strg++ / Strg+- (auch Strg+=)“).
List<DocKey> parseCell(String cell) {
  var c = cell.replaceAll('**', '');
  c = c.replaceAllMapped(RegExp(r'\(auch ([^)]*)\)'), (m) => ', ${m.group(1)}');
  c = c.replaceAll(RegExp(r'\([^)]*\)'), '');
  // „Alt+Umschalt+,“: das Komma ist hier die Taste, kein Trenner.
  c = c.replaceAll(RegExp(r'\+,(?=\s|$)'), '+komma');
  final out = <DocKey>[];
  for (var part in c.split(RegExp(r'\s+/\s+|/(?=\S)|,\s+|\s+oder\s+'))) {
    part = part.trim();
    if (part.isEmpty || part == '…') continue;
    final range = RegExp(r'^(.*\+)(\d) … (\d)$').firstMatch(part);
    if (range != null) {
      for (
        var d = int.parse(range.group(2)!);
        d <= int.parse(range.group(3)!);
        d++
      ) {
        out.add(parseKey('${range.group(1)}$d')!);
      }
      continue;
    }
    part = part.replaceAll(RegExp(r'\s*…$'), '');
    if (part.endsWith('Pfeiltasten')) {
      final mods = part.substring(0, part.length - 'Pfeiltasten'.length);
      for (final a in ['↑', '↓', '←', '→']) {
        out.add(parseKey('$mods$a')!);
      }
      continue;
    }
    final k = parseKey(part);
    if (k != null) out.add(k);
  }
  return out;
}

class DocRow {
  DocRow(this.section, this.action, this.keys, {required this.editor});
  final String section;
  final String action;
  final List<DocKey> keys;

  /// Zeile gilt nur im Editiermodus eines Zweigs.
  final bool editor;
}

/// Tabellen von Kapitel 6 (bis Kapitel 7): Zeilen „| Aktion | Taste |“ und
/// die Abweichungen (6.2: „| Taste | Referenz | Areole | Grund |“).
({List<DocRow> rows, List<DocKey> deviations}) readDoc() {
  final text = File('docs/referenz/referenzprogramm.md').readAsStringSync();
  final start = text.indexOf('## 6. Vollständige Tastenkürzel-Tabelle');
  final end = text.indexOf('## 7. ', start);
  expect(start, greaterThan(0));
  final rows = <DocRow>[];
  final deviations = <DocKey>[];
  var section = '';
  var inDeviations = false;
  for (final line in text.substring(start, end).split('\n')) {
    if (line.startsWith('### ')) {
      section = line.substring(4).trim();
      inDeviations = section.startsWith('6.2');
      continue;
    }
    if (!line.startsWith('|') || line.startsWith('|---')) continue;
    final cells = line.split('|').map((c) => c.trim()).toList()
      ..removeAt(0)
      ..removeLast();
    if (cells.first == 'Aktion' || cells.first == 'Taste') continue;
    if (inDeviations) {
      deviations.addAll(parseCell(cells.first));
    } else {
      rows.add(
        DocRow(
          section,
          cells[0],
          parseCell(cells[1]),
          editor: cells[0].startsWith('*im Editiermodus'),
        ),
      );
    }
  }
  return (rows: rows, deviations: deviations);
}

void main() {
  final ws = createWorkspace();
  final commands = ws.commands.all.toList();

  List<AreoleCommand> bound(DocKey k) => [
    for (final c in commands)
      if (c.shortcuts.any(k.matches)) c,
  ];

  test('Doku wird vollständig gelesen', () {
    final doc = readDoc();
    expect(doc.rows.length, greaterThan(90));
    expect(doc.deviations.map((d) => d.text), contains('Tab'));
    for (final r in doc.rows) {
      expect(r.keys, isNotEmpty, reason: '${r.section}: ${r.action}');
    }
    final all = [for (final r in doc.rows) ...r.keys.map((k) => k.text)];
    expect(all.length, greaterThan(150));
    expect(
      all,
      containsAll([
        'Strg+Umschalt+F5',
        'Alt+Umschalt+9',
        'Strg+Umschalt+0',
        'Alt+Umschalt+komma',
        'Strg+→',
        'Bild↓',
        'Alt+Umschalt+↓',
        'Strg+Umschalt+Leertaste',
      ]),
    );
    // Die Prüfung erkennt Lücken.
    expect(bound(parseKey('Strg+Alt+Umschalt+Q')!), isEmpty);
  });

  test('jede Taste der Referenz ist belegt (sonst Abweichung laut 6.2)', () {
    final doc = readDoc();
    final missing = <String>[];
    // Tasten, die der Inline-Editor selbst kennt (Textfeld).
    const editorNative = {
      'Umschalt+Enter',
      'Pos1',
      'Strg+Pos1',
      'Strg+Ende',
      'Esc',
    };
    for (final r in doc.rows) {
      for (final k in r.keys) {
        if (doc.deviations.any(
          (d) =>
              d.keys.containsAll(k.keys) &&
              d.ctrl == k.ctrl &&
              d.shift == k.shift &&
              d.alt == k.alt,
        )) {
          continue;
        }
        if (r.editor) {
          final inEditor =
              MapCanvas.editorShortcuts.any((s) => k.matches(s.activator)) ||
              editorNative.contains(k.text);
          if (!inEditor) missing.add('${r.action}: $k (Editor)');
          continue;
        }
        if (bound(k).isEmpty) missing.add('${r.section} · ${r.action}: $k');
      }
    }
    expect(missing, isEmpty, reason: missing.join('\n'));
  });

  test('keine Taste doppelt belegt (gleicher Gültigkeitsbereich)', () {
    final seen = <String, String>{};
    final dupes = <String>[];
    for (final c in commands) {
      for (final s in c.shortcuts) {
        final sig = '${s.trigger.keyId}|${s.control}|${s.shift}|${s.alt}';
        for (final scope in [
          c.scope.name,
          if (c.scope == CommandScope.global) 'canvas',
        ]) {
          final key = '$sig|$scope';
          final other = seen[key];
          if (other != null && other != c.id) {
            dupes.add('${formatShortcut(s)}: $other ↔ ${c.id}');
          }
          seen[key] = c.id;
        }
      }
    }
    expect(dupes, isEmpty, reason: dupes.join('\n'));
  });

  test('Kollisionen wie die Referenz belegt', () {
    String? id(String key) {
      final k = parseKey(key)!;
      final b = bound(k);
      return b.isEmpty ? null : b.single.id;
    }

    expect(id('Strg+Umschalt+G'), InputIds.fontColor);
    expect(id('Strg+Umschalt+C'), InputIds.fillColor);
    expect(id('Strg+Umschalt+N'), 'library.toggle');
    expect(id('Strg+Alt+G'), 'view.mode.gantt');
    expect(id('Strg+Alt+N'), 'file.newFromTemplate');
    expect(id('Strg+Umschalt+Leertaste'), 'format.painter');
    expect(id('Strg+Alt+K'), 'task.toggleDone');
    expect(id('Umschalt+F3'), InputIds.selectSubtopics);
    expect(id('F11'), InputIds.notesWindow);
    expect(id('Strg+F11'), 'review.comment.new');
    expect(id('Strg+Umschalt+F5'), InputIds.label);
    expect(id('Strg+Umschalt+D'), InputIds.dateTimeNow);
    expect(id('Alt+Strg+D'), InputIds.dateTime);
    expect(id('Alt+Strg+Enter'), InputIds.splitTopics);
    expect(id('Alt+Strg+Einfg'), InputIds.splitSubtopics);
    expect(id('Alt+Strg+C'), InputIds.copyAsLink);
    expect(id('Strg+Umschalt+V'), InputIds.pasteCallout);
    expect(id('Alt+Strg+V'), InputIds.pasteNext);
    expect(id('Alt+Strg+Umschalt+V'), InputIds.pasteInside);
    expect(id('Rücktaste'), InputIds.selectBack);
    expect(id('Umschalt+Rücktaste'), InputIds.selectForward);
    expect(id('Strg+Rücktaste'), 'nav.parent');
    expect(id('Umschalt+Tab'), 'nav.prev');
    expect(id('Tab'), 'insert.subtopic', reason: 'Abweichung laut 6.2');
    expect(id('Strg+J'), 'content.link.open');
    expect(id('Strg+Umschalt+Y'), InputIds.linkAdd);
    expect(id('F8'), 'present.start');
    expect(id('Umschalt+F9'), 'present.start');
    expect(id('Strg+Ende'), InputIds.selectLast);
    expect(id('F1'), InputIds.shortcutsHelp);
  });
}
