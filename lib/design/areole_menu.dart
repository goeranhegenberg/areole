// Kontextmenüs im Areole-Stil: auf dem Desktop ein Popup an der Zeigerstelle
// (Rahmen, runde Ecken, Symbol + Text), auf dem Handy dieselben Einträge als
// Bottom-Sheet mit großen Zeilen. Dazu die Layout-Weiche Handy/Desktop.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'areole_sheet.dart';
import 'areole_theme.dart';
import 'tokens.dart';

/// Ab dieser Breite gilt das Desktop-Layout.
const kMobileBreakpoint = 600.0;

/// Handy-Aufbau: schmal (< 600) oder ein Handy quer (Touch-Plattform und
/// weniger als 480 hoch – dort frisst der Desktop-Aufbau die Map).
bool useMobileLayout(Size size) =>
    size.width < kMobileBreakpoint ||
    (size.height < 480 &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS));

/// Eintrag eines [showAreoleMenu].
class AreoleMenuItem<T> {
  const AreoleMenuItem({
    required T this.value,
    required String this.label,
    this.icon,
    this.iconColor,
    this.enabled = true,
    this.shortcut,
    this.key,
    this.dividerBefore = false,
    this.trailing,
  }) : child = null,
       height = 36;

  /// Eigener, nicht wählbarer Inhalt (z. B. Farbraster); wählt selbst per
  /// `Navigator.pop(context, wert)`.
  const AreoleMenuItem.custom(Widget this.child, {this.key, this.height = 48})
    : value = null,
      label = null,
      icon = null,
      iconColor = null,
      enabled = false,
      shortcut = null,
      dividerBefore = false,
      trailing = null;

  final T? value;
  final String? label;
  final IconData? icon;

  /// Farbe des Symbols (Standard: Fließtext-Farbe).
  final Color? iconColor;
  final bool enabled;

  /// Tastenkürzel rechts (nur Desktop).
  final String? shortcut;
  final Key? key;

  /// Trennlinie vor dem Eintrag.
  final bool dividerBefore;
  final Widget? child;

  /// Zusätzliche Knöpfe rechts (z. B. „Entfernen"); sie wählen selbst per
  /// `Navigator.pop(context, wert)`.
  final Widget? trailing;

  /// Zeilenhöhe im Desktop-Popup.
  final double height;
}

/// Zeigt ein Menü mit [items] an der globalen Position [at] und liefert den
/// gewählten Wert (null = abgebrochen). Auf dem Handy ([useMobileLayout])
/// erscheint es als Bottom-Sheet. [title] steht als Überschrift darüber.
Future<T?> showAreoleMenu<T>(
  BuildContext context, {
  required Offset at,
  required List<AreoleMenuItem<T>> items,
  String? title,
}) {
  final p = context.palette;
  if (useMobileLayout(MediaQuery.sizeOf(context))) {
    return showAreoleSheet<T>(
      context: context,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: AreoleSpace.s),
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AreoleSpace.l,
                0,
                AreoleSpace.l,
                AreoleSpace.s,
              ),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.textMuted,
                ),
              ),
            ),
          for (final i in items) ...[
            if (i.dividerBefore) Divider(height: 9, color: p.chromeLine),
            if (i.child != null)
              Padding(
                key: i.key,
                padding: const EdgeInsets.symmetric(
                  horizontal: AreoleSpace.l,
                  vertical: AreoleSpace.s,
                ),
                child: i.child,
              )
            else
              ListTile(
                key: i.key,
                enabled: i.enabled,
                minTileHeight: 52,
                leading: i.icon == null
                    ? null
                    : Icon(i.icon, color: _iconColor(p, i)),
                title: Text(
                  i.label!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _textColor(p, i)),
                ),
                trailing: i.trailing,
                onTap: () => Navigator.of(sheet).pop(i.value),
              ),
          ],
        ],
      ),
    );
  }
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
    color: p.chrome,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AreoleRadius.l),
      side: BorderSide(color: p.chromeLine),
    ),
    items: [
      if (title != null)
        PopupMenuItem<T>(
          enabled: false,
          height: 28,
          child: Text(
            title,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.textMuted,
            ),
          ),
        ),
      for (final i in items) ...[
        if (i.dividerBefore) const PopupMenuDivider(height: 8),
        if (i.child != null)
          PopupMenuItem<T>(
            key: i.key,
            enabled: false,
            height: i.height,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: i.child!,
          )
        else
          PopupMenuItem<T>(
            key: i.key,
            value: i.value,
            enabled: i.enabled,
            height: i.height,
            child: Row(
              children: [
                if (i.icon != null) ...[
                  Icon(i.icon, size: 17, color: _iconColor(p, i)),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    i.label!,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _textColor(p, i)),
                  ),
                ),
                ?i.trailing,
                if (i.shortcut != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 18),
                    child: Text(
                      i.shortcut!,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 11.5,
                        color: p.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ],
  );
}

Color _iconColor(AreolePalette p, AreoleMenuItem<Object?> i) => i.enabled
    ? (i.iconColor ?? p.textBody)
    : p.textMuted.withValues(alpha: 0.5);

Color _textColor(AreolePalette p, AreoleMenuItem<Object?> i) =>
    i.enabled ? p.text : p.textMuted.withValues(alpha: 0.6);
