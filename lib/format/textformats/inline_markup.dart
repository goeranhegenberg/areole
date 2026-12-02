// Fett/kursiv/unterstrichen/durchgestrichen im Zweigtext von Text-Formaten:
// Abschnitte ([StyledRun]) ↔ Areole-Zeichenformat (`Topic.font`,
// `Topic.fontRanges` mit inklusivem `to`) und ein kleiner Zerleger für
// Auszeichnungen wie `**fett**` (Markdown in Mermaid, Creole in PlantUML).
// Reines Dart.

import '../../model/mind_map.dart';

/// Bits der Auszeichnungen, die Text-Formate tragen.
abstract final class Emph {
  static const bold = 1;
  static const italic = 2;
  static const underline = 4;
  static const strike = 8;
}

/// Ein Stück Text mit Auszeichnung ([Emph]-Bits).
class StyledRun {
  const StyledRun(this.text, this.emph);
  final String text;
  final int emph;

  @override
  String toString() => '$emph:$text';
}

int _bits(FontSpec f, int Function(int, int, bool?) set, int base) {
  var m = base;
  m = set(m, Emph.bold, f.bold);
  m = set(m, Emph.italic, f.italic);
  m = set(m, Emph.underline, f.underline);
  m = set(m, Emph.strike, f.strikethrough);
  return m;
}

int _set(int m, int bit, bool? v) =>
    v == null ? m : (v ? m | bit : m & ~bit);

/// Auszeichnung je Zeichen von [t] (nur die vier Bits aus [Emph]).
List<int> emphPerChar(Topic t) {
  final base = _bits(t.font, _set, 0);
  final out = List<int>.filled(t.text.length, base);
  for (final r in t.fontRanges) {
    final from = r.from.clamp(0, t.text.length);
    final to = (r.to + 1).clamp(from, t.text.length);
    for (var i = from; i < to; i++) {
      out[i] = _bits(r.font, _set, out[i]);
    }
  }
  return out;
}

/// Abschnitte des Zweigtexts, nur mit den Bits aus [supported].
List<StyledRun> runsOf(Topic t, int supported) {
  final per = emphPerChar(t);
  final runs = <StyledRun>[];
  var start = 0;
  for (var i = 1; i <= t.text.length; i++) {
    if (i == t.text.length || (per[i] & supported) != (per[start] & supported)) {
      runs.add(StyledRun(t.text.substring(start, i), per[start] & supported));
      start = i;
    }
  }
  return runs;
}

/// Trägt [supported] das Zeichenformat von [t] vollständig (nur gesetzte
/// Bits, keine Schrift, Größe, Farbe)?
bool emphOnly(Topic t, int supported) {
  bool ok(FontSpec f) =>
      f.family == null &&
      f.size == null &&
      f.color == null &&
      _flagOk(f.bold, Emph.bold, supported) &&
      _flagOk(f.italic, Emph.italic, supported) &&
      _flagOk(f.underline, Emph.underline, supported) &&
      _flagOk(f.strikethrough, Emph.strike, supported);
  if (!ok(t.font) || !t.fontRanges.every((r) => ok(r.font))) return false;
  // Gleiche Bits müssen aus dem Gelesenen wieder gleich entstehen.
  final probe = Topic(id: '', text: t.text);
  applyRuns(probe, runsOf(t, supported));
  return _sameFont(probe, t);
}

bool _flagOk(bool? v, int bit, int supported) =>
    v == null || (v && supported & bit != 0);

bool _sameFont(Topic a, Topic b) {
  String spec(FontSpec f) => '${f.bold}|${f.italic}|${f.underline}|'
      '${f.strikethrough}|${f.family}|${f.size}|${f.color}';
  if (spec(a.font) != spec(b.font)) return false;
  if (a.fontRanges.length != b.fontRanges.length) return false;
  for (var i = 0; i < a.fontRanges.length; i++) {
    final x = a.fontRanges[i], y = b.fontRanges[i];
    if (x.from != y.from || x.to != y.to || spec(x.font) != spec(y.font)) {
      return false;
    }
  }
  return true;
}

/// Kurzform der sichtbaren Auszeichnung (für den Abgleich mit Kommentaren).
String emphSignature(Topic t, int supported) => [
      for (final r in runsOf(t, supported))
        if (r.emph != 0) '${r.emph}:${r.text}' else r.text,
    ].join('|');

/// Setzt Text und Zeichenformat von [t] aus [runs]: ein durchgehend
/// ausgezeichneter Text wird zum Zweigformat, sonst je Abschnitt ein
/// `FontRange`.
void applyRuns(Topic t, List<StyledRun> runs) {
  final merged = <StyledRun>[];
  for (final r in runs) {
    if (r.text.isEmpty) continue;
    if (merged.isNotEmpty && merged.last.emph == r.emph) {
      merged[merged.length - 1] =
          StyledRun(merged.last.text + r.text, r.emph);
    } else {
      merged.add(r);
    }
  }
  t
    ..text = merged.map((r) => r.text).join()
    ..font = FontSpec()
    ..fontRanges = [];
  FontSpec spec(int m) => FontSpec(
        bold: m & Emph.bold != 0 ? true : null,
        italic: m & Emph.italic != 0 ? true : null,
        underline: m & Emph.underline != 0 ? true : null,
        strikethrough: m & Emph.strike != 0 ? true : null,
      );
  if (merged.length == 1 && merged.single.emph != 0) {
    t.font = spec(merged.single.emph);
    return;
  }
  var pos = 0;
  for (final r in merged) {
    if (r.emph != 0) {
      t.fontRanges.add(FontRange(
          from: pos, to: pos + r.text.length - 1, font: spec(r.emph)));
    }
    pos += r.text.length;
  }
}

// ---------------------------------------------------------------- Zerlegen

/// Baustein beim Zerlegen: Text oder Begrenzer.
class MarkupToken {
  MarkupToken.text(this.text)
      : delim = null,
        emph = 0,
        canOpen = false,
        canClose = false;
  MarkupToken.delim(this.text, this.emph,
      {required this.canOpen, required this.canClose})
      : delim = text;

  /// Text (bei Begrenzern: die Zeichen, falls sie unverbraucht bleiben).
  final String text;

  /// Schlüssel zum Paaren (null = Text).
  final String? delim;
  final int emph;
  final bool canOpen;
  final bool canClose;

  int _applied = 0;
  bool _used = false;
}

/// Paart Begrenzer (der nächste passende Öffner gewinnt) und liefert die
/// Abschnitte; [decode] wandelt den Rohtext jedes Abschnitts (Entities …).
/// Unverbrauchte Begrenzer bleiben Text.
List<StyledRun> resolveMarkup(
    List<MarkupToken> tokens, String Function(String raw) decode) {
  final open = <int>[];
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    if (t.delim == null) continue;
    if (t.canClose) {
      final j = open.lastIndexWhere((o) => tokens[o].delim == t.delim);
      if (j >= 0) {
        final o = open[j];
        // Zwischen Öffner und Schließer muss Text stehen.
        final inner = [for (var k = o + 1; k < i; k++) tokens[k]];
        if (inner.any((k) => k.delim == null && k.text.isNotEmpty)) {
          for (final k in inner) {
            k._applied |= t.emph;
          }
          tokens[o]._used = true;
          t._used = true;
          open.removeRange(j, open.length);
          continue;
        }
      }
    }
    if (t.canOpen) open.add(i);
  }
  final runs = <StyledRun>[];
  for (final t in tokens) {
    if (t.delim != null && t._used) continue;
    runs.add(StyledRun(decode(t.text), t._applied));
  }
  return runs;
}
