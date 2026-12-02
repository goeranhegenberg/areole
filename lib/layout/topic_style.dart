// Wirksamer Stil eines Zweigs – so, wie die Referenz ihn auflöst.
//
// Die Referenz zeichnet einen Zweig nie nur mit den Werten, die an ihm in der
// Datei stehen. Sie nimmt zuerst das Standardformat seiner Ebene aus der
// `ap:StyleGroup` (Hauptthema, Hauptzweige, Unterzweige, ab Ebene 3 …,
// Anmerkungen, freie Anmerkungen, Organigramm, Zeitachse) und legt nur die
// ausdrücklich gesetzten Werte des Zweigs darüber. Fehlt in der Datei etwas,
// gilt das Standard-Design der Referenz (`Standard.mmas`).
//
// Beispiel (Packliste „Winter Schweden"): „2 Unterhemden" trägt nur
// `FillColor=ffedf6f0`. Wirksam ist trotzdem die Form der Ebene ab 3 („Linie",
// grauer Unterstrich #999999, Segoe UI 9) – die Referenz legt die Füllung als
// Fläche hinter Text und Unterstrich, die Form bleibt „Linie". „2 T-Shirts"
// daneben hat dieselbe Form ohne Füllung. Beide sehen gleich aus, nur die
// Hinterlegung unterscheidet sich.
//
// Reines Dart ohne Flutter: Farben als ARGB, Längen in mm.

import '../model/mind_map.dart';
import '../model/task_highlight.dart';
import 'map_layout.dart';

/// Zu welchem Baum ein Zweig gehört (eigene Standardformate je Baum).
enum TopicFamily {
  /// Hauptthema und alles darunter.
  map,

  /// Freie Anmerkung und ihre Unterzweige (`Label…DefaultsGroup`).
  floating,

  /// Anmerkung (Callout) und ihre Unterzweige (`Callout…DefaultsGroup`).
  callout,
}

/// Besondere Anordnung, in der ein Zweig liegt (eigene Standardformate).
enum TopicArrangement { normal, orgChart, timeline }

/// Aufgelöster Stil eines Zweigs (Ebene + ausdrückliche Werte).
class ResolvedTopicStyle {
  const ResolvedTopicStyle({
    required this.shape,
    required this.fill,
    required this.line,
    required this.fontFamily,
    required this.fontSizePt,
    required this.fontColor,
    required this.bold,
    required this.italic,
    required this.branchLine,
    required this.marginLeft,
    required this.marginRight,
    required this.marginTop,
    required this.marginBottom,
    required this.padding,
    required this.widthMm,
    required this.siblingDistanceMm,
    required this.centerText,
    this.explicitFill = false,
    this.explicitLine = false,
  });

  /// Form (nie `inherit`).
  final TopicShape shape;

  /// Füllung, null = keine (auch bei Alpha 0).
  final Argb? fill;

  /// Linienfarbe: Rand bzw. Unterstrich und die Linie vom Elternzweig her.
  final Argb? line;

  final String? fontFamily;
  final double fontSizePt;
  final Argb? fontColor;
  final bool bold;
  final bool italic;

  /// Linienform zu den eigenen Unterzweigen.
  final BranchLineStyle branchLine;

  /// Innenränder (mm).
  final double marginLeft;
  final double marginRight;
  final double marginTop;
  final double marginBottom;

  /// Zusätzlicher Innenabstand (mm, `DefaultTopicLayout Padding`).
  final double padding;

  /// Umbruchbreite (mm).
  final double widthMm;

  /// Abstand zu den Geschwistern (mm).
  final double siblingDistanceMm;
  final bool centerText;

  /// Füllung bzw. Linienfarbe stehen am Zweig selbst (nicht aus der Ebene).
  final bool explicitFill;
  final bool explicitLine;

  /// Linien-Form: nur Unterstrich (ggf. mit Fläche dahinter).
  bool get isLine => shape == TopicShape.line || shape == TopicShape.none;

  String get cacheKey =>
      '${shape.index}/$fontFamily/$fontSizePt/$bold/$italic/$marginLeft/'
      '$marginRight/$marginTop/$marginBottom/$padding/$widthMm/$centerText';
}

/// Sichtbare Farbe (Alpha 0 = „keine", wie `00000000` in der Datei).
Argb? _visible(Argb? c) => c == null || (c >> 24) == 0 ? null : c;

/// Standard-Design der Referenz („Standard-Map", `Standard.mmas`, Referenz 17
/// deutsch) – gilt für alles, was die Datei nicht festlegt.
MapStyle classicStandardStyle() {
  TopicStyleDefaults d({
    required int fill,
    required int line,
    required int font,
    required double size,
    required TopicShape shape,
    double ml = 0,
    double mr = 0,
    double mt = 0,
    double mb = 0,
    double padding = 0,
    double width = 60,
    double sibling = 3,
    bool center = false,
  }) =>
      TopicStyleDefaults(
        fillColor: fill,
        lineColor: line,
        fontColor: font,
        fontSize: size,
        fontFamily: 'Segoe UI',
        bold: false,
        italic: false,
        shape: shape,
        branchLine: BranchLineStyle.roundedElbow,
        marginLeft: ml,
        marginRight: mr,
        marginTop: mt,
        marginBottom: mb,
        padding: padding,
        width: width,
        siblingDistance: sibling,
        centerText: center,
      );
  const rr = TopicShape.roundedRectangle;
  return MapStyle(
    central: d(fill: 0xfff4f4f4, line: 0xff333333, font: 0xff1e1e1e,
        size: 14, shape: rr, ml: 4, mr: 4, mt: 2.5, mb: 2.5, padding: 2,
        width: 80, sibling: 7, center: true),
    main: d(fill: 0xffeef4fa, line: 0xff3170af, font: 0xff0f252d, size: 12,
        shape: rr, ml: 5, mr: 5, mt: 2, mb: 2, padding: 2, width: 66.8,
        sibling: 3.4),
    sub: d(fill: 0xffedf6f0, line: 0xff6ebb89, font: 0xff112b21, size: 10,
        shape: rr, ml: 3, mr: 3, mt: 0.5, mb: 0.5, padding: 1, width: 60.7,
        sibling: 3.4),
    deep: d(fill: 0x00000000, line: 0xff999999, font: 0xff141414, size: 9,
        shape: TopicShape.line, ml: 0.2, mr: 0.2, mt: 0.2, mb: 0.2,
        width: 66.8, sibling: 3),
    callout: d(fill: 0xfff4f3eb, line: 0xffc4a224, font: 0xff332b09, size: 10,
        shape: rr, ml: 2, mr: 2, mt: 2, mb: 2, padding: 2, width: 61),
    calloutSub: d(fill: 0x00000000, line: 0xffc4a224, font: 0xff252217,
        size: 9, shape: TopicShape.line, ml: 4, mr: 4, mt: 0.2, mb: 0.2),
    floating: d(fill: 0xfff8f8f8, line: 0xff333333, font: 0xff333333,
        size: 12, shape: rr, ml: 2, mr: 2, mt: 2, mb: 2, padding: 2,
        width: 90),
    floatingSub: d(fill: 0xffffffff, line: 0xff748a9f, font: 0xff333333,
        size: 9, shape: TopicShape.line, ml: 0.5, mr: 0.5, mt: 0.5, mb: 0.5,
        width: 61),
    floatingDeep: d(fill: 0xffffffff, line: 0xff748a9f, font: 0xff333333,
        size: 9, shape: TopicShape.line, ml: 0.5, mr: 0.5, mt: 0.5, mb: 0.5,
        width: 61),
    orgChart: [
      d(fill: 0xffeef4fa, line: 0xff3170b3, font: 0xff0f252d, size: 12,
          shape: rr, ml: 5, mr: 5, mt: 2, mb: 2, padding: 2, width: 50,
          center: true),
      d(fill: 0xffeaf5ee, line: 0xff6ebb89, font: 0xff102c2b, size: 10,
          shape: rr, ml: 5, mr: 5, mt: 0.5, mb: 0.5, padding: 1, width: 50,
          center: true),
      d(fill: 0xffedf6f0, line: 0xff6ebb89, font: 0xff192223, size: 10,
          shape: TopicShape.rectangle, ml: 1, mr: 1, mt: 1, mb: 1,
          padding: 1, width: 50, center: true),
    ],
    timeline: [
      d(fill: 0xffeef4fa, line: 0xff3170af, font: 0xff0f252d, size: 12,
          shape: rr, ml: 1, mr: 1, mt: 1, mb: 1, padding: 2, width: 35),
    ],
    hideCollapseSign: false,
    relationshipColor: 0xffc04b00,
    relationshipDash: LineDash.roundDot,
    relationshipWidth: 1.5,
    relationshipShape: RelationshipLineShape.bezier,
    relationshipStart: ArrowHead.none,
    relationshipEnd: ArrowHead.arrow,
    boundaryShape: BoundaryShape.curvedLine,
    boundaryDash: LineDash.solid,
    boundaryWidth: 1,
  );
}

/// Datei-Design über den Standard der Referenz gelegt (fehlende Werte ergänzt).
MapStyle effectiveMapStyle(MapStyle? file) {
  final base = classicStandardStyle();
  if (file == null) return base;
  List<TopicStyleDefaults> levels(
      List<TopicStyleDefaults> f, List<TopicStyleDefaults> b) {
    final n = f.length > b.length ? f.length : b.length;
    return [
      for (var i = 0; i < n; i++)
        i < f.length
            ? f[i].over(b[i < b.length ? i : b.length - 1])
            : b[i],
    ];
  }

  return MapStyle(
    central: file.central.over(base.central),
    main: file.main.over(base.main),
    sub: file.sub.over(base.sub),
    deep: file.deep.over(base.deep),
    callout: file.callout.over(base.callout),
    floating: file.floating.over(base.floating),
    calloutSub: file.calloutSub.over(base.calloutSub),
    floatingSub: file.floatingSub.over(base.floatingSub),
    floatingDeep: file.floatingDeep.over(file.floatingSub.over(base.floatingDeep)),
    orgChart: levels(file.orgChart, base.orgChart),
    timeline: levels(file.timeline, base.timeline),
    hideCollapseSign: file.hideCollapseSign ?? base.hideCollapseSign,
    relationshipColor: file.relationshipColor ?? base.relationshipColor,
    relationshipDash: file.relationshipDash ?? base.relationshipDash,
    relationshipWidth: file.relationshipWidth ?? base.relationshipWidth,
    relationshipShape: file.relationshipShape ?? base.relationshipShape,
    relationshipStart: file.relationshipStart ?? base.relationshipStart,
    relationshipEnd: file.relationshipEnd ?? base.relationshipEnd,
    boundaryShape: file.boundaryShape ?? base.boundaryShape,
    boundaryDash: file.boundaryDash ?? base.boundaryDash,
    boundaryWidth: file.boundaryWidth ?? base.boundaryWidth,
  );
}

/// Löst den Stil je Zweig auf. [style] muss vollständig sein (siehe
/// [effectiveMapStyle]).
class TopicStyleResolver {
  TopicStyleResolver(this.style);

  final MapStyle style;

  /// Standardformat der Ebene: [level] wie im Layout (0 = Hauptthema bzw.
  /// freie Anmerkung/Anmerkung selbst, 1 = Hauptzweig …), [depth] = Tiefe
  /// unter dem Organigramm-/Zeitachsen-Zweig (1 = direkt darunter).
  TopicStyleDefaults levelDefaults(
    TopicKind kind,
    int level, {
    TopicFamily family = TopicFamily.map,
    TopicArrangement arrangement = TopicArrangement.normal,
    int depth = 0,
  }) {
    if (kind == TopicKind.central) return style.central;
    if (kind == TopicKind.callout) return style.callout;
    if (kind == TopicKind.floating) return style.floating;
    switch (family) {
      case TopicFamily.callout:
        return style.calloutSub;
      case TopicFamily.floating:
        return level <= 1 ? style.floatingSub : style.floatingDeep;
      case TopicFamily.map:
        break;
    }
    if (depth > 0) {
      final list = switch (arrangement) {
        TopicArrangement.orgChart => style.orgChart,
        TopicArrangement.timeline => style.timeline,
        TopicArrangement.normal => const <TopicStyleDefaults>[],
      };
      if (list.isNotEmpty) {
        return list[depth - 1 < list.length ? depth - 1 : list.length - 1];
      }
    }
    return switch (level) {
      <= 1 => style.main,
      2 => style.sub,
      _ => style.deep,
    };
  }

  /// Wirksamer Stil von [t]: Standard der Ebene, darüber die Werte des
  /// Zweigs (Form, Füllung, Linienfarbe, Schrift, Breite, Linienform);
  /// [highlight] = Aufgaben-Hervorhebung des Zweigs (`task_highlight.dart`).
  ResolvedTopicStyle resolve(
    Topic t,
    TopicKind kind,
    int level, {
    TopicFamily family = TopicFamily.map,
    TopicArrangement arrangement = TopicArrangement.normal,
    int depth = 0,
    TaskHighlight? highlight,
  }) {
    final d = levelDefaults(kind, level,
        family: family, arrangement: arrangement, depth: depth);
    final shape = t.shape != TopicShape.inherit
        ? t.shape
        : (d.shape == null || d.shape == TopicShape.inherit
            ? TopicShape.roundedRectangle
            : d.shape!);
    final f = t.font;
    // Smart Fill vor der Aufgaben-Hervorhebung vor der manuellen Füllfarbe.
    final ownFill = highlightedFill(t, highlight);
    final fill = ownFill != null ? _visible(ownFill) : _visible(d.fillColor);
    return ResolvedTopicStyle(
      shape: shape,
      fill: fill,
      line: _visible(t.lineColor) ?? _visible(d.lineColor),
      fontFamily: f.family ?? d.fontFamily,
      fontSizePt: f.size ?? d.fontSize ?? 10,
      fontColor: f.color ?? d.fontColor,
      bold: f.bold ?? d.bold ?? false,
      italic: f.italic ?? d.italic ?? false,
      branchLine: t.branchLine ?? d.branchLine ?? BranchLineStyle.roundedElbow,
      marginLeft: d.marginLeft ?? 0,
      marginRight: d.marginRight ?? 0,
      marginTop: d.marginTop ?? 0,
      marginBottom: d.marginBottom ?? 0,
      padding: d.padding ?? 0,
      widthMm: t.width ?? d.width ?? 60,
      siblingDistanceMm: t.siblingSpacing ?? d.siblingDistance ?? 3,
      centerText: d.centerText ?? false,
      explicitFill: ownFill != null,
      explicitLine: t.lineColor != null,
    );
  }
}
