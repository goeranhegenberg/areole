// Startbildschirm: Neue Map, Öffnen, Beispiel, zuletzt geöffnet, Vorlagen.

import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/brand_mark.dart';
import '../../design/tokens.dart';
import 'commands.dart';
import 'core_commands.dart';
import 'workspace.dart';

class StartScreen extends StatelessWidget {
  const StartScreen({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final ws = ctx.workspace;
    final narrow = MediaQuery.sizeOf(context).width < 600;

    final actions = [
      _ActionCard(
        key: const Key('start-new'),
        icon: Icons.add_rounded,
        title: 'Neue Map',
        subtitle: 'Leeres Hauptthema',
        primary: true,
        onTap: ws.newMap,
      ),
      _ActionCard(
        key: const Key('start-open'),
        icon: Icons.folder_open_rounded,
        title: 'Öffnen …',
        subtitle: 'Mindmap öffnen (.mmap, OPML, Markdown …)',
        onTap: () => openFileDialog(ws),
      ),
      _ActionCard(
        key: const Key('start-sample'),
        icon: Icons.luggage_outlined,
        title: 'Beispiel',
        subtitle: 'Packliste Winter Schweden',
        onTap: ws.openSample,
      ),
      for (final f in ws.quickFolders)
        _ActionCard(
          key: Key('start-folder-${f.label}'),
          icon: Icons.folder_special_outlined,
          title: f.label,
          subtitle: f.subtitle ?? f.path,
          onTap: () => openFileDialog(ws, initialDirectory: f.path),
        ),
    ];

    return Container(
      color: p.canvas,
      child: CustomPaint(
        painter: _DotGrid(p.gridDot),
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: narrow ? 18 : 32,
              vertical: narrow ? 24 : 48,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AreoleMark(size: narrow ? 40 : 52),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Areole', style: t.displaySmall),
                            const SizedBox(height: 2),
                            Text(
                              'Mindmaps, die austreiben.',
                              style: t.bodyLarge?.copyWith(color: p.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: narrow ? 24 : 36),
                  if (narrow)
                    Column(
                      children: [
                        for (final a in actions)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: a,
                          ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        for (var i = 0; i < actions.length; i++) ...[
                          if (i > 0) const SizedBox(width: 14),
                          Expanded(child: actions[i]),
                        ],
                      ],
                    ),
                  SizedBox(height: narrow ? 28 : 40),
                  _SectionTitle('Zuletzt geöffnet'),
                  const SizedBox(height: 10),
                  ListenableBuilder(
                    listenable: ws.recent,
                    builder: (context, _) {
                      final paths = ws.recent.paths;
                      if (paths.isEmpty) {
                        return _Card(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 18,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.history_rounded,
                                  size: 18,
                                  color: p.textMuted,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Noch keine Dateien geöffnet. Geöffnete und gespeicherte Maps erscheinen hier.',
                                    style: t.bodyMedium?.copyWith(
                                      color: p.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      return _Card(
                        child: Column(
                          children: [
                            for (var i = 0; i < paths.length; i++) ...[
                              if (i > 0)
                                Divider(
                                  height: 1,
                                  color: p.chromeLine,
                                  indent: 52,
                                ),
                              _RecentRow(
                                path: paths[i],
                                onTap: () => ws.openPath(paths[i]),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                  SizedBox(height: narrow ? 28 : 40),
                  Row(
                    children: [
                      _SectionTitle('Vorlagen'),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(
                            AreoleRadius.pill,
                          ),
                        ),
                        child: Text(
                          'bald',
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: p.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, c) {
                      final cols = c.maxWidth < 520 ? 2 : 4;
                      const gap = 12.0;
                      final w = (c.maxWidth - gap * (cols - 1)) / cols;
                      const templates = [
                        ('Packliste', 'Aus alter Reise neu', 0),
                        ('Projektplan', 'Phasen & Aufgaben', 1),
                        ('Brainstorming', 'Freie Ideen-Map', 2),
                        ('Besprechung', 'Agenda & Beschlüsse', 3),
                      ];
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final (name, sub, seed) in templates)
                            SizedBox(
                              width: w,
                              child: _TemplateCard(
                                name: name,
                                subtitle: sub,
                                seed: seed,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 11,
      letterSpacing: 1,
      fontWeight: FontWeight.w600,
      color: context.palette.textMuted,
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.chrome,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        border: Border.all(color: p.chromeLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = primary ? AreoleColors.white : p.text;
    return Material(
      color: primary ? AreoleColors.signal : p.chrome,
      borderRadius: BorderRadius.circular(AreoleRadius.l),
      child: InkWell(
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        onTap: onTap,
        child: Container(
          height: 92,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            border: primary ? null : Border.all(color: p.chromeLine),
            boxShadow: primary
                ? [
                    BoxShadow(
                      color: AreoleColors.signal.withValues(alpha: 0.28),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: primary
                      ? Colors.white.withValues(alpha: 0.18)
                      : p.accentSoft,
                  borderRadius: BorderRadius.circular(AreoleRadius.m + 2),
                ),
                child: Icon(
                  icon,
                  color: primary ? AreoleColors.white : p.accent,
                  size: 21,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 12.5,
                        color: primary
                            ? Colors.white.withValues(alpha: 0.82)
                            : p.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.path, required this.onTap});
  final String path;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final name = path.split(RegExp(r'[\\/]')).last;
    final dir =
        RecentFiles.describeLocation?.call(path) ??
        path.substring(0, math.max(0, path.length - name.length));
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            const AreoleMark(size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.replaceAll(RegExp(r'\.mmap$'), ''),
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: p.text,
                    ),
                  ),
                  Text(
                    dir,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 11.5,
                      color: p.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.textMuted, size: 18),
          ],
        ),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.name,
    required this.subtitle,
    required this.seed,
  });
  final String name;
  final String subtitle;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.chrome,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        border: Border.all(color: p.chromeLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 84, child: CustomPaint(painter: _MiniMap(p, seed))),
          Divider(height: 1, color: p.chromeLine),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 11.5,
                    color: p.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kleine abstrakte Map als Vorlagen-Vorschau.
class _MiniMap extends CustomPainter {
  _MiniMap(this.p, this.seed);
  final AreolePalette p;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed * 7 + 3);
    final c = Offset(size.width / 2, size.height / 2);
    final branches = 4 + seed % 3;
    for (var i = 0; i < branches; i++) {
      final right = i < (branches + 1) ~/ 2;
      final k = right ? i : i - (branches + 1) ~/ 2;
      final n = right ? (branches + 1) ~/ 2 : branches ~/ 2;
      final y = size.height * (0.2 + 0.6 * (n == 1 ? 0.5 : k / (n - 1)));
      final x = c.dx + (right ? 1 : -1) * size.width * 0.28;
      final color = p.branch(i);
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..cubicTo((c.dx + x) / 2, c.dy, (c.dx + x) / 2, y, x, y);
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      final w = 18.0 + rnd.nextInt(14);
      final r = Rect.fromCenter(
        center: Offset(x + (right ? w / 2 : -w / 2), y),
        width: w,
        height: 8,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(4)),
        Paint()..color = color.withValues(alpha: 0.22),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: 34, height: 14),
        const Radius.circular(7),
      ),
      Paint()..color = p.centralFill,
    );
  }

  @override
  bool shouldRepaint(_MiniMap old) => old.p != p || old.seed != seed;
}

class _DotGrid extends CustomPainter {
  _DotGrid(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final pts = <Offset>[];
    for (var y = 12.0; y < size.height; y += 24) {
      for (var x = 12.0; x < size.width; x += 24) {
        pts.add(Offset(x, y));
      }
    }
    canvas.drawPoints(PointMode.points, pts, paint);
  }

  @override
  bool shouldRepaint(_DotGrid old) => old.color != color;
}
