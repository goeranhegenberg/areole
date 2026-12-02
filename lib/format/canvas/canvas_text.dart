// Sichtbarer Text eines Canvas-Textknotens ↔ Zweig: erste Zeile = Zweigtext
// (Hauptthema als Überschrift, Symbole als Emoji davor, Link als
// `[Text](Ziel)`), dann ein Bild als `![|Breite](data:…)` und die Notiz als
// Markdown. Dazu die geschätzte Knotengröße in Obsidian. Reines Dart.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../stock_icons.dart';
import 'canvas_layout.dart' show canvasMmToPx;
import 'canvas_markdown.dart';

/// Was der sichtbare Text eines Knotens hergibt.
class CanvasVisible {
  CanvasVisible({
    required this.text,
    this.notesXhtml,
    this.link,
    this.imageBytes,
    this.imageMime,
    this.imageWidthPx,
  });

  final String text;
  final String? notesXhtml;
  final Hyperlink? link;
  final Uint8List? imageBytes;
  final String? imageMime;
  final double? imageWidthPx;
}

/// Emojis der Symbole von [t] mit Leerzeichen dahinter (leer = keine).
String canvasIconPrefix(Topic t) {
  final emoji = [
    for (final urn in t.icons)
      ?mmapStockIconEmoji[urn],
  ];
  return emoji.isEmpty ? '' : '${emoji.join()} ';
}

final _scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*:');

/// Ist [url] absolut (mit Schema, z. B. `https:`, `mailto:`)?
bool canvasUrlIsAbsolute(String url) => _scheme.hasMatch(url);

/// Sichtbarer Markdown-Text eines Zweigs.
String renderTopicText(Topic t, {required bool isRoot, MapMedia? media}) {
  final lines = t.text.replaceAll('\r\n', '\n').split('\n');
  final first = lines.first;
  final link = t.hyperlink;
  final title = link == null
      ? mdEscapeLine(first)
      : '[${mdEscapeInline(first.isEmpty ? link.url : first)}](${mdLinkTarget(link.url)})';
  final b = StringBuffer()
    ..write(isRoot ? '# ' : '')
    ..write(canvasIconPrefix(t))
    ..write(title);
  for (final l in lines.skip(1)) {
    b
      ..write('\n')
      ..write(mdEscapeLine(l));
  }
  final img = t.image;
  final bytes = img == null ? null : media?.read(img.binId);
  if (img != null && bytes != null) {
    final mime = media?.mimeTypeOf(img.binId) ?? sniffMediaType(bytes);
    final w = img.width == null ? '' : '|${(img.width! * canvasMmToPx).round()}';
    b.write('\n\n![$w](data:$mime;base64,${base64.encode(bytes)})');
  }
  final notes = t.notesXhtml;
  if (notes != null) {
    final md = notesToMarkdown(notes);
    if (md.isNotEmpty) b.write('\n\n$md');
  }
  return b.toString();
}

final _headingPrefix = RegExp(r'^#{1,6}\s+');
final _wholeLink =
    RegExp(r'^\[((?:\\.|[^\]\\])*)\]\((?:<([^>]*)>|(\S+?))\)$');
final _wikiLink = RegExp(r'^\[\[([^\]|#]+)(#[^\]|]*)?(?:\|([^\]]*))?\]\]$');
final _dataImage = RegExp(
    r'^!\[([^\]]*)\]\(data:([\w/+.\-]+);base64,([A-Za-z0-9+/=\s]+)\)\s*$');

/// Liest den sichtbaren Text eines Knotens. [iconPrefix] wird am Anfang der
/// ersten Zeile entfernt (die Emojis, die der Writer für die Symbole
/// davorgesetzt hat).
CanvasVisible parseTopicText(String md, {String iconPrefix = ''}) {
  final lines = md.replaceAll('\r\n', '\n').split('\n');
  var i = 0;
  while (i < lines.length && lines[i].trim().isEmpty) {
    i++;
  }
  if (i >= lines.length) return CanvasVisible(text: '');
  var title = lines[i].trim().replaceFirst(_headingPrefix, '');
  if (title.startsWith('#') && RegExp(r'^#+$').hasMatch(title)) title = '';
  if (iconPrefix.isNotEmpty && title.startsWith(iconPrefix)) {
    title = title.substring(iconPrefix.length);
  } else if (iconPrefix.isNotEmpty && title == iconPrefix.trimRight()) {
    title = '';
  }
  String text;
  Hyperlink? link;
  final wl = _wholeLink.firstMatch(title);
  final wiki = _wikiLink.firstMatch(title);
  if (wl != null) {
    final url = (wl.group(2) ?? wl.group(3))!;
    text = mdUnescape(wl.group(1)!);
    link = Hyperlink(url: url, absolute: canvasUrlIsAbsolute(url));
  } else if (wiki != null) {
    final target = wiki.group(1)!.trim();
    final url = '$target${wiki.group(2) ?? ''}';
    text = (wiki.group(3)?.trim().isNotEmpty ?? false)
        ? wiki.group(3)!.trim()
        : target.split('/').last;
    link = Hyperlink(url: url, absolute: false);
  } else {
    text = mdUnescape(title).trim();
  }

  Uint8List? imageBytes;
  String? imageMime;
  double? imageWidth;
  final body = <String>[];
  for (final l in lines.skip(i + 1)) {
    final m = imageBytes == null ? _dataImage.firstMatch(l.trim()) : null;
    if (m != null) {
      try {
        imageBytes = base64.decode(m.group(3)!.replaceAll(RegExp(r'\s'), ''));
        imageMime = m.group(2);
        final w = RegExp(r'\|\s*(\d+)').firstMatch(m.group(1)!);
        imageWidth = w == null ? null : double.parse(w.group(1)!);
        continue;
      } on FormatException {
        imageBytes = null;
      }
    }
    body.add(l);
  }
  final rest = body.join('\n').trim();
  return CanvasVisible(
    text: text,
    notesXhtml: rest.isEmpty ? null : markdownToNotes(rest),
    link: link,
    imageBytes: imageBytes,
    imageMime: imageMime,
    imageWidthPx: imageWidth,
  );
}

// ---------------------------------------------------------------- Größe

bool _wide(int rune) =>
    rune >= 0x1100 &&
    (rune <= 0x115f ||
        (rune >= 0x2e80 && rune <= 0xa4cf) ||
        (rune >= 0xac00 && rune <= 0xd7a3) ||
        (rune >= 0xf900 && rune <= 0xfaff) ||
        (rune >= 0xfe30 && rune <= 0xfe4f) ||
        (rune >= 0xff00 && rune <= 0xff60) ||
        (rune >= 0x1f300 && rune <= 0x1faff) ||
        (rune >= 0x2600 && rune <= 0x27bf));

/// Geschätzte Breite eines Textes in Pixeln bei [font] px.
double _textWidth(String s, double font) {
  var w = 0.0;
  for (final r in s.runes) {
    if (r == 0xfe0f || r == 0x200d) continue;
    if (_wide(r)) {
      w += font * 1.15;
    } else if ('iljtf.,:;\'|!I '.contains(String.fromCharCode(r))) {
      w += font * 0.32;
    } else if (r >= 0x41 && r <= 0x5a || 'mwMW@%'.contains(String.fromCharCode(r))) {
      w += font * 0.72;
    } else {
      w += font * 0.56;
    }
  }
  return w;
}

/// Was Obsidian von einer Markdown-Zeile zeigt (grob, nur zum Messen).
String _displayed(String line) => line
    .replaceAll(RegExp(r'\]\((<[^>]*>|[^)]*)\)'), ']')
    .replaceAll(RegExp(r'\\(.)'), r'$1')
    .replaceAll(RegExp(r'[*`~\[\]]'), '')
    .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
    .replaceFirst(RegExp(r'^\s*([-+*]|\d+[.)])\s+'), '•  ');

/// Knotengröße (Breite, Höhe) in Obsidian für den Text [md], damit nichts
/// abgeschnitten wird. [imageHeightPx] = Höhe eines eingebetteten Bildes,
/// [width] = feste Breite (nur die Höhe wird geschätzt).
(double, double) estimateNodeSize(String md,
    {bool isRoot = false, double? width, double? imageWidthPx, double? imageHeightPx}) {
  const pad = 26.0, padV = 14.0;
  const font = 16.0, lineH = 24.0;
  const hFont = 28.0, hLineH = 36.0;
  final maxW = isRoot ? 520.0 : 400.0;
  final minW = isRoot ? 180.0 : 90.0;
  final lines = md.split('\n');
  var widest = 0.0;
  for (final l in lines) {
    if (l.startsWith('![')) continue;
    final f = _headingPrefix.hasMatch(l) ? hFont * (l.startsWith('# ') ? 1 : 0.8) : font;
    widest = math.max(widest, _textWidth(_displayed(l), f));
  }
  if (imageWidthPx != null) widest = math.max(widest, imageWidthPx);
  final w = width ?? (widest + 2 * pad + 4).clamp(minW, maxW).ceilToDouble();
  final inner = math.max(20, w - 2 * pad);
  var height = 2 * padV;
  var blank = false;
  for (final l in lines) {
    if (l.trim().isEmpty) {
      blank = true;
      continue;
    }
    if (blank) height += 12; // Absatzabstand
    blank = false;
    if (l.startsWith('![')) {
      height += (imageHeightPx ?? 100) + 26;
      continue;
    }
    if (l.trim() == '```') {
      height += 8;
      continue;
    }
    final heading = _headingPrefix.hasMatch(l);
    final f = heading ? hFont * (l.startsWith('# ') ? 1 : 0.8) : font;
    final lh = heading ? hLineH * (l.startsWith('# ') ? 1 : 0.85) : lineH;
    final tw = _textWidth(_displayed(l), f);
    height += math.max(1, (tw / inner).ceil()) * lh;
    if (heading) height += 8;
  }
  return (w, math.max(height, isRoot ? 70.0 : 50.0).ceilToDouble());
}
