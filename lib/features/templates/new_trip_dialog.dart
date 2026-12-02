// „Neue Reise aus alter Reise" (Konzept §1.2): alte Packliste wählen, Jahr
// und Name abfragen, Kopie mit allen Haken auf 0 als `JJJJ_Name.mmap` im
// selben Ordner anlegen. Liegt die alte Reise nicht als Datei vor (Android:
// per Dateiauswahl geöffnet, `content://…`), fragt „Speichern unter" nach dem
// Ort der neuen Datei ([NewTripDialog.saveElsewhere]).

import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../format/mmap/mmap_reader.dart';
import '../export/dialog_frame.dart';
import 'template_logic.dart';

/// Quelle einer neuen Reise: Datei auf der Platte und optional die Bytes
/// des geöffneten (evtl. ungespeicherten) Dokuments.
class TripSource {
  TripSource(this.path, {this.liveBytes});
  final String path;
  final Uint8List? liveBytes;

  /// Dokument-Adresse statt Datei (Android `content://`, Web) – kein Ordner
  /// zum Danebenlegen.
  bool get isDocumentUri => path.contains('://');

  Future<Uint8List> bytes() async =>
      liveBytes ?? await File(path).readAsBytes();
}

/// Ergebnis: angelegte Datei.
class NewTripResult {
  NewTripResult(this.path, this.resetCount);
  final String path;
  final int resetCount;
}

/// Legt die neue Reise an einem selbst gewählten Ort an („Speichern unter")
/// und liefert ihren Pfad (null = abgebrochen).
typedef SaveTripElsewhere = Future<String?> Function(
    NewTrip trip, String fileName);

Future<NewTripResult?> showNewTripDialog(
  BuildContext context, {
  required List<TripSource> sources,
  Future<Uint8List?> Function(NewTrip trip)? preview,
  SaveTripElsewhere? saveElsewhere,
  DateTime? now,
}) =>
    showDialog<NewTripResult>(
      context: context,
      // Handy: Vollbild bis unter die Systemleisten (Rahmen hält sie frei).
      useSafeArea: !isCompact(context),
      builder: (_) => NewTripDialog(
        sources: sources,
        preview: preview,
        saveElsewhere: saveElsewhere,
        now: now,
      ),
    );

class NewTripDialog extends StatefulWidget {
  const NewTripDialog({
    super.key,
    required this.sources,
    this.preview,
    this.saveElsewhere,
    this.now,
  });
  final List<TripSource> sources;
  final Future<Uint8List?> Function(NewTrip trip)? preview;

  /// Für Quellen ohne Ordner ([TripSource.isDocumentUri]).
  final SaveTripElsewhere? saveElsewhere;
  final DateTime? now;

  @override
  State<NewTripDialog> createState() => _NewTripDialogState();
}

class _NewTripDialogState extends State<NewTripDialog> {
  late final List<TripSource> _sources = [...widget.sources];
  TripSource? _source;
  final _year = TextEditingController();
  final _name = TextEditingController();
  int? _checked;
  int? _topics;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_sources.isNotEmpty) _choose(_sources.first);
  }

  @override
  void dispose() {
    _year.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _choose(TripSource s) async {
    final next = suggestNextTrip(s.path, now: widget.now);
    setState(() {
      _source = s;
      _year.text = '${next.year}';
      _name.text = next.name;
      _checked = null;
      _error = null;
    });
    try {
      final map = MmapReader.read(await s.bytes());
      if (!mounted || _source != s) return;
      setState(() {
        _topics = map.allTopics.length;
        _checked = map.allTopics.where((t) => (t.task.percentage ?? 0) > 0).length;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Datei nicht lesbar: $e');
    }
  }

  Future<void> _pickFile() async {
    try {
      final r = await FilePicker.pickFiles(
        dialogTitle: 'Alte Reise wählen',
        type: FileType.custom,
        allowedExtensions: const ['mmap'],
        initialDirectory: _source == null ? null : p.dirname(_source!.path),
      );
      final path = r.isEmpty ? null : r.first.path;
      if (path == null) return;
      final s = TripSource(path);
      setState(() => _sources.insert(0, s));
      await _choose(s);
    } catch (e) {
      setState(() => _error = 'Dateiauswahl nicht möglich: $e');
    }
  }

  TripName get _target =>
      TripName(int.tryParse(_year.text.trim()), _name.text.trim());

  /// Neue Datei wird per „Speichern unter" abgelegt (kein Ordner bekannt).
  bool get _elsewhere => _source?.isDocumentUri ?? false;

  String? get _targetPath => _source == null
      ? null
      : _elsewhere
          ? _target.fileName()
          : p.join(p.dirname(_source!.path), _target.fileName());

  bool get _exists =>
      !_elsewhere && _targetPath != null && File(_targetPath!).existsSync();

  Future<void> _create() async {
    final src = _source;
    final path = _targetPath;
    if (src == null || path == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final old = TripName.parse(
          src.isDocumentUri ? src.path.split('#/').last : src.path);
      final trip = newTripFromBytes(await src.bytes(), _target, oldYear: old.year);
      String? target = path;
      if (_elsewhere) {
        final save = widget.saveElsewhere;
        if (save == null) {
          throw const FileSystemException('Für diese Datei ist kein Ordner '
              'bekannt – alte Reise bitte über „Andere Datei …" wählen.');
        }
        target = await save(trip, _target.fileName());
        if (target == null) {
          if (mounted) setState(() => _busy = false);
          return;
        }
      } else {
        final png = await widget.preview?.call(trip);
        await writeNewTrip(path, trip.map, previewPng: png);
      }
      if (mounted) {
        Navigator.of(context).pop(NewTripResult(target, trip.resetCount));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is FileSystemException ? e.message : '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final target = _targetPath;
    final yearOk = _target.year != null && _year.text.trim().length == 4;
    final canCreate = !_busy && _source != null && yearOk &&
        _name.text.trim().isNotEmpty && !_exists && _error == null;
    return AreoleDialogFrame(
      title: 'Neue Reise aus alter Reise',
      subtitle: 'Kopie der Packliste – alle Haken auf 0',
      icon: Icons.luggage_outlined,
      maxWidth: 640,
      maxHeight: 640,
      actions: [
        if (!isCompact(context))
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Abbrechen'),
          ),
        FilledButton.icon(
          key: const ValueKey('trip.create'),
          onPressed: canCreate ? _create : null,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Neue Reise anlegen'),
        ),
      ],
      body: ListView(
        padding: const EdgeInsets.all(AreoleSpace.xl),
        children: [
          OptionSection(title: 'Alte Reise', children: [
            for (final s in _sources.take(8))
              _SourceTile(
                source: s,
                selected: identical(s, _source),
                onTap: () => _choose(s),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _pickFile,
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('Andere Datei …'),
              ),
            ),
          ]),
          OptionSection(title: 'Neue Reise', children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 110,
                child: LabeledField(
                  label: 'Jahr',
                  controller: _year,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: AreoleSpace.m),
              Expanded(
                child: LabeledField(
                  label: 'Name',
                  controller: _name,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
          ]),
          if (target != null)
            Container(
              padding: const EdgeInsets.all(AreoleSpace.m),
              decoration: BoxDecoration(
                color: _exists ? AreoleColors.warning.withValues(alpha: 0.10) : pal.accentSoft,
                borderRadius: BorderRadius.circular(AreoleRadius.m),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(_exists ? Icons.warning_amber_rounded : Icons.insert_drive_file_outlined,
                    size: 18, color: _exists ? AreoleColors.warning : pal.accent),
                const SizedBox(width: AreoleSpace.s),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.basename(target),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: pal.text)),
                    Text(
                        _elsewhere
                            ? 'Ort wählst du beim Anlegen („Speichern unter")'
                            : p.dirname(target),
                        style: TextStyle(fontSize: 12, color: pal.textMuted)),
                    const SizedBox(height: 4),
                    Text(
                      _exists
                          ? 'Diese Datei gibt es schon – bitte Jahr oder Name ändern.'
                          : _checked == null
                              ? 'Wird geprüft …'
                              : '$_topics Zweige werden kopiert, '
                                  '${_checked == 0 ? 'kein Haken' : '$_checked Haken'} '
                                  'auf 0 gesetzt.',
                      style: TextStyle(fontSize: 12.5, color: pal.textBody),
                    ),
                  ]),
                ),
              ]),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AreoleSpace.m),
              child: Text(_error!, style: const TextStyle(color: AreoleColors.warning, fontSize: 12.5)),
            ),
        ],
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source, required this.selected, required this.onTap});
  final TripSource source;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? pal.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        child: InkWell(
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 18, color: selected ? pal.accent : pal.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.basenameWithoutExtension(source.path),
                      style: TextStyle(fontSize: 13.5, color: pal.text,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
                  Text(
                    source.isDocumentUri
                        ? 'geöffnete Map'
                        : source.liveBytes != null
                            ? 'geöffnete Map · ${p.dirname(source.path)}'
                            : p.dirname(source.path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: pal.textMuted),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
