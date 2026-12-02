// Suchleiste (Strg+F) mit Ersetzen (Strg+H): schwebt oben rechts über Map
// und Gliederung. Enter/F3 = nächster Treffer, Umschalt+Enter/Umschalt+F3 =
// voriger, Esc = schließen (Fokus zurück an die Ansicht).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'search_controller.dart';
import 'search_engine.dart';

class MapSearchBar extends StatefulWidget {
  const MapSearchBar({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  State<MapSearchBar> createState() => _MapSearchBarState();
}

class _MapSearchBarState extends State<MapSearchBar> {
  late final TextEditingController _find;
  late final TextEditingController _replace;
  final FocusNode _findFocus = FocusNode(debugLabel: 'SearchFind');
  final FocusNode _replaceFocus = FocusNode(debugLabel: 'SearchReplace');
  FocusNode? _returnFocus;
  int _focusRequest = -1;

  MapSearchController get s => MapSearchController.of(widget.tab);

  @override
  void initState() {
    super.initState();
    _find = TextEditingController(text: s.query)
      ..selection = TextSelection(baseOffset: 0, extentOffset: s.query.length);
    _replace = TextEditingController(text: s.replacement);
    final prev = FocusManager.instance.primaryFocus;
    if (prev != null && prev != _findFocus && prev != _replaceFocus) {
      _returnFocus = prev;
    }
  }

  @override
  void dispose() {
    _find.dispose();
    _replace.dispose();
    _findFocus.dispose();
    _replaceFocus.dispose();
    super.dispose();
  }

  void _close() {
    s.close();
    widget.ctx.workspace.views.refresh();
    final f = _returnFocus;
    if (f != null && f.context != null && f.canRequestFocus) {
      f.requestFocus();
    } else {
      // Sonst zurück auf die Map, damit Kürzel (Strg+Z …) wieder wirken.
      widget.ctx.canvas?.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        // Fokuswunsch über den Controller (erneutes Strg+F / Strg+H).
        if (s.focusRequest != _focusRequest) {
          _focusRequest = s.focusRequest;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (s.replaceMode && s.query.isNotEmpty && s.focusReplace) {
              _replaceFocus.requestFocus();
            } else {
              _findFocus.requestFocus();
              _find.selection = TextSelection(
                baseOffset: 0,
                extentOffset: _find.text.length,
              );
            }
          });
        }
        final count = s.hitTopics.length;
        final status = s.query.isEmpty
            ? ''
            : count == 0
            ? 'Keine Treffer'
            : '${s.current < 0 ? '–' : s.current + 1} / $count';
        final mobile = MediaQuery.sizeOf(context).width < 600;
        return Container(
          key: const Key('search-bar'),
          width: mobile ? double.infinity : 430,
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
          decoration: BoxDecoration(
            color: p.chrome,
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            border: Border.all(color: p.chromeLine),
            boxShadow: AreoleShadows.float(p.brightness),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _icon(
                      s.replaceMode
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      s.replaceMode
                          ? 'Ersetzen ausblenden'
                          : keysText('Ersetzen (Strg+H)'),
                      () => s.setReplaceMode(!s.replaceMode),
                      key: const Key('search-toggle-replace'),
                    ),
                    Expanded(
                      child: _field(
                        p,
                        controller: _find,
                        focus: _findFocus,
                        hint: 'In der Map suchen',
                        icon: Icons.search_rounded,
                        key: const Key('search-field'),
                        onChanged: s.setQuery,
                        onEnter: s.next,
                        onShiftEnter: s.previous,
                        trailing: Text(
                          status,
                          key: const Key('search-status'),
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 11.5,
                            color: count == 0 && s.query.isNotEmpty
                                ? p.warning
                                : p.textMuted,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ),
                    ),
                    _toggle(
                      p,
                      'Aa',
                      'Groß-/Kleinschreibung beachten',
                      s.matchCase,
                      () => s.setOptions(matchCase: !s.matchCase),
                    ),
                    _toggle(
                      p,
                      'W',
                      'Nur ganze Wörter',
                      s.wholeWord,
                      () => s.setOptions(wholeWord: !s.wholeWord),
                    ),
                    _icon(
                      Icons.keyboard_arrow_up_rounded,
                      'Voriger Treffer (Umschalt+F3)',
                      s.previous,
                      key: const Key('search-prev'),
                    ),
                    _icon(
                      Icons.keyboard_arrow_down_rounded,
                      'Nächster Treffer (F3)',
                      s.next,
                      key: const Key('search-next'),
                    ),
                    _icon(
                      Icons.select_all_rounded,
                      'Alles suchen (alle Treffer auswählen)',
                      s.hitCount == 0 ? null : s.selectAllHits,
                      key: const Key('search-select-all'),
                    ),
                    _icon(
                      Icons.close_rounded,
                      'Schließen (Esc)',
                      _close,
                      key: const Key('search-close'),
                    ),
                  ],
                ),
                if (s.replaceMode) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const SizedBox(width: 32),
                      Expanded(
                        child: _field(
                          p,
                          controller: _replace,
                          focus: _replaceFocus,
                          hint: 'Ersetzen durch',
                          icon: Icons.find_replace_rounded,
                          key: const Key('replace-field'),
                          onChanged: (v) => s.replacement = v,
                          onEnter: _replaceOne,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _action(
                        p,
                        'Ersetzen',
                        _replaceOne,
                        key: const Key('replace-one'),
                      ),
                      const SizedBox(width: 4),
                      _action(
                        p,
                        'Alle',
                        _replaceAll,
                        key: const Key('replace-all'),
                        filled: true,
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 32),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final f in SearchField.values) _fieldChip(p, f),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _replaceOne() {
    s.replacement = _replace.text;
    s.replaceCurrent();
  }

  void _replaceAll() {
    s.replacement = _replace.text;
    final n = s.replaceAll();
    widget.ctx.toast(
      n == 0
          ? 'Nichts ersetzt.'
          : '$n ${n == 1 ? 'Stelle' : 'Stellen'} ersetzt – ${keysText('Strg+Z')} macht es rückgängig.',
    );
  }

  Widget _field(
    AreolePalette p, {
    required TextEditingController controller,
    required FocusNode focus,
    required String hint,
    required IconData icon,
    required ValueChanged<String> onChanged,
    required VoidCallback onEnter,
    VoidCallback? onShiftEnter,
    Widget? trailing,
    Key? key,
  }) {
    return CallbackShortcuts(
      bindings: platformBindings({
        const SingleActivator(LogicalKeyboardKey.enter): onEnter,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): onEnter,
        const SingleActivator(LogicalKeyboardKey.f3): s.next,
        const SingleActivator(LogicalKeyboardKey.f3, shift: true): s.previous,
        const SingleActivator(LogicalKeyboardKey.enter, shift: true):
            ?onShiftEnter,
        const SingleActivator(LogicalKeyboardKey.escape): _close,
        const SingleActivator(LogicalKeyboardKey.keyH, control: true): () {
          s.setReplaceMode(true);
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _replaceFocus.requestFocus(),
          );
        },
      }),
      child: ListenableBuilder(
        listenable: focus,
        builder: (context, child) => Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: p.chromeRaised,
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            border: Border.all(color: focus.hasFocus ? p.accent : p.chromeLine),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: p.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  key: key,
                  controller: controller,
                  focusNode: focus,
                  onChanged: onChanged,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 13.5,
                    color: p.text,
                  ),
                  cursorColor: p.accent,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: hint,
                    hintStyle: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13.5,
                      color: p.textMuted,
                    ),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }

  Widget _icon(IconData icon, String tip, VoidCallback? onTap, {Key? key}) {
    final p = context.palette;
    return Tooltip(
      message: tip,
      child: InkResponse(
        key: key,
        onTap: onTap,
        radius: 16,
        child: SizedBox(
          width: 30,
          height: 32,
          child: Icon(
            icon,
            size: 19,
            color: onTap == null ? p.textMuted.withValues(alpha: 0.5) : p.textBody,
          ),
        ),
      ),
    );
  }

  Widget _toggle(
    AreolePalette p,
    String label,
    String tip,
    bool on,
    VoidCallback onTap,
  ) => Tooltip(
    message: tip,
    child: InkWell(
      borderRadius: BorderRadius.circular(AreoleRadius.s),
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        margin: const EdgeInsets.only(left: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? p.accentSoft : null,
          border: Border.all(color: on ? p.accent : Colors.transparent),
          borderRadius: BorderRadius.circular(AreoleRadius.s),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: kAreoleFont,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: on ? p.accent : p.textMuted,
            decoration: label == 'W' ? TextDecoration.underline : null,
          ),
        ),
      ),
    ),
  );

  Widget _action(
    AreolePalette p,
    String label,
    VoidCallback onTap, {
    Key? key,
    bool filled = false,
  }) => SizedBox(
    height: 32,
    child: filled
        ? FilledButton(
            key: key,
            onPressed: s.query.isEmpty ? null : onTap,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              visualDensity: VisualDensity.compact,
            ),
            child: Text(label),
          )
        : OutlinedButton(
            key: key,
            onPressed: s.query.isEmpty ? null : onTap,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              visualDensity: VisualDensity.compact,
            ),
            child: Text(label),
          ),
  );

  Widget _fieldChip(AreolePalette p, SearchField f) {
    final on = s.fields.contains(f);
    return InkWell(
      key: Key('search-scope-${f.name}'),
      borderRadius: BorderRadius.circular(AreoleRadius.pill),
      onTap: () {
        final next = {...s.fields};
        if (on) {
          next.remove(f);
        } else {
          next.add(f);
        }
        s.setOptions(fields: next);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: on ? p.accentSoft : null,
          borderRadius: BorderRadius.circular(AreoleRadius.pill),
          border: Border.all(color: on ? Colors.transparent : p.chromeLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (on) ...[
              Icon(Icons.check_rounded, size: 12, color: p.accent),
              const SizedBox(width: 3),
            ],
            Text(
              f.label,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: on ? p.accent : p.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
