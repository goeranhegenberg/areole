// Gemeinsame Bausteine der Dialoge für Export, Drucken, Vorlagen und
// Vergleich: Abschnitte, Schalter- und Auswahlzeilen im INTSODE-Stil und
// Speichern mit Dialog. Der Rahmen selbst liegt in `design/dialog_frame.dart`
// (hier weitergereicht).

import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';

export '../../design/dialog_frame.dart';

/// Überschrift eines Optionsblocks.
class OptionSection extends StatelessWidget {
  const OptionSection({super.key, required this.title, required this.children, this.hint});
  final String title;
  final String? hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AreoleSpace.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title.toUpperCase(),
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w600,
                color: p.textMuted,
              )),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(hint!,
                  style: TextStyle(fontSize: 12, color: p.textMuted, height: 1.3)),
            ),
          const SizedBox(height: AreoleSpace.s),
          ...children,
        ],
      ),
    );
  }
}

/// Schalter mit Beschriftung (ganze Zeile klickbar).
class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.label, required this.value, required this.onChanged, this.subtitle});
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(AreoleRadius.m),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 13.5, color: p.textBody)),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(fontSize: 11.5, color: p.textMuted)),
              ],
            ),
          ),
          Transform.scale(
            scale: 0.8,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ]),
      ),
    );
  }
}

/// Auswahl aus wenigen Werten als Segmente.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    this.title,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AreoleSpace.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(title!, style: TextStyle(fontSize: 12.5, color: p.textMuted)),
            ),
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: p.chromeRaised,
              borderRadius: BorderRadius.circular(AreoleRadius.m),
              border: Border.all(color: p.chromeLine),
            ),
            child: Row(children: [
              for (final v in values)
                Expanded(
                  child: _Segment(
                    label: label(v),
                    selected: v == selected,
                    onTap: () => onChanged(v),
                  ),
                ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AreoleMotion.fast,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? p.chrome : Colors.transparent,
          borderRadius: BorderRadius.circular(AreoleRadius.m - 2),
          boxShadow: selected ? AreoleShadows.topic(p.brightness) : null,
        ),
        alignment: Alignment.center,
        // Zu lange Beschriftungen (schmale Seitenleiste) etwas kleiner statt
        // abgeschnitten.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? p.accent : p.textBody,
            ),
          ),
        ),
      ),
    );
  }
}

/// Zahl mit −/+ (z. B. Seiten nebeneinander).
class StepperRow extends StatelessWidget {
  const StepperRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 9,
    this.suffix = '',
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final String suffix;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget btn(IconData i, bool enabled, int delta) => SizedBox(
          width: 30,
          height: 30,
          child: IconButton(
            padding: EdgeInsets.zero,
            iconSize: 16,
            onPressed: enabled ? () => onChanged(value + delta) : null,
            icon: Icon(i, color: enabled ? p.textBody : p.chromeLine),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 13.5, color: p.textBody))),
        btn(Icons.remove_rounded, value > min, -1),
        SizedBox(
          width: 52,
          child: Text('$value$suffix',
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                  fontFeatures: kTabularFigures)),
        ),
        btn(Icons.add_rounded, value < max, 1),
      ]),
    );
  }
}

/// Kompaktes Textfeld mit Beschriftung.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.controller, this.onChanged, this.hint, this.keyboardType, this.autofocus = false, this.obscureText = false});
  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String? hint;
  final TextInputType? keyboardType;
  final bool autofocus;

  /// Eingabe verdecken (Kennwort).
  final bool obscureText;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AreoleSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12.5, color: p.textMuted)),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            onChanged: onChanged,
            autofocus: autofocus,
            keyboardType: keyboardType,
            obscureText: obscureText,
            autocorrect: !obscureText,
            enableSuggestions: !obscureText,
            style: TextStyle(fontSize: 13.5, color: p.text),
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AreoleRadius.m)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Speichert [bytes] über den Speichern-Dialog des Systems. Liefert den
/// Pfad (bzw. die URI) oder null bei Abbruch.
///
/// [saver] ersetzt den Dialog (Tests, eigene Ziele).
typedef BytesSaver = Future<String?> Function(
    String fileName, Uint8List bytes, String mimeType);

BytesSaver? debugBytesSaver;

Future<String?> saveBytesWithDialog(
    String fileName, Uint8List bytes, String mimeType,
    {String? initialDirectory}) async {
  final override = debugBytesSaver;
  if (override != null) return override(fileName, bytes, mimeType);
  final uri = await FilePicker.saveFile(
    dialogTitle: 'Exportieren',
    fileName: fileName,
    bytes: bytes,
    mimeType: mimeType,
    initialDirectory: initialDirectory,
  );
  if (uri == null) return null;
  if (uri.scheme == 'file') {
    final path = uri.toFilePath();
    // Manche Plattformen liefern nur den Pfad – dann selbst schreiben.
    final f = File(path);
    if (!await f.exists() || await f.length() != bytes.length) {
      await f.writeAsBytes(bytes, flush: true);
    }
    return path;
  }
  return uri.toString();
}
