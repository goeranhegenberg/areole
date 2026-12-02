// Canvas, der Zeichenbefehle als Vektor-Elemente aufzeichnet.
//
// Gedacht für die vorhandenen Icon-Maler (`StockIcons.paint`,
// `TaskMarkers.paintProgress`/`paintIndicator`), damit SVG/PDF dieselben
// Symbole wie die Map-Fläche zeigen – als echte Vektoren. Unterstützt werden
// die Befehle, die diese Maler nutzen (Linie, Rechteck, RRect, Kreis, Oval,
// Bogen, Pfad, save/restore/translate/scale/rotate, Rechteck-in-RRect-Clip).
// `ui.Path` ist undurchsichtig und wird über `computeMetrics` fein abgetastet.
// Text (`drawParagraph`) lässt sich nicht auslesen – Maler zeichnen Text
// deshalb über [paintText]: auf einem [RecordingCanvas] wird daraus echter
// Vektortext ([VText], je Zeile und Formatlauf), sonst `TextPainter.paint`.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show
        BoxFit,
        InlineSpan,
        TextDecoration,
        TextPainter,
        TextPosition,
        TextSelection,
        TextSpan,
        TextStyle;

import 'print_colors.dart' show SceneMarks;
import 'vector_scene.dart';

final _lineBreaks = RegExp('[\r\n]');

/// Zeichnet [tp] bei [offset] – auf einem [RecordingCanvas] als Vektortext.
/// Alle Maler, deren Ausgabe auch in SVG/PDF/Vorschau erscheint, nutzen das
/// statt `tp.paint`.
void paintText(Canvas canvas, TextPainter tp, Offset offset) {
  if (canvas is RecordingCanvas) {
    canvas.recordText(tp, offset);
  } else {
    tp.paint(canvas, offset);
  }
}

/// Zeichnet ein Symbol (Marker, Indikator): auf einem [RecordingCanvas] werden
/// die Elemente dafür markiert – der Schwarzweiß-Druck macht sie hart
/// schwarz/weiß statt sie aufzuhellen (print_colors.dart).
void paintGlyph(Canvas canvas, void Function() paint) {
  if (canvas is RecordingCanvas) {
    canvas.mark(paint, glyph: true);
  } else {
    paint();
  }
}

class RecordingCanvas implements Canvas {
  RecordingCanvas(this.items, {this.marks});

  final List<VItem> items;

  /// Markierungen für den Farbmodus (null = keine sammeln).
  final SceneMarks? marks;

  /// Was [paint] aufzeichnet, als Symbol ([glyph]) bzw. mit fester Farbe
  /// ([fixed], z. B. Muster und Legende des Schwarzweiß-Drucks) markieren.
  void mark(void Function() paint, {bool glyph = false, bool fixed = false}) {
    final start = items.length;
    paint();
    final m = marks;
    if (m == null) return;
    for (var i = start; i < items.length; i++) {
      if (glyph) m.glyphs.add(items[i]);
      if (fixed) m.fixed.add(items[i]);
    }
  }
  final List<_State> _stack = [];
  _State _s = _State(_Affine.identity, null);

  // ------------------------------------------------------------ Zustand

  @override
  void save() => _stack.add(_s);

  /// Ebenen (Deckkraft) gibt es in der Szene nicht – nur der Zustand zählt,
  /// damit `restore` passt.
  @override
  void saveLayer(Rect? bounds, Paint paint) => save();

  @override
  void restore() {
    if (_stack.isNotEmpty) _s = _stack.removeLast();
  }

  @override
  void restoreToCount(int count) {
    while (_stack.length >= count && _stack.isNotEmpty) {
      restore();
    }
  }

  @override
  int getSaveCount() => _stack.length + 1;

  /// Die Szene schneidet nicht ab – alles ist „sichtbar" (Maler, die nur den
  /// sichtbaren Teil zeichnen, zeichnen so alles).
  @override
  Rect getLocalClipBounds() => Rect.largest;

  @override
  void translate(double dx, double dy) =>
      _s = _State(_s.m.multiply(_Affine.translation(dx, dy)), _s.clip);

  @override
  void scale(double sx, [double? sy]) =>
      _s = _State(_s.m.multiply(_Affine.scaling(sx, sy ?? sx)), _s.clip);

  @override
  void rotate(double radians) =>
      _s = _State(_s.m.multiply(_Affine.rotation(radians)), _s.clip);

  @override
  void clipRRect(RRect rrect, {bool doAntiAlias = true}) =>
      _s = _State(_s.m, (rrect, _s.m));

  @override
  void clipRect(Rect rect,
          {ClipOp clipOp = ClipOp.intersect, bool doAntiAlias = true}) =>
      clipRRect(RRect.fromRectAndRadius(rect, Radius.zero));

  // ------------------------------------------------------------ Zeichnen

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) =>
      _emit(VPath.line(p1, p2), paint, forceStroke: true);

  @override
  void drawRect(Rect rect, Paint paint) {
    final clip = _s.clip;
    if (clip != null && identical(clip.$2, _s.m)) {
      // Rechteck innerhalb eines RRect-Clips: Schnittmenge als RRect.
      _emit(VPath()..addRRect(_intersect(rect, clip.$1)), paint);
      return;
    }
    _emit(VPath.rect(rect), paint);
  }

  @override
  void drawRRect(RRect rrect, Paint paint) =>
      _emit(VPath()..addRRect(rrect), paint);

  @override
  void drawDRRect(RRect outer, RRect inner, Paint paint) {
    _emit(VPath()..addRRect(outer), paint);
  }

  @override
  void drawCircle(Offset c, double radius, Paint paint) =>
      _emit(VPath.circle(c, radius), paint);

  @override
  void drawOval(Rect rect, Paint paint) => _emit(VPath()..addOval(rect), paint);

  @override
  void drawArc(Rect rect, double startAngle, double sweepAngle, bool useCenter,
      Paint paint) {
    final p = VPath();
    if (useCenter) {
      p.moveTo(rect.center.dx, rect.center.dy);
      p.arc(rect, startAngle, sweepAngle, moveTo: false);
      p.close();
    } else {
      p.arc(rect, startAngle, sweepAngle);
    }
    _emit(p, paint);
  }

  /// Abtastung nach Größe: Icons (16 Einheiten) fein, lange Linien gröber
  /// (Sehnenfehler bleibt unter ~0,05 Einheiten).
  @override
  void drawPath(Path path, Paint paint) {
    final r = path.getBounds();
    final step = (math.max(r.width, r.height) / 100).clamp(0.25, 1.5);
    _emit(flattenPath(path, step: step), paint);
  }

  @override
  void drawPaint(Paint paint) {}

  /// Schatten als zwei weiche, leicht versetzte Flächen (Vektor ohne
  /// Unschärfe – nah an Flutters Schatten bei kleiner Höhe).
  @override
  void drawShadow(
      Path path, Color color, double elevation, bool transparentOccluder) {
    final flat = flattenPath(path, step: 1);
    for (final (dy, a) in [(elevation * 0.25, 0.10), (elevation * 0.6, 0.05)]) {
      _emit(
        flat.map((p) => p + Offset(0, dy)),
        Paint()..color = color.withValues(alpha: color.a * a / 0.33),
      );
    }
  }

  /// Bilddaten (PNG/JPEG …) in [rect] (Map-Koordinaten des aktuellen
  /// Zustands), „cover" eingepasst, Ecken mit [radius] gerundet.
  void recordImage(Rect rect, Uint8List bytes,
      {double radius = 0, double opacity = 1, BoxFit fit = BoxFit.cover}) {
    final m = _s.m;
    final a = m.apply(rect.topLeft), b = m.apply(rect.bottomRight);
    items.add(VImage(
      rect: Rect.fromPoints(a, b),
      bytes: bytes,
      radius: radius * m.scale,
      opacity: opacity,
      fit: fit,
    ));
  }

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) {}

  /// Text eines (gelayouteten) [TextPainter]s als [VText]-Elemente: je Zeile
  /// und Formatlauf eins (fett, kursiv, Farbe, Schrift pro Wort bleiben).
  void recordText(TextPainter tp, Offset offset) {
    final span = tp.text;
    if (span == null) return;
    final plain = tp.plainText;
    final runs = <(int, int, TextStyle)>[];
    var pos = 0;
    void visit(InlineSpan s, TextStyle? parent) {
      if (s is TextSpan) {
        final st = parent == null
            ? (s.style ?? const TextStyle())
            : parent.merge(s.style);
        final t = s.text;
        if (t != null && t.isNotEmpty) {
          runs.add((pos, pos + t.length, st));
          pos += t.length;
        }
        for (final c in s.children ?? const <InlineSpan>[]) {
          visit(c, st);
        }
      } else {
        pos += 1; // Platzhalter (WidgetSpan)
      }
    }

    visit(span, null);
    final m = _s.m;
    for (final line in tp.computeLineMetrics()) {
      final start = tp
          .getPositionForOffset(
              Offset(line.left + 0.01, line.baseline - line.ascent * 0.5))
          .offset;
      final end = tp.getLineBoundary(TextPosition(offset: start)).end;
      for (final (a0, b0, st) in runs) {
        final a = math.max(a0, start);
        var b = math.min(b0, end);
        if (b <= a || b > plain.length) continue;
        // Leerzeichen/Umbruch am Ende zählen nicht zur Breite.
        while (b > a && plain.substring(b - 1, b).trim().isEmpty) {
          b--;
        }
        if (b <= a) continue;
        final text = plain.substring(a, b).replaceAll(_lineBreaks, '');
        if (text.trim().isEmpty) continue;
        final boxes = tp
            .getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b))
            .where((x) => x.top <= line.baseline && x.bottom >= line.baseline)
            .toList();
        if (boxes.isEmpty) continue;
        final left = boxes.map((x) => x.left).reduce(math.min);
        final right = boxes.map((x) => x.right).reduce(math.max);
        final deco = st.decoration;
        items.add(VText(
          text: text.trimRight(),
          origin: m.apply(offset + Offset(left, line.baseline)),
          fontSize: (st.fontSize ?? 14) * m.scale,
          color: st.color ?? const Color(0xFF000000),
          width: (right - left) * m.scale,
          weight: st.fontWeight ?? FontWeight.w400,
          italic: st.fontStyle == FontStyle.italic,
          underline: deco?.contains(TextDecoration.underline) ?? false,
          strikethrough: deco?.contains(TextDecoration.lineThrough) ?? false,
          family: st.fontFamily == 'Inter' ? null : st.fontFamily,
          letterSpacing: (st.letterSpacing ?? 0) * m.scale,
        ));
      }
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  // ------------------------------------------------------------ intern

  void _emit(VPath local, Paint paint, {bool forceStroke = false}) {
    final m = _s.m;
    final path = local.map(m.apply);
    final c = paint.color;
    final stroke = forceStroke || paint.style == PaintingStyle.stroke;
    final width = (paint.strokeWidth == 0 ? 1.0 : paint.strokeWidth) * m.scale;
    items.add(VShape(
      path,
      fill: stroke ? null : c,
      stroke: stroke ? c : null,
      strokeWidth: width,
      cap: switch (paint.strokeCap) {
        StrokeCap.round => VCap.round,
        StrokeCap.square => VCap.square,
        StrokeCap.butt => VCap.butt,
      },
      join: switch (paint.strokeJoin) {
        StrokeJoin.round => VJoin.round,
        StrokeJoin.bevel => VJoin.bevel,
        StrokeJoin.miter => VJoin.miter,
      },
    ));
  }

  static RRect _intersect(Rect r, RRect clip) {
    final outer = clip.outerRect;
    final i = r.intersect(outer);
    bool near(double a, double b) => (a - b).abs() < 0.01;
    Radius corner(bool atX, bool atY, Radius rad) =>
        atX && atY ? rad : Radius.zero;
    return RRect.fromRectAndCorners(
      i,
      topLeft: corner(near(i.left, outer.left), near(i.top, outer.top),
          clip.tlRadius),
      topRight: corner(near(i.right, outer.right), near(i.top, outer.top),
          clip.trRadius),
      bottomRight: corner(near(i.right, outer.right),
          near(i.bottom, outer.bottom), clip.brRadius),
      bottomLeft: corner(near(i.left, outer.left),
          near(i.bottom, outer.bottom), clip.blRadius),
    );
  }
}

/// Wandelt einen `ui.Path` in einen [VPath] aus Geradenstücken um
/// (Abtastung alle [step] Einheiten; Icons sind 16 Einheiten groß).
///
/// Punkte, die (bis auf [tolerance]) auf der Geraden zwischen Nachbarn liegen,
/// entfallen – gerade Linien bleiben so zwei Punkte statt Hunderte.
VPath flattenPath(Path path, {double step = 0.25, double tolerance = 0.02}) {
  final out = VPath();
  for (final m in path.computeMetrics()) {
    final n = math.max(2, (m.length / step).ceil());
    final pts = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final t = m.getTangentForOffset(m.length * i / n);
      if (t != null) pts.add(t.position);
    }
    if (pts.isEmpty) continue;
    final kept = _simplify(pts, tolerance);
    out.moveTo(kept.first.dx, kept.first.dy);
    for (final q in kept.skip(1)) {
      out.lineTo(q.dx, q.dy);
    }
    if (m.isClosed) out.close();
  }
  return out;
}

/// Lässt Zwischenpunkte weg, solange alle übersprungenen Punkte höchstens
/// [tol] von der Sehne entfernt liegen.
List<Offset> _simplify(List<Offset> pts, double tol) {
  if (pts.length <= 2) return pts;
  final out = <Offset>[pts.first];
  var anchor = 0;
  for (var i = 2; i < pts.length; i++) {
    final a = pts[anchor], b = pts[i];
    final d = b - a;
    final len = d.distance;
    var ok = true;
    for (var k = anchor + 1; k < i && ok; k++) {
      final v = pts[k] - a;
      final dist = len < 1e-9
          ? v.distance
          : (v.dx * d.dy - v.dy * d.dx).abs() / len;
      // Auch Umkehrpunkte (Rückweg auf derselben Linie) behalten.
      final along = len < 1e-9 ? 0.0 : (v.dx * d.dx + v.dy * d.dy) / len;
      if (dist > tol || along < -tol || along > len + tol) ok = false;
    }
    if (!ok || i - anchor > 48) {
      out.add(pts[i - 1]);
      anchor = i - 1;
    }
  }
  out.add(pts.last);
  return out;
}

class _State {
  _State(this.m, this.clip);
  final _Affine m;

  /// Aktiver RRect-Clip mit der Matrix, unter der er gesetzt wurde.
  final (RRect, _Affine)? clip;
}

/// Affine 2D-Abbildung: x' = a·x + c·y + e, y' = b·x + d·y + f.
class _Affine {
  const _Affine(this.a, this.b, this.c, this.d, this.e, this.f);
  final double a, b, c, d, e, f;

  static const identity = _Affine(1, 0, 0, 1, 0, 0);
  static _Affine translation(double x, double y) => _Affine(1, 0, 0, 1, x, y);
  static _Affine scaling(double x, double y) => _Affine(x, 0, 0, y, 0, 0);
  static _Affine rotation(double r) {
    final cs = math.cos(r), sn = math.sin(r);
    return _Affine(cs, sn, -sn, cs, 0, 0);
  }

  /// this · o (o wird zuerst angewendet).
  _Affine multiply(_Affine o) => _Affine(
        a * o.a + c * o.b,
        b * o.a + d * o.b,
        a * o.c + c * o.d,
        b * o.c + d * o.d,
        a * o.e + c * o.f + e,
        b * o.e + d * o.f + f,
      );

  Offset apply(Offset p) =>
      Offset(a * p.dx + c * p.dy + e, b * p.dx + d * p.dy + f);

  /// Mittlerer Maßstab (für Strichstärken).
  double get scale => math.sqrt((a * d - b * c).abs());
}
