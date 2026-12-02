// Optionen des Markdown-Exports im Export-Dialog, inkl. „Für KI"
// (vollständig und verlustarm, siehe lib/format/markdown/ai_markdown.dart).

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../format/markdown/ai_markdown.dart';
import 'dialog_frame.dart';
import 'map_exporter.dart';

List<Widget> markdownExportOptions(
  BuildContext context,
  ExportOptions o,
  void Function(VoidCallback change) set,
) {
  final muted = TextStyle(fontSize: 12.5, color: context.palette.textMuted, height: 1.4);
  return [
    OptionSection(title: 'Inhalt', children: [
      SwitchRow(
        key: const ValueKey('export.markdownForAi'),
        label: 'Für KI (vollständig)',
        subtitle: 'Termine, Ressourcen, Symbole als Text, Links, Eigenschaften, '
            'Beziehungen – lässt sich wieder importieren',
        value: o.markdownForAi,
        onChanged: (v) => set(() => o.markdownForAi = v),
      ),
      if (!o.markdownForAi)
        Text('Alle Zweige als Gliederung mit Haken, Symbolen und Notizen.', style: muted),
    ]),
    if (o.markdownForAi) ...[
      OptionSection(title: 'Gliederung', children: [
        ChoiceRow<AiMarkdownHierarchy>(
          values: AiMarkdownHierarchy.values,
          selected: o.markdownHierarchy,
          label: (h) => switch (h) {
            AiMarkdownHierarchy.list => 'Liste',
            AiMarkdownHierarchy.mainHeadings => 'Hauptzweige',
            AiMarkdownHierarchy.headings => 'Überschriften',
          },
          onChanged: (h) => set(() => o.markdownHierarchy = h),
        ),
      ]),
      OptionSection(title: 'Zweig-IDs', children: [
        SwitchRow(
          key: const ValueKey('export.markdownIds'),
          label: 'IDs als Kommentar',
          subtitle: '<!-- id:… --> – damit eine KI Änderungen gezielt zurückspielen kann',
          value: o.markdownIds,
          onChanged: (v) => set(() => o.markdownIds = v),
        ),
      ]),
    ],
  ];
}
