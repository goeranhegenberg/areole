// Optionen des Export-Dialogs für Bild-Dateitypen, PowerPoint, Excel,
// Projektdateien, HTML-Vorlagen und Pack & Go – Begriffe wie die
// Export-Einstellungen der Referenz.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import 'dialog_frame.dart';
import 'map_exporter.dart';
import 'xlsx_export.dart';

typedef ExportOptionChange = void Function(VoidCallback change);

TextStyle _muted(BuildContext c) =>
    TextStyle(fontSize: 12.5, color: c.palette.textMuted, height: 1.4);

/// Dateityp innerhalb einer Gruppe (Bild: PNG/JPEG/BMP/GIF/EMF, Project:
/// XML/MPX). [onFormat] wechselt das Format des Dialogs.
Widget formatTypeChoice(ExportFormat current, ValueChanged<ExportFormat> onFormat) =>
    OptionSection(title: 'Dateityp', children: [
      ChoiceRow<ExportFormat>(
        values: current.siblings,
        selected: current,
        label: (f) => f.extension.toUpperCase(),
        onChanged: onFormat,
      ),
    ]);

List<Widget> imageTypeOptions(BuildContext context, ExportFormat f, ExportOptions o, ExportOptionChange set) => [
      if (f == ExportFormat.jpeg)
        OptionSection(title: 'Qualität', children: [
          ChoiceRow<int>(
            values: const [70, 85, 90, 100],
            selected: o.jpegQuality,
            label: (v) => '$v %',
            onChanged: (v) => set(() => o.jpegQuality = v),
          ),
        ]),
      if (f == ExportFormat.emf)
        OptionSection(title: 'Hinweis', children: [
          Text(
              'Vektorbild für Word, PowerPoint und Visio unter Windows: Linien und '
              'Texte bleiben scharf und bearbeitbar. Durchsichtige Flächen gibt es in EMF nicht.',
              style: _muted(context)),
        ]),
      if (f == ExportFormat.bmp || f == ExportFormat.jpeg)
        OptionSection(title: 'Hinweis', children: [
          Text('${f.extension.toUpperCase()} kennt keine Transparenz – der Hintergrund wird gefüllt.',
              style: _muted(context)),
        ]),
    ];

List<Widget> pptxOptions(BuildContext context, ExportOptions o, ExportOptionChange set) => [
      OptionSection(title: 'Folien', hint: 'Zweige bis zu dieser Ebene bekommen eine eigene Folie (1 = Hauptzweige).', children: [
        ChoiceRow<int>(
          values: const [1, 2, 3],
          selected: o.pptxSlideDepth,
          label: (v) => v == 1 ? '1 Ebene' : '$v Ebenen',
          onChanged: (v) => set(() => o.pptxSlideDepth = v),
        ),
      ]),
      OptionSection(title: 'Aufzählung', hint: 'So viele Ebenen unter dem Folienzweig.', children: [
        ChoiceRow<int>(
          values: const [1, 2, 3],
          selected: o.pptxBulletDepth,
          label: (v) => v == 1 ? '1 Ebene' : '$v Ebenen',
          onChanged: (v) => set(() => o.pptxBulletDepth = v),
        ),
      ]),
      OptionSection(title: 'Inhalt', children: [
        SwitchRow(
            key: const ValueKey('export.pptx.overview'),
            label: 'Map-Übersicht',
            subtitle: 'Folie mit der ganzen Map als Grafik',
            value: o.pptxMapOverview,
            onChanged: (v) => set(() => o.pptxMapOverview = v)),
        SwitchRow(
            label: 'Zweig-Grafik',
            subtitle: 'neben der Aufzählung den Zweig als Map',
            value: o.pptxBranchImages,
            onChanged: (v) => set(() => o.pptxBranchImages = v)),
        SwitchRow(
            label: 'Notizen als Sprechernotizen',
            value: o.pptxSpeakerNotes,
            onChanged: (v) => set(() => o.pptxSpeakerNotes = v)),
        SwitchRow(
            label: 'Markierungen',
            subtitle: 'Kästchen für den Fortschritt, Priorität, Symbole und Tags als Text',
            value: o.includeMarkers,
            onChanged: (v) => set(() => o.includeMarkers = v)),
        SwitchRow(
            label: 'Foliennummer',
            value: o.pptxSlideNumbers,
            onChanged: (v) => set(() => o.pptxSlideNumbers = v)),
      ]),
    ];

List<Widget> xlsxOptions(BuildContext context, ExportOptions o, ExportOptionChange set) => [
      OptionSection(title: 'Layout', hint: o.xlsxLayout.hint, children: [
        ChoiceRow<XlsxLayout>(
          values: XlsxLayout.values,
          selected: o.xlsxLayout,
          label: (v) => v.label,
          onChanged: (v) => set(() => o.xlsxLayout = v),
        ),
      ]),
      OptionSection(title: 'Inhalt', children: [
        SwitchRow(
            label: 'Kopfzeilen einschließen',
            value: o.xlsxHeader,
            onChanged: (v) => set(() => o.xlsxHeader = v)),
        SwitchRow(
            label: 'Aufgabeninfo einschließen',
            subtitle: 'Priorität, Fortschritt, Termine, Dauer, Ressourcen',
            value: o.xlsxTaskInfo,
            onChanged: (v) => set(() => o.xlsxTaskInfo = v)),
        SwitchRow(
            label: 'Zweigeigenschaften miteinbeziehen',
            value: o.xlsxProperties,
            onChanged: (v) => set(() => o.xlsxProperties = v)),
        SwitchRow(
            label: 'Freie Anmerkungen einschließen',
            value: o.xlsxFloating,
            onChanged: (v) => set(() => o.xlsxFloating = v)),
        SwitchRow(
            label: 'Symbole und Tags',
            value: o.includeMarkers,
            onChanged: (v) => set(() => o.includeMarkers = v)),
        SwitchRow(
            label: 'Notizen',
            value: o.includeNotes,
            onChanged: (v) => set(() => o.includeNotes = v)),
      ]),
      OptionSection(title: 'Format', children: [
        Text('Datum, Prozent und Zahlen als echte Excel-Werte – sortier- und rechenbar.',
            style: _muted(context)),
      ]),
    ];

List<Widget> projectOptions(BuildContext context, ExportFormat f, ExportOptions o, ExportOptionChange set) => [
      OptionSection(title: 'Zu exportierende Aufgaben', children: [
        SwitchRow(
            label: 'Nur Zweige mit Aufgabeninfos',
            subtitle: 'und die Zweige darüber als Sammelvorgänge',
            value: o.projectOnlyTasks,
            onChanged: (v) => set(() => o.projectOnlyTasks = v)),
        SwitchRow(
            label: 'Fertige Aufgaben (100 %) überspringen',
            value: o.projectSkipDone,
            onChanged: (v) => set(() => o.projectSkipDone = v)),
        SwitchRow(
            label: 'Hauptthema einbeziehen',
            subtitle: 'als oberster Sammelvorgang',
            value: o.projectIncludeRoot,
            onChanged: (v) => set(() => o.projectIncludeRoot = v)),
      ]),
      OptionSection(title: 'Hinweis', children: [
        Text(
            f == ExportFormat.mpx
                ? 'MPX lesen Project 98 und viele Planungsprogramme. Abhängigkeiten werden '
                    'Vorgänger, Priorität 1–9 wird „Höchste" … „Niedrigste".'
                : 'Project-XML öffnet Project ab 2003 direkt (Datei → Öffnen). Termine bleiben als '
                    '„Anfang nicht früher als", Abhängigkeiten werden Vorgänger.',
            style: _muted(context)),
      ]),
    ];

List<Widget> htmlTemplateOptions(BuildContext context, ExportOptions o, ExportOptionChange set) => [
      OptionSection(title: 'Vorlage', hint: o.htmlTemplate.hint, children: [
        ChoiceRow<HtmlTemplate>(
          values: HtmlTemplate.values,
          selected: o.htmlTemplate,
          label: (v) => v.label,
          onChanged: (v) => set(() => o.htmlTemplate = v),
        ),
      ]),
    ];

List<Widget> packOptions(BuildContext context, ExportOptions o, ExportOptionChange set, String? mapPath) => [
      OptionSection(title: 'Paket', children: [
        _TextOption(
          key: const ValueKey('export.pack.password'),
          label: 'Kennwort (optional)',
          hint: 'AES-256 – öffnet mit 7-Zip oder WinZip',
          value: o.packPassword,
          obscure: true,
          onChanged: (v) => set(() => o.packPassword = v),
        ),
        _TextOption(
          label: 'Kommentar (optional)',
          value: o.packComment,
          onChanged: (v) => set(() => o.packComment = v),
        ),
      ]),
      if (mapPath == null)
        OptionSection(title: 'Hinweis', children: [
          Text(
              'Die Map ist noch nicht gespeichert: relative Links lassen sich nicht auflösen, '
              'eingepackt werden nur Dateien mit vollständigem Pfad.',
              style: _muted(context)),
        ]),
    ];

class _TextOption extends StatefulWidget {
  const _TextOption({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.obscure = false,
  });
  final String label;
  final String value;
  final String? hint;
  final bool obscure;
  final ValueChanged<String> onChanged;

  @override
  State<_TextOption> createState() => _TextOptionState();
}

class _TextOptionState extends State<_TextOption> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LabeledField(
        label: widget.label,
        controller: _c,
        hint: widget.hint,
        onChanged: widget.onChanged,
        keyboardType: widget.obscure ? TextInputType.visiblePassword : TextInputType.text,
        obscureText: widget.obscure,
      );
}
