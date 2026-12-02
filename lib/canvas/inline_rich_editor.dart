// Zeichenformate im Inline-Editor (Referenz: Fett/Kursiv/Unterstrichen auf
// markierte Zeichen, `ap:FontRange`).
//
// [TopicTextController] hält die Formate als Abschnitte über dem Text,
// verschiebt sie beim Tippen mit und zeichnet sie im TextField genauso wie
// die Map-Fläche (gemeinsamer Span-Bau in `layout/rich_text.dart`).
// [InlineFormatBar] ist die Mini-Symbolleiste über dem Editor; sie nimmt
// keinen Fokus und öffnet keine Routen, damit der Editor offen bleibt.

import 'package:flutter/material.dart';

import '../design/areole_theme.dart';
import '../design/platform_keys.dart';
import '../design/tokens.dart';
import '../document/styled_text.dart';
import '../layout/rich_text.dart';
import '../layout/text_measurer.dart';
import '../model/mind_map.dart';

/// Umschaltbare Auszeichnungen.
enum TextToggle { bold, italic, underline, strike }

class TopicTextController extends TextEditingController {
  TopicTextController({
    required String text,
    required List<FontRange> ranges,
    required this.spec,
    this.scale = 1,
    this.adaptColor,
  }) : spans = spansFromFontRanges(ranges, text.length),
       super(text: text);

  /// Formate als halboffene Abschnitte.
  List<AttrSpan> spans;

  /// Grundschrift des Themas (Rolle + Themenschrift).
  TopicTextStyle spec;

  /// Zoom der Fläche (Schriftgrößen der Abschnitte skalieren mit).
  double scale;
  Color Function(Color fileColor)? adaptColor;

  /// Format für das nächste getippte Zeichen (Strg+B ohne Markierung
  /// zwischen Wörtern).
  TextAttrs? pending;

  /// Wird nach jeder Formatänderung aufgerufen (Text unverändert).
  VoidCallback? onFormatChanged;

  List<FontRange> get fontRanges => fontRangesFromSpans(spans);

  @override
  set value(TextEditingValue v) {
    final old = super.value;
    if (v.text != old.text) {
      final e = StyledText.diff(
        old.text,
        v.text,
        caret: v.selection.isValid ? v.selection.extentOffset : null,
      );
      spans = StyledText.adjust(spans, e, v.text.length, insertAttrs: pending);
      pending = null;
    } else if (v.selection != old.selection) {
      pending = null;
    }
    super.value = v;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    if (spans.isEmpty) return TextSpan(text: text, style: base);
    return topicTextSpan(
      text,
      spec,
      fontRanges,
      base: base,
      scale: scale,
      adaptColor: adaptColor,
    );
  }

  // ------------------------------------------------------------ Bereich

  /// Bereich der Formatierung: Markierung, sonst das Wort am Cursor.
  (int, int)? get _target {
    final sel = selection;
    if (!sel.isValid) return null;
    if (!sel.isCollapsed) return (sel.start, sel.end);
    final t = text;
    var a = sel.start, b = sel.start;
    bool word(int i) => i >= 0 && i < t.length && !_isSpace(t[i]);
    if (!word(a) && !word(a - 1)) return null;
    while (a > 0 && word(a - 1)) {
      a--;
    }
    while (b < t.length && word(b)) {
      b++;
    }
    return a < b ? (a, b) : null;
  }

  static bool _isSpace(String c) => c.trim().isEmpty;

  bool _baseValue(TextToggle w) => switch (w) {
    TextToggle.bold => spec.weight.value >= 700,
    TextToggle.italic => spec.italic,
    TextToggle.underline => spec.underline,
    TextToggle.strike => spec.strikethrough,
  };

  bool? _attr(TextAttrs a, TextToggle w) => switch (w) {
    TextToggle.bold => a.bold,
    TextToggle.italic => a.italic,
    TextToggle.underline => a.underline,
    TextToggle.strike => a.strike,
  };

  TextAttr _field(TextToggle w) => switch (w) {
    TextToggle.bold => TextAttr.bold,
    TextToggle.italic => TextAttr.italic,
    TextToggle.underline => TextAttr.underline,
    TextToggle.strike => TextAttr.strike,
  };

  TextAttrs _with(TextAttrs a, TextToggle w, bool v) {
    // Entspricht der Wert der Grundschrift, wird das Feld gelöscht –
    // so bleiben in der Datei nur echte Abweichungen stehen.
    if (v == _baseValue(w)) return a.copyWith(clear: {_field(w)});
    return switch (w) {
      TextToggle.bold => a.copyWith(bold: v),
      TextToggle.italic => a.copyWith(italic: v),
      TextToggle.underline => a.copyWith(underline: v),
      TextToggle.strike => a.copyWith(strike: v),
    };
  }

  /// Gilt [w] für den ganzen Bereich (Markierung / Wort / Cursor)?
  bool isActive(TextToggle w) {
    final sel = selection;
    if (pending != null && sel.isValid && sel.isCollapsed) {
      return _attr(pending!, w) ?? _baseValue(w);
    }
    final r = _target;
    if (r == null) {
      final i = sel.isValid && sel.start > 0 ? sel.start - 1 : 0;
      return _attr(StyledText.attrsAt(spans, i), w) ?? _baseValue(w);
    }
    return StyledText.attrsIn(
      spans,
      r.$1,
      r.$2,
    ).every((a) => _attr(a, w) ?? _baseValue(w));
  }

  /// Größe (pt) am Cursor bzw. am Bereichsanfang, null = Themenschrift.
  double? get sizePt {
    final r = _target;
    final i = r?.$1 ?? (selection.isValid ? selection.start : 0);
    return StyledText.attrsAt(spans, i).sizePt;
  }

  int? get color {
    final r = _target;
    final i = r?.$1 ?? (selection.isValid ? selection.start : 0);
    return StyledText.attrsAt(spans, i).color;
  }

  String? get family {
    final r = _target;
    final i = r?.$1 ?? (selection.isValid ? selection.start : 0);
    return StyledText.attrsAt(spans, i).family;
  }

  void _applyTo(TextAttrs Function(TextAttrs a) f) {
    final r = _target;
    if (r == null) {
      pending = f(pending ?? StyledText.attrsAt(spans, selection.start - 1));
    } else {
      spans = StyledText.apply(spans, text.length, r.$1, r.$2, f);
    }
    notifyListeners();
    onFormatChanged?.call();
  }

  void toggle(TextToggle w) {
    final v = !isActive(w);
    _applyTo((a) => _with(a, w, v));
  }

  /// Schriftgröße in pt, null = Themenschrift.
  void setSize(double? pt) => _applyTo(
    (a) => pt == null
        ? a.copyWith(clear: {TextAttr.size})
        : a.copyWith(sizePt: pt),
  );

  /// Schrift um eine Stufe größer/kleiner (Referenz: A▲/A▼).
  void stepSize(int dir) {
    const steps = [
      6.0,
      7,
      8,
      9,
      10,
      11,
      12,
      14,
      16,
      18,
      20,
      24,
      28,
      36,
      48,
      72,
    ];
    final cur = sizePt ?? spec.fontSize * 3 / 4;
    double next = cur;
    if (dir > 0) {
      next = steps
          .firstWhere((s) => s > cur + 0.01, orElse: () => steps.last)
          .toDouble();
    } else {
      next = steps
          .lastWhere((s) => s < cur - 0.01, orElse: () => steps.first)
          .toDouble();
    }
    setSize(next);
  }

  void setColor(int? argb) => _applyTo(
    (a) => argb == null
        ? a.copyWith(clear: {TextAttr.color})
        : a.copyWith(color: argb),
  );

  void setFamily(String? family) => _applyTo(
    (a) => family == null
        ? a.copyWith(clear: {TextAttr.family})
        : a.copyWith(family: family),
  );

  /// Strg+Leertaste: Zeichenformat im Bereich löschen (ganzer Text ohne
  /// Markierung, wie „Formatierung löschen" der Referenz).
  void clearFormatting() {
    final sel = selection;
    if (sel.isValid && !sel.isCollapsed) {
      spans = StyledText.apply(
        spans,
        text.length,
        sel.start,
        sel.end,
        (_) => TextAttrs.empty,
      );
    } else {
      spans = const [];
    }
    pending = null;
    notifyListeners();
    onFormatChanged?.call();
  }
}

/// Schriftfarben zur Auswahl (werden als Dateifarbe gespeichert):
/// INTSODE-Töne plus Rot, Grün und Violett für Hervorhebungen.
const kInlineTextColors = <int>[
  0xFF101820, // Tinte
  0xFF6B7378, // Muted
  0xFF009FE3, // Signalblau
  0xFF0B6E99, // Blau dunkel
  0xFF2E9E6A, // Kaktus-Grün
  0xFFFF7600, // Hinweis-Orange
  0xFFD93025, // Rot
  0xFF8E44AD, // Violett
];

/// Mini-Symbolleiste über dem Inline-Editor.
class InlineFormatBar extends StatefulWidget {
  const InlineFormatBar({super.key, required this.controller});
  final TopicTextController controller;

  @override
  State<InlineFormatBar> createState() => _InlineFormatBarState();
}

enum _Extra { none, color, font }

class _InlineFormatBarState extends State<InlineFormatBar> {
  _Extra _extra = _Extra.none;

  TopicTextController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        // Themenschrift in pt (gerundet, wie die Referenz sie anzeigt).
        final size = c.sizePt ?? (c.spec.fontSize * 3 / 4).roundToDouble();
        return ExcludeFocus(
          child: Material(
            color: p.chrome,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AreoleRadius.m + 2),
              side: BorderSide(color: p.chromeLine),
            ),
            shadowColor: Colors.black,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _btn(
                        'B',
                        keysText('Fett (Strg+B)'),
                        c.isActive(TextToggle.bold),
                        () => c.toggle(TextToggle.bold),
                        weight: FontWeight.w800,
                      ),
                      _btn(
                        'I',
                        keysText('Kursiv (Strg+I)'),
                        c.isActive(TextToggle.italic),
                        () => c.toggle(TextToggle.italic),
                        italic: true,
                      ),
                      _btn(
                        'U',
                        keysText('Unterstrichen (Strg+U)'),
                        c.isActive(TextToggle.underline),
                        () => c.toggle(TextToggle.underline),
                        deco: TextDecoration.underline,
                      ),
                      _btn(
                        'S',
                        keysText('Durchgestrichen (Strg+Umschalt+S)'),
                        c.isActive(TextToggle.strike),
                        () => c.toggle(TextToggle.strike),
                        deco: TextDecoration.lineThrough,
                      ),
                      _sep(p),
                      _icon(
                        Icons.text_decrease_rounded,
                        'Schrift kleiner',
                        () => c.stepSize(-1),
                      ),
                      SizedBox(
                        width: 30,
                        child: Text(
                          size == size.roundToDouble()
                              ? '${size.round()}'
                              : size.toStringAsFixed(1),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 12,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: p.textBody,
                          ),
                        ),
                      ),
                      _icon(
                        Icons.text_increase_rounded,
                        'Schrift größer',
                        () => c.stepSize(1),
                      ),
                      _sep(p),
                      _colorButton(p),
                      _icon(
                        Icons.font_download_outlined,
                        'Schriftart',
                        () => setState(
                          () => _extra = _extra == _Extra.font
                              ? _Extra.none
                              : _Extra.font,
                        ),
                        active: _extra == _Extra.font,
                      ),
                      _icon(
                        Icons.format_clear_rounded,
                        keysText('Formatierung löschen (Strg+Leertaste)'),
                        c.clearFormatting,
                      ),
                    ],
                  ),
                  if (_extra == _Extra.color) _colorRow(p),
                  if (_extra == _Extra.font) _fontRow(p),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sep(AreolePalette p) => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 3),
    color: p.chromeLine,
  );

  Widget _btn(
    String label,
    String tip,
    bool active,
    VoidCallback onTap, {
    FontWeight weight = FontWeight.w600,
    bool italic = false,
    TextDecoration? deco,
  }) {
    final p = context.palette;
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        key: Key('inline-format-$label'),
        onTap: onTap,
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? p.accentSoft : null,
            borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 14,
              fontWeight: weight,
              fontStyle: italic ? FontStyle.italic : FontStyle.normal,
              decoration: deco,
              decorationColor: active ? p.accent : p.text,
              color: active ? p.accent : p.text,
            ),
          ),
        ),
      ),
    );
  }

  Widget _icon(
    IconData icon,
    String tip,
    VoidCallback onTap, {
    bool active = false,
  }) {
    final p = context.palette;
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        onTap: onTap,
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? p.accentSoft : null,
            borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
          ),
          child: Icon(icon, size: 17, color: active ? p.accent : p.textBody),
        ),
      ),
    );
  }

  Widget _colorButton(AreolePalette p) {
    final cur = c.color;
    return Tooltip(
      message: 'Schriftfarbe',
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        key: const Key('inline-format-color'),
        onTap: () => setState(
          () => _extra = _extra == _Extra.color ? _Extra.none : _Extra.color,
        ),
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _extra == _Extra.color ? p.accentSoft : null,
            borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'A',
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 13,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              Container(
                width: 14,
                height: 3,
                decoration: BoxDecoration(
                  color: cur == null ? p.text : Color(cur),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _colorRow(AreolePalette p) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _swatch(p, null),
        for (final argb in kInlineTextColors) _swatch(p, argb),
      ],
    ),
  );

  Widget _swatch(AreolePalette p, int? argb) {
    final selected = c.color == argb;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Tooltip(
        message: argb == null ? 'Automatisch' : 'Farbe',
        child: InkWell(
          key: Key('inline-color-${argb?.toRadixString(16) ?? 'auto'}'),
          canRequestFocus: false,
          onTap: () => c.setColor(argb),
          customBorder: const CircleBorder(),
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: argb == null ? p.chrome : p.adaptText(Color(argb)),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? p.accent : p.chromeLine,
                width: selected ? 2 : 1,
              ),
            ),
            child: argb == null
                ? Icon(Icons.block_rounded, size: 12, color: p.textMuted)
                : null,
          ),
        ),
      ),
    );
  }

  Widget _fontRow(AreolePalette p) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 4, 2, 2),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final f in [null, ...kRenderableFamilies])
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: InkWell(
              canRequestFocus: false,
              onTap: () => c.setFamily(f),
              borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  color: c.family == f ? p.accentSoft : null,
                  borderRadius: BorderRadius.circular(AreoleRadius.s + 2),
                ),
                child: Text(
                  f ?? 'Inter',
                  style: TextStyle(
                    fontFamily: f ?? kAreoleFont,
                    fontFamilyFallback: const [kAreoleFont],
                    fontSize: 12,
                    color: c.family == f ? p.accent : p.textBody,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
