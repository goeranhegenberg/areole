// Dialoge rund um Dateiformate:
//  · Format-Wahl bei „Speichern unter" – alle schreibbaren Formate mit dem,
//    was in diesem Format verloren ginge („verlustfrei" bzw. „3 Termine, …").
//  · Verlust-Dialog vor dem Speichern in ein Format, das nicht alles trägt:
//    „Trotzdem speichern" · „Als .areole speichern" · „Abbrechen", dazu
//    „Für diese Datei nicht mehr fragen".

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../../format/formats.dart';

/// Ergebnis des Verlust-Dialogs.
typedef LossAnswer = ({SaveConfirmation choice, bool mute});

/// Fragt, ob trotz [losses] im Format [format] gespeichert werden soll.
Future<LossAnswer> showLossDialog(
  BuildContext context, {
  required String fileName,
  required MapFormat format,
  required MapFormat native,
  required List<FormatLoss> losses,
}) async {
  var mute = false;
  final choice = await showDialog<SaveConfirmation>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final p = ctx.palette;
        return AlertDialog(
          key: const Key('loss-dialog'),
          title: Text('Als ${format.name} speichern?'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '„$fileName" kann nicht alles aufnehmen, was die Map '
                  'enthält. Beim Speichern gehen verloren:',
                ),
                const SizedBox(height: 10),
                for (final l in losses)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.remove_circle_outline,
                            size: 16, color: p.warning),
                        const SizedBox(width: 8),
                        Expanded(child: Text(l.text)),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Als ${native.label} bleibt alles erhalten.',
                  style: TextStyle(color: p.textMuted),
                ),
                const SizedBox(height: 4),
                CheckboxListTile(
                  key: const Key('loss-mute'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  value: mute,
                  onChanged: (v) => setState(() => mute = v ?? false),
                  title: const Text('Für diese Datei nicht mehr fragen'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              key: const Key('loss-cancel'),
              onPressed: () => Navigator.pop(ctx, SaveConfirmation.cancel),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              key: const Key('loss-native'),
              onPressed: () =>
                  Navigator.pop(ctx, SaveConfirmation.saveAsNative),
              child: Text('Als .${native.extensions.first} speichern'),
            ),
            FilledButton(
              key: const Key('loss-save'),
              onPressed: () => Navigator.pop(ctx, SaveConfirmation.save),
              child: const Text('Trotzdem speichern'),
            ),
          ],
        );
      },
    ),
  );
  final c = choice ?? SaveConfirmation.cancel;
  return (choice: c, mute: mute && c == SaveConfirmation.save);
}

/// Rückfrage beim Beenden (Android-Zurück-Taste) für [doc], das nicht
/// automatisch gespeichert werden kann: neue, nie gespeicherte Map
/// ([format] null) oder Format mit [losses].
Future<ExitChoice> showExitDialog(
  BuildContext context, {
  required MapDocument doc,
  required MapFormat native,
  MapFormat? format,
  List<FormatLoss> losses = const [],
}) async {
  final choice = await showDialog<ExitChoice>(
    context: context,
    builder: (ctx) {
      final p = ctx.palette;
      return AlertDialog(
        key: const Key('exit-dialog'),
        title: Text('„${doc.title}" sichern?'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  format == null
                      ? 'Die Map wurde noch nie gespeichert. Beim Beenden geht '
                          'sie verloren.'
                      : 'Die Änderungen sind noch nicht gespeichert. '
                          '${format.name} kann nicht alles aufnehmen – '
                          'beim Speichern gingen verloren:',
                ),
                if (format != null) ...[
                  const SizedBox(height: 10),
                  for (final l in losses)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.remove_circle_outline,
                              size: 16, color: p.warning),
                          const SizedBox(width: 8),
                          Expanded(child: Text(l.text)),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Als ${native.label} bleibt alles erhalten.',
                  style: TextStyle(color: p.textMuted),
                ),
              ],
            ),
          ),
        ),
        actionsOverflowDirection: VerticalDirection.up,
        actions: [
          TextButton(
            key: const Key('exit-cancel'),
            onPressed: () => Navigator.pop(ctx, ExitChoice.cancel),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            key: const Key('exit-discard'),
            onPressed: () => Navigator.pop(ctx, ExitChoice.discard),
            child: const Text('Verwerfen'),
          ),
          if (format != null)
            TextButton(
              key: const Key('exit-format'),
              onPressed: () => Navigator.pop(ctx, ExitChoice.saveInFormat),
              child: Text('Trotzdem als .${format.extensions.first}'),
            ),
          FilledButton(
            key: const Key('exit-native'),
            onPressed: () => Navigator.pop(ctx, ExitChoice.saveNative),
            child: Text('Als .${native.extensions.first} sichern'),
          ),
        ],
      );
    },
  );
  return choice ?? ExitChoice.cancel;
}

/// Ergebnis der Format-Wahl: Endung (ohne Punkt) und ob Text-Formate die
/// Areole-Zusatzdaten als Kommentar mitschreiben.
typedef SaveFormatChoice = ({String extension, bool textExtras});

/// Format-Wahl für „Speichern unter": liefert Endung und Zusatzdaten-Schalter
/// oder null bei Abbruch. [lossesOf] berechnet die Verluste je Format für
/// [doc] (mit bzw. ohne Zusatzdaten). Für Formate mit abschaltbaren
/// Zusatzdaten (`MapFormat.hasTextExtras`: Mermaid, PlantUML) erscheint das
/// Häkchen „Areole-Zusatzdaten als Kommentar mitschreiben".
Future<SaveFormatChoice?> showSaveFormatDialog(
  BuildContext context, {
  required MapDocument doc,
  required List<MapFormat> formats,
  required String selected,
  required List<FormatLoss> Function(MapFormat format, bool textExtras)
      lossesOf,
  bool textExtras = true,
}) {
  var current = formats.firstWhere(
    (f) => f.extensions.first == selected,
    orElse: () => formats.first,
  );
  var extras = textExtras;
  final cache = <(String, bool), List<FormatLoss>>{};
  List<FormatLoss> lossesFor(MapFormat f) {
    final on = f.hasTextExtras ? extras : true;
    return cache[(f.id, on)] ??= lossesOf(f, on);
  }

  return showDialog<SaveFormatChoice>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final p = ctx.palette;
        return AlertDialog(
          key: const Key('save-format-dialog'),
          title: Text('„${doc.title}" speichern unter'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RadioGroup<String>(
                    groupValue: current.id,
                    onChanged: (id) => setState(() =>
                        current = formats.firstWhere((f) => f.id == id)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final f in formats)
                          Builder(builder: (_) {
                            final losses = lossesFor(f);
                            return RadioListTile<String>(
                              key: Key('save-format-${f.id}'),
                              value: f.id,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(f.label),
                              subtitle: Text(
                                losses.isEmpty
                                    ? 'Verlustfrei – alles bleibt erhalten'
                                    : 'Verliert: ${describeLosses(losses)}',
                                style: TextStyle(
                                  color: losses.isEmpty ? p.done : p.warning,
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                  if (current.hasTextExtras) ...[
                    const Divider(height: 16),
                    CheckboxListTile(
                      key: const Key('save-format-extras'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                      value: extras,
                      onChanged: (v) => setState(() => extras = v ?? true),
                      title: const Text(
                          'Areole-Zusatzdaten als Kommentar mitschreiben'),
                      subtitle: Text(
                        'Aufgaben, Symbole, Notizen … bleiben so beim '
                        'Wiederöffnen in Areole erhalten. Ohne: nur, was '
                        '${current.name} selbst zeigt.',
                        style: TextStyle(color: p.textMuted),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              key: const Key('save-format-ok'),
              onPressed: () => Navigator.pop(ctx, (
                extension: current.extensions.first,
                textExtras: current.hasTextExtras ? extras : true,
              )),
              child: const Text('Weiter …'),
            ),
          ],
        );
      },
    ),
  );
}

/// Antwort auf „Datei wurde außerhalb von Areole geändert".
enum SaveConflictChoice { overwrite, saveCopy, cancel }

/// Strg+S, aber [fileName] wurde seit dem Öffnen außerhalb von Areole
/// geändert (z. B. im Referenzprogramm gespeichert): überschreiben, als
/// Kopie [copyName] speichern oder abbrechen.
Future<SaveConflictChoice> showSaveConflictDialog(
  BuildContext context, {
  required String fileName,
  required String copyName,
}) async {
  final choice = await showDialog<SaveConflictChoice>(
    context: context,
    builder: (ctx) {
      final p = ctx.palette;
      return AlertDialog(
        key: const Key('conflict-dialog'),
        title: const Text('Datei wurde außerhalb geändert'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '„$fileName" wurde geändert, seit Areole sie geöffnet hat – '
                'zum Beispiel in einem anderen Programm. Beim Überschreiben '
                'gehen diese Änderungen verloren.',
              ),
              const SizedBox(height: 8),
              Text(
                'Als Kopie bleibt die geänderte Datei unberührt; Areole '
                'speichert dann als „$copyName".',
                style: TextStyle(color: p.textMuted),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('conflict-cancel'),
            onPressed: () => Navigator.pop(ctx, SaveConflictChoice.cancel),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            key: const Key('conflict-copy'),
            onPressed: () => Navigator.pop(ctx, SaveConflictChoice.saveCopy),
            child: const Text('Als Kopie speichern'),
          ),
          FilledButton(
            key: const Key('conflict-overwrite'),
            onPressed: () => Navigator.pop(ctx, SaveConflictChoice.overwrite),
            child: const Text('Überschreiben'),
          ),
        ],
      );
    },
  );
  return choice ?? SaveConflictChoice.cancel;
}
