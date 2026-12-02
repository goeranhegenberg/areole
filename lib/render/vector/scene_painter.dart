// Zeichnet eine [VectorScene] auf einen Flutter-Canvas – für Vorschauen im
// Export-/Druckdialog (zeigt exakt das, was in SVG/PDF landet).

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../design/tokens.dart';
import 'vector_scene.dart';

/// Wandelt einen [VPath] in einen `ui.Path`.
Path toUiPath(VPath v) {
  final out = Path();
  for (final c in v.cmds) {
    switch (c) {
      case VMove(:final p):
        out.moveTo(p.dx, p.dy);
      case VLine(:final p):
        out.lineTo(p.dx, p.dy);
      case VCubic(:final c1, :final c2, :final p):
        out.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p.dx, p.dy);
      case VClose():
        out.close();
    }
  }
  return out;
}

/// Dekodiert die Bilder einer Szene einmal (Vorschauen in Dialogen) und meldet
/// sich, sobald eins fertig ist.
class SceneImages extends ChangeNotifier {
  SceneImages._();
  static final instance = SceneImages._();

  final Map<Uint8List, ui.Image?> _cache = Map.identity();

  /// Dekodiertes Bild (null = noch nicht fertig bzw. unlesbar).
  ui.Image? operator [](VImage v) {
    if (_cache.containsKey(v.bytes)) return _cache[v.bytes];
    _cache[v.bytes] = null;
    if (_cache.length > 200) _cache.remove(_cache.keys.first);
    _decode(v.bytes);
    return null;
  }

  Future<void> _decode(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      _cache[bytes] = frame.image;
      notifyListeners();
    } catch (_) {
      // unlesbar: Platzhalter bleibt
    }
  }
}

/// Malt [scene] (Ausschnitt [window]) eingepasst in [size].
class VectorScenePainter extends CustomPainter {
  VectorScenePainter(this.scene, {Rect? window, Map<VImage, ui.Image>? images})
      : window = window ?? scene.bounds,
        images = images,
        super(repaint: images == null ? SceneImages.instance : null);

  final VectorScene scene;
  final Rect window;

  /// Bereits dekodierte Bilder (Schlüssel: VImage); null = selbst dekodieren
  /// ([SceneImages]), fehlende = Platzhalter.
  final Map<VImage, ui.Image>? images;

  @override
  void paint(Canvas canvas, Size size) {
    if (window.isEmpty) return;
    final s = (size.width / window.width) < (size.height / window.height)
        ? size.width / window.width
        : size.height / window.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate((size.width - window.width * s) / 2,
        (size.height - window.height * s) / 2);
    canvas.scale(s);
    canvas.translate(-window.left, -window.top);
    paintVectorScene(canvas, scene, images: images);
    canvas.restore();
  }

  @override
  bool shouldRepaint(VectorScenePainter old) =>
      old.scene != scene || old.window != window || old.images != images;
}

/// Zeichnet alle Elemente in Map-Koordinaten. Ohne [images] dekodiert
/// [SceneImages] die Bilder (beim nächsten Neuzeichnen sichtbar).
void paintVectorScene(Canvas canvas, VectorScene scene,
    {Map<VImage, ui.Image>? images}) {
  if (scene.background != null) {
    canvas.drawRect(scene.bounds, Paint()..color = scene.background!);
  }
  for (final item in scene.items) {
    switch (item) {
      case VShape():
        final path = toUiPath(item.path);
        if (item.fill != null) {
          canvas.drawPath(path, Paint()..color = item.fill!);
        }
        if (item.stroke != null) {
          final paint = Paint()
            ..color = item.stroke!
            ..style = PaintingStyle.stroke
            ..strokeWidth = item.strokeWidth
            ..strokeCap = switch (item.cap) {
              VCap.butt => StrokeCap.butt,
              VCap.round => StrokeCap.round,
              VCap.square => StrokeCap.square,
            }
            ..strokeJoin = switch (item.join) {
              VJoin.miter => StrokeJoin.miter,
              VJoin.round => StrokeJoin.round,
              VJoin.bevel => StrokeJoin.bevel,
            };
          if (item.dash == null) {
            canvas.drawPath(path, paint);
          } else {
            _dashed(canvas, path, paint, item.dash!);
          }
        }
      case VText():
        final tp = TextPainter(
          text: TextSpan(
            text: item.text,
            style: TextStyle(
              letterSpacing:
                  item.letterSpacing == 0 ? null : item.letterSpacing,
              fontFamily: item.family ?? kAreoleFont,
              fontFamilyFallback:
                  item.family == null ? null : const [kAreoleFont],
              fontSize: item.fontSize,
              fontWeight: item.weight,
              fontStyle: item.italic ? FontStyle.italic : FontStyle.normal,
              color: item.color,
              decoration: TextDecoration.combine([
                if (item.underline) TextDecoration.underline,
                if (item.strikethrough) TextDecoration.lineThrough,
              ]),
              decorationColor: item.color,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final base = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
        tp.paint(canvas, item.origin - Offset(0, base));
        tp.dispose();
      case VImage():
        final img = images != null ? images[item] : SceneImages.instance[item];
        final rr = RRect.fromRectAndRadius(item.rect, Radius.circular(item.radius));
        if (img == null) {
          canvas.drawRRect(rr, Paint()..color = const Color(0x22009FE3));
        } else {
          canvas.save();
          canvas.clipRRect(rr);
          paintImage(
              canvas: canvas,
              rect: item.rect,
              image: img,
              fit: item.fit,
              opacity: item.opacity);
          canvas.restore();
        }
    }
  }
}

void _dashed(Canvas canvas, Path path, Paint paint, List<double> dash) {
  for (final m in path.computeMetrics()) {
    var d = 0.0;
    var i = 0;
    while (d < m.length) {
      final len = dash[i % dash.length];
      final on = i.isEven;
      final e = (d + len).clamp(0.0, m.length);
      if (on) {
        if (len < 0.5) {
          // Punkt (runde Kappe): kurzes Stück zeichnen.
          final t = m.getTangentForOffset(d);
          if (t != null) {
            canvas.drawCircle(t.position, paint.strokeWidth / 2,
                Paint()..color = paint.color);
          }
        } else {
          canvas.drawPath(m.extractPath(d, e), paint);
        }
      }
      d = e;
      i++;
    }
  }
}
