// Maße der Layout-Engine. Nah an der Referenz (Max-Breite ~50 mm, Schrift-
// größen 18/14/10 pt), aber auf Areole-Optik abgestimmt.

import 'package:flutter/painting.dart';

import '../model/mind_map.dart';
import 'map_layout.dart';
import 'text_measurer.dart';

class LayoutConfig {
  const LayoutConfig({
    this.mmToPx = 96 / 25.4,
    this.centralMaxText = 240,
    this.mainMaxText = 190,
    this.subMaxText = 190,
    this.centralFont = 20,
    this.mainFont = 15,
    this.subFont = 13,
    this.calloutFont = 12.5,
    this.rootGap = 64,
    this.mainGap = 30,
    this.subGap = 22,
    this.mainSiblingGap = 22,
    this.subSiblingGap = 4,
    this.orgSiblingGap = 18,
    this.orgLevelGap = 38,
    this.treeIndent = 26,
    this.treeStem = 12,
    this.treeLevelGap = 8,
    this.timelineStem = 28,
    this.timelineGap = 26,
    this.floatingGap = 48,
    this.calloutGap = 14,
  });

  /// Umrechnung für Offsets aus der Datei (die Referenz speichert mm).
  final double mmToPx;

  final double centralMaxText;
  final double mainMaxText;
  final double subMaxText;

  final double centralFont;
  final double mainFont;
  final double subFont;
  final double calloutFont;

  /// Horizontaler Abstand Eltern → Kind je Ebene.
  final double rootGap;
  final double mainGap;
  final double subGap;

  /// Vertikaler Abstand zwischen Geschwister-Teilbäumen.
  final double mainSiblingGap;
  final double subSiblingGap;

  final double orgSiblingGap;
  final double orgLevelGap;
  final double treeIndent;
  final double treeStem;
  final double treeLevelGap;
  final double timelineStem;
  final double timelineGap;
  final double floatingGap;

  /// Abstand zwischen Thema und darüber sitzender Anmerkung (Zeiger).
  final double calloutGap;

  double hGap(int parentLevel) => parentLevel == 0
      ? rootGap
      : parentLevel == 1
      ? mainGap
      : subGap;

  double siblingGap(int childLevel) =>
      childLevel <= 1 ? mainSiblingGap : subSiblingGap;

  double maxTextWidth(TopicKind kind) => switch (kind) {
    TopicKind.central => centralMaxText,
    TopicKind.main => mainMaxText,
    _ => subMaxText,
  };

  /// Typografie nach Rolle; Schriftangaben der Datei (pt) überschreiben.
  /// Schriftart: die des Zweigs, sonst die des Map-Designs ([designFamily]),
  /// sonst Inter.
  TopicTextStyle textStyle(
    TopicKind kind,
    FontSpec font, {
    String? designFamily,
  }) {
    final base = switch (kind) {
      TopicKind.central => centralFont,
      TopicKind.main => mainFont,
      TopicKind.callout => calloutFont,
      _ => subFont,
    };
    final weight = switch (kind) {
      TopicKind.central => FontWeight.w700,
      TopicKind.main => FontWeight.w600,
      TopicKind.floating => FontWeight.w500,
      _ => FontWeight.w400,
    };
    return TopicTextStyle(
      // Datei-Größen sind pt; px = pt * 4/3, mild an Areole angepasst.
      fontSize: font.size != null ? (font.size! * 4 / 3).clamp(8, 72) : base,
      weight: font.bold == null
          ? weight
          : (font.bold! ? FontWeight.w700 : FontWeight.w400),
      italic: font.italic ?? false,
      underline: font.underline ?? false,
      strikethrough: font.strikethrough ?? false,
      family: renderFamily(font.family ?? designFamily),
    );
  }

  /// Innenabstand nach Rolle und Form.
  EdgeInsets padding(TopicKind kind, TopicShape shape) {
    if (shape == TopicShape.line || shape == TopicShape.none) {
      return const EdgeInsets.fromLTRB(3, 3, 3, 5);
    }
    return switch (kind) {
          TopicKind.central => const EdgeInsets.symmetric(
            horizontal: 26,
            vertical: 16,
          ),
          TopicKind.main => const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 9,
          ),
          TopicKind.callout => const EdgeInsets.symmetric(
            horizontal: 11,
            vertical: 7,
          ),
          _ => const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        } +
        (shape == TopicShape.ellipse || shape == TopicShape.hexagon
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 4)
            : EdgeInsets.zero);
  }

  /// Kantenlänge von Icons/Markern nach Rolle.
  double iconSize(TopicKind kind) => switch (kind) {
    TopicKind.central => 20,
    TopicKind.main => 17,
    _ => 15,
  };
}
