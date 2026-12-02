// Thementext mit Zeichenformaten (`ap:FontRange`) als TextSpan –
// gemeinsam genutzt von Messung (Layout), Zeichnen (MapPainter) und
// Inline-Editor, damit alle drei exakt gleich umbrechen.
//
// `FontRange.to` ist wie in der Datei **inklusiv** (`Essen` = 0…4).

import 'package:flutter/painting.dart';

import '../design/tokens.dart';
import '../model/mind_map.dart';
import 'text_measurer.dart';

/// Schriftarten, die der Inline-Editor zur Auswahl anbietet. Gezeichnet wird
/// jede Schriftart aus der Datei (z. B. „Segoe UI") als Systemschrift; fehlt
/// sie, springt die Schrift des Zweigs bzw. Inter ein.
const kRenderableFamilies = <String>[
  'Georgia',
  'Times New Roman',
  'Consolas',
  'Courier New',
];

/// Zusammengeführtes Format eines Abschnitts.
class RangeStyle {
  RangeStyle(this.start, this.end, this.font);
  final int start;
  final int end;
  final FontSpec font;
}

/// Zerlegt [text] in Abschnitte mit dem jeweils gültigen Format (spätere
/// Ranges überschreiben frühere feldweise). Abschnitte ohne Format haben
/// eine leere [FontSpec].
List<RangeStyle> resolveFontRanges(String text, List<FontRange> ranges) {
  final n = text.length;
  if (ranges.isEmpty || n == 0) return [RangeStyle(0, n, FontSpec())];
  final cuts = <int>{0, n};
  for (final r in ranges) {
    cuts
      ..add(r.from.clamp(0, n))
      ..add((r.to + 1).clamp(0, n));
  }
  final points = cuts.toList()..sort();
  final out = <RangeStyle>[];
  for (var i = 0; i + 1 < points.length; i++) {
    final a = points[i], b = points[i + 1];
    if (b <= a) continue;
    final f = FontSpec();
    for (final r in ranges) {
      if (r.from <= a && r.to + 1 >= b) {
        f
          ..bold = r.font.bold ?? f.bold
          ..italic = r.font.italic ?? f.italic
          ..underline = r.font.underline ?? f.underline
          ..strikethrough = r.font.strikethrough ?? f.strikethrough
          ..size = r.font.size ?? f.size
          ..color = r.font.color ?? f.color
          ..family = r.font.family ?? f.family;
      }
    }
    out.add(RangeStyle(a, b, f));
  }
  return out;
}

/// Textstil eines Abschnitts auf Basis von [base].
///
/// `Bold=false` macht nur Themen mit fetter Grundschrift (Hauptthema) mager;
/// sonst bleibt das Gewicht der Rolle (Hauptzweige halbfett).
TextStyle rangeTextStyle(
  TextStyle base,
  TopicTextStyle baseSpec,
  FontSpec f, {
  double scale = 1,
  Color Function(Color fileColor)? adaptColor,
}) {
  if (_isPlain(f)) return base;
  FontWeight? weight;
  if (f.bold == true) {
    weight = FontWeight.w700;
  } else if (f.bold == false && baseSpec.weight.value >= 700) {
    weight = FontWeight.w400;
  }
  final underline = f.underline ?? baseSpec.underline;
  final strike = f.strikethrough ?? baseSpec.strikethrough;
  Color? color;
  if (f.color != null) {
    final c = Color(f.color!);
    color = adaptColor == null ? c : adaptColor(c);
  }
  final family = renderFamily(f.family);
  final size = f.size == null ? null : (f.size! * 4 / 3).clamp(6, 96) * scale;
  // Laufweite wächst mit der Schriftgröße des Abschnitts.
  final spacing = base.letterSpacing;
  final letterSpacing = size == null || spacing == null || base.fontSize == null
      ? null
      : spacing * size / base.fontSize!;
  return base.copyWith(
    fontWeight: weight,
    fontStyle: f.italic == null
        ? null
        : (f.italic! ? FontStyle.italic : FontStyle.normal),
    decoration: TextDecoration.combine([
      if (underline) TextDecoration.underline,
      if (strike) TextDecoration.lineThrough,
    ]),
    decorationColor: color,
    color: color,
    fontSize: size?.toDouble(),
    letterSpacing: letterSpacing,
    fontFamily: family,
    fontFamilyFallback: family == null
        ? null
        : [?baseSpec.family, kAreoleFont],
  );
}

bool _isPlain(FontSpec f) =>
    f.bold == null &&
    f.italic == null &&
    f.underline == null &&
    f.strikethrough == null &&
    f.size == null &&
    f.color == null &&
    f.family == null;

/// TextSpan für einen Thementext mit Zeichenformaten.
TextSpan topicTextSpan(
  String text,
  TopicTextStyle baseSpec,
  List<FontRange> ranges, {
  required TextStyle base,
  double scale = 1,
  Color Function(Color fileColor)? adaptColor,
}) {
  if (ranges.isEmpty) return TextSpan(text: text, style: base);
  return TextSpan(
    style: base,
    children: [
      for (final r in resolveFontRanges(text, ranges))
        TextSpan(
          text: text.substring(r.start, r.end),
          style: rangeTextStyle(
            base,
            baseSpec,
            r.font,
            scale: scale,
            adaptColor: adaptColor,
          ),
        ),
    ],
  );
}

/// Kurzer Schlüssel der Formate (Caches).
String fontRangesKey(List<FontRange> ranges) => ranges.isEmpty
    ? ''
    : ranges
          .map(
            (r) =>
                '${r.from}-${r.to}:${r.font.bold}${r.font.italic}'
                '${r.font.underline}${r.font.strikethrough}${r.font.size}'
                '${r.font.color}${r.font.family}',
          )
          .join(';');
