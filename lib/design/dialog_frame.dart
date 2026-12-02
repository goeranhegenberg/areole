// Dialograhmen im INTSODE-Stil für alle Features: Titelzeile mit Symbol,
// Inhalt, Fußleiste mit Aktionen. Große Dialoge (Export, Drucken, Kalender …)
// werden auf dem Handy zum Vollbild; kompakte Dialoge ([fitContent], z. B.
// Datum einfügen, Erinnerung) bleiben schwebend und so hoch wie ihr Inhalt.

import 'package:flutter/material.dart';

import 'areole_theme.dart';
import 'tokens.dart';

/// Unterhalb dieser Breite werden Dialoge zum Vollbild (Handy).
const kCompactWidth = 640.0;

bool isCompact(BuildContext context) =>
    MediaQuery.sizeOf(context).width < kCompactWidth;

/// Dialograhmen: Titelzeile, Inhalt, Fußleiste mit Aktionen.
class AreoleDialogFrame extends StatelessWidget {
  const AreoleDialogFrame({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.icon,
    this.actions = const [],
    this.maxWidth = 1080,
    this.maxHeight = 720,
    this.leadingFooter,
    this.fitContent = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget body;
  final List<Widget> actions;
  final Widget? leadingFooter;
  final double maxWidth;
  final double maxHeight;

  /// Kompakter Dialog: so hoch wie der Inhalt (scrollt bei Bedarf), mit
  /// Innenabstand um [body] und auch auf dem Handy schwebend.
  final bool fitContent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final compact = isCompact(context);
    final t = Theme.of(context).textTheme;
    final side = compact ? AreoleSpace.l : AreoleSpace.xl;
    final header = Container(
      padding: EdgeInsets.fromLTRB(
        side,
        AreoleSpace.l,
        AreoleSpace.s,
        AreoleSpace.m,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(AreoleRadius.m),
              ),
              child: Icon(icon, size: 18, color: p.accent),
            ),
            const SizedBox(width: AreoleSpace.m),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: t.titleMedium?.copyWith(
                    color: p.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(color: p.textMuted),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Schließen (Esc)',
            icon: Icon(Icons.close_rounded, color: p.textMuted),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
    final footer = actions.isEmpty && leadingFooter == null
        ? null
        : Container(
            padding: EdgeInsets.symmetric(
              horizontal: side,
              vertical: AreoleSpace.m,
            ),
            decoration: BoxDecoration(
              color: p.chromeRaised,
              border: Border(top: BorderSide(color: p.chromeLine)),
            ),
            child: SafeArea(
              top: false,
              child: leadingFooter == null
                  // Rechtsbündig; reicht die Breite nicht (Handy), brechen
                  // die Knöpfe um statt überzulaufen.
                  ? SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AreoleSpace.s,
                        runSpacing: AreoleSpace.s,
                        children: actions,
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(child: leadingFooter!),
                        for (final (i, a) in actions.indexed) ...[
                          if (i > 0) const SizedBox(width: AreoleSpace.s),
                          a,
                        ],
                      ],
                    ),
            ),
          );
    final content = Column(
      mainAxisSize: fitContent ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: fitContent
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: [
        header,
        if (fitContent)
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                side,
                AreoleSpace.l,
                side,
                AreoleSpace.l,
              ),
              child: body,
            ),
          )
        else
          Expanded(child: body),
        ?footer,
      ],
    );
    if (compact && !fitContent) {
      // Die Fußleiste hält die Navigationsleiste selbst frei (ihr Grund
      // reicht bis an den Rand).
      return Dialog.fullscreen(
        backgroundColor: p.chrome,
        child: SafeArea(bottom: footer == null, child: content),
      );
    }
    return Dialog(
      backgroundColor: p.chrome,
      insetPadding: EdgeInsets.all(compact ? AreoleSpace.m : AreoleSpace.xl),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.xl),
        side: BorderSide(color: p.chromeLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: content,
      ),
    );
  }
}

/// Zweigeteilter Dialoginhalt: auf dem Desktop nebeneinander mit Trennlinie,
/// auf dem Handy untereinander ([start] mit fester Höhe oben) bzw. als
/// eigener [compactBody].
class SplitDialogBody extends StatelessWidget {
  const SplitDialogBody({
    super.key,
    required this.start,
    required this.end,
    this.startWidth,
    this.endWidth,
    this.compactStartHeight = 240,
    this.compactDivider = true,
    this.compactBody,
  });

  final Widget start;
  final Widget end;

  /// Feste Breite der linken bzw. rechten Spalte (null = Rest).
  final double? startWidth;
  final double? endWidth;
  final double compactStartHeight;
  final bool compactDivider;

  /// Eigener Inhalt für das Handy statt der beiden Hälften untereinander.
  final Widget? compactBody;

  @override
  Widget build(BuildContext context) {
    final line = context.palette.chromeLine;
    if (isCompact(context)) {
      return compactBody ??
          Column(
            children: [
              SizedBox(height: compactStartHeight, child: start),
              if (compactDivider) Divider(height: 1, color: line),
              Expanded(child: end),
            ],
          );
    }
    Widget sized(Widget child, double? width) => width == null
        ? Expanded(child: child)
        : SizedBox(width: width, child: child);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sized(start, startWidth),
        VerticalDivider(width: 1, color: line),
        sized(end, endWidth),
      ],
    );
  }
}
