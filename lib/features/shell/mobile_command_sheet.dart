// Befehls-Sheet der unteren Handy-Leiste (Datei · Einfügen · Format …).
//
// Liest wie alle Menüs nur die Befehls-Registry, ordnet aber fürs Handy:
// Gruppen mit Überschrift (statt die Gruppe unter jedem Eintrag zu
// wiederholen), Auswahl-Sätze (Layout, Ansichten) als Kacheln mit sichtbarer
// aktiver Wahl, Symbole/Priorität/Fortschritt als Marker-Leiste, Schalter mit
// Switch, kompakte Zeilen mit passenden Symbolen.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/areole_sheet.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../design/icons/task_markers.dart';
import '../../design/tokens.dart';
import 'command_icons.dart';
import 'commands.dart';

/// Öffnet das Sheet eines Menüs der Handy-Leiste.
Future<void> showMobileCommandSheet(
  BuildContext context,
  CommandContext ctx,
  CommandMenu menu,
) async {
  final chosen = await showAreoleSheet<AreoleCommand>(
    context: context,
    maxHeightFactor: 0.8,
    builder: (sheet) => MobileCommandSheet(ctx: ctx, menu: menu),
  );
  if (chosen != null) await chosen.run(ctx);
}

/// Inhalt des Sheets (eigenes Widget für Tests und Screenshots).
class MobileCommandSheet extends StatelessWidget {
  const MobileCommandSheet({super.key, required this.ctx, required this.menu});
  final CommandContext ctx;
  final CommandMenu menu;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sections = groupCommands(ctx.workspace.commands.forMenu(menu));
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
        child: Text(
          menu.label,
          style: TextStyle(
            fontFamily: kAreoleFont,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: p.text,
          ),
        ),
      ),
    ];
    for (final s in sections) {
      if (s.title != null) children.add(_SectionTitle(s.title!));
      final glyphs = [
        for (final c in s.commands)
          if (commandGlyph(c) != null) c,
      ];
      final choices = _isChoiceSet(s.commands)
          ? [
              for (final c in s.commands)
                if (c.isChecked != null && c.icon != null) c,
            ]
          : const <AreoleCommand>[];
      if (glyphs.length >= 3) {
        children.add(_GlyphStrip(ctx: ctx, commands: glyphs));
      }
      if (choices.isNotEmpty) {
        children.add(_ChoiceGrid(ctx: ctx, commands: choices));
      }
      for (final c in s.commands) {
        if (glyphs.length >= 3 && glyphs.contains(c)) continue;
        if (choices.contains(c)) continue;
        children.add(_CommandRow(ctx: ctx, command: c));
      }
    }
    return ListView(
      key: Key('mobile-sheet-${menu.name}'),
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 12),
      children: children,
    );
  }
}

/// Eine Gruppe im Sheet ([title] null = ohne Überschrift).
class CommandSection {
  CommandSection(this.title, this.commands);
  final String? title;
  final List<AreoleCommand> commands;
}

/// Fasst Befehle je Gruppe zusammen (Reihenfolge des ersten Auftretens;
/// innerhalb der Gruppe die Registry-Reihenfolge).
List<CommandSection> groupCommands(List<AreoleCommand> cmds) {
  final byGroup = <String?, List<AreoleCommand>>{};
  for (final c in cmds) {
    (byGroup[c.group] ??= []).add(c);
  }
  return [for (final e in byGroup.entries) CommandSection(e.key, e.value)];
}

/// Auswahl-Satz (Layout, Ansichten): mindestens drei Schalter mit Symbol –
/// als Kacheln, die aktive Wahl hervorgehoben.
bool _isChoiceSet(List<AreoleCommand> cmds) =>
    cmds.where((c) => c.isChecked != null && c.icon != null).length >= 3;

/// Bezeichnung ohne wiederholten Gruppennamen („Sortieren: Alphabetisch" →
/// „Alphabetisch", „Fortschritt 25 %" → „25 %").
String shortCommandLabel(AreoleCommand c) {
  final g = c.group;
  final l = c.label;
  if (g == null || l.length <= g.length + 1) return l;
  if (!l.toLowerCase().startsWith(g.toLowerCase())) return l;
  final rest = l.substring(g.length);
  if (!rest.startsWith(' ') && !rest.startsWith(':')) return l;
  final trimmed = rest.replaceFirst(RegExp(r'^[:\s]+'), '');
  // „Suchen …" bleibt „Suchen …" (Rest ohne Buchstaben/Ziffern).
  if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(trimmed)) return l;
  return trimmed[0].toUpperCase() + trimmed.substring(1);
}

/// Marker-Grafik eines Befehls (Symbol, Priorität, Fortschritt) und ob der
/// gewählte Zweig sie gerade trägt.
class CommandGlyph {
  CommandGlyph(this.build, this.isActive);
  final Widget Function(double size) build;
  final bool Function(CommandContext ctx) isActive;
}

CommandGlyph? commandGlyph(AreoleCommand c) {
  final id = c.id;
  final icon = RegExp(r'^format\.icon\.(\d)$').firstMatch(id);
  if (icon != null) {
    final i = int.parse(icon.group(1)!) - 1;
    if (i < 0 || i >= StockIcons.quickKeys.length) return null;
    final urn = StockIcons.quickKeys[i];
    return CommandGlyph(
      (s) => StockIconView(urn, size: s),
      (ctx) => ctx.doc?.primary?.icons.contains(urn) ?? false,
    );
  }
  final prio = RegExp(r'^task\.priority\.(\d)$').firstMatch(id);
  if (prio != null) {
    final n = int.parse(prio.group(1)!);
    return CommandGlyph(
      (s) => PriorityMarkerView(n, size: s),
      (ctx) => ctx.doc?.primary?.task.priority == n,
    );
  }
  final prog = RegExp(r'^task\.progress\.(\d+)$').firstMatch(id);
  if (prog != null) {
    final n = int.parse(prog.group(1)!);
    return CommandGlyph(
      (s) => ProgressMarkerView(n, size: s),
      (ctx) => ctx.doc?.primary?.task.percentage == n,
    );
  }
  return null;
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
          color: p.textMuted,
        ),
      ),
    );
  }
}

/// Kompakte Zeile: Symbol · Bezeichnung · (Schalter).
class _CommandRow extends StatelessWidget {
  const _CommandRow({required this.ctx, required this.command});
  final CommandContext ctx;
  final AreoleCommand command;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = command;
    final enabled = c.enabled(ctx);
    final checked = c.isChecked?.call(ctx);
    final color = enabled ? p.textBody : p.textMuted.withValues(alpha: 0.55);
    return InkWell(
      key: Key('mobile-cmd-${c.id}'),
      onTap: enabled ? () => Navigator.pop(context, c) : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 14, 4),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: commandIconWidget(
                  c,
                  size: 21,
                  color: checked == true && enabled ? p.accent : color,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  shortCommandLabel(c),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: enabled ? p.text : color,
                  ),
                ),
              ),
              if (checked != null)
                IgnorePointer(
                  child: Transform.scale(
                    scale: 0.8,
                    child: Switch(
                      value: checked,
                      onChanged: enabled ? (_) {} : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Auswahl-Kacheln (Layout, Ansicht): Symbol über Bezeichnung, aktive Wahl
/// in Signalblau.
class _ChoiceGrid extends StatelessWidget {
  const _ChoiceGrid({required this.ctx, required this.commands});
  final CommandContext ctx;
  final List<AreoleCommand> commands;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 8.0;
        const side = 16.0;
        final avail = box.maxWidth - 2 * side;
        final cols = (avail / 92).floor().clamp(3, 8);
        final w = (avail - gap * (cols - 1)) / cols;
        return Padding(
          padding: const EdgeInsets.fromLTRB(side, 4, side, 6),
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final c in commands) _choiceTile(context, p, c, w)],
          ),
        );
      },
    );
  }

  Widget _choiceTile(
    BuildContext context,
    AreolePalette p,
    AreoleCommand c,
    double w,
  ) {
    final enabled = c.enabled(ctx);
    final active = c.isChecked?.call(ctx) ?? false;
    final fg = !enabled
        ? p.textMuted.withValues(alpha: 0.5)
        : active
        ? p.accent
        : p.textBody;
    return SizedBox(
      width: w,
      child: Material(
        color: active
            ? p.accent.withValues(alpha: p.isDark ? 0.22 : 0.1)
            : p.chromeRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.l),
          side: BorderSide(
            color: active ? p.accent : p.chromeLine,
            width: active ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          key: Key('mobile-cmd-${c.id}'),
          borderRadius: BorderRadius.circular(AreoleRadius.l),
          onTap: enabled ? () => Navigator.pop(context, c) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                commandIconWidget(c, size: 22, color: fg),
                const SizedBox(height: 5),
                SizedBox(
                  height: 28,
                  child: Text(
                    shortCommandLabel(c),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 11.5,
                      height: 1.2,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active ? p.accent : (enabled ? p.text : fg),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Marker-Leiste (Symbole, Priorität 1–9, Fortschritt): runde Knöpfe mit der
/// echten Marker-Grafik; was der gewählte Zweig trägt, ist umrandet.
class _GlyphStrip extends StatelessWidget {
  const _GlyphStrip({required this.ctx, required this.commands});
  final CommandContext ctx;
  final List<AreoleCommand> commands;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, box) {
        // Alle Marker in einer Reihe (Priorität 1–9), Knöpfe höchstens 46.
        final cell = math.min(46.0, (box.maxWidth - 28) / commands.length);
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
          child: Wrap(
            children: [
              for (final c in commands)
                Builder(
                  builder: (context) {
                    final g = commandGlyph(c)!;
                    final enabled = c.enabled(ctx);
                    final active = enabled && g.isActive(ctx);
                    return Tooltip(
                      message: c.label,
                      child: InkWell(
                        key: Key('mobile-cmd-${c.id}'),
                        customBorder: const CircleBorder(),
                        onTap: enabled ? () => Navigator.pop(context, c) : null,
                        child: Container(
                          width: cell,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AreoleRadius.l),
                            color: active
                                ? p.accent.withValues(
                                    alpha: p.isDark ? 0.22 : 0.1,
                                  )
                                : null,
                            border: active
                                ? Border.all(color: p.accent, width: 1.5)
                                : null,
                          ),
                          child: Opacity(
                            opacity: enabled ? 1 : 0.4,
                            child: g.build(math.min(22, cell - 14)),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
