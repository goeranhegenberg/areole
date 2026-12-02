// Bausteine der Seitenleisten-Register „Markierungen" und „Aufgabe":
// Kopf mit Auswahl, aufklappbare Abschnitte, Listenzeilen, kleine Dialoge.
// Optik INTSODE: ruhig, 4-px-Raster, Signalblau nur für Aktives.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';

/// Kleine Großbuchstaben-Überschrift (wie in der übrigen Shell).
class PanelCaption extends StatelessWidget {
  const PanelCaption(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 10.5,
      letterSpacing: 0.8,
      fontWeight: FontWeight.w600,
      color: color ?? context.palette.textMuted,
    ),
  );
}

/// Kopf eines Registers: ausgewählter Zweig bzw. Zahl der Zweige.
class SelectionHeader extends StatelessWidget {
  const SelectionHeader({super.key, required this.doc, this.emptyHint});
  final MapDocument? doc;
  final String? emptyHint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sel = doc?.selectedTopics ?? const [];
    final title = sel.isEmpty
        ? 'Kein Zweig ausgewählt'
        : sel.length == 1
        ? (sel.single.text.isEmpty ? '(ohne Text)' : sel.single.text)
        : '${sel.length} Zweige';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelCaption(sel.length > 1 ? 'Auswahl' : 'Ausgewählt'),
          const SizedBox(height: 3),
          Text(
            title.replaceAll('\n', ' '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 16,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: sel.isEmpty ? p.textMuted : p.text,
            ),
          ),
          if (sel.isEmpty && emptyHint != null) ...[
            const SizedBox(height: 4),
            Text(
              emptyHint!,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                color: p.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Merkt sich, welche Abschnitte aufgeklappt sind (für die Sitzung).
final Map<String, bool> _expanded = {};

/// Aufklappbarer Abschnitt mit Überschrift, Zähler und Aktionen.
class PanelSection extends StatefulWidget {
  const PanelSection({
    super.key,
    required this.id,
    required this.title,
    required this.child,
    this.count,
    this.actions = const [],
    this.initiallyExpanded = true,
    this.onTitleTap,
  });

  final String id;
  final String title;
  final Widget child;

  /// Zahl rechts neben der Überschrift (Treffer in der Map).
  final int? count;
  final List<Widget> actions;
  final bool initiallyExpanded;

  /// Langdruck/Doppelklick auf den Titel (z. B. Umbenennen).
  final VoidCallback? onTitleTap;

  @override
  State<PanelSection> createState() => _PanelSectionState();
}

class _PanelSectionState extends State<PanelSection> {
  bool get _open => _expanded[widget.id] ?? widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 2),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  key: Key('section-${widget.id}'),
                  borderRadius: BorderRadius.circular(AreoleRadius.m),
                  onTap: () => setState(() => _expanded[widget.id] = !_open),
                  onDoubleTap: widget.onTitleTap,
                  onLongPress: widget.onTitleTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        AnimatedRotation(
                          turns: _open ? 0.25 : 0,
                          duration: AreoleMotion.fast,
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: p.textMuted,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            widget.title,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: kAreoleFont,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.text,
                            ),
                          ),
                        ),
                        if (widget.count != null && widget.count! > 0) ...[
                          const SizedBox(width: 8),
                          CountPill(widget.count!),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              ...widget.actions,
            ],
          ),
        ),
        AnimatedSize(
          duration: AreoleMotion.normal,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open ? widget.child : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Kleine Zahl in einer Kapsel (tabellarische Ziffern).
class CountPill extends StatelessWidget {
  const CountPill(this.count, {super.key, this.active = false});
  final int count;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: active ? p.accentSoft : p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontFamily: kAreoleFont,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          fontFeatures: kTabularFigures,
          color: active ? p.accent : p.textMuted,
        ),
      ),
    );
  }
}

/// Listenzeile: Symbol · Bedeutung · Zähler · Menü. [active] = alle
/// ausgewählten Zweige haben die Markierung, [partly] = einige.
class MarkerRow extends StatefulWidget {
  const MarkerRow({
    super.key,
    required this.leading,
    required this.label,
    this.count = 0,
    this.active = false,
    this.partly = false,
    this.enabled = true,
    this.onTap,
    this.menu,
    this.subtitle,
  });

  final Widget leading;
  final String label;
  final String? subtitle;
  final int count;
  final bool active;
  final bool partly;
  final bool enabled;
  final VoidCallback? onTap;

  /// Einträge des ⋯-Menüs (null = kein Menü).
  final List<PopupMenuEntry<VoidCallback>>? menu;

  @override
  State<MarkerRow> createState() => _MarkerRowState();
}

class _MarkerRowState extends State<MarkerRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = widget.active
        ? p.accentSoft
        : _hover
        ? p.chromeRaised
        : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          child: InkWell(
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            onTap: widget.enabled ? widget.onTap : null,
            onLongPress: widget.menu == null
                ? null
                : () => _openMenu(context, null),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 2, 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: Center(child: widget.leading),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: kAreoleFont,
                              fontSize: 13,
                              fontWeight: widget.active
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: widget.enabled
                                  ? (widget.active ? p.text : p.textBody)
                                  : p.textMuted,
                            ),
                          ),
                          if (widget.subtitle != null)
                            Text(
                              widget.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: kAreoleFont,
                                fontSize: 11,
                                color: p.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (widget.partly && !widget.active)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: p.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    if (widget.active)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: p.accent,
                        ),
                      ),
                    if (widget.count > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          '${widget.count}',
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 11.5,
                            fontFeatures: kTabularFigures,
                            color: p.textMuted,
                          ),
                        ),
                      ),
                    if (widget.menu != null)
                      Builder(
                        builder: (bc) => IconButton(
                          tooltip: 'Mehr',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          iconSize: 17,
                          color: p.textMuted,
                          onPressed: () => _openMenu(bc, bc),
                          icon: const Icon(Icons.more_horiz_rounded),
                        ),
                      )
                    else
                      const SizedBox(width: 6),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openMenu(BuildContext context, BuildContext? anchor) async {
    final box = (anchor ?? context).findRenderObject() as RenderBox?;
    if (box == null) return;
    final pos = box.localToGlobal(Offset(0, box.size.height));
    final chosen = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx + 1, pos.dy + 1),
      color: context.palette.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        side: BorderSide(color: context.palette.chromeLine),
      ),
      items: widget.menu!,
    );
    chosen?.call();
  }
}

/// Menüeintrag mit Symbol für [MarkerRow.menu] und Abschnitts-Menüs.
PopupMenuItem<VoidCallback> menuItem(
  BuildContext context,
  IconData icon,
  String label,
  VoidCallback action, {
  bool danger = false,
}) {
  final p = context.palette;
  final color = danger ? p.warning : p.textBody;
  return PopupMenuItem<VoidCallback>(
    value: action,
    height: 36,
    child: Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(
            fontFamily: kAreoleFont,
            fontSize: 13,
            color: danger ? p.warning : p.text,
          ),
        ),
      ],
    ),
  );
}

/// ⋯-Knopf mit Menü (Abschnitts-Aktionen).
class MoreButton extends StatelessWidget {
  const MoreButton({
    super.key,
    required this.items,
    this.tooltip = 'Mehr',
    this.icon = Icons.more_horiz_rounded,
  });
  final List<PopupMenuEntry<VoidCallback>> Function(BuildContext) items;
  final String tooltip;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<VoidCallback>(
      tooltip: tooltip,
      icon: Icon(icon, size: 17, color: p.textMuted),
      padding: EdgeInsets.zero,
      iconSize: 17,
      constraints: const BoxConstraints(minWidth: 200),
      color: p.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        side: BorderSide(color: p.chromeLine),
      ),
      itemBuilder: items,
      onSelected: (a) => a(),
    );
  }
}

/// Fragt einen Text ab (Umbenennen, Neue Gruppe …). null = abgebrochen.
Future<String?> showTextPrompt(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  String confirm = 'Übernehmen',
}) {
  final ctrl = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return showDialog<String>(
    context: context,
    builder: (dc) {
      void submit() {
        final v = ctrl.text.trim();
        Navigator.pop(dc, v.isEmpty ? null : v);
      }

      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 320,
          child: TextField(
            key: const Key('prompt-field'),
            controller: ctrl,
            autofocus: true,
            decoration: InputDecoration(hintText: hint),
            onSubmitted: (_) => submit(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            key: const Key('prompt-ok'),
            onPressed: submit,
            child: Text(confirm),
          ),
        ],
      );
    },
  );
}

/// Rückfrage mit zwei Knöpfen. true = bestätigt.
Future<bool> showConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  bool danger = false,
}) async {
  final p = context.palette;
  final r = await showDialog<bool>(
    context: context,
    builder: (dc) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 340, child: Text(message)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dc, false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('confirm-ok'),
          style: danger
              ? FilledButton.styleFrom(backgroundColor: p.warning)
              : null,
          onPressed: () => Navigator.pop(dc, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r ?? false;
}
