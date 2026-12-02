// Notiz-Editor (Seitenleiste und Notizenfenster): Symbolleiste + Textfeld.
//
// Speichert verzögert (700 ms nach der letzten Änderung, beim Verlassen und
// beim Zweigwechsel) als ein Undo-Schritt pro Schreibphase. Geschrieben wird
// nur, wenn wirklich bearbeitet wurde – unberührte Notizen bleiben
// Zeichen für Zeichen, wie die Referenz sie gespeichert hat.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../canvas/inline_rich_editor.dart' show kInlineTextColors;
import '../../../design/areole_theme.dart';
import '../../../design/platform_keys.dart';
import '../../../design/tokens.dart';
import '../../../document/map_document.dart';
import '../content_actions.dart';
import 'note_codec.dart';
import 'note_controller.dart';

class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.doc,
    required this.topicId,
    this.autofocus = false,
    this.onOpenLink,
  });

  final MapDocument doc;
  final String topicId;
  final bool autofocus;

  /// Link unter dem Cursor öffnen (Strg+Klick bzw. Knopf).
  final void Function(String url)? onOpenLink;

  @override
  State<NoteEditor> createState() => NoteEditorState();
}

class NoteEditorState extends State<NoteEditor> {
  late NoteEditingController _c;
  final FocusNode _focus = FocusNode(debugLabel: 'NoteEditor');
  Timer? _debounce;
  bool _dirty = false;

  /// XHTML, das zuletzt geladen bzw. geschrieben wurde.
  String? _known;
  late String _topicId;

  NoteEditingController get controller => _c;

  @override
  void initState() {
    super.initState();
    _topicId = widget.topicId;
    _known = widget.doc.findById(_topicId)?.notesXhtml;
    _c = NoteEditingController(parseNote(_known))..onEdited = _onEdited;
    widget.doc.addListener(_onDoc);
    // Speichern/Schließen übernimmt eine noch nicht geschriebene Notiz.
    widget.doc.addPendingEditor(save);
    _focus.addListener(() {
      if (!_focus.hasFocus) save();
    });
  }

  @override
  void didUpdateWidget(NoteEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.doc != widget.doc) {
      _saveTo(old.doc);
      old.doc.removeListener(_onDoc);
      old.doc.removePendingEditor(save);
      widget.doc.addListener(_onDoc);
      widget.doc.addPendingEditor(save);
      _reload();
    } else if (old.topicId != widget.topicId) {
      save();
      _reload();
    }
  }

  @override
  void dispose() {
    save();
    _debounce?.cancel();
    widget.doc.removeListener(_onDoc);
    widget.doc.removePendingEditor(save);
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _reload() {
    _topicId = widget.topicId;
    _known = widget.doc.findById(_topicId)?.notesXhtml;
    _dirty = false;
    _c.load(parseNote(_known));
  }

  /// Notiz wurde außerhalb geändert (Rückgängig, anderes Fenster).
  void _onDoc() {
    final current = widget.doc.findById(_topicId)?.notesXhtml;
    if (current == _known || (_focus.hasFocus && _dirty)) return;
    _known = current;
    _dirty = false;
    _c.load(parseNote(current));
  }

  void _onEdited() {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), save);
  }

  /// Schreibt die Notiz ins Modell (ein Undo-Schritt), falls bearbeitet.
  void save() => _saveTo(widget.doc);

  void _saveTo(MapDocument doc) {
    _debounce?.cancel();
    if (!_dirty) return;
    _dirty = false;
    final xhtml = encodeNote(_c.content);
    _known = xhtml;
    ContentActions.setNote(doc, _topicId, xhtml);
  }

  void focus() => _focus.requestFocus();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    _c.style = NoteEditorStyle(
      accent: p.accent,
      muted: p.textMuted,
      blockBackground: p.accentSoft,
      adaptColor: p.adaptText,
    );
    final base = TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 14,
      height: 1.5,
      color: p.text,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NoteToolbar(
          controller: _c,
          onLink: () => _editLink(context),
          onOpenLink: widget.onOpenLink,
        ),
        Divider(height: 1, color: p.chromeLine),
        Expanded(
          child: CallbackShortcuts(
            bindings: platformBindings({
              const SingleActivator(
                LogicalKeyboardKey.keyB,
                control: true,
              ): () =>
                  _c.toggle(NoteToggle.bold),
              const SingleActivator(
                LogicalKeyboardKey.keyI,
                control: true,
              ): () =>
                  _c.toggle(NoteToggle.italic),
              const SingleActivator(
                LogicalKeyboardKey.keyU,
                control: true,
              ): () =>
                  _c.toggle(NoteToggle.underline),
              const SingleActivator(
                LogicalKeyboardKey.keyF,
                control: true,
                shift: true,
              ): () =>
                  _c.toggle(NoteToggle.bold),
              const SingleActivator(
                LogicalKeyboardKey.keyK,
                control: true,
                shift: true,
              ): () =>
                  _c.toggle(NoteToggle.italic),
              const SingleActivator(
                LogicalKeyboardKey.keyU,
                control: true,
                shift: true,
              ): () =>
                  _c.toggle(NoteToggle.underline),
              const SingleActivator(
                LogicalKeyboardKey.keyS,
                control: true,
                shift: true,
              ): () =>
                  _c.toggle(NoteToggle.strike),
              const SingleActivator(
                LogicalKeyboardKey.keyK,
                control: true,
              ): () =>
                  _editLink(context),
              const SingleActivator(LogicalKeyboardKey.space, control: true):
                  _c.clearFormatting,
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  _focus.unfocus(),
            }),
            child: TextField(
              key: const Key('note-editor-field'),
              controller: _c,
              focusNode: _focus,
              autofocus: widget.autofocus,
              maxLines: null,
              expands: true,
              keyboardType: TextInputType.multiline,
              textAlignVertical: TextAlignVertical.top,
              style: base,
              cursorColor: p.accent,
              decoration: InputDecoration(
                hintText: 'Notiz schreiben …',
                hintStyle: base.copyWith(color: p.textMuted),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _editLink(BuildContext context) async {
    final current = _c.link;
    final sel = _c.selection;
    final url = await showDialog<String>(
      context: context,
      builder: (_) => _NoteLinkDialog(initial: current ?? ''),
    );
    if (!mounted || url == null) return;
    _c.selection = sel;
    _c.setLink(url.isEmpty ? null : url);
    _focus.requestFocus();
  }
}

/// Symbolleiste des Notiz-Editors (Referenz: Notizen-Symbolleiste).
class NoteToolbar extends StatelessWidget {
  const NoteToolbar({
    super.key,
    required this.controller,
    required this.onLink,
    this.onOpenLink,
  });
  final NoteEditingController controller;
  final VoidCallback onLink;
  final void Function(String url)? onOpenLink;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final link = c.link;
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Wrap(
            spacing: 2,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ToolButton(
                key: const Key('note-bold'),
                tip: keysText('Fett (Strg+B)'),
                active: c.isActive(NoteToggle.bold),
                onTap: () => c.toggle(NoteToggle.bold),
                child: const _Glyph('B', weight: FontWeight.w800),
              ),
              _ToolButton(
                key: const Key('note-italic'),
                tip: keysText('Kursiv (Strg+I)'),
                active: c.isActive(NoteToggle.italic),
                onTap: () => c.toggle(NoteToggle.italic),
                child: const _Glyph('I', italic: true),
              ),
              _ToolButton(
                key: const Key('note-underline'),
                tip: keysText('Unterstrichen (Strg+U)'),
                active: c.isActive(NoteToggle.underline),
                onTap: () => c.toggle(NoteToggle.underline),
                child: const _Glyph('U', deco: TextDecoration.underline),
              ),
              _ToolButton(
                key: const Key('note-strike'),
                tip: keysText('Durchgestrichen (Strg+Umschalt+S)'),
                active: c.isActive(NoteToggle.strike),
                onTap: () => c.toggle(NoteToggle.strike),
                child: const _Glyph('S', deco: TextDecoration.lineThrough),
              ),
              _sep(p),
              _ToolButton(
                tip: 'Schrift kleiner',
                onTap: () => c.stepSize(-1),
                child: const Icon(Icons.text_decrease_rounded, size: 17),
              ),
              SizedBox(
                width: 26,
                child: Text(
                  _fmt(c.sizePt ?? 10),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: p.textBody,
                  ),
                ),
              ),
              _ToolButton(
                tip: 'Schrift größer',
                onTap: () => c.stepSize(1),
                child: const Icon(Icons.text_increase_rounded, size: 17),
              ),
              _ColorMenu(controller: c),
              _sep(p),
              _ToolButton(
                key: const Key('note-bullets'),
                tip: 'Aufzählung',
                active: c.isList(NoteList.bullet),
                onTap: () => c.toggleList(NoteList.bullet),
                child: const Icon(Icons.format_list_bulleted_rounded, size: 18),
              ),
              _ToolButton(
                key: const Key('note-numbers'),
                tip: 'Nummerierung',
                active: c.isList(NoteList.ordered),
                onTap: () => c.toggleList(NoteList.ordered),
                child: const Icon(Icons.format_list_numbered_rounded, size: 18),
              ),
              _sep(p),
              _ToolButton(
                key: const Key('note-link'),
                tip: link == null
                    ? keysText('Link einfügen (Strg+K)')
                    : 'Link bearbeiten',
                active: link != null,
                onTap: onLink,
                child: const Icon(Icons.link_rounded, size: 18),
              ),
              if (link != null && onOpenLink != null)
                _ToolButton(
                  tip: 'Link öffnen: $link',
                  onTap: () => onOpenLink!(link),
                  child: const Icon(Icons.open_in_new_rounded, size: 16),
                ),
              _ToolButton(
                tip: keysText('Formatierung löschen (Strg+Leertaste)'),
                onTap: c.clearFormatting,
                child: const Icon(Icons.format_clear_rounded, size: 17),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

  Widget _sep(AreolePalette p) => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 4),
    color: p.chromeLine,
  );
}

class _Glyph extends StatelessWidget {
  const _Glyph(
    this.text, {
    this.weight = FontWeight.w600,
    this.italic = false,
    this.deco,
  });
  final String text;
  final FontWeight weight;
  final bool italic;
  final TextDecoration? deco;

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color;
    return Text(
      text,
      style: TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 14.5,
        fontWeight: weight,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        decoration: deco,
        decorationColor: color,
        color: color,
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    super.key,
    required this.tip,
    required this.onTap,
    required this.child,
    this.active = false,
  });
  final String tip;
  final VoidCallback onTap;
  final Widget child;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = active ? p.accent : p.textBody;
    return Tooltip(
      message: tip,
      child: InkWell(
        onTap: onTap,
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? p.accentSoft : null,
            borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
          ),
          child: IconTheme(
            data: IconThemeData(color: fg, size: 18),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: fg),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Schriftfarbe: Knopf mit Farbbalken, Auswahl als Menü (MenuAnchor hält
/// den Fokus im Editor nicht, deshalb gibt es nach der Wahl den Fokus zurück).
class _ColorMenu extends StatelessWidget {
  const _ColorMenu({required this.controller});
  final NoteEditingController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cur = controller.color;
    return MenuAnchor(
      menuChildren: [
        Padding(
          padding: const EdgeInsets.all(6),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final argb in <int?>[null, ...kInlineTextColors])
                InkWell(
                  key: Key('note-color-${argb?.toRadixString(16) ?? 'auto'}'),
                  customBorder: const CircleBorder(),
                  onTap: () {
                    controller.setColor(argb);
                    MenuController.maybeOf(context)?.close();
                  },
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: argb == null ? p.chrome : p.adaptText(Color(argb)),
                      border: Border.all(
                        color: cur == argb ? p.accent : p.chromeLine,
                        width: cur == argb ? 2 : 1,
                      ),
                    ),
                    child: argb == null
                        ? Icon(
                            Icons.block_rounded,
                            size: 13,
                            color: p.textMuted,
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ],
      builder: (context, menu, _) => _ToolButton(
        key: const Key('note-color'),
        tip: 'Schriftfarbe',
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _Glyph('A'),
            Container(
              width: 14,
              height: 3,
              decoration: BoxDecoration(
                color: cur == null ? p.text : p.adaptText(Color(cur)),
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteLinkDialog extends StatefulWidget {
  const _NoteLinkDialog({required this.initial});
  final String initial;

  @override
  State<_NoteLinkDialog> createState() => _NoteLinkDialogState();
}

class _NoteLinkDialogState extends State<_NoteLinkDialog> {
  late final TextEditingController _url = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _ok() {
    var u = _url.text.trim();
    if (u.isNotEmpty && !RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(u)) {
      u = u.contains('@') ? 'mailto:$u' : 'https://$u';
    }
    Navigator.pop(context, u);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Link in der Notiz'),
      content: SizedBox(
        width: 380,
        child: TextField(
          key: const Key('note-link-url'),
          controller: _url,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Adresse',
            hintText: 'https://… oder E-Mail-Adresse',
          ),
          onSubmitted: (_) => _ok(),
        ),
      ),
      actions: [
        if (widget.initial.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Link entfernen'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _ok, child: const Text('OK')),
      ],
    );
  }
}
