// Kontextleiste am ausgewählten Zweig (Konzept §2): eine schwebende Leiste
// im INTSODE-Stil mit den häufigsten Befehlen – Unterzweig, Nebenzweig,
// Anmerkung, Notizen, Link, Abhaken, Fett, Füll- und Schriftfarbe, Menü.
// Sie erscheint nach einer kurzen Ruhepause der Auswahl (kein Flackern beim
// Durchlaufen mit den Pfeiltasten), weicht anderen Zweigen aus (oben, unten,
// rechts, links) und ist abschaltbar (Ansicht → „Kontextleiste am Zweig“,
// gespeichert). Nicht auf dem Handy (dort Langdruck-Menü und „+“), nicht beim
// Bearbeiten (eigene Mini-Symbolleiste), Ziehen oder im Abhak-Modus.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../canvas/canvas_controller.dart';
import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'input_ids.dart';

/// Schalter der Kontextleiste (Standard: an).
abstract final class ContextBarSettings {
  static const _key = 'areole.contextBar';
  static final ValueNotifier<bool> enabled = ValueNotifier(true)
    ..addListener(_save);
  static bool _loading = false;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _loading = true;
      enabled.value = prefs.getBool(_key) ?? true;
    } catch (_) {
      // Ohne Plattform-Speicher: Standard.
    } finally {
      _loading = false;
    }
  }

  static Future<void> _save() async {
    if (_loading) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, enabled.value);
    } catch (_) {}
  }
}

/// Ein Knopf der Leiste: Befehl aus der Registry.
class _BarItem {
  const _BarItem(this.commandId, this.icon, {this.tip});
  final String commandId;
  final IconData icon;
  final String? tip;
}

const _items = <_BarItem?>[
  _BarItem('insert.subtopic', Icons.subdirectory_arrow_right_rounded),
  _BarItem('insert.sibling', Icons.playlist_add_rounded),
  _BarItem('insert.callout', Icons.chat_bubble_outline_rounded),
  null,
  _BarItem('content.notes', Icons.sticky_note_2_outlined),
  _BarItem('content.link', Icons.link_rounded),
  _BarItem('task.toggleDone', Icons.check_circle_outline_rounded),
  null,
  _BarItem('format.font.bold', Icons.format_bold_rounded),
  _BarItem(InputIds.fillColor, Icons.format_color_fill_rounded),
  _BarItem(InputIds.fontColor, Icons.format_color_text_rounded),
  null,
  _BarItem(
    InputIds.contextMenu,
    Icons.more_horiz_rounded,
    tip: 'Weitere Befehle (Umschalt+F10)',
  ),
];

const _barHeight = 38.0;
const _gap = 10.0;

/// Breite der Leiste (Knöpfe 32 px, Trenner 9 px, Rand 6 px).
double get contextBarWidth {
  var w = 12.0;
  for (final i in _items) {
    w += i == null ? 9 : 32;
  }
  return w;
}

final _anchors = Expando<GlobalKey>('Kontextleiste');

/// Bildschirmpunkt (global) unter dem gewählten Zweig – für Menüs, die an der
/// Auswahl aufgehen (Farben, Kontextmenü per Tastatur). null = unbekannt.
Offset? contextBarAnchor(CommandContext c) {
  final tab = c.tab;
  final id = c.doc?.primaryId;
  if (tab == null || id == null) return null;
  final box = tab.canvas.layout[id];
  final key = _anchors[tab];
  final render = key?.currentContext?.findRenderObject() as RenderBox?;
  if (box == null || render == null || !render.attached) return null;
  final r = box.shapeRect;
  final local = tab.canvas.viewport.toScreen(r.bottomCenter);
  return render.localToGlobal(local + const Offset(0, 6));
}

/// Ebene über der Map-Fläche (registriert in `ws.canvasOverlays`).
Widget contextBarOverlay(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  bool mobile,
) {
  final key = _anchors[tab] ??= GlobalKey(debugLabel: 'Kontextleiste');
  return Positioned.fill(
    key: key,
    child: mobile
        ? const SizedBox.shrink()
        : _ContextBarLayer(ctx: ctx, tab: tab),
  );
}

class _ContextBarLayer extends StatelessWidget {
  const _ContextBarLayer({required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final c = tab.canvas;
    return ListenableBuilder(
      listenable: Listenable.merge([
        ContextBarSettings.enabled,
        tab.document,
        c,
        c.viewport,
      ]),
      // Die Leiste selbst hängt nicht an der Ansicht: Verschieben und Zoomen
      // setzen nur die Position neu, die Knöpfe bauen sich bei Änderungen
      // von Dokument und Fläche neu auf.
      child: ListenableBuilder(
        listenable: Listenable.merge([tab.document, c]),
        builder: (context, _) =>
            ContextBar(ctx: CommandContext(ctx.workspace, context)),
      ),
      builder: (context, bar) {
        final rect = _placement(c, context);
        if (rect == null) return const SizedBox.shrink();
        final id = tab.document.primaryId!;
        return Stack(
          children: [
            Positioned.fromRect(
              rect: rect,
              child: TweenAnimationBuilder<double>(
                // Neuer Zweig = neue Ruhepause.
                key: ValueKey(id),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 520),
                curve: const Interval(0.55, 1, curve: Curves.easeOut),
                builder: (context, v, child) => IgnorePointer(
                  ignoring: v < 1,
                  child: Opacity(
                    opacity: v,
                    child: Transform.translate(
                      offset: Offset(0, (1 - v) * 4),
                      child: child,
                    ),
                  ),
                ),
                child: bar,
              ),
            ),
          ],
        );
      },
    );
  }

  /// Rechteck der Leiste in Flächenkoordinaten, null = keine Leiste.
  Rect? _placement(MapCanvasController c, BuildContext context) {
    final doc = tab.document;
    if (!ContextBarSettings.enabled.value ||
        ctx.workspace.showingStart ||
        ctx.workspace.current != tab ||
        doc.selection.length != 1 ||
        doc.editingId != null ||
        c.dragging.isNotEmpty ||
        c.rubberBand != null ||
        c.tapInterceptor != null ||
        c.structure.hasObjectSelection ||
        c.structure.editingLabelId != null ||
        c.viewport.scale < 0.3) {
      return null;
    }
    final box = c.layout[doc.primaryId!];
    if (box == null) return null;
    final vp = c.viewport;
    // Ganzer Zweig samt Symbolen und den „+“-Knöpfen am Auswahlrahmen.
    final shape = Rect.fromPoints(
      vp.toScreen(box.rect.topLeft),
      vp.toScreen(box.rect.bottomRight),
    ).inflate(12);
    final size = vp.size;
    if (!(Offset.zero & size).overlaps(shape)) return null;
    final w = contextBarWidth;
    if (size.width < w + 16 || size.height < 160) return null;
    // Platz, den Leisten über der Fläche belegen (Banner, Suche, Zoom …).
    final blocked = c.obstacles.toList();
    Rect clampRect(Rect r) => Rect.fromLTWH(
      r.left.clamp(8, size.width - w - 8).toDouble(),
      r.top.clamp(8, size.height - _barHeight - 8).toDouble(),
      w,
      _barHeight,
    );
    final candidates = [
      for (final dx in [0.0, -w / 2 + 20, w / 2 - 20])
        Rect.fromLTWH(
          shape.center.dx - w / 2 + dx,
          shape.top - _gap - _barHeight,
          w,
          _barHeight,
        ),
      for (final dx in [0.0, -w / 2 + 20, w / 2 - 20])
        Rect.fromLTWH(
          shape.center.dx - w / 2 + dx,
          shape.bottom + _gap,
          w,
          _barHeight,
        ),
      Rect.fromLTWH(
        shape.right + _gap,
        shape.center.dy - _barHeight / 2,
        w,
        _barHeight,
      ),
      Rect.fromLTWH(
        shape.left - _gap - w,
        shape.center.dy - _barHeight / 2,
        w,
        _barHeight,
      ),
    ].map(clampRect).toList();
    // Nur Zweige in der Nähe können eine Stelle überdecken: Vorauswahl im
    // Map-Raum gegen die Hülle aller Stellen (großzügig, damit Rundung beim
    // Umrechnen nichts ausschließt), gerechnet wird wie bisher am Bildschirm.
    final hull = candidates.reduce((a, b) => a.expandToInclude(b)).inflate(1);
    final near = Rect.fromPoints(
      vp.toMap(hull.topLeft),
      vp.toMap(hull.bottomRight),
    );
    final others = [
      for (final b in c.layout.paintOrder)
        if (b.id != box.id && b.rect.overlaps(near))
          Rect.fromPoints(
            vp.toScreen(b.rect.topLeft),
            vp.toScreen(b.rect.bottomRight),
          ),
    ];
    // Erste Stelle ohne Überdeckung; sonst die mit der kleinsten (die Leiste
    // darf den gewählten Zweig und schwebende Leisten nie verdecken).
    double cost(Rect r) {
      if (r.inflate(2).overlaps(shape) || blocked.any((o) => o.overlaps(r))) {
        return double.infinity;
      }
      var a = 0.0;
      for (final o in others) {
        final x = o.intersect(r);
        if (x.width > 0 && x.height > 0) a += x.width * x.height;
      }
      return a;
    }

    Rect? best;
    var bestCost = double.infinity;
    for (final r in candidates) {
      final c = cost(r);
      if (c == 0) return r;
      if (c < bestCost) {
        best = r;
        bestCost = c;
      }
    }
    return best;
  }
}

/// Die Leiste selbst (auch für Screenshots/Tests einzeln nutzbar).
class ContextBar extends StatelessWidget {
  const ContextBar({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      key: const Key('context-bar'),
      color: p.chrome,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        side: BorderSide(color: p.chromeLine),
      ),
      shadowColor: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AreoleRadius.l),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F101820),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in _items)
                if (item == null)
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: p.chromeLine,
                  )
                else
                  _button(context, item),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(BuildContext context, _BarItem item) {
    final p = context.palette;
    final cmd = ctx.workspace.commands[item.commandId];
    if (cmd == null) return const SizedBox(width: 32);
    final enabled = cmd.enabled(ctx);
    final checked = cmd.isChecked?.call(ctx) ?? false;
    final shortcut = cmd.shortcutLabel;
    final tip =
        item.tip ?? (shortcut == null ? cmd.label : '${cmd.label} ($shortcut)');
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 400),
      child: InkResponse(
        key: Key('context-bar-${item.commandId}'),
        radius: 18,
        onTap: enabled ? () => cmd.run(ctx) : null,
        child: Container(
          width: 32,
          height: 32,
          decoration: checked
              ? BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(AreoleRadius.m),
                )
              : null,
          child: Icon(
            item.icon,
            size: 18,
            color: !enabled
                ? p.textMuted.withValues(alpha: 0.45)
                : checked
                ? p.accent
                : p.textBody,
          ),
        ),
      ),
    );
  }
}
