// Zeichnet die Aufgabeninfo-Karte unter dem Zweigtext (Termine, Dauer,
// Aufwand, Ressourcen, Meilenstein) – „Aufgabeninfo am Zweig" der Referenz in
// Areole-Optik: helle Karte, feine Linie in Astfarbe, kleine Strich-Symbole.
// Überfällige Termine erscheinen in Hinweis-Orange.

import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../design/areole_theme.dart';
import '../design/tokens.dart';
import '../layout/task_card.dart';
import '../model/mind_map.dart';
import 'map_painter.dart';
import '../render/vector/recording_canvas.dart' show paintText;

/// Zeichnet die Karte für [task] in [rect] (Map-Koordinaten).
void paintTaskCard(
  Canvas canvas,
  Rect rect,
  TaskInfo task, {
  required AreolePalette palette,
  required Color branch,
  required TextPainterCache texts,
  DateTime? today,
  List<TaskCardLine>? lines,
}) {
  final p = palette;
  lines ??= taskCardLines(task, today ?? DateTime.now());
  if (lines.isEmpty) return;
  final overdue = lines.any((l) => l.overdue);
  final rr = RRect.fromRectAndRadius(rect, const Radius.circular(6));
  canvas.drawRRect(
    rr,
    Paint()
      ..color = p.isDark
          ? AreoleColors.inkHigh.withValues(alpha: 0.92)
          : AreoleColors.white.withValues(alpha: 0.94),
  );
  canvas.drawRRect(
    rr,
    Paint()
      ..color = overdue
          ? p.warning.withValues(alpha: 0.85)
          : branch.withValues(alpha: p.isDark ? 0.55 : 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
  var y = rect.top + taskCardPadV;
  for (final l in lines) {
    final color = l.overdue ? p.warning : p.textBody;
    final iconColor = l.overdue ? p.warning : p.textMuted;
    final iconRect = Rect.fromLTWH(
      rect.left + taskCardPadH,
      y + (taskCardLineH - taskCardIcon) / 2,
      taskCardIcon,
      taskCardIcon,
    );
    paintTaskKindIcon(canvas, iconRect, l.kind, iconColor);
    final tp = texts.get(
      l.text,
      TextStyle(
        fontFamily: kAreoleFont,
        fontSize: taskCardFontSize,
        height: 1.3,
        // Gleiche Typografie wie bei der Messung im Layout.
        color: color,
        leadingDistribution: TextLeadingDistribution.even,
      ),
      400,
    );
    paintText(
      canvas,
      tp,
      Offset(rect.left + taskCardPadH + taskCardIcon + taskCardGap, y),
    );
    y += taskCardLineH;
  }
}

/// Strich-Symbol einer Kartenzeile (Termin, Dauer, Aufwand, Ressourcen,
/// Meilenstein) in [r].
void paintTaskKindIcon(Canvas c, Rect r, TaskCardKind kind, Color color) {
  final s = math.min(r.width, r.height) / 10;
  c.save();
  c.translate(r.left, r.top);
  c.scale(s);
  final line = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.1
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final fill = Paint()..color = color;
  switch (kind) {
    case TaskCardKind.dates:
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0.8, 1.6, 8.4, 7.6),
          const Radius.circular(1.4),
        ),
        line,
      );
      c.drawLine(const Offset(0.8, 4.2), const Offset(9.2, 4.2), line);
      c.drawLine(const Offset(3.2, 0.6), const Offset(3.2, 2.4), line);
      c.drawLine(const Offset(6.8, 0.6), const Offset(6.8, 2.4), line);
    case TaskCardKind.duration:
    case TaskCardKind.effort:
      c.drawCircle(const Offset(5, 5.4), 4.0, line);
      c.drawLine(const Offset(5, 5.4), const Offset(5, 3.0), line);
      c.drawLine(const Offset(5, 5.4), const Offset(6.8, 6.4), line);
      if (kind == TaskCardKind.effort) {
        c.drawLine(const Offset(4.0, 0.6), const Offset(6.0, 0.6), line);
      }
    case TaskCardKind.resources:
      c.drawCircle(const Offset(5, 3.0), 2.0, line);
      c.drawPath(
        Path()
          ..moveTo(1.0, 9.4)
          ..cubicTo(1.0, 6.6, 2.8, 5.8, 5, 5.8)
          ..cubicTo(7.2, 5.8, 9.0, 6.6, 9.0, 9.4),
        line,
      );
    case TaskCardKind.milestone:
      c.drawPath(
        Path()
          ..moveTo(5, 0.6)
          ..lineTo(9.4, 5)
          ..lineTo(5, 9.4)
          ..lineTo(0.6, 5)
          ..close(),
        fill,
      );
  }
  c.restore();
}
