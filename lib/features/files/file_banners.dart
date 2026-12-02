// Dezente Hinweis-Banner über der Map-Fläche:
//  · Lock einer anderen Anwendung (Referenz) – nur Hinweis, nie blockierend.
//  · Datei wurde außerhalb von Areole geändert – „Neu laden" anbieten.
//  · Hinweise des Formats beim Öffnen (`MapFormat.openNotes`): was die Datei
//    trägt, Areole erhält, aber nicht anzeigt – ausblendbar.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/workspace.dart';
import 'map_file_service.dart';

/// Banner für [tab] oder null.
Widget? fileBannerFor(
  BuildContext context,
  OpenMap tab,
  MapFileService service,
  Future<void> Function(OpenMap tab) reload,
) {
  final path = tab.document.path;
  if (path == null) return null;
  return ListenableBuilder(
    listenable: service,
    builder: (context, _) {
      final children = <Widget>[];
      if (service.changedOutside(path)) {
        children.add(
          FileBanner(
            key: const Key('banner-changed'),
            icon: Icons.sync_problem_rounded,
            warning: true,
            message: tab.document.dirty
                ? 'Die Datei wurde außerhalb von Areole geändert. Neu laden '
                      'verwirft deine ungespeicherten Änderungen.'
                : 'Die Datei wurde außerhalb von Areole geändert.',
            actions: [
              ('Ignorieren', () => service.ignoreChange(path)),
              ('Neu laden', () => reload(tab)),
            ],
          ),
        );
      }
      final lock = service.lockNotice(path);
      if (lock != null) {
        final user = lock.userName.isEmpty
            ? ''
            : ' (Benutzer ${lock.userName})';
        children.add(
          FileBanner(
            key: const Key('banner-lock'),
            icon: Icons.lock_clock_outlined,
            message:
                'Diese Datei ist evtl. in einem anderen Programm geöffnet$user – '
                'Änderungen können sich überschreiben.',
            actions: [('Ausblenden', () => service.dismissLock(path))],
          ),
        );
      }
      final notes = service.openNotesFor(path);
      if (notes.isNotEmpty) {
        final format = service.formatOf(path);
        children.add(
          FileBanner(
            key: const Key('banner-open-notes'),
            icon: Icons.info_outline_rounded,
            message: '${format == null ? 'Datei' : format.name}: '
                '${notes.join(' · ')}.',
            actions: [('Ausblenden', () => service.dismissOpenNotes(path))],
          ),
        );
      }
      if (children.isEmpty) return const SizedBox.shrink();
      return Column(mainAxisSize: MainAxisSize.min, children: children);
    },
  );
}

/// Schmale Hinweiszeile im INTSODE-Stil.
class FileBanner extends StatelessWidget {
  const FileBanner({
    super.key,
    required this.icon,
    required this.message,
    this.actions = const [],
    this.warning = false,
  });

  final IconData icon;
  final String message;
  final List<(String, VoidCallback)> actions;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = warning ? p.warning : p.accent;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final text = Text(
      message,
      style: TextStyle(
        fontFamily: kAreoleFont,
        fontSize: 13,
        height: 1.35,
        color: p.textBody,
      ),
    );
    final buttons = [
      for (final (label, onTap) in actions)
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: tone,
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Text(label),
        ),
    ];
    return Material(
      color: Color.alphaBlend(tone.withValues(alpha: 0.10), p.chrome),
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: tone, width: 3),
            bottom: BorderSide(color: p.chromeLine),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 18, color: tone),
                      const SizedBox(width: 10),
                      Expanded(child: text),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(children: buttons),
                  ),
                ],
              )
            : Row(
                children: [
                  Icon(icon, size: 18, color: tone),
                  const SizedBox(width: 10),
                  Expanded(child: text),
                  ...buttons,
                ],
              ),
      ),
    );
  }
}
