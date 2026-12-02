// Galerie der Map-Designs (Referenz: Entwurf → Map-Design ▾) mit
// Vorschau je Design. Klick weist das Design der ganzen Map zu.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../canvas/map_design.dart';
import '../../canvas/structure_paint.dart';
import '../../design/areole_sheet.dart';
import '../../design/areole_theme.dart';
import '../../design/platform_keys.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import 'format_ops.dart';

/// Designs, die für [map] zur Wahl stehen; „Klassisch (Datei)" zeigt das
/// Design der Datei, solange kein Areole-Design zugewiesen ist.
List<MapDesign> designChoices(MindMap map) {
  final areole = MapDesigns.byId(map.designId);
  final fromFile = areole == null || areole.isClassic;
  return [
    for (final d in MapDesigns.builtIn)
      if (d.id == classicDesignId && fromFile)
        classicDesignFor(map.style)
      else
        d,
  ];
}

/// Öffnet die Galerie als Dialog (Desktop) bzw. Bottom-Sheet (Handy).
Future<void> showDesignGallery(BuildContext context, MapDocument doc) async {
  final narrow = MediaQuery.sizeOf(context).width < 600;
  final body = DesignGallery(doc: doc, onPicked: () => Navigator.pop(context));
  if (narrow) {
    await showAreoleSheet<void>(
      context: context,
      showDragHandle: false,
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: body,
      ),
    );
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(padding: const EdgeInsets.all(22), child: body),
      ),
    ),
  );
}

class DesignGallery extends StatelessWidget {
  const DesignGallery({super.key, required this.doc, this.onPicked});
  final MapDocument doc;
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final current = resolveDesign(doc.map).id;
    final choices = designChoices(doc.map);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Map-Design', style: t.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Gilt für die ganze Map. Einzeln formatierte Zweige behalten ihr '
          'Format – vorher „Formatierung löschen" (${keysText('Strg+Leertaste')}).',
          style: t.bodySmall?.copyWith(color: p.textMuted),
        ),
        const SizedBox(height: 16),
        Flexible(
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final d in choices)
                  DesignTile(
                    design: d,
                    selected: d.id == current,
                    onTap: () {
                      applyDesign(doc, d);
                      onPicked?.call();
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Kachel mit Vorschau, Name und Beschreibung.
class DesignTile extends StatelessWidget {
  const DesignTile({
    super.key,
    required this.design,
    required this.selected,
    required this.onTap,
    this.width = 168,
  });

  final MapDesign design;
  final bool selected;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Map-Design ${design.name}',
      child: Material(
        color: p.chrome,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        child: InkWell(
          borderRadius: BorderRadius.circular(AreoleRadius.l),
          onTap: onTap,
          child: Container(
            width: width,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AreoleRadius.l),
              border: Border.all(
                color: selected ? p.accent : p.chromeLine,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AreoleRadius.m),
                  child: SizedBox(
                    height: width * 0.56,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: DesignPreviewPainter(design, dark: p.isDark),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        design.name,
                        style: t.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(Icons.check_circle_rounded,
                          size: 18, color: p.accent),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  design.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: p.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Schematische Mini-Map in den Farben, Formen und Linien eines Designs.
class DesignPreviewPainter extends CustomPainter {
  DesignPreviewPainter(this.design, {required this.dark});
  final MapDesign design;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final c = design.colors(dark);
    Color adapt(Color x) => x;
    canvas.drawRect(Offset.zero & size, Paint()..color = c.canvas);
    if (design.grid) {
      final dot = Paint()..color = c.gridDot;
      for (var y = 6.0; y < size.height; y += 12) {
        for (var x = 6.0; x < size.width; x += 12) {
          canvas.drawCircle(Offset(x, y), 0.8, dot);
        }
      }
    }
    final s = size.width / 220;
    final center = Offset(size.width / 2, size.height / 2);
    final cw = 54 * s, ch = 22 * s;
    final centralRect = Rect.fromCenter(center: center, width: cw, height: ch);

    // Umrandung um den rechten unteren Ast.
    final bRect = Rect.fromLTWH(
      center.dx + 30 * s,
      center.dy + 14 * s,
      78 * s,
      40 * s,
    );
    final bPath = Path()
      ..addRRect(RRect.fromRectAndRadius(bRect, Radius.circular(10 * s)));
    canvas.drawPath(bPath, Paint()..color = c.boundaryFill);
    strokeDashed(
      canvas,
      bPath,
      Paint()
        ..color = c.boundaryLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
      design.id == MapDesigns.intsode.id ? LineDash.roundDot : LineDash.solid,
    );

    final mains = <(Offset, bool, int)>[
      (Offset(center.dx + 52 * s, center.dy - 26 * s), true, 0),
      (Offset(center.dx + 52 * s, center.dy + 26 * s), true, 1),
      (Offset(center.dx - 52 * s, center.dy + 26 * s), false, 2),
      (Offset(center.dx - 52 * s, center.dy - 26 * s), false, 3),
    ];
    for (final (pos, right, i) in mains) {
      final branch = c.main?.line ?? c.branchShades[i % c.branchShades.length];
      final mw = 38 * s, mh = 14 * s;
      final r = Rect.fromCenter(center: pos, width: mw, height: mh);
      final from = Offset(
        right ? centralRect.right - 6 * s : centralRect.left + 6 * s,
        center.dy,
      );
      final to = Offset(right ? r.left : r.right, r.center.dy);
      _line(canvas, from, to, branch, 2.4 * s, organicStart: 4 * s);
      // Unterzweige.
      for (var k = -1; k <= 1; k += 2) {
        final subLine = c.sub?.line ?? branch;
        final sp = Offset(
          right ? r.right + 22 * s : r.left - 22 * s,
          r.center.dy + k * 9 * s,
        );
        final sr = Rect.fromCenter(center: sp, width: 20 * s, height: 7 * s);
        _line(
          canvas,
          Offset(right ? r.right : r.left, r.center.dy),
          Offset(right ? sr.left : sr.right, sr.bottom),
          subLine,
          1.1 * s,
        );
        final subBoxed = design.layout.sub != null &&
            design.layout.sub != TopicShape.line &&
            design.layout.sub != TopicShape.none;
        if (subBoxed) {
          final rr = RRect.fromRectAndRadius(sr, Radius.circular(2 * s));
          canvas.drawRRect(rr, Paint()..color = c.sub?.fill ?? c.topicFill);
          canvas.drawRRect(
            rr,
            Paint()
              ..color = subLine
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8,
          );
        } else {
          canvas.drawLine(
            sr.bottomLeft,
            sr.bottomRight,
            Paint()
              ..color = subLine
              ..strokeWidth = 1 * s,
          );
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(sr.left + 3 * s, sr.top + 1.5 * s, sr.width * 0.6,
                2.2 * s),
            Radius.circular(1 * s),
          ),
          Paint()..color = (c.sub?.text ?? c.subTopicText).withValues(alpha: 0.55),
        );
      }
      final fill = c.main?.fill ??
          Color.alphaBlend(
            branch.withValues(alpha: dark ? 0.16 : 0.09),
            dark ? c.topicFill : const Color(0xFFFFFFFF),
          );
      final shape = _shapePath(r, design.layout.main, design.mainRadius * s * 0.6);
      canvas.drawPath(shape, Paint()..color = adapt(fill));
      canvas.drawPath(
        shape,
        Paint()
          ..color = branch
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: r.center, width: mw * 0.55, height: 3 * s),
          Radius.circular(1.5 * s),
        ),
        Paint()..color = (c.main?.text ?? c.topicText).withValues(alpha: 0.7),
      );
    }

    // Hauptthema.
    final central =
        _shapePath(centralRect, design.layout.central, design.centralRadius * s * 0.6);
    canvas.drawShadow(central, const Color(0x55101820), 2, false);
    canvas.drawPath(central, Paint()..color = c.central?.fill ?? c.centralFill);
    if (c.central?.line != null) {
      canvas.drawPath(
        central,
        Paint()
          ..color = c.central!.line!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: cw * 0.5, height: 3.6 * s),
        Radius.circular(1.8 * s),
      ),
      Paint()..color = c.central?.text ?? c.centralText,
    );

    // Anmerkung + Verbindung.
    final callout = Rect.fromLTWH(
      center.dx - 32 * s,
      center.dy - 52 * s,
      34 * s,
      12 * s,
    );
    final cr = RRect.fromRectAndRadius(callout, Radius.circular(4 * s));
    canvas.drawRRect(cr, Paint()..color = c.callout?.fill ?? c.calloutFill);
    canvas.drawRRect(
      cr,
      Paint()
        ..color = c.callout?.line ?? c.relationship.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final a = mains[3].$1 + Offset(0, -8 * s);
    final b = mains[0].$1 + Offset(0, -8 * s);
    final rel = Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(a.dx + 20 * s, a.dy - 30 * s, b.dx - 20 * s, b.dy - 30 * s,
          b.dx, b.dy);
    strokeDashed(
      canvas,
      rel,
      Paint()
        ..color = c.relationship
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
      design.relationshipDash,
    );
  }

  void _line(Canvas canvas, Offset from, Offset to, Color color, double w,
      {double? organicStart}) {
    if (design.rendering == BranchRendering.organic) {
      final dx = to.dx - from.dx;
      final path = Path()
        ..moveTo(from.dx, from.dy - (organicStart ?? w) / 2)
        ..cubicTo(from.dx + dx * 0.55, from.dy - (organicStart ?? w) / 2,
            to.dx - dx * 0.45, to.dy - w / 4, to.dx, to.dy - w / 4)
        ..lineTo(to.dx, to.dy + w / 4)
        ..cubicTo(to.dx - dx * 0.45, to.dy + w / 4, from.dx + dx * 0.55,
            from.dy + (organicStart ?? w) / 2, from.dx,
            from.dy + (organicStart ?? w) / 2)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
      return;
    }
    paintBranchLine(canvas, design.branchLine, from, to, color,
        width: math.max(1, w * 0.55));
  }

  Path _shapePath(Rect r, TopicShape? shape, double radius) => switch (shape) {
        TopicShape.ellipse => Path()..addOval(r),
        TopicShape.capsule => Path()
          ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2))),
        TopicShape.rectangle => Path()..addRect(r),
        _ => Path()
          ..addRRect(RRect.fromRectAndRadius(
              r, Radius.circular(math.min(radius, r.height / 2)))),
      };

  @override
  bool shouldRepaint(DesignPreviewPainter old) =>
      old.design != design || old.dark != dark;
}

/// Kleine Plakette „Design: Name" (für das Format-Register).
class DesignBadge extends StatelessWidget {
  const DesignBadge({super.key, required this.design, required this.onTap});
  final MapDesign design;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(AreoleRadius.l),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: p.chromeRaised,
          borderRadius: BorderRadius.circular(AreoleRadius.l),
          border: Border.all(color: p.chromeLine),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AreoleRadius.s),
              child: SizedBox(
                width: 72,
                height: 42,
                child: CustomPaint(
                  painter: DesignPreviewPainter(design, dark: p.isDark),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    design.name,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    'Map-Design ändern …',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 12,
                      color: p.accent,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.textMuted),
          ],
        ),
      ),
    );
  }
}
