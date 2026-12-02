// VectorScene → SVG 1.1 (eine Datei, echte Texte, Bilder als data-URI).

import 'dart:convert';
import 'dart:ui';

import 'package:flutter/painting.dart' show BoxFit;

import 'vector_scene.dart';

class SvgWriter {
  SvgWriter._();

  /// Schreibt [scene] als SVG. [scale] vergrößert die Ausgabegröße (die
  /// Koordinaten bleiben in Map-Einheiten, `viewBox` skaliert).
  static String write(VectorScene scene, {double scale = 1}) {
    final b = scene.bounds;
    final sb = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<svg xmlns="http://www.w3.org/2000/svg" '
          'xmlns:xlink="http://www.w3.org/1999/xlink" version="1.1" '
          'width="${_n(b.width * scale)}" height="${_n(b.height * scale)}" '
          'viewBox="${_n(b.left)} ${_n(b.top)} ${_n(b.width)} ${_n(b.height)}">');
    if (scene.title != null && scene.title!.isNotEmpty) {
      sb.writeln('<title>${_esc(scene.title!)}</title>');
    }
    sb.writeln('<desc>Erstellt mit Areole Mindmap</desc>');
    sb.writeln('<style>text{font-family:Inter,"Segoe UI",Roboto,Arial,'
        'sans-serif;white-space:pre}</style>');
    if (scene.background != null) {
      sb.writeln('<rect x="${_n(b.left)}" y="${_n(b.top)}" '
          'width="${_n(b.width)}" height="${_n(b.height)}"'
          '${_paint('fill', scene.background)}/>');
    }
    sb.write(elements(scene.items));
    sb.writeln('</svg>');
    return sb.toString();
  }

  /// SVG-Elemente zu [items] (ohne Rahmen) – für Exporte, die die Szene in
  /// Gruppen aufteilen. [clipPrefix] hält Clip-IDs eindeutig.
  static String elements(Iterable<VItem> items, {String clipPrefix = 'c'}) {
    final sb = StringBuffer();
    var clipId = 0;
    for (final item in items) {
      switch (item) {
        case VShape():
          sb.writeln(_shape(item));
        case VText():
          sb.writeln(_text(item));
        case VImage():
          final r = item.rect;
          final data = base64.encode(item.bytes);
          String? clip;
          if (item.radius > 0) {
            clip = '$clipPrefix${clipId++}';
            sb.writeln('<clipPath id="$clip"><rect x="${_n(r.left)}" '
                'y="${_n(r.top)}" width="${_n(r.width)}" '
                'height="${_n(r.height)}" rx="${_n(item.radius)}"/></clipPath>');
          }
          sb.writeln('<image x="${_n(r.left)}" y="${_n(r.top)}" '
              'width="${_n(r.width)}" height="${_n(r.height)}" '
              'preserveAspectRatio="${item.fit == BoxFit.fill ? 'none' : 'xMidYMid slice'}"'
              '${item.opacity < 1 ? ' opacity="${_n(item.opacity)}"' : ''}'
              '${clip == null ? '' : ' clip-path="url(#$clip)"'} '
              'xlink:href="data:${item.mimeType};base64,$data"/>');
      }
    }
    return sb.toString();
  }

  /// SVG-Pfaddaten.
  static String pathData(VPath path) {
    final sb = StringBuffer();
    for (final c in path.cmds) {
      switch (c) {
        case VMove(:final p):
          sb.write('M${_n(p.dx)} ${_n(p.dy)}');
        case VLine(:final p):
          sb.write('L${_n(p.dx)} ${_n(p.dy)}');
        case VCubic(:final c1, :final c2, :final p):
          sb.write('C${_n(c1.dx)} ${_n(c1.dy)} ${_n(c2.dx)} ${_n(c2.dy)} '
              '${_n(p.dx)} ${_n(p.dy)}');
        case VClose():
          sb.write('Z');
      }
    }
    return sb.toString();
  }

  static String _shape(VShape s) {
    final a = StringBuffer('<path d="${pathData(s.path)}"');
    a.write(s.fill == null ? ' fill="none"' : _paint('fill', s.fill));
    if (s.stroke != null) {
      a.write(_paint('stroke', s.stroke));
      a.write(' stroke-width="${_n(s.strokeWidth)}"');
      if (s.cap != VCap.butt) a.write(' stroke-linecap="${s.cap.name}"');
      if (s.join != VJoin.miter) a.write(' stroke-linejoin="${s.join.name}"');
      if (s.dash != null) {
        a.write(' stroke-dasharray="${s.dash!.map(_n).join(' ')}"');
      }
    }
    a.write('/>');
    return a.toString();
  }

  static String _text(VText t) {
    final a = StringBuffer('<text x="${_n(t.origin.dx)}" y="${_n(t.origin.dy)}" '
        'font-size="${_n(t.fontSize)}"');
    if (t.family != null) {
      // Inline-Stil: schlägt die Standardschrift aus <style> (ein
      // Präsentationsattribut täte das nicht).
      final f = _esc(t.family!.replaceAll("'", ''));
      a.write(" style=\"font-family:'$f',Inter,sans-serif\"");
    }
    if (t.weight.value != 400) a.write(' font-weight="${t.weight.value}"');
    if (t.italic) a.write(' font-style="italic"');
    final deco = [
      if (t.underline) 'underline',
      if (t.strikethrough) 'line-through',
    ];
    if (deco.isNotEmpty) a.write(' text-decoration="${deco.join(' ')}"');
    a.write(_paint('fill', t.color));
    // Breite festhalten: Ohne Inter weicht die Ersatzschrift sonst aus dem
    // Thema heraus.
    if (t.width > 0) {
      a.write(' textLength="${_n(t.width)}" lengthAdjust="spacing"');
    }
    a.write('>${_esc(t.text)}</text>');
    return a.toString();
  }

  static String _paint(String attr, Color? c) {
    if (c == null) return ' $attr="none"';
    final argb = c.toARGB32();
    final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final alpha = (argb >> 24) & 0xFF;
    final op = alpha == 255 ? '' : ' $attr-opacity="${_n(alpha / 255)}"';
    return ' $attr="#$rgb"$op';
  }

  static String _n(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    var s = v.toStringAsFixed(2);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s == '-0' ? '0' : s;
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll(_invalidXml, '');

  /// In XML 1.0 verbotene Steuerzeichen.
  static final _invalidXml =
      RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]');
}
