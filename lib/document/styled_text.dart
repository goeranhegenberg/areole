// Zeichenformate über einem Text: reine Dart-Logik für Thementext
// (`ap:FontRange`) und Notizen (XHTML-Runs).
//
// Intern sind Formate nicht überlappende, halboffene Abschnitte
// [start, end) mit [TextAttrs]. Die Datei speichert `FontRange From/To`
// dagegen mit **inklusivem** `To` (`Essen` = From 0, To 4) – die Umrechnung
// steckt in [spansFromFontRanges] / [fontRangesFromSpans].

import '../model/mind_map.dart';

/// Zeichenformat. `null` = erbt vom Thema bzw. Absatz.
class TextAttrs {
  const TextAttrs({
    this.bold,
    this.italic,
    this.underline,
    this.strike,
    this.sizePt,
    this.color,
    this.family,
    this.link,
  });

  static const empty = TextAttrs();

  final bool? bold;
  final bool? italic;
  final bool? underline;
  final bool? strike;

  /// Schriftgröße in Punkt (wie in der Referenz).
  final double? sizePt;

  /// ARGB.
  final int? color;
  final String? family;

  /// Linkziel (nur Notizen).
  final String? link;

  bool get isEmpty =>
      bold == null &&
      italic == null &&
      underline == null &&
      strike == null &&
      sizePt == null &&
      color == null &&
      family == null &&
      link == null;

  /// [over] gewinnt, wo es einen Wert hat.
  TextAttrs merge(TextAttrs over) => TextAttrs(
    bold: over.bold ?? bold,
    italic: over.italic ?? italic,
    underline: over.underline ?? underline,
    strike: over.strike ?? strike,
    sizePt: over.sizePt ?? sizePt,
    color: over.color ?? color,
    family: over.family ?? family,
    link: over.link ?? link,
  );

  /// Kopie mit geänderten Feldern; [clear] setzt die genannten Felder auf null.
  TextAttrs copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    double? sizePt,
    int? color,
    String? family,
    String? link,
    Set<TextAttr> clear = const {},
  }) => TextAttrs(
    bold: clear.contains(TextAttr.bold) ? null : bold ?? this.bold,
    italic: clear.contains(TextAttr.italic) ? null : italic ?? this.italic,
    underline: clear.contains(TextAttr.underline)
        ? null
        : underline ?? this.underline,
    strike: clear.contains(TextAttr.strike) ? null : strike ?? this.strike,
    sizePt: clear.contains(TextAttr.size) ? null : sizePt ?? this.sizePt,
    color: clear.contains(TextAttr.color) ? null : color ?? this.color,
    family: clear.contains(TextAttr.family) ? null : family ?? this.family,
    link: clear.contains(TextAttr.link) ? null : link ?? this.link,
  );

  @override
  bool operator ==(Object other) =>
      other is TextAttrs &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline &&
      other.strike == strike &&
      other.sizePt == sizePt &&
      other.color == color &&
      other.family == family &&
      other.link == link;

  @override
  int get hashCode =>
      Object.hash(bold, italic, underline, strike, sizePt, color, family, link);

  @override
  String toString() {
    final parts = [
      if (bold != null) 'bold=$bold',
      if (italic != null) 'italic=$italic',
      if (underline != null) 'underline=$underline',
      if (strike != null) 'strike=$strike',
      if (sizePt != null) 'size=$sizePt',
      if (color != null) 'color=${color!.toRadixString(16)}',
      if (family != null) 'family=$family',
      if (link != null) 'link=$link',
    ];
    return 'TextAttrs(${parts.join(', ')})';
  }
}

/// Einzelne Formatfelder (zum gezielten Löschen).
enum TextAttr { bold, italic, underline, strike, size, color, family, link }

/// Formatierter Abschnitt [start, end) (halboffen).
class AttrSpan {
  const AttrSpan(this.start, this.end, this.attrs);
  final int start;
  final int end;
  final TextAttrs attrs;

  int get length => end - start;

  @override
  bool operator ==(Object other) =>
      other is AttrSpan &&
      other.start == start &&
      other.end == end &&
      other.attrs == attrs;

  @override
  int get hashCode => Object.hash(start, end, attrs);

  @override
  String toString() => 'AttrSpan($start, $end, $attrs)';
}

/// Ergebnis eines Textvergleichs: [start] bis [oldEnd] wurde durch den
/// neuen Text [start] bis [newEnd] ersetzt.
class TextEdit {
  const TextEdit(this.start, this.oldEnd, this.newEnd);
  final int start;
  final int oldEnd;
  final int newEnd;

  int get removed => oldEnd - start;
  int get inserted => newEnd - start;
  bool get isNoop => removed == 0 && inserted == 0;
}

abstract final class StyledText {
  /// Kleinste Änderung von [oldText] zu [newText] (gemeinsamer Anfang/Ende).
  /// [caret] (Cursor nach der Änderung) löst Mehrdeutigkeiten bei
  /// wiederholten Zeichen auf („aa" → „aaa").
  static TextEdit diff(String oldText, String newText, {int? caret}) {
    var start = 0;
    final maxStart = oldText.length < newText.length
        ? oldText.length
        : newText.length;
    while (start < maxStart &&
        oldText.codeUnitAt(start) == newText.codeUnitAt(start)) {
      start++;
    }
    if (caret != null && newText.length >= oldText.length) {
      // Einfügen endet am Cursor: Anfang nicht über ihn hinausschieben.
      final inserted = newText.length - oldText.length;
      final s = caret - inserted;
      if (s >= 0 && s < start) start = s;
    }
    var oldEnd = oldText.length, newEnd = newText.length;
    while (oldEnd > start &&
        newEnd > start &&
        oldText.codeUnitAt(oldEnd - 1) == newText.codeUnitAt(newEnd - 1)) {
      oldEnd--;
      newEnd--;
    }
    return TextEdit(start, oldEnd, newEnd);
  }

  /// Bringt Abschnitte in Normalform: im Text, nicht leer, ohne Überlappung
  /// (spätere Abschnitte überschreiben frühere feldweise), gleiche Nachbarn
  /// zusammengefasst.
  static List<AttrSpan> normalize(List<AttrSpan> spans, int length) {
    if (spans.isEmpty || length <= 0) return const [];
    final cuts = <int>{0, length};
    for (final s in spans) {
      cuts
        ..add(s.start.clamp(0, length))
        ..add(s.end.clamp(0, length));
    }
    final points = cuts.toList()..sort();
    final out = <AttrSpan>[];
    for (var i = 0; i + 1 < points.length; i++) {
      final a = points[i], b = points[i + 1];
      if (b <= a) continue;
      var attrs = TextAttrs.empty;
      for (final s in spans) {
        if (s.start <= a && s.end >= b) attrs = attrs.merge(s.attrs);
      }
      if (attrs.isEmpty) continue;
      if (out.isNotEmpty && out.last.end == a && out.last.attrs == attrs) {
        out[out.length - 1] = AttrSpan(out.last.start, b, attrs);
      } else {
        out.add(AttrSpan(a, b, attrs));
      }
    }
    return out;
  }

  /// Format an Position [index] (Zeichen index), leer wenn keins.
  static TextAttrs attrsAt(List<AttrSpan> spans, int index) {
    for (final s in spans) {
      if (s.start <= index && index < s.end) return s.attrs;
    }
    return TextAttrs.empty;
  }

  /// Alle Formate, die [start, end) berühren (für Toolbar-Zustand).
  static List<TextAttrs> attrsIn(List<AttrSpan> spans, int start, int end) {
    if (end <= start) return [attrsAt(spans, start > 0 ? start - 1 : 0)];
    final out = <TextAttrs>[];
    var pos = start;
    for (final s in spans) {
      if (s.end <= start || s.start >= end) continue;
      if (s.start > pos) out.add(TextAttrs.empty);
      out.add(s.attrs);
      pos = s.end;
    }
    if (pos < end) out.add(TextAttrs.empty);
    return out;
  }

  /// Wendet [f] auf alle Zeichen in [start, end) an.
  static List<AttrSpan> apply(
    List<AttrSpan> spans,
    int length,
    int start,
    int end,
    TextAttrs Function(TextAttrs current) f,
  ) {
    start = start.clamp(0, length);
    end = end.clamp(0, length);
    if (end <= start) return normalize(spans, length);
    final base = normalize(spans, length);
    final cuts = <int>{0, length, start, end};
    for (final s in base) {
      cuts
        ..add(s.start)
        ..add(s.end);
    }
    final points = cuts.toList()..sort();
    final out = <AttrSpan>[];
    for (var i = 0; i + 1 < points.length; i++) {
      final a = points[i], b = points[i + 1];
      if (b <= a) continue;
      var attrs = attrsAt(base, a);
      if (a >= start && b <= end) attrs = f(attrs);
      out.add(AttrSpan(a, b, attrs));
    }
    return normalize(out, length);
  }

  /// Verschiebt Formate nach einer Textänderung. Eingefügter Text übernimmt
  /// [insertAttrs] oder – wenn null – das Format des Zeichens davor
  /// (am Textanfang das des Zeichens danach), wie in Textverarbeitungen.
  static List<AttrSpan> adjust(
    List<AttrSpan> spans,
    TextEdit e,
    int newLength, {
    TextAttrs? insertAttrs,
  }) {
    if (e.isNoop) return spans;
    final delta = e.inserted - e.removed;
    final inherit =
        insertAttrs ??
        (e.start > 0 ? attrsAt(spans, e.start - 1) : attrsAt(spans, e.oldEnd));
    final out = <AttrSpan>[];
    for (final s in spans) {
      // Teil vor der Änderung
      if (s.start < e.start) {
        out.add(AttrSpan(s.start, s.end < e.start ? s.end : e.start, s.attrs));
      }
      // Teil nach der Änderung
      if (s.end > e.oldEnd) {
        final a = s.start > e.oldEnd ? s.start : e.oldEnd;
        out.add(AttrSpan(a + delta, s.end + delta, s.attrs));
      }
    }
    if (e.inserted > 0 && !inherit.isEmpty) {
      out.add(AttrSpan(e.start, e.newEnd, inherit));
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return normalize(out, newLength);
  }

  /// Abschnitte für den Bereich [start, end), auf 0 verschoben.
  static List<AttrSpan> slice(List<AttrSpan> spans, int start, int end) => [
    for (final s in spans)
      if (s.end > start && s.start < end)
        AttrSpan(
          (s.start < start ? start : s.start) - start,
          (s.end > end ? end : s.end) - start,
          s.attrs,
        ),
  ];
}

// ------------------------------------------------------------------ FontRange

TextAttrs attrsFromFontSpec(FontSpec f) => TextAttrs(
  bold: f.bold,
  italic: f.italic,
  underline: f.underline,
  strike: f.strikethrough,
  sizePt: f.size,
  color: f.color,
  family: f.family,
);

FontSpec fontSpecFromAttrs(TextAttrs a) => FontSpec(
  bold: a.bold,
  italic: a.italic,
  underline: a.underline,
  strikethrough: a.strike,
  size: a.sizePt,
  color: a.color,
  family: a.family,
);

/// `FontRange` (inklusives `To`) → normalisierte Abschnitte.
List<AttrSpan> spansFromFontRanges(List<FontRange> ranges, int length) =>
    StyledText.normalize([
      for (final r in ranges)
        AttrSpan(r.from, r.to + 1, attrsFromFontSpec(r.font)),
    ], length);

/// Abschnitte → `FontRange` (inklusives `To`).
List<FontRange> fontRangesFromSpans(List<AttrSpan> spans) => [
  for (final s in spans)
    if (s.length > 0 && !s.attrs.isEmpty)
      FontRange(from: s.start, to: s.end - 1, font: fontSpecFromAttrs(s.attrs)),
];
