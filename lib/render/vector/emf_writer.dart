// VectorScene → EMF (Enhanced Metafile), wie „Als Bild → EMF" der Referenz:
// Vektorgrafik für Word/PowerPoint/Visio unter Windows. Pfade als
// GDI-Pfade (Bézier), Texte als echte Texte (EXTTEXTOUTW mit Schriftart der
// Szene), Bilder als DIB. Transparenz kennt GDI nicht: halbdurchsichtige
// Farben werden über dem Hintergrund gemischt. Koordinaten in 1/10 Pixel
// (MM_ANISOTROPIC), damit Kurven glatt bleiben. Reines Dart.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

import 'vector_scene.dart';

class EmfWriter {
  EmfWriter._();

  /// Logische Einheiten je Pixel.
  static const _k = 10;

  static Uint8List write(VectorScene scene) {
    final w = _Emf();
    final b = scene.bounds;
    final pw = math.max(1, b.width.ceil()), ph = math.max(1, b.height.ceil());
    final bg = scene.background ?? const Color(0xFFFFFFFF);
    int x(double v) => ((v - b.left) * _k).round();
    int y(double v) => ((v - b.top) * _k).round();

    w.rec(17, [8]); // SETMAPMODE MM_ANISOTROPIC
    w.rec(9, [pw * _k, ph * _k]); // SETWINDOWEXTEX
    w.rec(11, [pw, ph]); // SETVIEWPORTEXTEX
    w.rec(18, [1]); // SETBKMODE TRANSPARENT
    w.rec(19, [2]); // SETPOLYFILLMODE WINDING
    w.rec(22, [24]); // SETTEXTALIGN TA_BASELINE|TA_LEFT
    if (scene.background != null) {
      final r = VPath.rect(b);
      _shape(w, VShape(r, fill: bg), x, y, bg);
    }
    for (final item in scene.items) {
      switch (item) {
        case VShape():
          _shape(w, item, x, y, bg);
        case VText():
          _text(w, item, x, y, bg);
        case VImage():
          _image(w, item, x, y, bg);
      }
    }
    return w.finish(pw, ph);
  }

  static int _colorRef(Color c, Color bg) {
    final a = c.a;
    int ch(double v, double bv) => ((v * a + bv * (1 - a)) * 255).round().clamp(0, 255);
    final r = ch(c.r, bg.r), g = ch(c.g, bg.g), bl = ch(c.b, bg.b);
    return r | (g << 8) | (bl << 16);
  }

  static void _path(_Emf w, VPath p, int Function(double) x, int Function(double) y) {
    w.rec(59, const []); // BEGINPATH
    final pending = <int>[];
    void flush() {
      if (pending.isEmpty) return;
      // POLYBEZIERTO: Rahmen (ungenutzt), Anzahl, Punkte.
      w.rec(5, [0, 0, -1, -1, pending.length ~/ 2, ...pending]);
      pending.clear();
    }

    for (final c in p.cmds) {
      switch (c) {
        case VMove(:final p):
          flush();
          w.rec(27, [x(p.dx), y(p.dy)]); // MOVETOEX
        case VLine(:final p):
          flush();
          w.rec(54, [x(p.dx), y(p.dy)]); // LINETO
        case VCubic(:final c1, :final c2, :final p):
          pending.addAll([x(c1.dx), y(c1.dy), x(c2.dx), y(c2.dy), x(p.dx), y(p.dy)]);
        case VClose():
          flush();
          w.rec(61, const []); // CLOSEFIGURE
      }
    }
    flush();
    w.rec(60, const []); // ENDPATH
  }

  static void _shape(_Emf w, VShape s, int Function(double) x, int Function(double) y, Color bg) {
    if (s.path.isEmpty || (s.fill == null && s.stroke == null)) return;
    int? brush, pen;
    if (s.fill != null && s.fill!.a > 0.01) {
      brush = w.handle();
      w.rec(39, [brush, 0, _colorRef(s.fill!, bg), 0]); // CREATEBRUSHINDIRECT
      w.rec(37, [brush]);
    } else {
      w.rec(37, [0x80000005]); // NULL_BRUSH
    }
    if (s.stroke != null && s.stroke!.a > 0.01 && s.strokeWidth > 0) {
      pen = w.handle();
      final cap = switch (s.cap) { VCap.round => 0x000, VCap.square => 0x100, VCap.butt => 0x200 };
      final join = switch (s.join) { VJoin.round => 0x0000, VJoin.bevel => 0x1000, VJoin.miter => 0x2000 };
      final dash = s.dash;
      final style = 0x10000 | cap | join | (dash == null ? 0 : 7);
      final entries = dash == null ? const <int>[] : [for (final d in dash) math.max(1, (d * _k).round())];
      // EXTCREATEPEN: ih, offBmi, cbBmi, offBits, cbBits, LogPenEx.
      w.rec(95, [
        pen, 0, 0, 0, 0,
        style, math.max(1, (s.strokeWidth * _k).round()), 0, _colorRef(s.stroke!, bg), 0,
        entries.length, ...entries,
      ]);
      w.rec(37, [pen]);
    } else {
      w.rec(37, [0x80000008]); // NULL_PEN
    }
    _path(w, s.path, x, y);
    final r = [0, 0, -1, -1];
    if (brush != null && pen != null) {
      w.rec(63, r); // STROKEANDFILLPATH
    } else if (brush != null) {
      w.rec(62, r); // FILLPATH
    } else if (pen != null) {
      w.rec(64, r); // STROKEPATH
    } else {
      w.rec(68, const []); // ABORTPATH
    }
    // Vorrat zurücksetzen, dann löschen.
    w.rec(37, [0x80000005]);
    w.rec(37, [0x80000008]);
    if (brush != null) w.rec(40, [brush]);
    if (pen != null) w.rec(40, [pen]);
  }

  static void _text(_Emf w, VText t, int Function(double) x, int Function(double) y, Color bg) {
    if (t.text.isEmpty) return;
    final font = w.handle();
    final face = (t.family ?? 'Segoe UI').replaceAll(RegExp(r'[^\x20-￿]'), '');
    final lf = ByteData(92)
      ..setInt32(0, -(t.fontSize * _k).round(), Endian.little)
      ..setInt32(16, t.weight.value.clamp(100, 900), Endian.little)
      ..setUint8(20, t.italic ? 1 : 0)
      ..setUint8(21, t.underline ? 1 : 0)
      ..setUint8(22, t.strikethrough ? 1 : 0)
      ..setUint8(23, 1) // DEFAULT_CHARSET
      ..setUint8(26, 5); // CLEARTYPE_QUALITY
    final units = face.codeUnits.take(31).toList();
    for (var i = 0; i < units.length; i++) {
      lf.setUint16(28 + i * 2, units[i], Endian.little);
    }
    w.recBytes(82, [font], lf.buffer.asUint8List()); // EXTCREATEFONTINDIRECTW
    w.rec(37, [font]);
    w.rec(24, [_colorRef(t.color, bg)]); // SETTEXTCOLOR
    // Zeichenabstände wie auf der Map-Fläche (Flutter misst mit derselben
    // Schrift), auf die gemessene Zeilenbreite gestreckt.
    final chars = t.text.codeUnits;
    final dx = <int>[];
    final total = (t.width * _k).round();
    final carets = _carets(t);
    var used = 0;
    for (var i = 0; i < chars.length; i++) {
      final next = carets == null || carets.last <= 0
          ? ((i + 1) * total / chars.length).round()
          : (carets[i + 1] / carets.last * total).round();
      dx.add(next - used);
      used = next;
    }
    final ref = [x(t.origin.dx), y(t.origin.dy)];
    // EXTTEXTOUTW: Rahmen, GM_COMPATIBLE, Skalen, EmrText.
    const head = 8 + 16 + 12 + 40; // bis zum Text
    final strBytes = (chars.length * 2 + 3) & ~3;
    final body = ByteData(16 + 12 + 40 + strBytes + dx.length * 4);
    var o = 0;
    void i32(int v) {
      body.setInt32(o, v, Endian.little);
      o += 4;
    }

    i32(0);
    i32(0);
    i32(-1);
    i32(-1);
    i32(1); // GM_COMPATIBLE
    body.setFloat32(o, 1 / _k * 25.4 / 96 * 100, Endian.little); // exScale (ungenutzt)
    o += 4;
    body.setFloat32(o, 1 / _k * 25.4 / 96 * 100, Endian.little);
    o += 4;
    i32(ref[0]);
    i32(ref[1]);
    i32(chars.length);
    i32(head); // offString ab Datensatzbeginn
    i32(0); // options
    i32(0);
    i32(0);
    i32(-1);
    i32(-1);
    i32(head + strBytes); // offDx
    for (final c in chars) {
      body.setUint16(o, c, Endian.little);
      o += 2;
    }
    o = 16 + 12 + 40 + strBytes;
    for (final d in dx) {
      i32(d);
    }
    w.raw(84, body.buffer.asUint8List());
    w.rec(37, [0x8000000D]); // SYSTEM_FONT
    w.rec(40, [font]);
  }

  /// Lage nach jedem UTF-16-Zeichen (Index 0 … Länge), null = nicht messbar.
  static List<double>? _carets(VText t) {
    try {
      final tp = TextPainter(
        text: TextSpan(
          text: t.text,
          style: TextStyle(
            fontFamily: t.family ?? 'Inter',
            fontSize: t.fontSize,
            fontWeight: t.weight,
            fontStyle: t.italic ? FontStyle.italic : FontStyle.normal,
            letterSpacing: t.letterSpacing == 0 ? null : t.letterSpacing,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final out = <double>[0];
      for (var i = 1; i <= t.text.length; i++) {
        out.add(tp.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx);
      }
      tp.dispose();
      // Monoton halten (Ersatzpaare, Ligaturen).
      for (var i = 1; i < out.length; i++) {
        if (out[i] < out[i - 1]) out[i] = out[i - 1];
      }
      return out;
    } on Object {
      return null;
    }
  }

  static void _image(_Emf w, VImage im, int Function(double) x, int Function(double) y, Color bg) {
    final decoded = img.decodeImage(im.bytes);
    if (decoded == null) return;
    final iw = decoded.width, ih = decoded.height;
    final stride = (iw * 3 + 3) & ~3;
    final bits = Uint8List(stride * ih);
    final br = (bg.r * 255).round(), bgg = (bg.g * 255).round(), bb = (bg.b * 255).round();
    for (final p in decoded) {
      final a = decoded.hasAlpha ? p.aNormalized.toDouble() : 1.0;
      final row = ih - 1 - p.y.toInt();
      final o = row * stride + p.x.toInt() * 3;
      bits[o] = (p.b * a + bb * (1 - a)).round();
      bits[o + 1] = (p.g * a + bgg * (1 - a)).round();
      bits[o + 2] = (p.r * a + br * (1 - a)).round();
    }
    final bmi = ByteData(40)
      ..setUint32(0, 40, Endian.little)
      ..setInt32(4, iw, Endian.little)
      ..setInt32(8, ih, Endian.little)
      ..setUint16(12, 1, Endian.little)
      ..setUint16(14, 24, Endian.little)
      ..setUint32(20, bits.length, Endian.little);
    final r = im.rect;
    const fixed = 8 + 72; // Kopf von EMR_STRETCHDIBITS
    final head = [
      0, 0, -1, -1, // Rahmen
      x(r.left), y(r.top), 0, 0, iw, ih,
      fixed, 40, fixed + 40, bits.length,
      0, 0x00CC0020, // DIB_RGB_COLORS, SRCCOPY
      x(r.right) - x(r.left), y(r.bottom) - y(r.top),
    ];
    final body = BytesBuilder()
      ..add(_ints(head))
      ..add(bmi.buffer.asUint8List())
      ..add(bits);
    w.raw(81, body.toBytes());
  }

  static Uint8List _ints(List<int> v) {
    final d = ByteData(v.length * 4);
    for (var i = 0; i < v.length; i++) {
      d.setInt32(i * 4, v[i].toSigned(32), Endian.little);
    }
    return d.buffer.asUint8List();
  }
}

/// Datensätze sammeln, am Ende Kopf und Ende davor/dahinter.
class _Emf {
  final _body = BytesBuilder();
  var _count = 0;
  var _handles = 1; // Index 0 ist reserviert

  int handle() => _handles++;

  void rec(int type, List<int> values) => raw(type, EmfWriter._ints(values));

  void recBytes(int type, List<int> values, Uint8List tail) {
    final b = BytesBuilder()
      ..add(EmfWriter._ints(values))
      ..add(tail);
    raw(type, b.toBytes());
  }

  void raw(int type, Uint8List payload) {
    final pad = (4 - payload.length % 4) % 4;
    final size = 8 + payload.length + pad;
    final h = ByteData(8)
      ..setUint32(0, type, Endian.little)
      ..setUint32(4, size, Endian.little);
    _body
      ..add(h.buffer.asUint8List())
      ..add(payload);
    if (pad > 0) _body.add(Uint8List(pad));
    _count++;
  }

  Uint8List finish(int pw, int ph) {
    // EOF: nPalEntries, offPalEntries, nSizeLast.
    raw(14, EmfWriter._ints([0, 16, 20]));
    const desc = 'Areole Mindmap\u0000Map\u0000\u0000';
    final descBytes = ByteData(((desc.length * 2) + 3) & ~3);
    for (var i = 0; i < desc.length; i++) {
      descBytes.setUint16(i * 2, desc.codeUnitAt(i), Endian.little);
    }
    const headerFixed = 108; // mit cbPixelFormat, offPixelFormat, bOpenGL, Mikrometer
    final headerSize = headerFixed + descBytes.lengthInBytes;
    final body = _body.toBytes();
    final total = headerSize + body.length;
    final mmW = (pw * 25.4 / 96).round(), mmH = (ph * 25.4 / 96).round();
    final h = ByteData(headerSize);
    var o = 0;
    void u(int v) {
      h.setInt32(o, v.toSigned(32), Endian.little);
      o += 4;
    }

    u(1); // EMR_HEADER
    u(headerSize);
    u(0); u(0); u(pw - 1); u(ph - 1); // Bounds (Geräte-Pixel)
    u(0); u(0); u((pw * 2540 / 96).round()); u((ph * 2540 / 96).round()); // Frame (0,01 mm)
    u(0x464D4520); // „ EMF"
    u(0x10000);
    u(total);
    u(_count + 1);
    h.setUint16(o, _handles, Endian.little);
    o += 4; // nHandles + reserviert
    u(desc.length);
    u(headerFixed);
    u(0); // nPalEntries
    u(pw); u(ph); // Referenzgerät in Pixel (96 dpi)
    u(math.max(1, mmW)); u(math.max(1, mmH)); // in mm
    u(0); u(0); u(0); // PixelFormat, OpenGL
    u(pw * 25400 ~/ 96); u(ph * 25400 ~/ 96); // Mikrometer
    for (var i = 0; i < descBytes.lengthInBytes; i++) {
      h.setUint8(headerFixed + i, descBytes.getUint8(i));
    }
    return (BytesBuilder()
          ..add(h.buffer.asUint8List())
          ..add(body))
        .toBytes();
  }
}

/// Für Tests: liest Typ und Größe aller Datensätze.
List<(int type, int size)> emfRecords(Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  final out = <(int, int)>[];
  var o = 0;
  while (o + 8 <= bytes.length) {
    final t = d.getUint32(o, Endian.little), s = d.getUint32(o + 4, Endian.little);
    out.add((t, s));
    if (s < 8) break;
    o += s;
  }
  return out;
}

