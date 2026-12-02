// Marker für Aufgaben (Priorität 1–9, Fortschritt 0–100 %) und kleine
// Indikatoren (Notiz, Link, Anhang). Eigene Grafiken im Areole-Stil:
// Priorität als nummeriertes Polster, Fortschritt als Areolen-Ring.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tokens.dart';
import '../../render/vector/recording_canvas.dart' show paintText;

/// Kleine Hinweis-Symbole rechts vom Thementext.
/// Symbole rechts neben dem Zweig: Notiz, Link (bei mehreren Links
/// [links]), Anhang, Kommentar, Erinnerung, Beschriftung.
enum TopicIndicator {
  note,
  link,
  attachment,
  comment,
  links,
  reminder,
  label,
}

abstract final class TaskMarkers {
  /// Farbe der Priorität [p] (1 = wichtigste). Blau-Rampe nach INTSODE:
  /// je wichtiger, desto satter/dunkler.
  static Color priorityFill(int p, {bool dark = false}) {
    const ramp = <Color>[
      AreoleColors.ink,
      Color(0xFF0B6E99),
      AreoleColors.signal,
      Color(0xFF39B6EA),
      Color(0xFF6CC8EF),
      Color(0xFF94D6F3),
      Color(0xFFB4E2F6),
      Color(0xFFCDEBF8),
      Color(0xFFE2F4FD),
    ];
    final i = (p.clamp(1, 9)) - 1;
    if (dark && i == 0) return const Color(0xFFF1F4F6);
    return ramp[i];
  }

  static final Map<String, TextPainter> _digitCache = {};

  static TextPainter _digit(String text, Color color, double size) {
    final key = '$text|${color.toARGB32()}|${size.toStringAsFixed(1)}';
    return _digitCache.putIfAbsent(
      key,
      () => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: kAreoleFont,
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: kTabularFigures,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
  }

  /// Prioritätsmarker: abgerundetes Polster mit Ziffer.
  static void paintPriority(
    Canvas c,
    Rect r,
    int priority, {
    bool dark = false,
  }) {
    final fill = priorityFill(priority, dark: dark);
    final side = math.min(r.width, r.height);
    final box = Rect.fromCenter(center: r.center, width: side, height: side);
    final rr = RRect.fromRectAndRadius(box, Radius.circular(side * 0.32));
    c.drawRRect(rr, Paint()..color = fill);
    final onFill = fill.computeLuminance() > 0.45
        ? AreoleColors.ink
        : AreoleColors.white;
    final t = _digit('$priority', onFill, side * 0.62);
    paintText(
      c,
      t,
      Offset(box.center.dx - t.width / 2, box.center.dy - t.height / 2),
    );
  }

  /// Prioritätsfarben des klassischen Designs (aus den Referenz-Exporten
  /// gemessen: 1 rot, 2 hellblau, 3 grün, danach eigene Töne).
  static const _classicPriority = <Color>[
    Color(0xFFE10000),
    Color(0xFF00A6FF),
    Color(0xFF2EB100),
    Color(0xFFFF8A00),
    Color(0xFF9B3FC8),
    Color(0xFF00A99D),
    Color(0xFF8A6A3B),
    Color(0xFF5B6B7B),
    Color(0xFF8C8C8C),
  ];

  /// Aufroll-Symbol (aufgerollte Aufgabeninfo): Uhr mit grünem Pfeil nach
  /// oben – Termine und Fortschritt kommen aus den Unterzweigen.
  static void paintRollup(Canvas c, Rect r) {
    final side = math.min(r.width, r.height);
    final center = r.center.translate(-side * 0.08, -side * 0.04);
    final radius = side * 0.34;
    final stroke = math.max(1.0, side * 0.08);
    final line = Paint()
      ..color = const Color(0xFF6B7378)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    c.drawCircle(center, radius, Paint()..color = AreoleColors.white);
    c.drawCircle(center, radius, line);
    c.drawLine(center, center.translate(0, -radius * 0.62), line);
    c.drawLine(center, center.translate(radius * 0.5, radius * 0.18), line);
    // Pfeil nach oben unten rechts.
    final ax = r.center.dx + side * 0.3, top = r.center.dy + side * 0.02;
    final bottom = r.center.dy + side * 0.46;
    final green = Paint()
      ..color = const Color(0xFF2EB100)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    c.drawLine(Offset(ax, bottom), Offset(ax, top), green);
    c.drawPath(
      Path()
        ..moveTo(ax - side * 0.13, top + side * 0.13)
        ..lineTo(ax, top)
        ..lineTo(ax + side * 0.13, top + side * 0.13),
      green,
    );
  }

  /// Priorität im klassischen Design: fast eckiges Quadrat in kräftiger
  /// Farbe, dunklerer Rand, fette weiße Ziffer.
  static void paintPriorityClassic(Canvas c, Rect r, int priority) {
    final fill = _classicPriority[priority.clamp(1, 9) - 1];
    final side = math.min(r.width, r.height) * 0.92;
    final box = Rect.fromCenter(center: r.center, width: side, height: side);
    final rr = RRect.fromRectAndRadius(box, Radius.circular(side * 0.07));
    c.drawRRect(rr, Paint()..color = fill);
    c.drawRRect(
      rr.deflate(side * 0.03),
      Paint()
        ..color = Color.lerp(fill, const Color(0xFF000000), 0.12)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * 0.06,
    );
    final t = _digit('$priority', AreoleColors.white, side * 0.86);
    paintText(
      c,
      t,
      Offset(box.center.dx - t.width / 2, box.center.dy - t.height / 2),
    );
  }

  /// Fortschritt im klassischen Design: dünner blauer Ring mit hellem
  /// Innensaum, 25–75 % hellblaue Tortenstücke im Uhrzeigersinn ab 12 Uhr,
  /// 100 % grüner Kreis mit weißem Haken. [computed] (Rollup) zeichnet den
  /// Ring gestrichelt.
  static void paintProgressClassic(
    Canvas c,
    Rect r,
    int percent, {
    bool computed = false,
  }) {
    final side = math.min(r.width, r.height);
    final center = r.center;
    final radius = side * 0.455;
    if (percent >= 100) {
      c.drawCircle(center, radius, Paint()..color = const Color(0xFF2EB100));
      final check = Path()
        ..moveTo(center.dx - radius * 0.5, center.dy + radius * 0.02)
        ..lineTo(center.dx - radius * 0.12, center.dy + radius * 0.4)
        ..lineTo(center.dx + radius * 0.52, center.dy - radius * 0.3);
      c.drawPath(
        check,
        Paint()
          ..color = AreoleColors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.6, side * 0.19)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      return;
    }
    final stroke = side * 0.075;
    c.drawCircle(center, radius, Paint()..color = AreoleColors.white);
    if (percent > 0) {
      c.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * percent / 100,
        true,
        Paint()..color = const Color(0xFF4197FF),
      );
    } else {
      // Heller Innensaum des leeren Rings.
      c.drawCircle(
        center,
        radius - stroke * 1.4,
        Paint()
          ..color = const Color(0xFFA9CBF2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 0.9,
      );
    }
    final ring = Paint()
      ..color = const Color(0xFF2A79CD)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final ringR = radius - stroke / 2;
    if (computed) {
      const n = 10;
      for (var i = 0; i < n; i++) {
        c.drawArc(
          Rect.fromCircle(center: center, radius: ringR),
          -math.pi / 2 + i * 2 * math.pi / n + 0.14,
          2 * math.pi / n - 0.28,
          false,
          ring,
        );
      }
    } else {
      c.drawCircle(center, ringR, ring);
    }
  }

  /// Fortschritts-Ring. 0 % = leerer Ring, 100 % = gefülltes Polster mit Haken.
  /// [computed] = aus den Unterzweigen berechnet (Rollup): Spur als
  /// gestrichelter Kranz – wie die Stacheln einer Areole um den Ring.
  static void paintProgress(
    Canvas c,
    Rect r,
    int percent, {
    required Color track,
    required Color accent,
    required Color done,
    bool computed = false,
  }) {
    final side = math.min(r.width, r.height);
    final center = r.center;
    final radius = side / 2;
    final stroke = math.max(1.4, side * 0.14);
    if (percent >= 100) {
      c.drawCircle(center, radius, Paint()..color = done);
      final check = Path()
        ..moveTo(center.dx - radius * 0.45, center.dy + radius * 0.02)
        ..lineTo(center.dx - radius * 0.1, center.dy + radius * 0.36)
        ..lineTo(center.dx + radius * 0.5, center.dy - radius * 0.36);
      c.drawPath(
        check,
        Paint()
          ..color = AreoleColors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.4, side * 0.15)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      return;
    }
    final ringR = radius - stroke / 2;
    if (computed) {
      // Gestrichelte Spur: 12 kurze Segmente.
      final seg = Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      const n = 12;
      for (var i = 0; i < n; i++) {
        c.drawArc(
          Rect.fromCircle(center: center, radius: ringR),
          -math.pi / 2 + i * 2 * math.pi / n + 0.12,
          2 * math.pi / n - 0.24,
          false,
          seg,
        );
      }
    } else {
      c.drawCircle(
        center,
        ringR,
        Paint()
          ..color = track
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }
    if (percent > 0) {
      c.drawArc(
        Rect.fromCircle(center: center, radius: ringR),
        -math.pi / 2,
        2 * math.pi * percent / 100,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    } else {
      // Areolen-Punkt in der Mitte: „hier treibt noch etwas aus".
      c.drawCircle(center, stroke * 0.55, Paint()..color = track);
    }
  }

  /// Kleine Indikatoren (Notiz, Link, Anhang).
  static void paintIndicator(
    Canvas c,
    Rect r,
    TopicIndicator kind,
    Color color,
  ) {
    final s = math.min(r.width, r.height) / 12;
    c.save();
    c.translate(r.center.dx - 6 * s, r.center.dy - 6 * s);
    c.scale(s);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (kind) {
      case TopicIndicator.note:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 1, 8, 10),
            const Radius.circular(1.6),
          ),
          p,
        );
        c.drawLine(const Offset(4, 4), const Offset(8, 4), p);
        c.drawLine(const Offset(4, 6), const Offset(8, 6), p);
        c.drawLine(const Offset(4, 8), const Offset(6.5, 8), p);
      case TopicIndicator.link:
        c.save();
        c.translate(6, 6);
        c.rotate(-math.pi / 4);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-5.4, -1.8, 5.8, 3.6),
            const Radius.circular(1.8),
          ),
          p,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-0.4, -1.8, 5.8, 3.6),
            const Radius.circular(1.8),
          ),
          p,
        );
        c.restore();
      case TopicIndicator.attachment:
        final clip = Path()
          ..moveTo(8.4, 4.0)
          ..lineTo(8.4, 8.6)
          ..cubicTo(8.4, 10.4, 7.2, 11.2, 6.0, 11.2)
          ..cubicTo(4.8, 11.2, 3.6, 10.4, 3.6, 8.6)
          ..lineTo(3.6, 3.0)
          ..cubicTo(3.6, 1.8, 4.4, 1.0, 5.4, 1.0)
          ..cubicTo(6.4, 1.0, 7.2, 1.8, 7.2, 3.0)
          ..lineTo(7.2, 8.2)
          ..cubicTo(7.2, 8.9, 6.6, 9.3, 6.0, 9.3)
          ..cubicTo(5.4, 9.3, 4.8, 8.9, 4.8, 8.2)
          ..lineTo(4.8, 4.0);
        c.drawPath(clip, p);
      case TopicIndicator.links:
        // Zwei Glieder übereinander: mehrere Links.
        for (final dy in const [-2.2, 2.2]) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(1.5, 4.2 + dy, 9, 3.6),
              const Radius.circular(1.8),
            ),
            p,
          );
        }
      case TopicIndicator.reminder:
        c.drawCircle(const Offset(6, 6.6), 4.2, p);
        c.drawLine(const Offset(6, 6.6), const Offset(6, 4.2), p);
        c.drawLine(const Offset(6, 6.6), const Offset(7.8, 7.6), p);
        c.drawLine(const Offset(2.2, 2.4), const Offset(3.6, 1.2), p);
        c.drawLine(const Offset(9.8, 2.4), const Offset(8.4, 1.2), p);
      case TopicIndicator.label:
        final tag = Path()
          ..moveTo(1.2, 3)
          ..lineTo(7.8, 3)
          ..lineTo(10.8, 6)
          ..lineTo(7.8, 9)
          ..lineTo(1.2, 9)
          ..close();
        c.drawPath(tag, p);
        c.drawCircle(const Offset(7.6, 6), 0.9, p);
      case TopicIndicator.comment:
        // Sprechblase mit zwei Zeilen.
        final bubble = Path()
          ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(1.2, 1.6, 9.6, 6.8), const Radius.circular(2.4)))
          ..moveTo(3.4, 8.2)
          ..lineTo(2.6, 10.8)
          ..lineTo(5.8, 8.4);
        c.drawPath(bubble, p);
        c.drawLine(const Offset(3.6, 4.2), const Offset(8.4, 4.2), p);
        c.drawLine(const Offset(3.6, 6.0), const Offset(7.0, 6.0), p);
    }
    c.restore();
  }
}

/// Widget-Varianten für UI-Listen (Seitenleiste, Menüs).
class PriorityMarkerView extends StatelessWidget {
  const PriorityMarkerView(this.priority, {super.key, this.size = 16});
  final int priority;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      size: Size.square(size),
      painter: _FnPainter(
        (c, s) =>
            TaskMarkers.paintPriority(c, Offset.zero & s, priority, dark: dark),
        'p$priority$dark',
      ),
    );
  }
}

class ProgressMarkerView extends StatelessWidget {
  const ProgressMarkerView(
    this.percent, {
    super.key,
    this.size = 16,
    this.computed = false,
  });
  final int percent;
  final double size;
  final bool computed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      size: Size.square(size),
      painter: _FnPainter(
        (c, s) => TaskMarkers.paintProgress(
          c,
          Offset.zero & s,
          percent,
          track: dark ? AreoleColors.inkLine : AreoleColors.line,
          accent: AreoleColors.signal,
          done: AreoleColors.done,
          computed: computed,
        ),
        'g$percent$dark$computed',
      ),
    );
  }
}

class _FnPainter extends CustomPainter {
  _FnPainter(this.fn, this.key);
  final void Function(Canvas, Size) fn;
  final String key;

  @override
  void paint(Canvas canvas, Size size) => fn(canvas, size);

  @override
  bool shouldRepaint(_FnPainter old) => old.key != key;
}
