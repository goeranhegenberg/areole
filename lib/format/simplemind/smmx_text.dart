// Texte im SimpleMind-Format (.smmx): Escapes, Zeichenformat-Markup,
// Notizen. Reines Dart.
//
// Aus Dateien von SimpleMind Pro 2.10.1 (Windows) abgeleitet
// (docs/formats/simplemind.md):
// - Attribut `text`: `\N` = Zeilenumbruch, `\\` = Backslash, `\x` = `x`.
// - `textfmt="rtf1"`: nach dem Entschlüsseln schalten `\*` (fett), `\/`
//   (kursiv), `\_` (unterstrichen), `\~` (durchgestrichen), `\^` (hoch) und
//   `` \` `` (tief) um; im Attribut steht also `\\*fett\\*`.
// - `<note>`: Text mit CRLF nach dem Start- und vor dem Endtag, Zeilen
//   innen mit einem einzelnen CR getrennt; rtf1-Markup steht dort direkt
//   (`\*fett\*`), ohne Attribut-Escapes.

import '../../model/mind_map.dart';
import '../notes_xhtml.dart';

/// Entschlüsselt einen Attributtext (`\N`, `\\`, `\x`).
String smmxUnescape(String raw) {
  final out = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final c = raw[i];
    if (c == '\\' && i + 1 < raw.length) {
      final n = raw[++i];
      out.write(n == 'N' ? '\n' : n);
    } else {
      out.write(c);
    }
  }
  return out.toString();
}

/// Verschlüsselt Text für ein Attribut (`\` → `\\`, Zeilenumbruch → `\N`).
String smmxEscape(String text) =>
    _lf(text).replaceAll('\\', '\\\\').replaceAll('\n', '\\N');

String _lf(String s) => s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

/// Text mit Zeichenformaten.
class SmmxText {
  const SmmxText(this.text, this.ranges);
  final String text;
  final List<FontRange> ranges;
}

const _toggles = {'*': 0, '/': 1, '_': 2, '~': 3, '^': 4, '`': 5};
const _marks = ['*', '/', '_', '~'];

/// Liest einen Attributtext samt Format (`textfmt`).
SmmxText smmxReadText(String raw, String? textfmt) {
  final plain = smmxUnescape(raw);
  return textfmt == 'rtf1' ? smmxParseMarkup(plain) : SmmxText(plain, const []);
}

/// rtf1-Markup → Text + Bereiche (Hoch-/Tiefstellung kennt Areole nicht).
SmmxText smmxParseMarkup(String s) {
  final out = StringBuffer();
  final state = List<bool>.filled(6, false);
  final mask = <int>[];
  for (var i = 0; i < s.length; i++) {
    var c = s[i];
    if (c == '\\' && i + 1 < s.length) {
      final n = s[++i];
      final t = _toggles[n];
      if (t != null) {
        state[t] = !state[t];
        continue;
      }
      c = n;
    }
    out.write(c);
    mask.add(
      (state[0] ? 1 : 0) |
          (state[1] ? 2 : 0) |
          (state[2] ? 4 : 0) |
          (state[3] ? 8 : 0),
    );
  }
  return SmmxText(out.toString(), _rangesOf(mask));
}

List<FontRange> _rangesOf(List<int> mask) {
  final ranges = <FontRange>[];
  var i = 0;
  while (i < mask.length) {
    final m = mask[i];
    var j = i;
    while (j + 1 < mask.length && mask[j + 1] == m) {
      j++;
    }
    if (m != 0) {
      ranges.add(
        FontRange(
          from: i,
          to: j,
          font: FontSpec(
            bold: m & 1 != 0 ? true : null,
            italic: m & 2 != 0 ? true : null,
            underline: m & 4 != 0 ? true : null,
            strikethrough: m & 8 != 0 ? true : null,
          ),
        ),
      );
    }
    i = j + 1;
  }
  return ranges;
}

/// Bitmaske b/i/u/s je Zeichen aus [ranges] (nur gesetzte `true`-Werte).
List<int> _maskOf(String text, List<FontRange> ranges) {
  final mask = List<int>.filled(text.length, 0);
  for (final r in ranges) {
    final f = r.font;
    final bits =
        (f.bold == true ? 1 : 0) |
        (f.italic == true ? 2 : 0) |
        (f.underline == true ? 4 : 0) |
        (f.strikethrough == true ? 8 : 0);
    if (bits == 0) continue;
    for (var i = r.from < 0 ? 0 : r.from; i <= r.to && i < text.length; i++) {
      mask[i] |= bits;
    }
  }
  return mask;
}

/// rtf1-Markup für [text] mit [ranges], null = ohne Formatierung.
String? smmxMarkup(String text, List<FontRange> ranges) {
  final t = _lf(text);
  final mask = _maskOf(t, ranges);
  if (!mask.any((m) => m != 0)) return null;
  final out = StringBuffer();
  var cur = 0;
  void switchTo(int next) {
    for (var b = 0; b < 4; b++) {
      if ((cur ^ next) & (1 << b) != 0) out.write('\\${_marks[b]}');
    }
    cur = next;
  }

  for (var i = 0; i < t.length; i++) {
    final c = t[i];
    // Zeilenumbrüche außerhalb der Formatierung (wie SimpleMind).
    switchTo(c == '\n' ? 0 : mask[i]);
    out.write(c == '\\' ? r'\\' : c);
  }
  switchTo(0);
  return out.toString();
}

/// Attributwert und `textfmt` für [text] mit [ranges].
(String, String) smmxWriteText(String text, List<FontRange> ranges) {
  final markup = smmxMarkup(text, ranges);
  return markup == null
      ? (smmxEscape(text), 'plain')
      : (smmxEscape(markup), 'rtf1');
}

// ---------------------------------------------------------------- Notizen

/// Notiztext aus dem Inhalt von `<note>` (CR/LF vereinheitlicht, ein
/// Umbruch am Anfang und Ende entfernt).
String smmxNoteContent(String raw) {
  var s = _lf(raw);
  if (s.startsWith('\n')) s = s.substring(1);
  if (s.endsWith('\n')) s = s.substring(0, s.length - 1);
  return s;
}

const _xhtmlNs = 'http://www.w3.org/1999/xhtml';

/// Notiz als XHTML für Areole (rtf1-Markup → `<b>`, `<i>`, `<u>`, `<s>`).
String smmxNoteToXhtml(String content, String? textfmt) {
  if (textfmt != 'rtf1') return notesFromPlainText(content);
  final t = smmxParseMarkup(content);
  if (t.ranges.isEmpty) return notesFromPlainText(t.text);
  String esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  const tags = ['b', 'i', 'u', 's'];
  final mask = _maskOf(t.text, t.ranges);
  final paragraphs = <String>[];
  final buf = StringBuffer();
  var cur = 0;
  void switchTo(int next) {
    for (var b = 3; b >= 0; b--) {
      if (cur & (1 << b) != 0) buf.write('</${tags[b]}>');
    }
    for (var b = 0; b < 4; b++) {
      if (next & (1 << b) != 0) buf.write('<${tags[b]}>');
    }
    cur = next;
  }

  for (var i = 0; i < t.text.length; i++) {
    final c = t.text[i];
    if (c == '\n') {
      switchTo(0);
      paragraphs.add('<p>$buf</p>');
      buf.clear();
      continue;
    }
    if (mask[i] != cur) switchTo(mask[i]);
    buf.write(esc(c));
  }
  switchTo(0);
  paragraphs.add('<p>$buf</p>');
  return '<html xmlns="$_xhtmlNs">${paragraphs.join()}</html>';
}

/// Notiz für SimpleMind: (Inhalt ohne Rahmen-Umbrüche, textfmt). Fett,
/// kursiv, unterstrichen und durchgestrichen werden zu rtf1-Markup, alles
/// andere (Listen, Tabellen, Farben) zu Text.
(String, String) smmxNoteFromXhtml(String xhtml) {
  final plain = notesToPlainText(xhtml);
  final marked = _markedNote(xhtml);
  if (marked != null && marked.$1 == plain) {
    final markup = smmxMarkup(plain, marked.$2);
    if (markup != null) return (markup, 'rtf1');
  }
  return (plain, 'plain');
}

/// (Klartext, Bereiche b/i/u/s) einer XHTML-Notiz.
(String, List<FontRange>)? _markedNote(String xhtml) {
  String mark(String s, String tags, String open, String close) => s
      .replaceAll(RegExp('<($tags)(\\s[^>]*)?>', caseSensitive: false), open)
      .replaceAll(RegExp('</($tags)>', caseSensitive: false), close);
  var tagged = mark(xhtml, 'b|strong', '', '');
  tagged = mark(tagged, 'i|em', '', '');
  tagged = mark(tagged, 'u', '', '');
  tagged = mark(tagged, 's|strike|del', '', '');
  final text = notesToPlainText(tagged);
  final out = StringBuffer();
  final mask = <int>[];
  var cur = 0;
  for (var i = 0; i < text.length; i++) {
    final u = text.codeUnitAt(i);
    if (u >= 0xE001 && u <= 0xE008) {
      final bit = 1 << ((u - 0xE001) ~/ 2);
      cur = (u - 0xE001).isEven ? cur | bit : cur & ~bit;
      continue;
    }
    out.writeCharCode(u);
    mask.add(cur);
  }
  return (out.toString(), _rangesOf(mask));
}
