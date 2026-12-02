// Farbpaletten und runde Farbfelder für Format-Register und
// Gestaltungs-Dialoge (Smart Fill, Map-Hintergrund, Design-Editor) sowie die
// Schnellfarben des Kontextmenüs. Optional vorn ein Feld „keine Farbe".

import 'package:flutter/material.dart';

import 'areole_theme.dart';

/// Kräftige Farben (Linien, Schrift, Smart Fill).
const kStrongColors = <int>[
  0xffe10000, // Rot (Ampel)
  0xffff7600, // Hinweis-Orange
  0xffc4a224, // Senf
  0xff2eb100, // Grün (Ampel)
  0xff2e7d4f, // Kaktusgrün
  0xff009fe3, // Signalblau
  0xff3170af, // Blau der Referenz
  0xff7e57c2, // Violett
  0xffc2577a, // Blüte
  0xff101820, // Tinte
  0xff6b7378, // Muted
  0xffffffff, // Weiß
];

/// Helle Flächenfarben (Füllung, Hintergrund).
const kPaleColors = <int>[
  0xffffcccc,
  0xfffdf1e7,
  0xfffff8db,
  0xffffffb9,
  0xffabe595,
  0xffe6f2e8,
  0xffedf6f0,
  0xffe2f4fd,
  0xffeef4fa,
  0xffede7f6,
  0xfffce4ec,
  0xfff1f4f6,
  0xfff4f4f4,
  0xffffffff,
];

/// Schnellwahl im Format-Register (kräftig): INTSODE-Token plus gängige
/// Referenz-Farben.
const kFormatStrongColors = <int>[
  0xff009fe3, // Signalblau
  0xff101820, // Tinte
  0xff2e7d4f, // Kaktusgrün
  0xffc2577a, // Blüte
  0xffff7600, // Hinweis-Orange
  0xff7e57c2, // Violett
  0xffc4a224, // Senf
  0xff6b7378, // Muted
];

/// Schnellwahl im Format-Register (hell).
const kFormatPaleColors = <int>[
  0xffe2f4fd,
  0xfff1f4f6,
  0xffe6f2e8,
  0xfffce4ec,
  0xfffdf1e7,
  0xffede7f6,
  0xfffff8db,
  0xffffffff,
];

/// Farben der Schnellauswahl im Kontextmenü (Standardfarben wie die
/// Referenz, Office-Palette) mit Namen für den Tooltip.
const kQuickColors = <(String, int)>[
  ('Dunkelrot', 0xFFC00000),
  ('Rot', 0xFFFF0000),
  ('Orange', 0xFFFFC000),
  ('Gelb', 0xFFFFFF00),
  ('Hellgrün', 0xFF92D050),
  ('Grün', 0xFF00B050),
  ('Hellblau', 0xFF00B0F0),
  ('Blau', 0xFF0070C0),
  ('Dunkelblau', 0xFF002060),
  ('Lila', 0xFF7030A0),
  ('Schwarz', 0xFF000000),
  ('Grau', 0xFF7F7F7F),
  ('Hellgrau', 0xFFD9D9D9),
  ('Weiß', 0xFFFFFFFF),
];

/// Reihe runder Farbfelder; [nullLabel] != null zeigt vorn ein Feld für
/// „keine Farbe" (z. B. „Wie Map-Design") mit [nullIcon].
class ColorSwatches extends StatelessWidget {
  const ColorSwatches({
    super.key,
    required this.keyPrefix,
    required this.colors,
    required this.selected,
    required this.onPick,
    this.nullLabel,
    this.nullIcon = Icons.block_rounded,
    this.size = 28,
  });

  final String keyPrefix;
  final List<int> colors;
  final int? selected;
  final ValueChanged<int?> onPick;
  final String? nullLabel;
  final IconData nullIcon;

  /// Durchmesser eines Feldes.
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget swatch(int? c) {
      final on = c == selected;
      final color = c == null ? null : Color(c);
      return Tooltip(
        message: c == null
            ? nullLabel!
            : '#${c.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
        waitDuration: const Duration(milliseconds: 600),
        child: InkWell(
          key: Key('$keyPrefix-${c?.toRadixString(16) ?? 'none'}'),
          customBorder: const CircleBorder(),
          onTap: () => onPick(c),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: on ? p.accent : p.chromeLine,
                width: on ? 2 : 1,
              ),
            ),
            padding: const EdgeInsets.all(3),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color ?? p.chrome,
                // Ring um Felder, die im Grund verschwinden würden.
                border: color == null ||
                        color.computeLuminance() > 0.85 ||
                        (p.isDark && color.computeLuminance() < 0.03)
                    ? Border.all(color: p.isDark ? p.textMuted : p.chromeLine)
                    : null,
              ),
              child: color == null
                  ? Icon(nullIcon,
                      size: (size * 0.43).roundToDouble(), color: p.textMuted)
                  : null,
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        if (nullLabel != null) swatch(null),
        for (final c in colors) swatch(c),
      ],
    );
  }
}
