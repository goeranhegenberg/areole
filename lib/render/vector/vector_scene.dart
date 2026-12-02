// Vektor-Szene: geräteunabhängige Zeichenbefehle einer Map für SVG, PDF und
// Druck. Anders als `ui.Path`/`ui.Paragraph` sind alle Daten hier lesbar
// (Pfadbefehle, echte Textzeilen mit Schrift und Grundlinie), damit die
// Exporte Vektoren und durchsuchbaren Text schreiben können.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart' show BoxFit;

import '../../model/map_media.dart';

/// Ein Pfadbefehl. Quadratische Kurven werden beim Bauen in kubische
/// umgerechnet, Bögen in kubische Segmente – SVG und PDF brauchen nur diese
/// vier Befehle.
sealed class VCmd {
  const VCmd();
}

class VMove extends VCmd {
  const VMove(this.p);
  final Offset p;
}

class VLine extends VCmd {
  const VLine(this.p);
  final Offset p;
}

class VCubic extends VCmd {
  const VCubic(this.c1, this.c2, this.p);
  final Offset c1;
  final Offset c2;
  final Offset p;
}

class VClose extends VCmd {
  const VClose();
}

/// Kreis-Näherung mit kubischen Bézierkurven (Fehler < 0,03 %).
const double _kappa = 0.5522847498;

class VPath {
  VPath();

  final List<VCmd> cmds = [];
  Offset _current = Offset.zero;
  Offset _start = Offset.zero;

  bool get isEmpty => cmds.isEmpty;

  void moveTo(double x, double y) {
    _current = _start = Offset(x, y);
    cmds.add(VMove(_current));
  }

  void lineTo(double x, double y) {
    _current = Offset(x, y);
    cmds.add(VLine(_current));
  }

  void cubicTo(double x1, double y1, double x2, double y2, double x, double y) {
    _current = Offset(x, y);
    cmds.add(VCubic(Offset(x1, y1), Offset(x2, y2), _current));
  }

  void quadTo(double cx, double cy, double x, double y) {
    final p0 = _current;
    final c = Offset(cx, cy);
    final p = Offset(x, y);
    final c1 = p0 + (c - p0) * (2 / 3);
    final c2 = p + (c - p) * (2 / 3);
    cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, x, y);
  }

  void close() {
    _current = _start;
    cmds.add(const VClose());
  }

  /// Bogen auf der Ellipse in [oval] ab [start] über [sweep] (Bogenmaß,
  /// Uhrzeigersinn wie in Flutter). [moveTo] beginnt einen neuen Teilpfad.
  void arc(Rect oval, double start, double sweep, {bool moveTo = true}) {
    final rx = oval.width / 2, ry = oval.height / 2;
    final c = oval.center;
    Offset pt(double a) => Offset(c.dx + rx * math.cos(a), c.dy + ry * math.sin(a));
    final segs = math.max(1, (sweep.abs() / (math.pi / 2)).ceil());
    final step = sweep / segs;
    final p0 = pt(start);
    if (moveTo) {
      this.moveTo(p0.dx, p0.dy);
    } else {
      lineTo(p0.dx, p0.dy);
    }
    var a = start;
    for (var i = 0; i < segs; i++) {
      final b = a + step;
      final k = 4 / 3 * math.tan((b - a) / 4);
      final s0 = pt(a), s1 = pt(b);
      final c1 = Offset(
        s0.dx - k * rx * math.sin(a),
        s0.dy + k * ry * math.cos(a),
      );
      final c2 = Offset(
        s1.dx + k * rx * math.sin(b),
        s1.dy - k * ry * math.cos(b),
      );
      cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, s1.dx, s1.dy);
      a = b;
    }
  }

  void addRect(Rect r) {
    moveTo(r.left, r.top);
    lineTo(r.right, r.top);
    lineTo(r.right, r.bottom);
    lineTo(r.left, r.bottom);
    close();
  }

  void addOval(Rect r) {
    final rx = r.width / 2, ry = r.height / 2;
    final c = r.center;
    final kx = rx * _kappa, ky = ry * _kappa;
    moveTo(c.dx + rx, c.dy);
    cubicTo(c.dx + rx, c.dy + ky, c.dx + kx, c.dy + ry, c.dx, c.dy + ry);
    cubicTo(c.dx - kx, c.dy + ry, c.dx - rx, c.dy + ky, c.dx - rx, c.dy);
    cubicTo(c.dx - rx, c.dy - ky, c.dx - kx, c.dy - ry, c.dx, c.dy - ry);
    cubicTo(c.dx + kx, c.dy - ry, c.dx + rx, c.dy - ky, c.dx + rx, c.dy);
    close();
  }

  void addCircle(Offset c, double r) =>
      addOval(Rect.fromCircle(center: c, radius: r));

  void addRRect(RRect rr) {
    final r = rr.outerRect;
    // Radien begrenzen (wie Flutter: nie größer als die halbe Kante).
    double cx(double v) => math.min(v, r.width / 2);
    double cy(double v) => math.min(v, r.height / 2);
    final tl = Radius.elliptical(cx(rr.tlRadiusX), cy(rr.tlRadiusY));
    final tr = Radius.elliptical(cx(rr.trRadiusX), cy(rr.trRadiusY));
    final br = Radius.elliptical(cx(rr.brRadiusX), cy(rr.brRadiusY));
    final bl = Radius.elliptical(cx(rr.blRadiusX), cy(rr.blRadiusY));
    if (tl == Radius.zero &&
        tr == Radius.zero &&
        br == Radius.zero &&
        bl == Radius.zero) {
      addRect(r);
      return;
    }
    moveTo(r.left + tl.x, r.top);
    lineTo(r.right - tr.x, r.top);
    _corner(r.right - tr.x, r.top, r.right, r.top + tr.y, tr, Offset(1, 0));
    lineTo(r.right, r.bottom - br.y);
    _corner(r.right, r.bottom - br.y, r.right - br.x, r.bottom, br,
        const Offset(0, 1));
    lineTo(r.left + bl.x, r.bottom);
    _corner(r.left + bl.x, r.bottom, r.left, r.bottom - bl.y, bl,
        const Offset(-1, 0));
    lineTo(r.left, r.top + tl.y);
    _corner(r.left, r.top + tl.y, r.left + tl.x, r.top, tl,
        const Offset(0, -1));
    close();
  }

  /// Viertelbogen von (x0,y0) nach (x1,y1); [dir] = Tangente am Start.
  void _corner(double x0, double y0, double x1, double y1, Radius rad,
      Offset dir) {
    if (rad == Radius.zero) {
      lineTo(x1, y1);
      return;
    }
    final kx = rad.x * _kappa, ky = rad.y * _kappa;
    // Tangente am Start = dir, am Ende senkrecht dazu (im Uhrzeigersinn).
    final c1 = Offset(x0 + dir.dx * kx, y0 + dir.dy * ky);
    final endDir = Offset(-dir.dy, dir.dx);
    final c2 = Offset(x1 - endDir.dx * kx, y1 - endDir.dy * ky);
    cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, x1, y1);
  }

  /// Umschließendes Rechteck (Kontrollpunkte eingeschlossen).
  Rect get bounds {
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    void add(Offset p) {
      minX = math.min(minX, p.dx);
      minY = math.min(minY, p.dy);
      maxX = math.max(maxX, p.dx);
      maxY = math.max(maxY, p.dy);
    }

    for (final c in cmds) {
      switch (c) {
        case VMove(:final p) || VLine(:final p):
          add(p);
        case VCubic(:final c1, :final c2, :final p):
          add(c1);
          add(c2);
          add(p);
        case VClose():
          break;
      }
    }
    return minX.isFinite ? Rect.fromLTRB(minX, minY, maxX, maxY) : Rect.zero;
  }

  /// Kopie mit transformierten Punkten ([f] muss affin sein).
  VPath map(Offset Function(Offset) f) {
    final out = VPath();
    for (final c in cmds) {
      out.cmds.add(switch (c) {
        VMove(:final p) => VMove(f(p)),
        VLine(:final p) => VLine(f(p)),
        VCubic(:final c1, :final c2, :final p) => VCubic(f(c1), f(c2), f(p)),
        VClose() => const VClose(),
      });
    }
    return out;
  }

  static VPath rect(Rect r) => VPath()..addRect(r);
  static VPath rrect(Rect r, double radius) => VPath()
    ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
  static VPath circle(Offset c, double r) => VPath()..addCircle(c, r);
  static VPath line(Offset a, Offset b) => VPath()
    ..moveTo(a.dx, a.dy)
    ..lineTo(b.dx, b.dy);
}

enum VCap { butt, round, square }

enum VJoin { miter, round, bevel }

/// Element der Szene.
sealed class VItem {
  const VItem();
}

/// Gefüllte und/oder umrandete Form.
class VShape extends VItem {
  VShape(
    this.path, {
    this.fill,
    this.stroke,
    this.strokeWidth = 1,
    this.dash,
    this.cap = VCap.butt,
    this.join = VJoin.miter,
  });

  final VPath path;
  final Color? fill;
  final Color? stroke;
  final double strokeWidth;

  /// Strich-/Lückenlängen, null = durchgehend.
  final List<double>? dash;
  final VCap cap;
  final VJoin join;
}

/// Eine Textzeile. [origin] = linker Punkt auf der Grundlinie.
class VText extends VItem {
  VText({
    required this.text,
    required this.origin,
    required this.fontSize,
    required this.color,
    required this.width,
    this.weight = FontWeight.w400,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.family,
    this.letterSpacing = 0,
  });

  final String text;
  final Offset origin;
  final double fontSize;
  final Color color;
  final FontWeight weight;
  final bool italic;
  final bool underline;
  final bool strikethrough;

  /// Gemessene Breite (für Unterstreichung und Textlängen-Anpassung).
  final double width;

  /// Schriftart (z. B. „Segoe UI" aus der Datei), null = Inter.
  final String? family;

  /// Zusätzlicher Abstand nach jedem Zeichen (klassisches Design).
  final double letterSpacing;
}

/// Eingebettetes Bild (PNG/JPEG/GIF/BMP-Bytes aus der Map).
class VImage extends VItem {
  VImage({
    required this.rect,
    required this.bytes,
    this.radius = 0,
    this.opacity = 1,
    this.fit = BoxFit.cover,
  });
  final Rect rect;
  final Uint8List bytes;
  final double radius;

  /// Deckkraft (Map-Hintergrund mit Durchsichtigkeit).
  final double opacity;

  /// Einpassen ins Rechteck: Zweigbilder füllen (cover), gestreckte
  /// Hintergrundbilder füllen verzerrt (fill).
  final BoxFit fit;

  /// MIME-Typ nach Dateisignatur (Unbekanntes gilt als PNG).
  String get mimeType => rasterMediaType(bytes);
}

/// Die ganze Map als Vektorszene in Map-Koordinaten (Pixel bei Zoom 1).
class VectorScene {
  VectorScene({
    required this.bounds,
    required this.items,
    this.background,
    this.title,
  });

  /// Sichtbarer Bereich inkl. Rand.
  final Rect bounds;
  final List<VItem> items;

  /// null = transparent.
  final Color? background;

  /// Titel für Metadaten (SVG `<title>`, PDF-Titel).
  final String? title;

  Iterable<VText> get texts => items.whereType<VText>();
}
