// Symbole des klassischen Map-Designs (Optik des Referenzprogramms, eigene
// Vektor-Nachzeichnungen): Link/Notiz/Anhang rechts neben der Form,
// Überfällig-Symbol (Kalender mit Warndreieck) vor dem Text und die
// Strich-Symbole der Aufgabeninfo (Kalender, Person).
//
// Alle Symbole sind auf ein Raster von 16 × 16 (bzw. 13 × 13 für die
// Aufgabeninfo) gezeichnet und werden auf das Zielrechteck skaliert.

import 'dart:math' as math;
import 'dart:ui';

import '../../layout/task_card.dart' show TaskCardKind;
import 'task_markers.dart' show TopicIndicator;

/// Art eines Links (bestimmt das Symbol).
enum ClassicLinkKind { web, topic, file, mail }

/// Art des Links von [url] (Zweig in dieser Map, Mail, Web, Datei).
ClassicLinkKind classicLinkKind(String? url) {
  final u = (url ?? '').trim().toLowerCase();
  if (u.startsWith('#') || u.contains('#xpointer')) {
    return ClassicLinkKind.topic;
  }
  if (u.startsWith('mailto:')) return ClassicLinkKind.mail;
  if (u.startsWith('http:') ||
      u.startsWith('https:') ||
      u.startsWith('www.') ||
      u.startsWith('ftp:')) {
    return ClassicLinkKind.web;
  }
  return ClassicLinkKind.file;
}

void _inBox(Canvas c, Rect r, double grid, void Function(Canvas c) draw) {
  final s = math.min(r.width, r.height) / grid;
  c.save();
  c.translate(r.center.dx - grid / 2 * s, r.center.dy - grid / 2 * s);
  c.scale(s);
  draw(c);
  c.restore();
}

Paint _stroke(Color color, double w) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

Paint _fill(Color color) => Paint()..color = color;

/// Notiz-, Link- oder Anhang-Symbol rechts neben der Form.
void paintClassicIndicator(
  Canvas canvas,
  Rect r,
  TopicIndicator kind, {
  String? url,
}) {
  _inBox(canvas, r, 16, (c) {
    switch (kind) {
      case TopicIndicator.note:
        _note(c);
      case TopicIndicator.attachment:
        _paperclip(c);
      case TopicIndicator.links:
        _multiLink(c);
      case TopicIndicator.reminder:
        _alarmClock(c);
      case TopicIndicator.label:
        _labelTag(c);
      case TopicIndicator.comment:
        _commentBubble(c);
      case TopicIndicator.link:
        switch (classicLinkKind(url)) {
          case ClassicLinkKind.web:
            _globe(c);
          case ClassicLinkKind.topic:
            _topicLink(c);
          case ClassicLinkKind.mail:
            _envelope(c);
          case ClassicLinkKind.file:
            _page(c, lines: false);
        }
    }
  });
}

/// Mehrere Links: blaue Kette mit Auswahlpfeil (Referenz: Link-Symbol mit
/// Aufklappliste).
void _multiLink(Canvas c) {
  const blue = Color(0xFF2F7FD0);
  final ring = _stroke(blue, 1.7);
  c.save();
  c.translate(6.2, 6.6);
  c.rotate(-math.pi / 6);
  for (final x in const [-3.4, 0.6]) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, -1.9, 5.6, 3.8),
        const Radius.circular(1.9),
      ),
      ring,
    );
  }
  c.restore();
  c.drawPath(
    Path()
      ..moveTo(10.2, 12.0)
      ..lineTo(15.2, 12.0)
      ..lineTo(12.7, 14.8)
      ..close(),
    _fill(const Color(0xFF2A2A2A)),
  );
}

/// Erinnerung: Wecker (weißes Zifferblatt, roter Rand).
void _alarmClock(Canvas c) {
  const red = Color(0xFFC8402E);
  c.drawCircle(const Offset(8, 8.8), 5.6, _fill(const Color(0xFFFFFFFF)));
  c.drawCircle(const Offset(8, 8.8), 5.6, _stroke(red, 1.3));
  final bell = _fill(red);
  c.drawCircle(const Offset(3.4, 3.4), 2.0, bell);
  c.drawCircle(const Offset(12.6, 3.4), 2.0, bell);
  final hand = _stroke(const Color(0xFF2A2A2A), 1.1);
  c.drawLine(const Offset(8, 8.8), const Offset(8, 5.6), hand);
  c.drawLine(const Offset(8, 8.8), const Offset(10.4, 10.0), hand);
}

/// Beschriftung: gelbes Anhänger-Etikett (wie die Referenz rechts am Zweig).
void _labelTag(Canvas c) {
  final tag = Path()
    ..moveTo(1.5, 4.5)
    ..lineTo(10.5, 4.5)
    ..lineTo(14.5, 8.0)
    ..lineTo(10.5, 11.5)
    ..lineTo(1.5, 11.5)
    ..close();
  c.drawPath(tag, _fill(const Color(0xFFFFD34D)));
  c.drawPath(tag, _stroke(const Color(0xFF9A7B12), 1));
  c.drawCircle(const Offset(10.6, 8.0), 1.2, _fill(const Color(0xFFFFFFFF)));
  c.drawCircle(const Offset(10.6, 8.0), 1.2, _stroke(const Color(0xFF9A7B12), 0.8));
  final l = _stroke(const Color(0xFF9A7B12), 0.9)..strokeCap = StrokeCap.butt;
  c.drawLine(const Offset(3.5, 8.0), const Offset(8.0, 8.0), l);
}

/// Blatt mit Eselsohr (Umriss grau, weiß gefüllt).
Path _sheet() => Path()
  ..moveTo(2.5, 1.5)
  ..lineTo(9.5, 1.5)
  ..lineTo(12.5, 4.5)
  ..lineTo(12.5, 14.5)
  ..lineTo(2.5, 14.5)
  ..close();

void _page(Canvas c, {required bool lines}) {
  final sheet = _sheet();
  c.drawPath(sheet, _fill(const Color(0xFFFFFFFF)));
  c.drawPath(sheet, _stroke(const Color(0xFF4A4A4A), 1));
  c.drawPath(
    Path()
      ..moveTo(9.5, 1.5)
      ..lineTo(9.5, 4.5)
      ..lineTo(12.5, 4.5),
    _stroke(const Color(0xFF4A4A4A), 0.9),
  );
  if (!lines) return;
  final l = _stroke(const Color(0xFF8A8A8A), 1)..strokeCap = StrokeCap.butt;
  for (final (y, x2) in const [(5.5, 8.5), (7.5, 10.5), (9.5, 10.5), (11.5, 8.0)]) {
    c.drawLine(Offset(4.5, y), Offset(x2, y), l);
  }
}

/// Notiz: beschriebenes Blatt mit blauem Stift.
void _note(Canvas c) {
  _page(c, lines: true);
  // Stift schräg unten rechts.
  c.save();
  c.translate(12.2, 11.4);
  c.rotate(-math.pi / 4);
  final body = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-4.6, -1.15, 7.4, 2.3),
    const Radius.circular(0.5),
  );
  c.drawRRect(body, _fill(const Color(0xFF3E7BD0)));
  c.drawRRect(body, _stroke(const Color(0xFF24528F), 0.6));
  c.drawPath(
    Path()
      ..moveTo(-4.6, -1.15)
      ..lineTo(-6.6, 0)
      ..lineTo(-4.6, 1.15)
      ..close(),
    _fill(const Color(0xFF2A2A2A)),
  );
  c.restore();
}

/// Kommentar: blaue Sprechblase mit zwei Zeilen (Referenz 17, Register
/// „Überprüfen").
void _commentBubble(Canvas c) {
  final bubble = Path()
    ..addRRect(RRect.fromRectAndRadius(
        const Rect.fromLTWH(1.5, 2.0, 13.0, 9.5), const Radius.circular(4.5)))
    ..moveTo(4.5, 11.0)
    ..lineTo(3.0, 14.5)
    ..lineTo(7.5, 11.2)
    ..close();
  c.drawPath(bubble, _fill(const Color(0xFFFFFFFF)));
  c.drawPath(bubble, _stroke(const Color(0xFF3B6CB4), 1.3));
  final l = _stroke(const Color(0xFF3B6CB4), 1.2);
  c.drawLine(const Offset(5.0, 5.5), const Offset(11.0, 5.5), l);
  c.drawLine(const Offset(5.0, 8.0), const Offset(11.0, 8.0), l);
}

/// Anhang: senkrechte Büroklammer (grauer Doppelstrich).
void _paperclip(Canvas c) {
  final clip = Path()
    ..moveTo(10.2, 5.0)
    ..lineTo(10.2, 11.6)
    ..cubicTo(10.2, 13.6, 9.2, 14.6, 7.8, 14.6)
    ..cubicTo(6.4, 14.6, 5.4, 13.6, 5.4, 11.6)
    ..lineTo(5.4, 3.6)
    ..cubicTo(5.4, 2.2, 6.2, 1.4, 7.4, 1.4)
    ..cubicTo(8.6, 1.4, 9.4, 2.2, 9.4, 3.6)
    ..lineTo(9.4, 11.0)
    ..cubicTo(9.4, 11.9, 8.8, 12.4, 8.0, 12.4)
    ..cubicTo(7.2, 12.4, 6.6, 11.9, 6.6, 11.0)
    ..lineTo(6.6, 5.0);
  c.drawPath(clip, _stroke(const Color(0xFFB4B4B4), 2.0));
  c.drawPath(clip, _stroke(const Color(0xFF6A6A6A), 0.9));
}

/// Web-Link: Erdkugel.
void _globe(Canvas c) {
  const o = Offset(8, 8);
  c.drawCircle(o, 6.4, _fill(const Color(0xFFDDEBFB)));
  final line = _stroke(const Color(0xFF3473C4), 0.9);
  c.drawCircle(o, 6.4, _stroke(const Color(0xFF2B62A8), 1));
  c.drawOval(Rect.fromCenter(center: o, width: 6, height: 12.8), line);
  c.drawLine(const Offset(1.6, 8), const Offset(14.4, 8), line);
  c.drawLine(const Offset(8, 1.6), const Offset(8, 14.4), line);
  c.drawLine(const Offset(2.6, 4.8), const Offset(13.4, 4.8), line);
  c.drawLine(const Offset(2.6, 11.2), const Offset(13.4, 11.2), line);
}

/// Link zu einem Zweig: kleine Form mit Pfeil.
void _topicLink(Canvas c) {
  final box = RRect.fromRectAndRadius(
    const Rect.fromLTWH(1.5, 5.0, 8.5, 6.0),
    const Radius.circular(1.6),
  );
  c.drawRRect(box, _fill(const Color(0xFFEEF4FA)));
  c.drawRRect(box, _stroke(const Color(0xFF3170AF), 1));
  final arrow = _stroke(const Color(0xFF2A2A2A), 1.2);
  c.drawLine(const Offset(8.5, 8), const Offset(14.2, 8), arrow);
  c.drawPath(
    Path()
      ..moveTo(12.0, 5.6)
      ..lineTo(14.4, 8)
      ..lineTo(12.0, 10.4),
    arrow,
  );
}

/// Mail-Link: Briefumschlag.
void _envelope(Canvas c) {
  const r = Rect.fromLTWH(1.5, 3.5, 13, 9);
  c.drawRect(r, _fill(const Color(0xFFFFFFFF)));
  final line = _stroke(const Color(0xFF4A4A4A), 1);
  c.drawRect(r, line);
  c.drawPath(
    Path()
      ..moveTo(1.5, 3.5)
      ..lineTo(8, 9)
      ..lineTo(14.5, 3.5),
    line,
  );
}

/// Termin-Hinweis: Kalenderblatt mit Warndreieck (vor dem Text), gelb =
/// heute fällig, rot ([late]) = überfällig.
void paintClassicOverdue(Canvas canvas, Rect r, {bool late = false}) {
  _inBox(canvas, r, 16, (c) {
    const page = Rect.fromLTWH(1.5, 1.5, 11, 11);
    c.drawRect(page, _fill(const Color(0xFFFFFFFF)));
    c.drawRect(page, _stroke(const Color(0xFF6E9AD6), 1));
    c.drawRect(const Rect.fromLTWH(2.6, 2.6, 8.8, 2.4),
        _fill(const Color(0xFFFF8A3D)));
    final dot = _fill(const Color(0xFFA9C2EA));
    for (var y = 0; y < 3; y++) {
      for (var x = 0; x < 4; x++) {
        c.drawRect(Rect.fromLTWH(3.0 + x * 2.2, 6.0 + y * 2.0, 1.2, 1.1), dot);
      }
    }
    c.drawRect(const Rect.fromLTWH(3.6, 8.0, 2.4, 2.2),
        _fill(const Color(0xFF4CA64C)));
    final tri = Path()
      ..moveTo(11.6, 7.4)
      ..lineTo(15.4, 14.6)
      ..lineTo(7.8, 14.6)
      ..close();
    c.drawPath(
        tri, _fill(late ? const Color(0xFFE0302A) : const Color(0xFFFFD84A)));
    c.drawPath(
        tri,
        _stroke(late ? const Color(0xFF9E1712) : const Color(0xFFB9821E), 1));
    final ink = late ? const Color(0xFFFFFFFF) : const Color(0xFF7A5210);
    c.drawLine(const Offset(11.6, 10.0), const Offset(11.6, 12.2),
        _stroke(ink, 1));
    c.drawCircle(const Offset(11.6, 13.5), 0.45, _fill(ink));
  });
}

/// Strich-Symbol einer Zeile der Aufgabeninfo (Kalender, Person …).
void paintClassicTaskKindIcon(
  Canvas canvas,
  Rect r,
  TaskCardKind kind,
  Color color,
) {
  _inBox(canvas, r, 13, (c) {
    final line = _stroke(color, 0.9);
    switch (kind) {
      case TaskCardKind.dates:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(0.7, 1.9, 12.3, 11.9),
            const Radius.circular(0.9),
          ),
          line,
        );
        c.drawLine(const Offset(0.7, 3.5), const Offset(12.3, 3.5), line);
        c.drawLine(const Offset(3.4, 0.6), const Offset(3.4, 2.8), line);
        c.drawLine(const Offset(9.6, 0.6), const Offset(9.6, 2.8), line);
      case TaskCardKind.resources:
        // Büste: Kopf geht in die Schultern über, ein Umriss.
        c.drawPath(
          Path()
            ..moveTo(1.0, 12.2)
            ..lineTo(12.0, 12.2)
            ..cubicTo(12.0, 10.0, 11.0, 9.2, 8.6, 8.6)
            ..lineTo(8.6, 7.6)
            ..cubicTo(9.6, 6.8, 9.8, 5.6, 9.8, 4.4)
            ..cubicTo(9.8, 2.2, 8.4, 0.8, 6.5, 0.8)
            ..cubicTo(4.6, 0.8, 3.2, 2.2, 3.2, 4.4)
            ..cubicTo(3.2, 5.6, 3.4, 6.8, 4.4, 7.6)
            ..lineTo(4.4, 8.6)
            ..cubicTo(2.0, 9.2, 1.0, 10.0, 1.0, 12.2)
            ..close(),
          line,
        );
      case TaskCardKind.duration:
      case TaskCardKind.effort:
        c.drawCircle(const Offset(6.5, 6.8), 5.0, line);
        c.drawLine(const Offset(6.5, 6.8), const Offset(6.5, 3.6), line);
        c.drawLine(const Offset(6.5, 6.8), const Offset(8.8, 8.0), line);
      case TaskCardKind.milestone:
        c.drawPath(
          Path()
            ..moveTo(6.5, 1.0)
            ..lineTo(12.0, 6.5)
            ..lineTo(6.5, 12.0)
            ..lineTo(1.0, 6.5)
            ..close(),
          line,
        );
    }
  });
}
