// Map-Designs (Referenz: „Map-Design" / Theme): Standardformat aller
// Objektarten einer Map.
//
// Standard ist „Klassisch (Datei)": die Map sieht aus wie in Referenz 17
// – jedes Thema bekommt das Standardformat seiner Ebene aus der
// `ap:StyleGroup` der Datei (fehlende Werte aus dem Standard der Referenz),
// darüber die am Thema gesetzten Werte (`lib/layout/topic_style.dart`).
// Daneben wählbar: die Areole-Designs INTSODE, Tinte, Kaktus.
//
// Auflösung (resolveDesign):
//  1. Areole-Design-Kennung in der Datei (`MindMap.designId`) gewinnt.
//  2. Sonst (auch „Klassisch"/„datei" älterer Areole-Stände): klassisch.
//
// Ein Design liefert Farben (über eine angepasste [AreolePalette] und Farben
// je Ebene), die Linienform zu den Unterzweigen und Formen je Ebene
// ([LayoutStyle]). Beim Zuweisen schreibt Areole die Werte zusätzlich in die
// StyleGroup, damit die Referenz die Map ähnlich zeigt.

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../design/areole_theme.dart';
import '../design/tokens.dart';
import '../layout/layout_style.dart';
import '../layout/map_layout.dart';
import '../layout/topic_style.dart';
import '../model/mind_map.dart';

/// Farben einer Objektart (Füllung, Linie/Rand, Text); null = Areole-Logik.
@immutable
class LevelColors {
  const LevelColors({this.fill, this.line, this.text});
  final Color? fill;
  final Color? line;
  final Color? text;
}

/// Farben eines Designs für Hell oder Dunkel.
@immutable
class DesignColors {
  const DesignColors({
    required this.canvas,
    required this.gridDot,
    required this.centralFill,
    required this.centralText,
    required this.branchShades,
    required this.topicFill,
    required this.topicText,
    required this.subTopicText,
    required this.calloutFill,
    required this.floatingFill,
    required this.relationship,
    required this.boundaryFill,
    required this.boundaryLine,
    this.central,
    this.main,
    this.sub,
    this.deep,
    this.callout,
    this.floating,
  });

  final Color canvas;
  final Color gridDot;
  final Color centralFill;
  final Color centralText;
  final List<Color> branchShades;
  final Color topicFill;
  final Color topicText;
  final Color subTopicText;
  final Color calloutFill;
  final Color floatingFill;
  final Color relationship;
  final Color boundaryFill;
  final Color boundaryLine;

  /// Feste Farben je Ebene (Klassisch/Datei-Design); null = Astfarben.
  final LevelColors? central;
  final LevelColors? main;
  final LevelColors? sub;
  final LevelColors? deep;
  final LevelColors? callout;
  final LevelColors? floating;

  LevelColors? forBox(TopicKind kind, int level) => switch (kind) {
        TopicKind.central => central,
        TopicKind.main => main,
        TopicKind.sub => level <= 2 ? sub : deep,
        TopicKind.callout => callout,
        TopicKind.floating => floating,
      };
}

/// Linien zu den Unterzweigen: organisch (sich verjüngende Kurven, Areole)
/// oder eine Linienform der Referenz.
enum BranchRendering {
  organic,
  uniform,

  /// Wie die Referenz: Stil je Ebene, Winkellinien mit Sammelstrich.
  classic,
}

@immutable
class MapDesign {
  const MapDesign({
    required this.id,
    required this.name,
    required this.description,
    required this.light,
    required this.dark,
    this.branchLine = BranchLineStyle.curve,
    this.rendering = BranchRendering.organic,
    this.layout = LayoutStyle.standard,
    this.grid = true,
    this.relationshipDash = LineDash.roundDot,
    this.relationshipStart = ArrowHead.none,
    this.relationshipEnd = ArrowHead.arrow,
    this.centralRadius = 20,
    this.mainRadius = 11,
    this.adaptDark = false,
    this.paperInDark = false,
  });

  final String id;
  final String name;
  final String description;
  final DesignColors light;
  final DesignColors dark;

  /// Standard-Linienform zu den Unterzweigen.
  final BranchLineStyle branchLine;
  final BranchRendering rendering;
  final LayoutStyle layout;

  /// Punktraster auf der Fläche.
  final bool grid;
  final LineDash relationshipDash;
  final ArrowHead relationshipStart;
  final ArrowHead relationshipEnd;
  final double centralRadius;
  final double mainRadius;

  /// Farben je Ebene im Dunkelmodus wie Dateifarben abdunkeln (Datei-Design).
  final bool adaptDark;

  /// Map-Fläche bleibt im Dunkelmodus hell wie Papier (klassisches Design):
  /// Dateifarben sind für Weiß gewählt, Ausdruck/Export/Vorschau sehen so
  /// genauso aus wie die Fläche.
  final bool paperInDark;

  /// Klassische Darstellung (Stil je Ebene aus [LayoutStyle.topicStyles]).
  bool get isClassic => rendering == BranchRendering.classic;

  DesignColors colors(bool dark) => dark ? this.dark : light;

  /// Palette der Map-Fläche: Chrome-Farben bleiben, Map-Farben vom Design.
  AreolePalette palette(AreolePalette base) {
    if (paperInDark && base.isDark) {
      return palette(AreolePalette.light);
    }
    final c = colors(base.isDark);
    return AreolePalette(
      brightness: base.brightness,
      canvas: c.canvas,
      gridDot: c.gridDot,
      chrome: base.chrome,
      chromeRaised: base.chromeRaised,
      chromeLine: base.chromeLine,
      text: base.text,
      textBody: base.textBody,
      textMuted: base.textMuted,
      accent: base.accent,
      accentSoft: base.accentSoft,
      selection: base.selection,
      centralFill: c.centralFill,
      centralText: c.centralText,
      topicFill: c.topicFill,
      topicText: c.topicText,
      subTopicText: c.subTopicText,
      branchShades: c.branchShades,
      calloutFill: c.calloutFill,
      floatingFill: c.floatingFill,
      relationship: c.relationship,
      boundaryFill: c.boundaryFill,
      boundaryLine: c.boundaryLine,
      warning: base.warning,
      done: base.done,
    );
  }

  /// Standardformat für die Datei (`ap:StyleGroup`), damit die Referenz die
  /// Map im selben Design zeigt. Nicht berührte Werte bleiben aus [base].
  MapStyle toMapStyle(MapStyle? base) {
    final s = base?.copy() ?? MapStyle();
    int argb(Color c) => c.toARGB32();
    final c = light;
    void level(TopicStyleDefaults d, LevelColors? lc, Color fill, Color line,
        Color text, TopicShape? shape) {
      d
        ..fillColor = argb(lc?.fill ?? fill)
        ..lineColor = argb(lc?.line ?? line)
        ..fontColor = argb(lc?.text ?? text)
        ..shape = shape ?? d.shape;
    }

    final branch = c.branchShades.first;
    level(s.central, c.central, c.centralFill, c.centralFill, c.centralText,
        layout.central);
    level(s.main, c.main, Color.alphaBlend(branch.withValues(alpha: 0.09),
        AreoleColors.white), branch, c.topicText, layout.main);
    level(s.sub, c.sub, c.topicFill, branch, c.subTopicText,
        layout.sub ?? TopicShape.line);
    level(s.deep, c.deep, c.topicFill, branch, c.subTopicText,
        layout.deep ?? TopicShape.line);
    level(s.callout, c.callout, c.calloutFill, branch, c.topicText,
        layout.callout);
    level(s.floating, c.floating, c.floatingFill, c.topicText, c.topicText,
        layout.floating);
    for (final d in [s.central, s.main, s.sub, s.deep]) {
      d.branchLine = branchLine;
    }
    s
      ..relationshipColor = argb(c.relationship)
      ..relationshipDash = relationshipDash
      ..relationshipStart = relationshipStart
      ..relationshipEnd = relationshipEnd
      ..relationshipShape = layout.relationshipShape
      ..boundaryShape = layout.boundaryShape;
    return s;
  }
}

// ---------------------------------------------------------------------------
// Mitgelieferte Designs
// ---------------------------------------------------------------------------

abstract final class MapDesigns {
  /// Wie Referenz 17: Standard für geöffnete und neue Maps. Die Werte je
  /// Ebene kommen aus der Datei ([classicDesignFor]); dies ist die
  /// Galerie-Fassung mit dem Standard-Design der Referenz.
  static final classic = classicDesignFor(null);

  /// Areole-Optik (INTSODE): Tinte im Zentrum, Signalblau-Äste, organisch.
  static final intsode = MapDesign(
    id: 'intsode',
    name: 'INTSODE hell',
    description: 'Tinte im Zentrum, Äste in Signalblau-Abstufungen, organisch '
        'geschwungen. Standard für neue Maps.',
    light: _fromPalette(AreolePalette.light),
    dark: _fromPalette(AreolePalette.dark),
  );

  /// Schwarz-weiß wie mit Tusche: ruhig, druckfreundlich.
  static const tinte = MapDesign(
    id: 'tinte',
    name: 'Tinte',
    description: 'Graphit und Tusche auf Papier, Akzente in Signalblau – '
        'ruhig und druckfreundlich.',
    light: DesignColors(
      canvas: Color(0xFFF8F8F6),
      gridDot: Color(0xFFDCDDD8),
      centralFill: Color(0xFF101820),
      centralText: Color(0xFFFFFFFF),
      branchShades: [
        Color(0xFF101820),
        Color(0xFF3A444C),
        Color(0xFF2E3338),
        Color(0xFF55606A),
        Color(0xFF1E2A33),
        Color(0xFF6B7378),
      ],
      topicFill: Color(0xFFFFFFFF),
      topicText: Color(0xFF101820),
      subTopicText: Color(0xFF2E3338),
      calloutFill: Color(0xFFFFFFFF),
      floatingFill: Color(0xFFFFFFFF),
      relationship: Color(0xFF009FE3),
      boundaryFill: Color(0x0D101820),
      boundaryLine: Color(0x80101820),
      main: LevelColors(fill: Color(0xFFFFFFFF), line: Color(0xFF101820)),
      callout: LevelColors(fill: Color(0xFFF1F4F6), line: Color(0xFF101820)),
    ),
    dark: DesignColors(
      canvas: Color(0xFF0B0F12),
      gridDot: Color(0xFF1E262C),
      centralFill: Color(0xFFF1F4F6),
      centralText: Color(0xFF101820),
      branchShades: [
        Color(0xFFE3E7EA),
        Color(0xFFB8C0C6),
        Color(0xFFD5DCE1),
        Color(0xFF9AA4AB),
        Color(0xFFC7CED3),
        Color(0xFF8D979E),
      ],
      topicFill: Color(0xFF151C22),
      topicText: Color(0xFFF1F4F6),
      subTopicText: Color(0xFFD5DCE1),
      calloutFill: Color(0xFF151C22),
      floatingFill: Color(0xFF151C22),
      relationship: Color(0xFF4FC0F0),
      boundaryFill: Color(0x12F1F4F6),
      boundaryLine: Color(0x80E3E7EA),
      main: LevelColors(fill: Color(0xFF151C22), line: Color(0xFFE3E7EA)),
      callout: LevelColors(fill: Color(0xFF1B242B), line: Color(0xFFB8C0C6)),
    ),
    relationshipDash: LineDash.dash,
    mainRadius: 6,
    centralRadius: 8,
  );

  /// Areole-Familie (Kaktingo): Kaktusgrün auf Sand, Blüten-Akzente.
  static const kaktus = MapDesign(
    id: 'kaktus',
    name: 'Kaktus',
    description: 'Kaktusgrün auf Sand, Anmerkungen als Blüten – die '
        'Kaktingo-Familie.',
    light: DesignColors(
      canvas: Color(0xFFFAF7EF),
      gridDot: Color(0xFFE4DCC8),
      centralFill: Color(0xFF2E6B4A),
      centralText: Color(0xFFFFFFFF),
      branchShades: [
        Color(0xFF2E7D4F),
        Color(0xFF5A9E6F),
        Color(0xFF3F8F7A),
        Color(0xFF7BA05B),
        Color(0xFF1F6E5C),
        Color(0xFF8AA86A),
      ],
      topicFill: Color(0xFFFFFEFA),
      topicText: Color(0xFF1C2B22),
      subTopicText: Color(0xFF34443A),
      calloutFill: Color(0xFFFCE4EC),
      floatingFill: Color(0xFFFFFEFA),
      relationship: Color(0xFFC2577A),
      boundaryFill: Color(0x142E7D4F),
      boundaryLine: Color(0x992E7D4F),
      callout: LevelColors(line: Color(0xFFC2577A), text: Color(0xFF5A1F33)),
    ),
    dark: DesignColors(
      canvas: Color(0xFF0E1712),
      gridDot: Color(0xFF1D2C23),
      centralFill: Color(0xFF3FA36B),
      centralText: Color(0xFF0E1712),
      branchShades: [
        Color(0xFF5FBF85),
        Color(0xFF8CCF9F),
        Color(0xFF4FAE96),
        Color(0xFFA6C77F),
        Color(0xFF3E9E80),
        Color(0xFFB5D19A),
      ],
      topicFill: Color(0xFF16231B),
      topicText: Color(0xFFEAF2EC),
      subTopicText: Color(0xFFC9D8CE),
      calloutFill: Color(0xFF3A1E29),
      floatingFill: Color(0xFF16231B),
      relationship: Color(0xFFEA8DAB),
      boundaryFill: Color(0x1A5FBF85),
      boundaryLine: Color(0x995FBF85),
      callout: LevelColors(line: Color(0xFFEA8DAB), text: Color(0xFFF8DCE6)),
    ),
    layout: LayoutStyle(
      central: TopicShape.ellipse,
      main: TopicShape.capsule,
      callout: TopicShape.capsule,
      boundaryShape: BoundaryShape.scallops,
    ),
    relationshipDash: LineDash.dash,
    mainRadius: 18,
  );

  /// „Standard"-Design der Referenz: Zuweisen setzt das Design der Datei
  /// darauf zurück; gezeichnet wird wie „Klassisch (Datei)".
  static const klassisch = MapDesign(
    id: 'klassisch',
    name: 'Klassisch – Standard',
    description: 'Setzt das Design der Datei auf den klassischen Standard: '
        'hellblaue Hauptzweige, grüne Unterzweige, abgerundete Winkellinien.',
    light: DesignColors(
      canvas: Color(0xFFFFFFFF),
      gridDot: Color(0xFFE6E6E6),
      centralFill: Color(0xFFF4F4F4),
      centralText: Color(0xFF1E1E1E),
      branchShades: [Color(0xFF3170AF)],
      topicFill: Color(0xFFFFFFFF),
      topicText: Color(0xFF0F252D),
      subTopicText: Color(0xFF141414),
      calloutFill: Color(0xFFF4F3EB),
      floatingFill: Color(0xFFF8F8F8),
      relationship: Color(0xFFC04B00),
      boundaryFill: Color(0x0F333333),
      boundaryLine: Color(0xFF7F7F7F),
      central: LevelColors(
        fill: Color(0xFFF4F4F4),
        line: Color(0xFF333333),
        text: Color(0xFF1E1E1E),
      ),
      main: LevelColors(
        fill: Color(0xFFEEF4FA),
        line: Color(0xFF3170AF),
        text: Color(0xFF0F252D),
      ),
      sub: LevelColors(
        fill: Color(0xFFEDF6F0),
        line: Color(0xFF6EBB89),
        text: Color(0xFF112B21),
      ),
      deep: LevelColors(line: Color(0xFF999999), text: Color(0xFF141414)),
      callout: LevelColors(
        fill: Color(0xFFF4F3EB),
        line: Color(0xFFC4A224),
        text: Color(0xFF332B09),
      ),
      floating: LevelColors(
        fill: Color(0xFFF8F8F8),
        line: Color(0xFF333333),
        text: Color(0xFF333333),
      ),
    ),
    dark: DesignColors(
      canvas: Color(0xFF15191C),
      gridDot: Color(0xFF262B30),
      centralFill: Color(0xFF2B3036),
      centralText: Color(0xFFF1F1F1),
      branchShades: [Color(0xFF6FA3D8)],
      topicFill: Color(0xFF1D2227),
      topicText: Color(0xFFE6EEF5),
      subTopicText: Color(0xFFDADADA),
      calloutFill: Color(0xFF2E2A1A),
      floatingFill: Color(0xFF22262A),
      relationship: Color(0xFFF08A4B),
      boundaryFill: Color(0x14FFFFFF),
      boundaryLine: Color(0xFF8C8C8C),
      central: LevelColors(
        fill: Color(0xFF2B3036),
        line: Color(0xFFB0B0B0),
        text: Color(0xFFF1F1F1),
      ),
      main: LevelColors(
        fill: Color(0xFF1C2E40),
        line: Color(0xFF6FA3D8),
        text: Color(0xFFE6EEF5),
      ),
      sub: LevelColors(
        fill: Color(0xFF1B3024),
        line: Color(0xFF7FC79A),
        text: Color(0xFFE3F2E8),
      ),
      deep: LevelColors(line: Color(0xFF8A8A8A), text: Color(0xFFDADADA)),
      callout: LevelColors(
        fill: Color(0xFF2E2A1A),
        line: Color(0xFFD9B94A),
        text: Color(0xFFF2E7C0),
      ),
      floating: LevelColors(
        fill: Color(0xFF22262A),
        line: Color(0xFFB0B0B0),
        text: Color(0xFFE0E0E0),
      ),
    ),
    branchLine: BranchLineStyle.roundedElbow,
    rendering: BranchRendering.classic,
    grid: false,
    paperInDark: true,
    layout: LayoutStyle(
      central: TopicShape.roundedRectangle,
      main: TopicShape.roundedRectangle,
      sub: TopicShape.roundedRectangle,
      deep: TopicShape.line,
      callout: TopicShape.roundedRectangle,
      floating: TopicShape.roundedRectangle,
      // Referenz-Standard (Standard.mmas): Segoe UI, sonst Inter.
      fontFamily: 'Segoe UI',
    ),
    centralRadius: 8,
    mainRadius: 6,
  );

  /// Wählbare Designs (Galerie).
  static final List<MapDesign> builtIn = [
    classic,
    intsode,
    tinte,
    kaktus,
    klassisch,
  ];

  static MapDesign? byId(String? id) {
    for (final d in builtIn) {
      if (d.id == id) return d;
    }
    return null;
  }
}

DesignColors _fromPalette(AreolePalette p) => DesignColors(
      canvas: p.canvas,
      gridDot: p.gridDot,
      centralFill: p.centralFill,
      centralText: p.centralText,
      branchShades: p.branchShades,
      topicFill: p.topicFill,
      topicText: p.topicText,
      subTopicText: p.subTopicText,
      calloutFill: p.calloutFill,
      floatingFill: p.floatingFill,
      relationship: p.relationship,
      boundaryFill: p.boundaryFill,
      boundaryLine: p.boundaryLine,
    );

/// Kennung des klassischen Designs (Stil aus der Datei).
const classicDesignId = 'classic';

/// Kennung älterer Areole-Stände für „Aus der Datei" (wie die Referenz).
const fileDesignId = 'datei';

/// Hat die Datei das unveränderte Standard-Design der Referenz (wie alle
/// Packlisten)?
bool isClassicStandard(MapStyle s) =>
    s.central.fillColor == 0xfff4f4f4 &&
    s.main.fillColor == 0xffeef4fa &&
    s.main.lineColor == 0xff3170af &&
    s.sub.fillColor == 0xffedf6f0 &&
    s.sub.lineColor == 0xff6ebb89;

/// Klassische Darstellung für eine Map mit dem Datei-Design [style]
/// (null = Standard-Design der Referenz).
MapDesign classicDesignFor(MapStyle? style, {String? id}) {
  final s = effectiveMapStyle(style);
  Color? c(int? v) => v == null || (v >> 24) == 0 ? null : Color(v);
  LevelColors lc(TopicStyleDefaults d) =>
      LevelColors(fill: c(d.fillColor), line: c(d.lineColor), text: c(d.fontColor));
  final colors = DesignColors(
    canvas: const Color(0xFFFFFFFF),
    gridDot: const Color(0xFFE6E6E6),
    centralFill: c(s.central.fillColor) ?? const Color(0xFFF4F4F4),
    centralText: c(s.central.fontColor) ?? const Color(0xFF1E1E1E),
    branchShades: [c(s.main.lineColor) ?? const Color(0xFF3170AF)],
    topicFill: const Color(0xFFFFFFFF),
    topicText: c(s.main.fontColor) ?? const Color(0xFF0F252D),
    subTopicText: c(s.deep.fontColor) ?? const Color(0xFF141414),
    calloutFill: c(s.callout.fillColor) ?? const Color(0xFFF4F3EB),
    floatingFill: c(s.floating.fillColor) ?? const Color(0xFFF8F8F8),
    relationship: c(s.relationshipColor) ?? const Color(0xFFC04B00),
    // Standard der Referenz 17 (Datei ohne Umrandungsfarben, gemessen).
    boundaryFill: const Color(0xFFFBFCFE),
    boundaryLine: const Color(0xFF3170AF),
    central: lc(s.central),
    main: lc(s.main),
    sub: lc(s.sub),
    deep: lc(s.deep),
    callout: lc(s.callout),
    floating: lc(s.floating),
  );
  return MapDesign(
    id: id ?? classicDesignId,
    name: id == MapDesigns.klassisch.id
        ? MapDesigns.klassisch.name
        : 'Klassisch (Datei)',
    description: 'Format je Ebene aus dem Design der '
        'Datei, abgerundete Winkellinien. Standard für geöffnete und neue Maps.',
    light: colors,
    dark: colors,
    branchLine: s.central.branchLine ?? BranchLineStyle.roundedElbow,
    rendering: BranchRendering.classic,
    grid: false,
    paperInDark: true,
    layout: LayoutStyle(
      central: s.central.shape,
      main: s.main.shape,
      sub: s.sub.shape,
      deep: s.deep.shape,
      callout: s.callout.shape,
      floating: s.floating.shape,
      relationshipShape: s.relationshipShape ?? RelationshipLineShape.bezier,
      boundaryShape: s.boundaryShape ?? BoundaryShape.curvedLine,
      fontFamily: s.main.fontFamily,
      topicStyles: s,
    ),
    relationshipDash: s.relationshipDash ?? LineDash.roundDot,
    relationshipStart: s.relationshipStart ?? ArrowHead.none,
    relationshipEnd: s.relationshipEnd ?? ArrowHead.arrow,
    centralRadius: 8,
    mainRadius: 6,
  );
}

/// Design aus der StyleGroup einer Datei (wie die Referenz es zeigt).
MapDesign designFromStyle(MapStyle s) => classicDesignFor(s);

/// Wirksames Design einer Map (siehe Kopfkommentar).
MapDesign resolveDesign(MindMap map) {
  final byId = MapDesigns.byId(map.designId);
  if (byId != null && !byId.isClassic) return byId;
  return classicDesignFor(map.style, id: byId?.id);
}

/// Ob die Datei ein eigenes (nicht-Standard) Design mitbringt.
bool hasFileDesign(MindMap map) =>
    map.style != null && !isClassicStandard(map.style!);
