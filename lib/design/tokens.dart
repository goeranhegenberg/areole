// Design-Token von Areole (INTSODE-Stil, siehe CLAUDE.md §2).
//
// Alle Farben, Abstände, Radien, Schatten und Bewegungen der App kommen von
// hier. Komponenten greifen nie auf freie Hex-Werte zu, sondern auf diese Token
// bzw. auf die daraus abgeleitete [AreolePalette] (areole_theme.dart).

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show Brightness;

/// Basisfarben laut Konzept. Dunkelmodus-Werte sind aus denselben Token
/// abgeleitet (Tinte wird Fläche, Signalblau bleibt Akzent).
abstract final class AreoleColors {
  /// Akzent, Auswahl, Fokus.
  static const signal = Color(0xFF009FE3);

  /// Text (hell) bzw. Fläche (dunkel).
  static const ink = Color(0xFF101820);
  static const body = Color(0xFF2E3338);
  static const muted = Color(0xFF6B7378);
  static const line = Color(0xFFE3E7EA);
  static const surface = Color(0xFFF1F4F6);

  /// Nur für Warnungen / Überfälliges.
  static const warning = Color(0xFFFF7600);
  static const paleBlue = Color(0xFFE2F4FD);
  static const white = Color(0xFFFFFFFF);

  // Signalblau-Abstufungen für die Hauptäste des Areole-Themas. Bewusst
  // nur Blau-Töne (INTSODE), unterscheidbar über Helligkeit und Sättigung.
  static const branchShades = <Color>[
    Color(0xFF009FE3),
    Color(0xFF0B6E99),
    Color(0xFF39B6EA),
    Color(0xFF1C4E66),
    Color(0xFF6CC8EF),
    Color(0xFF00809F),
    Color(0xFF4A90B8),
    Color(0xFF2A6F8A),
  ];

  // Abgeleitete Dunkel-Töne (Tinte als Fläche).
  static const inkRaised = Color(0xFF18222B);
  static const inkHigh = Color(0xFF212D37);
  static const inkLine = Color(0xFF2B3843);
  static const inkCanvas = Color(0xFF0C1318);
  static const inkMutedText = Color(0xFF8D979E);
  static const inkBodyText = Color(0xFFD5DCE1);

  // Fortschritt / Kaktus-Grün für „erledigt" im Areolen-Ring. Abgeleitet aus
  // dem Kaktus-Motiv der Familie (Kaktingo), sparsam eingesetzt.
  static const done = Color(0xFF2E9E6A);
}

/// 4-px-Raster.
abstract final class AreoleSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AreoleRadius {
  static const double s = 4;
  static const double m = 8;
  static const double l = 12;
  static const double xl = 16;
  static const double pill = 999;
}

abstract final class AreoleShadows {
  /// Schwebende Leisten (Zoom-Leiste, Kontextleiste).
  static List<BoxShadow> float(Brightness b) => [
    BoxShadow(
      color: b == Brightness.light
          ? const Color(0x1A101820)
          : const Color(0x66000000),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
    BoxShadow(
      color: b == Brightness.light
          ? const Color(0x0F101820)
          : const Color(0x33000000),
      blurRadius: 3,
      offset: const Offset(0, 1),
    ),
  ];

  /// Ausgewähltes Thema / Hauptthemen auf der Fläche.
  static List<BoxShadow> topic(Brightness b) => [
    BoxShadow(
      color: b == Brightness.light
          ? const Color(0x14101820)
          : const Color(0x40000000),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ];
}

abstract final class AreoleMotion {
  static const fast = Duration(milliseconds: 120);
  static const normal = Duration(milliseconds: 200);

  /// „Austreiben" eines neuen Themas (Konzept §1.3).
  static const sprout = Duration(milliseconds: 420);
}

/// Schriftfamilie (gebündelt unter assets/fonts).
const kAreoleFont = 'Inter';

/// Tabellarische Ziffern (Zähler, Prozent, Zoom).
const kTabularFigures = [FontFeature.tabularFigures()];
