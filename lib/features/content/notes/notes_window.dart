// Notizenfenster wie in der Referenz (Strg+T): bleibt offen, zeigt immer die
// Notiz des ausgewählten Zweigs, verschiebbar (Kopfzeile ziehen) und in der
// Größe veränderbar (Ecke unten rechts). Auf dem Handy als Bottom-Sheet.

import 'package:flutter/material.dart';

import '../../../design/areole_sheet.dart';
import '../../../design/areole_theme.dart';
import '../../../design/tokens.dart';
import '../../shell/commands.dart';
import '../../shell/workspace.dart';
import '../content_actions.dart';
import 'note_editor.dart';

abstract final class NotesWindow {
  static final Map<Workspace, OverlayEntry> _open = {};
  static final Map<Workspace, GlobalKey<NoteEditorState>> _editors = {};

  static bool isOpen(Workspace ws) => _open.containsKey(ws);

  /// Öffnet das Fenster (bzw. fokussiert den Editor, wenn es offen ist).
  static void open(CommandContext ctx) {
    final ws = ctx.workspace;
    final mobile = MediaQuery.sizeOf(ctx.context).width < 600;
    if (mobile) {
      _sheet(ctx);
      return;
    }
    if (_open.containsKey(ws)) {
      _editors[ws]?.currentState?.focus();
      return;
    }
    final overlay = Overlay.of(ctx.context, rootOverlay: true);
    final key = GlobalKey<NoteEditorState>();
    _editors[ws] = key;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => _NotesWindowView(
        ctx: CommandContext(ws, context),
        editorKey: key,
        onClose: () => close(ws),
      ),
    );
    _open[ws] = entry;
    overlay.insert(entry);
  }

  static void close(Workspace ws) {
    _editors.remove(ws)?.currentState?.save();
    _open.remove(ws)?.remove();
  }

  static void toggle(CommandContext ctx) =>
      isOpen(ctx.workspace) ? close(ctx.workspace) : open(ctx);

  static Future<void> _sheet(CommandContext ctx) async {
    final doc = ctx.doc;
    final topic = doc?.primary;
    if (doc == null || topic == null) return;
    await showAreoleSheet<void>(
      context: ctx.context,
      heightFactor: 0.82,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                Icon(
                  Icons.sticky_note_2_outlined,
                  size: 18,
                  color: context.palette.accent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    topic.text.isEmpty ? 'Notizen' : topic.text,
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Fertig'),
                ),
              ],
            ),
          ),
          Expanded(
            child: NoteEditor(
              doc: doc,
              topicId: topic.id,
              autofocus: true,
              onOpenLink: (u) => ContentActions.openUrl(ctx, u),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotesWindowView extends StatefulWidget {
  const _NotesWindowView({
    required this.ctx,
    required this.editorKey,
    required this.onClose,
  });
  final CommandContext ctx;
  final GlobalKey<NoteEditorState> editorKey;
  final VoidCallback onClose;

  @override
  State<_NotesWindowView> createState() => _NotesWindowViewState();
}

class _NotesWindowViewState extends State<_NotesWindowView> {
  Offset? _pos;
  Size _size = const Size(440, 340);

  Workspace get ws => widget.ctx.workspace;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final screen = MediaQuery.sizeOf(context);
    final size = Size(
      _size.width.clamp(300, screen.width - 16),
      _size.height.clamp(200, screen.height - 16),
    );
    final def = Offset(
      screen.width - size.width - (ws.sidebarOpen ? 312 : 0) - 28,
      screen.height - size.height - 136,
    );
    final pos = _pos ?? def;
    final left = pos.dx.clamp(8, screen.width - size.width - 8).toDouble();
    final top = pos.dy.clamp(8, screen.height - size.height - 8).toDouble();
    return Positioned(
      left: left,
      top: top,
      width: size.width,
      height: size.height,
      child: Material(
        key: const Key('notes-window'),
        color: p.chrome,
        elevation: 14,
        shadowColor: p.isDark ? Colors.black : const Color(0x66101820),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.xl),
          side: BorderSide(color: p.chromeLine),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  onPanUpdate: (d) =>
                      setState(() => _pos = Offset(left, top) + d.delta),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.move,
                    child: _header(context),
                  ),
                ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: ws,
                    builder: (context, _) {
                      final doc = ws.current?.document;
                      final topic = ws.showingStart ? null : doc?.primary;
                      if (doc == null || topic == null) {
                        return Center(
                          child: Text(
                            'Kein Zweig ausgewählt',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: p.textMuted),
                          ),
                        );
                      }
                      return NoteEditor(
                        key: widget.editorKey,
                        doc: doc,
                        topicId: topic.id,
                        autofocus: true,
                        onOpenLink: (u) =>
                            ContentActions.openUrl(widget.ctx, u),
                      );
                    },
                  ),
                ),
              ],
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: GestureDetector(
                onPanUpdate: (d) => setState(
                  () => _size = Size(
                    size.width + d.delta.dx,
                    size.height + d.delta.dy,
                  ),
                ),
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeDownRight,
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CustomPaint(painter: _GripPainter(p.textMuted)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: ws,
      builder: (context, _) {
        final topic = ws.showingStart ? null : ws.current?.document.primary;
        return Container(
          height: 46,
          padding: const EdgeInsets.only(left: 16, right: 6),
          decoration: BoxDecoration(
            color: p.chromeRaised,
            border: Border(bottom: BorderSide(color: p.chromeLine)),
          ),
          child: Row(
            children: [
              Icon(Icons.sticky_note_2_outlined, size: 17, color: p.accent),
              const SizedBox(width: 10),
              Text(
                'Notizen',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              if (topic != null) ...[
                Text(
                  '  ·  ',
                  style: TextStyle(color: p.textMuted, fontSize: 13),
                ),
                Expanded(
                  child: Text(
                    topic.text.isEmpty ? '(ohne Text)' : topic.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13,
                      color: p.textBody,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              IconButton(
                tooltip: 'In der Seitenleiste zeigen',
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  ws.sidebarPanel = 'notes';
                  widget.onClose();
                },
                icon: Icon(Icons.vertical_split_outlined, color: p.textBody),
              ),
              IconButton(
                key: const Key('notes-window-close'),
                tooltip: 'Schließen',
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                onPressed: widget.onClose,
                icon: Icon(Icons.close_rounded, color: p.textBody),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GripPainter extends CustomPainter {
  _GripPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i <= 3; i++) {
      final d = i * 4.0;
      canvas.drawLine(
        Offset(size.width - 3, size.height - 3 - d),
        Offset(size.width - 3 - d, size.height - 3),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GripPainter old) => old.color != color;
}
