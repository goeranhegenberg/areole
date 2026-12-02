// ThemeData (hell + dunkel) und die Map-Palette von Areole.

import 'package:flutter/material.dart';

import 'tokens.dart';

/// Farben für Map-Fläche und Chrome, als [ThemeExtension] am Theme.
@immutable
class AreolePalette extends ThemeExtension<AreolePalette> {
  const AreolePalette({
    required this.brightness,
    required this.canvas,
    required this.gridDot,
    required this.chrome,
    required this.chromeRaised,
    required this.chromeLine,
    required this.text,
    required this.textBody,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.selection,
    required this.centralFill,
    required this.centralText,
    required this.topicFill,
    required this.topicText,
    required this.subTopicText,
    required this.branchShades,
    required this.calloutFill,
    required this.floatingFill,
    required this.relationship,
    required this.boundaryFill,
    required this.boundaryLine,
    required this.warning,
    required this.done,
  });

  final Brightness brightness;

  /// Hintergrund der Map-Fläche.
  final Color canvas;
  final Color gridDot;

  /// Leisten, Seitenleiste, Tabs.
  final Color chrome;
  final Color chromeRaised;
  final Color chromeLine;
  final Color text;
  final Color textBody;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color selection;

  // Areole-Thema für Maps ohne eigene Dateifarben.
  final Color centralFill;
  final Color centralText;
  final Color topicFill;
  final Color topicText;
  final Color subTopicText;
  final List<Color> branchShades;
  final Color calloutFill;
  final Color floatingFill;
  final Color relationship;
  final Color boundaryFill;
  final Color boundaryLine;
  final Color warning;
  final Color done;

  bool get isDark => brightness == Brightness.dark;

  /// Farbe des Hauptasts mit Index [i] (wiederholt sich zyklisch).
  Color branch(int i) => branchShades[i % branchShades.length];

  /// Passt eine Dateifarbe an den Modus an. Hell: unverändert (Dateifarben
  /// haben Vorrang). Dunkel: gleicher Farbton, aber auf dunkle Fläche gesetzt,
  /// damit Pastell-Füllungen aus .mmap-Dateien nicht blenden.
  Color adaptFill(Color c) {
    if (!isDark) return c;
    final hsl = HSLColor.fromColor(c);
    final l = hsl.lightness;
    final nl = l > 0.5 ? 0.16 + (1 - l) * 0.35 : l;
    return hsl
        .withLightness(nl.clamp(0.10, 0.42))
        .withSaturation((hsl.saturation * 0.7).clamp(0.0, 1.0))
        .toColor()
        .withValues(alpha: c.a);
  }

  /// Textfarbe aus der Datei, im Dunkelmodus aufgehellt.
  Color adaptText(Color c) {
    if (!isDark) return c;
    final hsl = HSLColor.fromColor(c);
    if (hsl.lightness >= 0.55) return c;
    return hsl.withLightness(1 - hsl.lightness * 0.6).toColor();
  }

  /// Gut lesbare Textfarbe auf [fill].
  Color onFill(Color fill) =>
      fill.computeLuminance() > 0.42 ? AreoleColors.ink : AreoleColors.white;

  static const light = AreolePalette(
    brightness: Brightness.light,
    canvas: Color(0xFFFBFCFD),
    gridDot: Color(0xFFD5DCE1),
    chrome: AreoleColors.white,
    chromeRaised: AreoleColors.surface,
    chromeLine: AreoleColors.line,
    text: AreoleColors.ink,
    textBody: AreoleColors.body,
    textMuted: AreoleColors.muted,
    accent: AreoleColors.signal,
    accentSoft: AreoleColors.paleBlue,
    selection: AreoleColors.signal,
    centralFill: AreoleColors.ink,
    centralText: AreoleColors.white,
    topicFill: AreoleColors.white,
    topicText: AreoleColors.ink,
    subTopicText: AreoleColors.body,
    branchShades: AreoleColors.branchShades,
    calloutFill: AreoleColors.paleBlue,
    floatingFill: AreoleColors.white,
    relationship: Color(0xFF5B6B76),
    boundaryFill: Color(0x14009FE3),
    boundaryLine: Color(0x66009FE3),
    warning: AreoleColors.warning,
    done: AreoleColors.done,
  );

  static const dark = AreolePalette(
    brightness: Brightness.dark,
    canvas: AreoleColors.inkCanvas,
    gridDot: Color(0xFF223039),
    chrome: AreoleColors.ink,
    chromeRaised: AreoleColors.inkRaised,
    chromeLine: AreoleColors.inkLine,
    text: Color(0xFFF1F4F6),
    textBody: AreoleColors.inkBodyText,
    textMuted: AreoleColors.inkMutedText,
    accent: AreoleColors.signal,
    accentSoft: Color(0xFF0E3446),
    selection: AreoleColors.signal,
    centralFill: AreoleColors.signal,
    centralText: AreoleColors.white,
    topicFill: AreoleColors.inkHigh,
    topicText: Color(0xFFF1F4F6),
    subTopicText: AreoleColors.inkBodyText,
    branchShades: [
      Color(0xFF009FE3),
      Color(0xFF4FC0F0),
      Color(0xFF1B86B8),
      Color(0xFF8AD3F3),
      Color(0xFF2A9CC4),
      Color(0xFF5FB0D6),
      Color(0xFF00B4D8),
      Color(0xFF7FB6CF),
    ],
    calloutFill: Color(0xFF0E3446),
    floatingFill: AreoleColors.inkHigh,
    relationship: Color(0xFF9AA7B0),
    boundaryFill: Color(0x1A009FE3),
    boundaryLine: Color(0x80009FE3),
    warning: AreoleColors.warning,
    done: Color(0xFF3DBE84),
  );

  @override
  AreolePalette copyWith() => this;

  @override
  AreolePalette lerp(covariant AreolePalette? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

extension AreoleThemeContext on BuildContext {
  AreolePalette get palette =>
      Theme.of(this).extension<AreolePalette>() ?? AreolePalette.light;
}

/// Baut das komplette ThemeData für [brightness].
ThemeData buildAreoleTheme(Brightness brightness) {
  final p = brightness == Brightness.light
      ? AreolePalette.light
      : AreolePalette.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: AreoleColors.signal,
    onPrimary: AreoleColors.white,
    primaryContainer: p.accentSoft,
    onPrimaryContainer: p.text,
    secondary: p.textBody,
    onSecondary: p.chrome,
    error: AreoleColors.warning,
    onError: AreoleColors.white,
    surface: p.chrome,
    onSurface: p.text,
    onSurfaceVariant: p.textMuted,
    surfaceContainerLowest: p.chrome,
    surfaceContainerLow: p.chrome,
    surfaceContainer: p.chromeRaised,
    surfaceContainerHigh: p.chromeRaised,
    surfaceContainerHighest: p.chromeRaised,
    outline: p.chromeLine,
    outlineVariant: p.chromeLine,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: kAreoleFont,
    scaffoldBackgroundColor: p.chrome,
    visualDensity: VisualDensity.compact,
    splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
    extensions: [p],
  );

  TextStyle s(double size, FontWeight w, Color c, {double? h, double? ls}) =>
      TextStyle(
        fontFamily: kAreoleFont,
        fontSize: size,
        fontWeight: w,
        color: c,
        height: h,
        letterSpacing: ls,
      );

  final text = TextTheme(
    displaySmall: s(30, FontWeight.w700, p.text, h: 1.15, ls: -0.6),
    headlineSmall: s(22, FontWeight.w700, p.text, h: 1.2, ls: -0.3),
    titleLarge: s(17, FontWeight.w600, p.text, h: 1.3, ls: -0.2),
    titleMedium: s(14, FontWeight.w600, p.text, h: 1.35),
    titleSmall: s(13, FontWeight.w600, p.text, h: 1.35),
    bodyLarge: s(14, FontWeight.w400, p.textBody, h: 1.45),
    bodyMedium: s(13, FontWeight.w400, p.textBody, h: 1.45),
    bodySmall: s(12, FontWeight.w400, p.textMuted, h: 1.4),
    labelLarge: s(13, FontWeight.w500, p.text),
    labelMedium: s(12, FontWeight.w500, p.textBody),
    labelSmall: s(11, FontWeight.w500, p.textMuted, ls: 0.2),
  );

  final focusBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AreoleRadius.m),
    borderSide: const BorderSide(color: AreoleColors.signal, width: 1.5),
  );
  final idleBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AreoleRadius.m),
    borderSide: BorderSide(color: p.chromeLine),
  );

  return base.copyWith(
    textTheme: text,
    dividerTheme: DividerThemeData(color: p.chromeLine, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: p.textBody, size: 18),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(
        color: p.isDark ? const Color(0xFFF1F4F6) : AreoleColors.ink,
        borderRadius: BorderRadius.circular(AreoleRadius.s),
      ),
      textStyle: s(
        12,
        FontWeight.w500,
        p.isDark ? AreoleColors.ink : AreoleColors.white,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: p.chromeRaised,
      hintStyle: s(13, FontWeight.w400, p.textMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: idleBorder,
      enabledBorder: idleBorder,
      focusedBorder: focusBorder,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.chrome),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(10),
        shadowColor: WidgetStatePropertyAll(
          p.isDark ? Colors.black : const Color(0x55101820),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            side: BorderSide(color: p.chromeLine),
          ),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        textStyle: WidgetStatePropertyAll(s(13, FontWeight.w400, p.text)),
        foregroundColor: WidgetStatePropertyAll(p.text),
        minimumSize: const WidgetStatePropertyAll(Size(220, 34)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 10),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AreoleRadius.m),
          ),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (st) =>
              st.contains(WidgetState.hovered) ||
                  st.contains(WidgetState.focused)
              ? p.accentSoft
              : Colors.transparent,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.chrome,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.xl),
        side: BorderSide(color: p.chromeLine),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.chrome,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.chromeLine,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStatePropertyAll(p.textMuted.withValues(alpha: 0.35)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AreoleColors.signal,
        foregroundColor: AreoleColors.white,
        textStyle: s(13, FontWeight.w600, AreoleColors.white),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        side: BorderSide(color: p.chromeLine),
        textStyle: s(13, FontWeight.w500, p.text),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.text,
        textStyle: s(13, FontWeight.w500, p.text),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
        ),
      ),
    ),
  );
}
