// Umrisse der Konzept-Map- und Flussdiagramm-Formen der Referenz 17
// (`SubTopicShape`/`LabelFloatingTopicShape`: Octagon, Circle, Diamond,
// Data, Database, PredefinedProcess, Document). Eigene Zeichnung, gleiche
// Bedeutung wie die Flussdiagramm-Symbole nach DIN 66001/ISO 5807.

import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../model/mind_map.dart';

/// Umriss einer Flussdiagramm-Form in [r]; null = keine solche Form.
Path? flowShapePath(Rect r, TopicShape shape) {
  switch (shape) {
    case TopicShape.octagon:
      final i = math.min(r.width, r.height) * 0.22;
      return Path()
        ..moveTo(r.left + i, r.top)
        ..lineTo(r.right - i, r.top)
        ..lineTo(r.right, r.top + i)
        ..lineTo(r.right, r.bottom - i)
        ..lineTo(r.right - i, r.bottom)
        ..lineTo(r.left + i, r.bottom)
        ..lineTo(r.left, r.bottom - i)
        ..lineTo(r.left, r.top + i)
        ..close();
    case TopicShape.circle:
      return Path()..addOval(r);
    case TopicShape.diamond:
      return Path()
        ..moveTo(r.center.dx, r.top)
        ..lineTo(r.right, r.center.dy)
        ..lineTo(r.center.dx, r.bottom)
        ..lineTo(r.left, r.center.dy)
        ..close();
    case TopicShape.data:
      // Referenz: leicht schräges Parallelogramm.
      final s = math.min(r.height * 0.25, r.width * 0.12);
      return Path()
        ..moveTo(r.left + s, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right - s, r.bottom)
        ..lineTo(r.left, r.bottom)
        ..close();
    case TopicShape.database:
      // Referenz: liegender Zylinder, Deckel rechts sichtbar.
      final e = math.min(r.width * 0.2, r.height * 0.32);
      final left = Rect.fromLTWH(r.left, r.top, 2 * e, r.height);
      final right = Rect.fromLTWH(r.right - 2 * e, r.top, 2 * e, r.height);
      return Path()
        ..moveTo(r.left + e, r.top)
        ..lineTo(r.right - e, r.top)
        ..arcTo(right, -math.pi / 2, math.pi, false)
        ..lineTo(r.left + e, r.bottom)
        ..arcTo(left, math.pi / 2, math.pi, false)
        ..close()
        // Deckel rechts (vordere Kante).
        ..moveTo(r.right - e, r.top)
        ..arcTo(right, -math.pi / 2, -math.pi, false);
    case TopicShape.predefinedProcess:
      final s = math.min(r.width * 0.08, 10.0);
      return Path()
        ..addRect(r)
        ..moveTo(r.left + s, r.top)
        ..lineTo(r.left + s, r.bottom)
        ..moveTo(r.right - s, r.top)
        ..lineTo(r.right - s, r.bottom);
    case TopicShape.document:
      final w = math.min(r.height * 0.18, 9.0);
      return Path()
        ..moveTo(r.left, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right, r.bottom - w)
        ..cubicTo(r.right - r.width * 0.25, r.bottom - 3 * w,
            r.left + r.width * 0.45, r.bottom + w, r.left, r.bottom - w * 0.4)
        ..close();
    case TopicShape.rectangle:
    case TopicShape.roundedRectangle:
    case TopicShape.line:
    case TopicShape.ellipse:
    case TopicShape.capsule:
    case TopicShape.hexagon:
    case TopicShape.none:
    case TopicShape.inherit:
      return null;
  }
}

/// Zusätzlicher Innenabstand, damit der Text in Raute, Kreis, Achteck,
/// Daten und Datenbank innerhalb der Form bleibt (Map-Pixel).
EdgeInsets flowShapeInsets(TopicShape shape, Size text) => switch (shape) {
      TopicShape.diamond => EdgeInsets.symmetric(
          horizontal: text.width * 0.5 + 6, vertical: text.height * 0.5 + 4),
      // Kreis um das Textrechteck (Durchmesser = Diagonale + Rand).
      TopicShape.circle => () {
          // Zwischen Inkreis und Umkreis des Texts (wie die Referenz: der
          // Text darf die Kreislinie knapp berühren).
          final d = (math.sqrt(text.width * text.width +
                          text.height * text.height) +
                      math.max(text.width, text.height)) /
                  2 +
              6;
          return EdgeInsets.symmetric(
              horizontal: (d - text.width) / 2, vertical: (d - text.height) / 2);
        }(),
      TopicShape.octagon => const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      TopicShape.data => const EdgeInsets.symmetric(horizontal: 8),
      TopicShape.database => EdgeInsets.only(
          left: 6, right: math.min(text.height * 0.64, text.width * 0.4) + 4),
      TopicShape.predefinedProcess =>
          const EdgeInsets.symmetric(horizontal: 10),
      TopicShape.document => const EdgeInsets.only(bottom: 6),
      TopicShape.rectangle ||
      TopicShape.roundedRectangle ||
      TopicShape.line ||
      TopicShape.ellipse ||
      TopicShape.capsule ||
      TopicShape.hexagon ||
      TopicShape.none ||
      TopicShape.inherit =>
        EdgeInsets.zero,
    };
