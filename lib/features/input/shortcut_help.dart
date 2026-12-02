// F1 „Tastenkürzel“: alle Kürzel der Registry, nach Menü gruppiert und
// durchsuchbar (Referenz: Hilfe → Tastenkombinationen).

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/dialog_frame.dart';
import '../../design/tokens.dart';
import '../shell/commands.dart';

Future<void> showShortcutHelp(CommandContext c) => showDialog<void>(
  context: c.context,
  builder: (_) => _ShortcutHelp(registry: c.workspace.commands),
);

class _ShortcutHelp extends StatefulWidget {
  const _ShortcutHelp({required this.registry});
  final CommandRegistry registry;

  @override
  State<_ShortcutHelp> createState() => _ShortcutHelpState();
}

class _ShortcutHelpState extends State<_ShortcutHelp> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _q.trim().toLowerCase();
    final groups = <CommandMenu, List<AreoleCommand>>{};
    for (final c in widget.registry.all) {
      if (c.shortcuts.isEmpty) continue;
      final keys = c.shortcuts.map(formatShortcut).toSet().join('  ·  ');
      if (q.isNotEmpty &&
          !c.label.toLowerCase().contains(q) &&
          !keys.toLowerCase().contains(q)) {
        continue;
      }
      (groups[c.menu] ??= []).add(c);
    }
    return AreoleDialogFrame(
      fitContent: true,
      title: 'Tastenkürzel',
      icon: Icons.keyboard_outlined,
      maxWidth: 620,
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Schließen'),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('shortcut-search'),
            autofocus: true,
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Befehl oder Taste suchen …',
              prefixIcon: Icon(Icons.search_rounded, size: 18),
            ),
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: AreoleSpace.m),
          for (final m in CommandMenu.values)
            if (groups[m] case final list?) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Text(
                  m.label,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: p.accent,
                  ),
                ),
              ),
              for (final c in list..sort((a, b) => a.order.compareTo(b.order)))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(c.label, style: TextStyle(color: p.text)),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          c.shortcuts.map(formatShortcut).toSet().join('  ·  '),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 12,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: p.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
        ],
      ),
    );
  }
}
