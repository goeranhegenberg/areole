// Bearbeitungslogik des Notiz-Editors: Text + Zeichenformate + Absatzinfos,
// Listen (Enter setzt die Aufzählung fort, Enter auf leerem Punkt beendet
// sie, Nummern werden automatisch fortgezählt) und Formatbefehle.

import 'package:flutter/material.dart';

import '../../../design/tokens.dart';
import '../../../document/styled_text.dart';
import '../../../layout/rich_text.dart';
import 'note_codec.dart';

enum NoteToggle { bold, italic, underline, strike }

enum NoteList { bullet, ordered }

class NoteEditingController extends TextEditingController {
  NoteEditingController(NoteContent content)
    : _content = content,
      super(text: content.text);

  NoteContent _content;

  /// Aktueller Inhalt (Text, Formate, Absatzinfos).
  NoteContent get content => _content..text = text;

  /// Ersetzt den Inhalt (anderer Zweig, Rückgängig von außen).
  void load(NoteContent c) {
    _content = c;
    pending = null;
    _internal = true;
    super.value = TextEditingValue(
      text: c.text,
      selection: TextSelection.collapsed(offset: c.text.length),
    );
    _internal = false;
  }

  List<AttrSpan> get spans => _content.spans;

  /// Format für die nächste Eingabe (Strg+B ohne Markierung).
  TextAttrs? pending;

  /// Nach jeder inhaltlichen Änderung (Text oder Format).
  VoidCallback? onEdited;

  /// Farben/Stile für Listenzeichen, Blöcke und Links (vom Widget gesetzt).
  NoteEditorStyle style = const NoteEditorStyle();

  bool _internal = false;

  // ------------------------------------------------------------ Text

  @override
  set value(TextEditingValue v) {
    final old = super.value;
    if (_internal || v.text == old.text) {
      if (!_internal && v.selection != old.selection) pending = null;
      super.value = v;
      return;
    }
    final e = StyledText.diff(
      old.text,
      v.text,
      caret: v.selection.isValid ? v.selection.extentOffset : null,
    );
    _content.spans = StyledText.adjust(
      _content.spans,
      e,
      v.text.length,
      insertAttrs: pending,
    );
    pending = null;
    _content.lines = _adjustLines(_content.lines, old.text, e, v.text);
    _internal = true;
    super.value = v;
    _internal = false;
    if (e.removed == 0 && v.text.substring(e.start, e.newEnd) == '\n') {
      _continueList(e.start);
    }
    _renumber();
    onEdited?.call();
  }

  static int _count(String s, int a, int b) {
    var n = 0;
    for (var i = a; i < b; i++) {
      if (s.codeUnitAt(i) == 10) n++;
    }
    return n;
  }

  static List<NoteLine> _adjustLines(
    List<NoteLine> lines,
    String oldText,
    TextEdit e,
    String newText,
  ) {
    final li = _count(oldText, 0, e.start);
    final removed = _count(oldText, e.start, e.oldEnd);
    final inserted = _count(newText, e.start, e.newEnd);
    final out = <NoteLine>[];
    final safe = List.of(lines);
    while (safe.length <= li + removed) {
      safe.add(NoteLine());
    }
    final atLineStart = e.start == 0 || oldText.codeUnitAt(e.start - 1) == 10;
    final insertedText = newText.substring(e.start, e.newEnd);
    if (removed == 0 && atLineStart && insertedText.endsWith('\n')) {
      // Enter am Zeilenanfang: neue Zeilen davor, die Zeile behält ihre Info.
      out
        ..addAll(safe.sublist(0, li))
        ..addAll([for (var i = 0; i < inserted; i++) safe[li].next()])
        ..addAll(safe.sublist(li));
    } else {
      out
        ..addAll(safe.sublist(0, li + 1))
        ..addAll([for (var i = 0; i < inserted; i++) safe[li].next()])
        ..addAll(safe.sublist(li + removed + 1));
    }
    final need = '\n'.allMatches(newText).length + 1;
    while (out.length < need) {
      out.add(NoteLine());
    }
    if (out.length > need) out.removeRange(need, out.length);
    return out;
  }

  /// Ersetzt [start, end) durch [insert] ohne Textvergleich (Formate und
  /// Absatzinfos exakt nachgeführt).
  void _replace(
    int start,
    int end,
    String insert, {
    TextAttrs? insertAttrs = TextAttrs.empty,
    TextSelection? selection,
  }) {
    final old = super.value;
    final newText = old.text.replaceRange(start, end, insert);
    final e = TextEdit(start, end, start + insert.length);
    _content.spans = StyledText.adjust(
      _content.spans,
      e,
      newText.length,
      insertAttrs: insertAttrs,
    );
    _content.lines = _adjustLines(_content.lines, old.text, e, newText);
    final delta = insert.length - (end - start);
    int shift(int p) =>
        p >= end ? p + delta : (p > start ? start + insert.length : p);
    final sel =
        selection ??
        (old.selection.isValid
            ? TextSelection(
                baseOffset: shift(old.selection.baseOffset),
                extentOffset: shift(old.selection.extentOffset),
              )
            : TextSelection.collapsed(offset: newText.length));
    _internal = true;
    super.value = TextEditingValue(text: newText, selection: sel);
    _internal = false;
  }

  /// Anfang der Zeile, in der [offset] liegt.
  int _lineStart(int offset) {
    if (offset <= 0) return 0;
    final i = text.lastIndexOf('\n', offset - 1);
    return i < 0 ? 0 : i + 1;
  }

  int _lineEnd(int offset) {
    final i = text.indexOf('\n', offset);
    return i < 0 ? text.length : i;
  }

  int _lineIndex(int offset) => _count(text, 0, offset);

  void _continueList(int newlineAt) {
    final prevStart = _lineStart(newlineAt);
    final prev = text.substring(prevStart, newlineAt);
    final info = _content.lines[_lineIndex(prevStart)];
    final kind = NoteContent.kindOf(prev, info);
    if (kind != NoteLineKind.bullet && kind != NoteLineKind.ordered) return;
    final prefixLen = NoteContent.prefixLength(prev);
    if (prev.length == prefixLen) {
      // Enter auf leerem Listenpunkt beendet die Liste.
      _replace(
        prevStart,
        newlineAt + 1,
        '',
        selection: TextSelection.collapsed(offset: prevStart),
      );
      return;
    }
    final prefix = kind == NoteLineKind.bullet
        ? kBulletPrefix
        : '${int.parse(kOrderedPrefix.firstMatch(prev)!.group(1)!) + 1}. ';
    _replace(
      newlineAt + 1,
      newlineAt + 1,
      prefix,
      selection: TextSelection.collapsed(offset: newlineAt + 1 + prefix.length),
    );
  }

  /// Nummerierte Listen fortlaufend zählen (1., 2., 3. …).
  void _renumber() {
    final lines = text.split('\n');
    var offset = 0;
    var n = 0;
    final edits = <(int, int, String)>[];
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final info = i < _content.lines.length ? _content.lines[i] : NoteLine();
      if (NoteContent.kindOf(l, info) == NoteLineKind.ordered) {
        n++;
        final m = kOrderedPrefix.firstMatch(l)!;
        if (int.parse(m.group(1)!) != n) {
          edits.add((offset, offset + m.end, '$n. '));
        }
      } else {
        n = 0;
      }
      offset += l.length + 1;
    }
    for (final (a, b, s) in edits.reversed) {
      _replace(a, b, s);
    }
  }

  // ------------------------------------------------------------ Formate

  (int, int)? get _target {
    final sel = selection;
    if (!sel.isValid) return null;
    if (!sel.isCollapsed) return (sel.start, sel.end);
    final t = text;
    var a = sel.start, b = sel.start;
    bool word(int i) => i >= 0 && i < t.length && t[i].trim().isNotEmpty;
    if (!word(a) && !word(a - 1)) return null;
    while (a > 0 && word(a - 1)) {
      a--;
    }
    while (b < t.length && word(b)) {
      b++;
    }
    return a < b ? (a, b) : null;
  }

  bool? _get(TextAttrs a, NoteToggle w) => switch (w) {
    NoteToggle.bold => a.bold,
    NoteToggle.italic => a.italic,
    NoteToggle.underline => a.underline,
    NoteToggle.strike => a.strike,
  };

  TextAttrs _set(TextAttrs a, NoteToggle w, bool v) => switch (w) {
    NoteToggle.bold =>
      v ? a.copyWith(bold: true) : a.copyWith(clear: {TextAttr.bold}),
    NoteToggle.italic =>
      v ? a.copyWith(italic: true) : a.copyWith(clear: {TextAttr.italic}),
    NoteToggle.underline =>
      v ? a.copyWith(underline: true) : a.copyWith(clear: {TextAttr.underline}),
    NoteToggle.strike =>
      v ? a.copyWith(strike: true) : a.copyWith(clear: {TextAttr.strike}),
  };

  TextAttrs get _caretAttrs {
    final s = selection.isValid ? selection.start : 0;
    return pending ?? StyledText.attrsAt(spans, s > 0 ? s - 1 : 0);
  }

  TextAttrs get _targetAttrs {
    final r = _target;
    if (r == null) return _caretAttrs;
    return StyledText.attrsAt(spans, r.$1);
  }

  bool isActive(NoteToggle w) {
    // Ohne Cursor (Editor nie betreten) ist nichts „aktiv".
    if (!selection.isValid) return false;
    final r = _target;
    if (r == null || (pending != null && selection.isCollapsed)) {
      return _get(_caretAttrs, w) ?? false;
    }
    return StyledText.attrsIn(
      spans,
      r.$1,
      r.$2,
    ).every((a) => _get(a, w) ?? false);
  }

  double? get sizePt => _targetAttrs.sizePt;
  int? get color => _targetAttrs.color;
  String? get link => _targetAttrs.link;

  void _apply(TextAttrs Function(TextAttrs a) f) {
    final r = _target;
    if (r == null) {
      pending = f(_caretAttrs);
      notifyListeners();
      return;
    }
    _content.spans = StyledText.apply(spans, text.length, r.$1, r.$2, f);
    notifyListeners();
    onEdited?.call();
  }

  void toggle(NoteToggle w) {
    final v = !isActive(w);
    _apply((a) => _set(a, w, v));
  }

  void setSize(double? pt) => _apply(
    (a) => pt == null
        ? a.copyWith(clear: {TextAttr.size})
        : a.copyWith(sizePt: pt),
  );

  void stepSize(int dir) {
    const steps = <double>[8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 36];
    final cur = sizePt ?? 10;
    final next = dir > 0
        ? steps.firstWhere((s) => s > cur + 0.01, orElse: () => steps.last)
        : steps.lastWhere((s) => s < cur - 0.01, orElse: () => steps.first);
    setSize(next);
  }

  void setColor(int? argb) => _apply(
    (a) => argb == null
        ? a.copyWith(clear: {TextAttr.color})
        : a.copyWith(color: argb),
  );

  /// Link auf Markierung/Wort setzen; null entfernt ihn. Ohne Markierung und
  /// ohne Wort wird [label] (oder die Adresse) als verlinkter Text eingefügt.
  void setLink(String? url, {String? label}) {
    final r = _target;
    if (r == null && url != null) {
      final at = selection.isValid ? selection.start : text.length;
      final t = label?.isNotEmpty == true ? label! : url;
      _replace(
        at,
        at,
        t,
        insertAttrs: TextAttrs(link: url),
        selection: TextSelection.collapsed(offset: at + t.length),
      );
      notifyListeners();
      onEdited?.call();
      return;
    }
    _apply(
      (a) => url == null
          ? a.copyWith(clear: {TextAttr.link})
          : a.copyWith(link: url),
    );
  }

  /// Strg+Leertaste: Zeichenformat der Markierung (ohne Markierung: alles)
  /// löschen; Links bleiben.
  void clearFormatting() {
    final sel = selection;
    TextAttrs keepLink(TextAttrs a) =>
        a.link == null ? TextAttrs.empty : TextAttrs(link: a.link);
    if (sel.isValid && !sel.isCollapsed) {
      _content.spans = StyledText.apply(
        spans,
        text.length,
        sel.start,
        sel.end,
        keepLink,
      );
    } else {
      _content.spans = StyledText.apply(
        spans,
        text.length,
        0,
        text.length,
        keepLink,
      );
    }
    pending = null;
    notifyListeners();
    onEdited?.call();
  }

  // ------------------------------------------------------------ Listen

  /// Zeilen, die die Markierung berührt (Startoffsets).
  List<int> get _selectedLineStarts {
    final sel = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    final a = _lineStart(sel.start);
    final b = sel.end;
    final starts = <int>[a];
    var i = text.indexOf('\n', a);
    while (i >= 0 && i < b) {
      starts.add(i + 1);
      i = text.indexOf('\n', i + 1);
    }
    return starts;
  }

  bool isList(NoteList kind) {
    if (!selection.isValid) return false;
    final starts = _selectedLineStarts;
    return starts.every((s) {
      final l = text.substring(s, _lineEnd(s));
      final k = NoteContent.kindOf(l, _content.lines[_lineIndex(s)]);
      return k ==
          (kind == NoteList.bullet
              ? NoteLineKind.bullet
              : NoteLineKind.ordered);
    });
  }

  /// Aufzählung / Nummerierung für die markierten Zeilen umschalten.
  void toggleList(NoteList kind) {
    final remove = isList(kind);
    final starts = _selectedLineStarts.reversed.toList();
    var n = starts.length;
    for (final s in starts) {
      final line = text.substring(s, _lineEnd(s));
      final info = _content.lines[_lineIndex(s)];
      if (NoteContent.kindOf(line, info) == NoteLineKind.block) {
        n--;
        continue;
      }
      final old = NoteContent.prefixLength(line);
      final prefix = remove
          ? ''
          : (kind == NoteList.bullet ? kBulletPrefix : '${n--}. ');
      _replace(s, s + old, prefix);
      final idx = _lineIndex(s);
      if (!remove && _content.lines[idx].tag != 'li') {
        _content.lines[idx] = NoteLine(
          tag: 'li',
          listAttrs: _content.lines[idx].listAttrs,
        );
      }
    }
    _renumber();
    notifyListeners();
    onEdited?.call();
  }

  // ------------------------------------------------------------ Darstellung

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    final t = text;
    final children = <InlineSpan>[];
    final cuts = <int>{0, t.length};
    for (final s in spans) {
      cuts
        ..add(s.start.clamp(0, t.length))
        ..add(s.end.clamp(0, t.length));
    }
    // Geschützte Objekte (Tabelle, Bild …) stehen als je ein Zeichen im Text.
    for (var i = 0; i < t.length; i++) {
      if (isNoteObjectChar(t.codeUnitAt(i))) {
        cuts
          ..add(i)
          ..add(i + 1);
      }
    }
    // Zeilenanfänge, Listenzeichen und Blockzeilen.
    final kinds = <(int, int, NoteLineKind, int)>[];
    var off = 0;
    final lines = t.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final info = i < _content.lines.length ? _content.lines[i] : NoteLine();
      final k = NoteContent.kindOf(l, info);
      final pl = k == NoteLineKind.block ? 0 : NoteContent.prefixLength(l);
      kinds.add((off, off + l.length, k, pl));
      cuts
        ..add(off)
        ..add(off + pl);
      off += l.length + 1;
    }
    final points = cuts.where((c) => c <= t.length).toList()..sort();
    var line = 0;
    for (var i = 0; i + 1 < points.length; i++) {
      final a = points[i], b = points[i + 1];
      if (b <= a) continue;
      while (line + 1 < kinds.length && a > kinds[line].$2) {
        line++;
      }
      final (ls, _, kind, pl) = kinds[line];
      final object = b == a + 1 ? _content.objects[t[a]] : null;
      if (object != null) {
        children.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _ObjectChip(object.label, base, this.style),
        ));
        continue;
      }
      final inPrefix = a < ls + pl && kind != NoteLineKind.paragraph;
      TextStyle st;
      if (inPrefix) {
        st = base.copyWith(
          color: this.style.accent,
          fontWeight: FontWeight.w700,
        );
      } else {
        st = attrsStyle(base, StyledText.attrsAt(spans, a));
      }
      children.add(TextSpan(text: t.substring(a, b), style: st));
    }
    return TextSpan(style: base, children: children);
  }

  /// Textstil eines Zeichenformats im Editor.
  TextStyle attrsStyle(TextStyle base, TextAttrs a) {
    if (a.isEmpty) return base;
    final color = a.link != null
        ? style.accent
        : (a.color == null ? null : style.adaptColor(Color(a.color!)));
    final family = a.family != null && kRenderableFamilies.contains(a.family)
        ? a.family
        : null;
    return base.copyWith(
      fontWeight: a.bold == true ? FontWeight.w700 : null,
      fontStyle: a.italic == true ? FontStyle.italic : null,
      decoration: TextDecoration.combine([
        if (a.underline == true || a.link != null) TextDecoration.underline,
        if (a.strike == true) TextDecoration.lineThrough,
      ]),
      decorationColor: color,
      color: color,
      fontSize: a.sizePt == null ? null : (a.sizePt! * 4 / 3).clamp(8, 64),
      fontFamily: family,
      fontFamilyFallback: family == null ? null : base.fontFamilyFallback,
    );
  }
}

/// Kästchen für ein geschütztes Objekt (Tabelle, Bild …): nicht bearbeitbar,
/// nur als Ganzes löschbar.
class _ObjectChip extends StatelessWidget {
  const _ObjectChip(this.label, this.base, this.style);

  final String label;
  final TextStyle base;
  final NoteEditorStyle style;

  @override
  Widget build(BuildContext context) {
    // Beschriftung „▦ Bild" → Symbol + Text (▦ fehlt in vielen Schriften).
    final text = label.startsWith('▦ ') ? label.substring(2) : label;
    final icon = text.startsWith('Bild')
        ? Icons.image_outlined
        : text.startsWith('Tabelle')
            ? Icons.table_chart_outlined
            : Icons.widgets_outlined;
    final size = (base.fontSize ?? 14) * 0.95;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: style.blockBackground,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: size, color: style.muted),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: base.copyWith(
                color: style.muted,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Farben für Listenzeichen, Blöcke und Links im Notiz-Editor.
class NoteEditorStyle {
  const NoteEditorStyle({
    this.accent = AreoleColors.signal,
    this.muted = AreoleColors.muted,
    this.blockBackground = AreoleColors.paleBlue,
    this.adaptColor = _identity,
  });

  final Color accent;
  final Color muted;
  final Color blockBackground;
  final Color Function(Color) adaptColor;

  static Color _identity(Color c) => c;
}
