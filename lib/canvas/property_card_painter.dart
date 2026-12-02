// Zeichnet die Eigenschaften-Tabelle unter dem Zweigtext (Referenz:
// Zweigeigenschaften als Tabelle am Zweig) in Areole-Optik: helle Karte mit
// feiner Linie in Astfarbe, Namen gedämpft links, Werte tabellarisch rechts.
// Berechnete Werte (Formeln) sind fett und tragen ein kleines „ƒ".

import 'package:flutter/painting.dart';

import '../design/areole_theme.dart';
import '../design/tokens.dart';
import '../layout/property_card.dart';
import '../layout/text_measurer.dart';
import '../model/mind_map.dart';
import 'map_painter.dart';
import '../render/vector/recording_canvas.dart' show paintText;

const _nameStyle = TopicTextStyle(fontSize: propertyCardFontSize, height: 1.45);
const _valueStyle = TopicTextStyle(
  fontSize: propertyCardFontSize,
  weight: FontWeight.w600,
  height: 1.45,
);

/// Zeichnet die Tabelle für [topic] in [rect] (Map-Koordinaten).
void paintPropertyCard(
  Canvas canvas,
  Rect rect,
  Topic topic, {
  required double nameWidth,
  required AreolePalette palette,
  required Color branch,
  required TextPainterCache texts,
}) {
  final p = palette;
  final lines = propertyCardLines(topic);
  if (lines.isEmpty) return;
  final rr = RRect.fromRectAndRadius(rect, const Radius.circular(6));
  canvas.drawRRect(
    rr,
    Paint()
      ..color = p.isDark
          ? AreoleColors.inkHigh.withValues(alpha: 0.92)
          : AreoleColors.white.withValues(alpha: 0.94),
  );
  final line = branch.withValues(alpha: p.isDark ? 0.55 : 0.4);
  canvas.drawRRect(
    rr,
    Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
  // Spaltentrenner wie die Tabelle der Referenz, nur feiner.
  final split = rect.left + propertyCardPadH + nameWidth + propertyCardColGap / 2;
  canvas.drawLine(
    Offset(split, rect.top + 3),
    Offset(split, rect.bottom - 3),
    Paint()
      ..color = line.withValues(alpha: 0.5)
      ..strokeWidth = 1,
  );
  var y = rect.top + propertyCardPadV;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    if (i > 0) {
      canvas.drawLine(
        Offset(rect.left + 4, y),
        Offset(rect.right - 4, y),
        Paint()
          ..color = line.withValues(alpha: 0.28)
          ..strokeWidth = 1,
      );
    }
    final name = texts.get(l.name, _nameStyle.toTextStyle(p.textMuted), 240);
    paintText(canvas, name, Offset(rect.left + propertyCardPadH, y));
    final valueStyle = (l.computed ? _valueStyle : _nameStyle)
        .toTextStyle(l.computed ? p.text : p.textBody)
        .copyWith(fontFeatures: kTabularFigures);
    final value = texts.get(l.value, valueStyle, 240);
    final vx = rect.right - propertyCardPadH - value.width;
    paintText(canvas, value, Offset(vx, y));
    if (l.computed) {
      final fx = texts.get(
        'ƒ',
        _nameStyle.toTextStyle(p.accent).copyWith(
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600,
        ),
        40,
      );
      paintText(canvas, fx, Offset(vx - propertyCardFxW + 1, y));
    }
    y += propertyCardLineH;
  }
}
