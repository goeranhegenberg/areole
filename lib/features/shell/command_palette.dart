// Befehlspalette (Strg+Umschalt+P): Suche über alle registrierten Befehle.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import 'commands.dart';

Future<void> showCommandPalette(CommandContext ctx) async {
  final chosen = await showDialog<AreoleCommand>(
    context: ctx.context,
    barrierColor: Colors.black.withValues(alpha: 0.18),
    builder: (context) => _Palette(ctx: ctx),
  );
  if (chosen != null) await chosen.run(ctx);
}

class _Palette extends StatefulWidget {
  const _Palette({required this.ctx});
  final CommandContext ctx;

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  int _index = 0;
  List<AreoleCommand> _results = [];

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _update() {
    setState(() {
      _results = widget.ctx.workspace.commands.search(_query.text);
      _index = 0;
    });
  }

  void _move(int d) {
    if (_results.isEmpty) return;
    setState(() => _index = (_index + d).clamp(0, _results.length - 1));
    const rowH = 40.0;
    final target = _index * rowH;
    if (target < _scroll.offset) {
      _scroll.jumpTo(target);
    } else if (target + rowH >
        _scroll.offset + _scroll.position.viewportDimension) {
      _scroll.jumpTo(target + rowH - _scroll.position.viewportDimension);
    }
  }

  void _pick([AreoleCommand? c]) {
    final cmd = c ?? (_results.isEmpty ? null : _results[_index]);
    if (cmd == null || !cmd.enabled(widget.ctx)) return;
    Navigator.pop(context, cmd);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Align(
      alignment: const Alignment(0, -0.55),
      child: Material(
        color: p.chrome,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.xl),
          side: BorderSide(color: p.chromeLine),
        ),
        clipBehavior: Clip.antiAlias,
        child: Container(
          width: 580,
          constraints: const BoxConstraints(maxHeight: 460),
          decoration: BoxDecoration(
            boxShadow: AreoleShadows.float(p.brightness),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                      _move(1),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      _move(-1),
                  const SingleActivator(LogicalKeyboardKey.enter): _pick,
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: TextField(
                    key: const Key('palette-search'),
                    controller: _query,
                    autofocus: true,
                    onChanged: (_) => _update(),
                    style: t.titleMedium?.copyWith(fontWeight: FontWeight.w500),
                    decoration: InputDecoration(
                      hintText:
                          'Befehl suchen … (z. B. „Unterthema", „Zeitleiste")',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: p.textMuted,
                        size: 20,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: p.chromeLine),
              Flexible(
                child: _results.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Kein Befehl gefunden.',
                          style: t.bodyMedium,
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: _results.length,
                        itemExtent: 40,
                        itemBuilder: (context, i) {
                          final c = _results[i];
                          final enabled = c.enabled(widget.ctx);
                          final active = i == _index;
                          return InkWell(
                            onTap: () => _pick(c),
                            onHover: (h) {
                              if (h) setState(() => _index = i);
                            },
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: active ? p.accentSoft : null,
                                borderRadius: BorderRadius.circular(
                                  AreoleRadius.m,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    c.icon ?? c.menu.icon,
                                    size: 17,
                                    color: enabled
                                        ? (active ? p.accent : p.textBody)
                                        : p.textMuted.withValues(alpha: 0.5),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      c.label,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.bodyLarge?.copyWith(
                                        color: enabled ? p.text : p.textMuted,
                                        fontWeight: active
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    c.group ?? c.menu.label,
                                    style: t.bodySmall,
                                  ),
                                  if (c.shortcutLabel != null) ...[
                                    const SizedBox(width: 12),
                                    KeyCap(c.shortcutLabel!),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tastenkappe für Kürzel-Anzeige.
class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: p.chromeLine),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: p.textMuted,
          fontFeatures: kTabularFigures,
        ),
      ),
    );
  }
}
