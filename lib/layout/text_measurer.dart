// Textmessung für die Layout-Engine.
//
// Die Engine selbst kennt nur [TextMeasurer]; die Flutter-Abhängigkeit
// (TextPainter) steckt ausschließlich in [PainterTextMeasurer]. So lässt sich
// die Messung in Tests oder auf dem Server (Preview-Rendering) austauschen.

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../design/tokens.dart';
import '../model/mind_map.dart';
import 'host_os.dart';
import 'rich_text.dart';

/// Typografie eines Thementextes (ohne Farbe – Farbe beeinflusst das Layout nicht).
@immutable
class TopicTextStyle {
  const TopicTextStyle({
    required this.fontSize,
    this.weight = FontWeight.w400,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.height = 1.25,
    this.family,
    this.letterSpacing = 0,
  });

  final double fontSize;
  final FontWeight weight;
  final bool italic;
  final bool underline;
  final bool strikethrough;

  /// Zeilenhöhe als Faktor der Schriftgröße.
  final double height;

  /// Schriftart aus der Datei bzw. dem Map-Design (z. B. „Segoe UI"), null =
  /// Inter. Fehlt sie auf dem System, zeichnet Flutter Inter (Fallback) –
  /// Messen und Zeichnen nutzen beide [toTextStyle], also dieselbe Schrift.
  final String? family;

  /// Zusätzlicher Abstand nach jedem Zeichen (px). Das klassische Design
  /// setzt ihn wie das Referenzprogramm (dessen Text läuft gut 3 % weiter).
  final double letterSpacing;

  String get cacheKey =>
      '${fontSize.toStringAsFixed(2)}/${weight.value}/${italic ? 1 : 0}/$height'
      '/${family ?? ''}/${letterSpacing.toStringAsFixed(3)}';

  TextStyle toTextStyle(Color color) => TextStyle(
    fontFamily: family ?? kAreoleFont,
    fontFamilyFallback: family == null ? null : const [kAreoleFont],
    fontSize: fontSize,
    fontWeight: weight,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    decoration: TextDecoration.combine([
      if (underline) TextDecoration.underline,
      if (strikethrough) TextDecoration.lineThrough,
    ]),
    decorationColor: color,
    color: color,
    height: height,
    letterSpacing: letterSpacing == 0 ? null : letterSpacing,
    leadingDistribution: TextLeadingDistribution.even,
  );

  @override
  bool operator ==(Object other) =>
      other is TopicTextStyle &&
      other.fontSize == fontSize &&
      other.weight == weight &&
      other.italic == italic &&
      other.underline == underline &&
      other.strikethrough == strikethrough &&
      other.height == height &&
      other.family == family &&
      other.letterSpacing == letterSpacing;

  @override
  int get hashCode => Object.hash(
    fontSize,
    weight,
    italic,
    underline,
    strikethrough,
    height,
    family,
    letterSpacing,
  );
}

/// Ergebnis einer Messung.
@immutable
class MeasuredText {
  const MeasuredText(
    this.width,
    this.height,
    this.firstLineHeight, {
    double? exactWidth,
  }) : exactWidth = exactWidth ?? width;

  /// Breite auf ganze Pixel aufgerundet.
  final double width;

  /// Höhe auf ganze Pixel aufgerundet (so rechnet auch das Referenzprogramm).
  final double height;

  /// Breite ohne Rundung.
  final double exactWidth;

  /// Höhe der ersten Zeile (Icons werden daran ausgerichtet).
  final double firstLineHeight;
}

abstract interface class TextMeasurer {
  /// Misst [text] umbrochen bei [maxWidth]. Leerer Text hat die Höhe einer Zeile.
  MeasuredText measure(String text, TopicTextStyle style, double maxWidth);

  /// Wie [measure], aber mit Zeichenformaten (`ap:FontRange`).
  MeasuredText measureRich(
    String text,
    TopicTextStyle style,
    List<FontRange> ranges,
    double maxWidth,
  );
}

/// Messung über Flutters [TextPainter] mit Cache (Relayout ohne Neumessung).
class PainterTextMeasurer implements TextMeasurer {
  PainterTextMeasurer({this.maxEntries = 20000});

  final int maxEntries;
  final Map<String, MeasuredText> _cache = {};

  int get cacheSize => _cache.length;

  @override
  MeasuredText measure(String text, TopicTextStyle style, double maxWidth) =>
      measureRich(text, style, const [], maxWidth);

  @override
  MeasuredText measureRich(
    String text,
    TopicTextStyle style,
    List<FontRange> ranges,
    double maxWidth,
  ) {
    final key =
        '${style.cacheKey}|${maxWidth.toStringAsFixed(1)}|$text'
        '|${fontRangesKey(ranges)}';
    final hit = _cache[key];
    if (hit != null) return hit;
    if (_cache.length >= maxEntries) _cache.clear();
    final base = style.toTextStyle(const Color(0xFF000000));
    final painter = TextPainter(
      text: text.isEmpty
          ? TextSpan(text: ' ', style: base)
          : topicTextSpan(text, style, ranges, base: base),
      textDirection: TextDirection.ltr,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth);
    final lines = painter.computeLineMetrics();
    final first = lines.isEmpty ? painter.height : lines.first.height;
    final result = MeasuredText(
      text.isEmpty ? 0 : painter.width.ceilToDouble(),
      painter.height.ceilToDouble(),
      first,
      exactWidth: text.isEmpty ? 0 : painter.width,
    );
    painter.dispose();
    _cache[key] = result;
    return result;
  }
}

/// Schriftart zum Zeichnen: null für Inter (Areole-Schrift, gebündelt),
/// sonst der Familienname der Datei. Windows/macOS/Linux finden
/// Systemschriften per Name; fehlt eine, springt Inter ein.
///
/// „Segoe UI" (Standardschrift der Referenzdateien) gibt es nur unter
/// Windows. Überall sonst zeichnet die gebündelte, metrisch kompatible
/// Selawik ([kSegoeSubstitute]), damit Zweigbreiten und Umbrüche wie am PC
/// bleiben.
String? renderFamily(String? family) {
  final f = family?.trim();
  if (f == null || f.isEmpty || f == kAreoleFont) return null;
  if (isSegoeUi(f) && (debugSubstituteSegoeUi ?? !hostIsWindows)) {
    return kSegoeSubstitute;
  }
  return f;
}

/// Tests/Screenshots: Segoe-Ersatz erzwingen (true) oder abschalten (false);
/// null = nach Betriebssystem.
bool? debugSubstituteSegoeUi;

/// Gebündelter Ersatz für „Segoe UI" außerhalb von Windows (OFL,
/// `assets/fonts/OFL-Selawik.txt`).
const kSegoeSubstitute = 'Selawik';

/// „Segoe UI" samt Schnitt-Familien („Segoe UI Semibold" …), aber nicht
/// „Segoe UI Symbol"/„Emoji" (andere Zeichen, kein Ersatz).
bool isSegoeUi(String family) {
  final f = family.trim().toLowerCase();
  if (f == 'segoe ui') return true;
  return const [
    'segoe ui light',
    'segoe ui semilight',
    'segoe ui semibold',
    'segoe ui bold',
    'segoe ui black',
  ].contains(f);
}
