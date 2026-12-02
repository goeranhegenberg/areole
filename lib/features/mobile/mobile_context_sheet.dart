// Kontextmenü auf dem Handy (Langdruck auf einen Zweig): Bottom-Sheet statt
// Popup am Finger. Oben fünf große Schnellaktionen für das, was man beim
// Packen am Handy wirklich braucht, darunter alle übrigen Einträge des
// Kontextmenüs aus der Registry.

import 'package:flutter/material.dart';

import '../../design/areole_sheet.dart';
import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/command_icons.dart';
import '../shell/commands.dart';

/// Befehle, die als große Schnellaktionen oben stehen (Reihenfolge = Anzeige).
const kQuickContextCommands = [
  'insert.subtopic',
  'insert.sibling',
  'edit.rename',
  'task.toggleDone',
  'edit.delete',
];

/// Kurze Beschriftungen für die Schnellaktionen (passen unter das Symbol).
const _quickLabels = {
  'insert.subtopic': 'Unterzweig',
  'insert.sibling': 'Nebenzweig',
  'edit.rename': 'Umbenennen',
  'task.toggleDone': 'Abhaken',
  'edit.delete': 'Löschen',
};

const _quickIcons = {
  'insert.subtopic': Icons.subdirectory_arrow_right_rounded,
  'insert.sibling': Icons.playlist_add_rounded,
  'edit.rename': Icons.edit_outlined,
  'task.toggleDone': Icons.check_circle_outline_rounded,
  'edit.delete': Icons.delete_outline_rounded,
};

/// Zeigt das Kontextmenü als Bottom-Sheet. [title] = Text des Zweigs.
Future<void> showMobileContextSheet(
  BuildContext context,
  CommandContext ctx,
  List<AreoleCommand> commands, {
  String? title,
}) async {
  final quick = [
    for (final id in kQuickContextCommands)
      ?commands.where((c) => c.id == id).firstOrNull,
  ];
  final rest = commands.where((c) => !quick.contains(c)).toList();
  final chosen = await showAreoleSheet<AreoleCommand>(
    context: context,
    maxHeightFactor: 0.75,
    builder: (sheet) =>
        _ContextSheet(ctx: ctx, title: title, quick: quick, rest: rest),
  );
  if (chosen != null) await chosen.run(ctx);
}

class _ContextSheet extends StatelessWidget {
  const _ContextSheet({
    required this.ctx,
    required this.title,
    required this.quick,
    required this.rest,
  });

  final CommandContext ctx;
  final String? title;
  final List<AreoleCommand> quick;
  final List<AreoleCommand> rest;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final heading = title?.replaceAll('\n', ' ').trim();
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          if (heading != null && heading.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                heading,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
            ),
          if (quick.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  for (final c in quick)
                    Expanded(
                      child: _QuickAction(command: c, ctx: ctx),
                    ),
                ],
              ),
            ),
          if (quick.isNotEmpty && rest.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Divider(height: 1, color: p.chromeLine),
            ),
          for (final c in rest)
            ListTile(
              key: Key('ctx-${c.id}'),
              minTileHeight: 52,
              enabled: c.enabled(ctx),
              leading: commandIconWidget(c, color: p.textBody),
              title: Text(c.label),
              onTap: () => Navigator.pop(context, c),
            ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.command, required this.ctx});
  final AreoleCommand command;
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = command.enabled(ctx);
    final danger = command.id == 'edit.delete';
    final color = !enabled
        ? p.textMuted.withValues(alpha: 0.5)
        : danger
        ? AreoleColors.warning
        : p.accent;
    return InkWell(
      key: Key('ctx-quick-${command.id}'),
      borderRadius: BorderRadius.circular(AreoleRadius.l),
      onTap: enabled ? () => Navigator.pop(context, command) : null,
      child: ConstrainedBox(
        // ≥ 48 dp Trefferfläche (Material), hier deutlich mehr.
        constraints: const BoxConstraints(minHeight: 76),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _quickIcons[command.id] ?? command.icon ?? command.menu.icon,
                color: color,
                size: 24,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _quickLabels[command.id] ?? command.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: enabled ? p.textBody : p.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
