// Optik eines Themas. Klassische Darstellung: der wirksame Stil der Ebene
// (`topic_style.dart`) 1:1; Areole-Designs: Dateifarben haben Vorrang, sonst
// die Farben des Designs.

import 'dart:ui';

import '../design/areole_theme.dart';
import '../layout/map_layout.dart';
import '../layout/topic_style.dart';
import '../model/mind_map.dart';
import '../model/task_highlight.dart';
import 'map_design.dart';

class TopicLook {
  const TopicLook({
    required this.fill,
    required this.border,
    required this.borderWidth,
    required this.text,
    required this.branch,
    required this.radius,
    required this.shadow,
  });

  /// null = keine Füllung (Linien-Form).
  final Color? fill;
  final Color? border;
  final double borderWidth;
  final Color text;

  /// Astfarbe (Linien, Unterstreichung, Badges).
  final Color branch;
  final double radius;
  final bool shadow;
}

Color _argb(int v) => Color(v);

/// Astfarbe eines Themas (Dateifarbe oder Areole-Blau-Abstufung).
Color branchColor(AreolePalette p, int branchIndex, Argb? lineArgb) {
  if (lineArgb != null) return p.adaptText(_argb(lineArgb));
  if (branchIndex < 0) return p.accent;
  return p.branch(branchIndex);
}

/// Eckenradius der Formen in der Referenz (px bei 100 %), gemessen an
/// Exporten der Referenz 17.
double classicRadius(TopicBox b) => switch (b.kind) {
      TopicKind.central => 8,
      TopicKind.main => 6,
      TopicKind.floating => 6,
      TopicKind.callout => 5,
      TopicKind.sub => 4.5,
    };

/// Ausgewertete Smart-Fill-Farbe je Box. Boxen entstehen mit jedem Layout
/// neu (nach jeder Dokumentänderung, neuer Projektion oder neuem Design),
/// gezeichnet wird dagegen bei jedem Bild.
final _smartFill = Expando<(Argb?,)>('Smart Fill');

/// Wirksame Füllfarbe wie [highlightedFill] (Smart Fill vor der
/// Aufgaben-Hervorhebung vor der eigenen Farbe), die Bedingungen nur einmal
/// je Box ausgewertet.
Argb? _fillOf(TopicBox b) {
  final t = b.topic;
  final h = b.content.highlight;
  final own = h == null ? t.fillColor : h.fill;
  if (t.smartFill.isEmpty) return own;
  return (_smartFill[b] ??= (smartFillColor(t),)).$1 ?? own;
}

/// Optik in der klassischen Darstellung: Werte 1:1 aus dem wirksamen Stil
/// (Ebene + Zweig), 1 px Rand, ohne Schatten.
TopicLook classicLook(TopicBox b, ResolvedTopicStyle s) {
  final line = s.line == null ? null : Color(s.line!);
  // Die Aufgaben-Hervorhebung steckt schon in s.fill (topic_style.dart).
  return TopicLook(
    fill: s.fill == null ? null : Color(s.fill!),
    border: s.isLine ? null : line,
    borderWidth: 1,
    text: Color(s.fontColor ?? 0xff000000),
    branch: line ?? const Color(0xff808080),
    radius: classicRadius(b),
    shadow: false,
  );
}

TopicLook resolveLook(TopicBox b, AreolePalette p, {MapDesign? design}) {
  final style = b.style;
  if (style != null) return classicLook(b, style);
  final t = b.topic;
  // Smart Fill vor der Aufgaben-Hervorhebung vor der manuellen Füllfarbe.
  final fillArgb = _fillOf(b);
  // Farben je Ebene aus dem Map-Design (Klassisch, Datei-Design …).
  final lc = design?.colors(p.isDark).forBox(b.kind, b.level);
  final adapt = design?.adaptDark ?? false;
  Color? lvFill = lc?.fill == null
      ? null
      : (adapt ? p.adaptFill(lc!.fill!) : lc!.fill);
  Color? lvLine = lc?.line == null
      ? null
      : (adapt ? p.adaptText(lc!.line!) : lc!.line);
  Color? lvText = lc?.text == null
      ? null
      : (adapt ? p.adaptText(lc!.text!) : lc!.text);
  final branch = b.lineArgb != null
      ? branchColor(p, b.branchIndex, b.lineArgb)
      : (lvLine ?? branchColor(p, b.branchIndex, null));
  final fileFill = fillArgb != null
      ? p.adaptFill(_argb(fillArgb))
      : null;
  final fileText = t.font.color != null
      ? p.adaptText(_argb(t.font.color!))
      : null;
  Color textOn(Color? fill, Color fallback) =>
      fileText ??
      (fill != null && fillArgb != null ? p.onFill(fill) : lvText ?? fallback);
  final centralRadius = design?.centralRadius ?? 20;
  final mainRadius = design?.mainRadius ?? 11;

  switch (b.kind) {
    case TopicKind.central:
      final fill = fileFill ?? lvFill ?? p.centralFill;
      return TopicLook(
        fill: fill,
        border: t.lineColor != null ? branch : lvLine,
        borderWidth: lvLine != null && t.lineColor == null ? 1.6 : 2,
        text: fileText ??
            (fillArgb != null ? p.onFill(fill) : lvText ?? p.centralText),
        branch: branch,
        radius: centralRadius,
        shadow: true,
      );
    case TopicKind.main:
      final tint = Color.alphaBlend(
        branch.withValues(alpha: p.isDark ? 0.16 : 0.09),
        p.isDark ? p.topicFill : const Color(0xFFFFFFFF),
      );
      final fill = fileFill ?? lvFill ?? tint;
      return TopicLook(
        fill: fill,
        border: branch.withValues(alpha: lvLine != null ? 1 : 0.75),
        borderWidth: 1.5,
        text: textOn(fill, p.topicText),
        branch: branch,
        radius: mainRadius,
        shadow: false,
      );
    case TopicKind.sub:
      if (b.shape == TopicShape.line || b.shape == TopicShape.none) {
        // Füllung an einer Linien-Form: Fläche hinter Text und Unterstrich
        // (wie die Referenz) – die Form bleibt die der Ebene.
        return TopicLook(
          fill: fileFill,
          border: null,
          borderWidth: 0,
          text: fileText ?? lvText ?? p.subTopicText,
          branch: branch,
          radius: 0,
          shadow: false,
        );
      }
      final fill = fileFill ?? lvFill ?? p.topicFill;
      return TopicLook(
        fill: fill,
        // Rand wie bei allen Zweigen der Ebene – auch mit eigener Füllung.
        border: branch.withValues(alpha: lvLine != null ? 1 : 0.5),
        borderWidth: 1.1,
        text: textOn(fill, p.subTopicText),
        branch: branch,
        radius: (mainRadius - 3).clamp(3, 20).toDouble(),
        shadow: false,
      );
    case TopicKind.floating:
      final fill = fileFill ?? lvFill ?? p.floatingFill;
      return TopicLook(
        fill: fill,
        border: lvLine ?? p.textMuted.withValues(alpha: 0.55),
        borderWidth: 1.2,
        text: textOn(fill, p.topicText),
        branch: lvLine ?? p.accent,
        radius: (mainRadius - 2).clamp(3, 20).toDouble(),
        shadow: true,
      );
    case TopicKind.callout:
      final fill = fileFill ?? lvFill ?? p.calloutFill;
      return TopicLook(
        fill: fill,
        border: lvLine ?? p.accent.withValues(alpha: 0.55),
        borderWidth: 1.2,
        text: textOn(fill, p.topicText),
        branch: lvLine ?? p.accent,
        radius: (mainRadius - 2).clamp(3, 20).toDouble(),
        shadow: false,
      );
  }
}
