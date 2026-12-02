// „Map-Hintergrund" wie die Referenz 17 (Entwurf → Map-Hintergrund):
// Hintergrundfarbe, Hintergrundbild (mittig, gestreckt, gekachelt,
// gespiegelt, Wasserzeichen) mit Durchsichtigkeit. Änderungen wirken sofort,
// je Änderung ein Undo-Schritt.

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/color_swatches.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../content/content_store.dart';
import '../content/pick_image.dart';
import '../export/dialog_frame.dart';
import 'image_collection.dart';

const tileLabels = {
  BackgroundTile.center: 'Mittig',
  BackgroundTile.stretchFit: 'Auf die Map strecken',
  BackgroundTile.noFlip: 'Kacheln',
  BackgroundTile.flipX: 'Kacheln, waagerecht gespiegelt',
  BackgroundTile.flipY: 'Kacheln, senkrecht gespiegelt',
  BackgroundTile.flipXY: 'Kacheln, gespiegelt',
  BackgroundTile.watermark: 'Wasserzeichen (unten rechts, fest)',
};

void setBackgroundColor(MapDocument doc, int? argb) {
  if (doc.map.backgroundColor == argb) return;
  doc.mutate('Hintergrundfarbe', () => doc.map.backgroundColor = argb);
}

/// Setzt [bytes] als Hintergrundbild (Bild in den Medienspeicher).
void setBackgroundImage(MapDocument doc, Uint8List bytes,
    {BackgroundTile? tile}) {
  doc.mutate('Hintergrundbild', () {
    final id = ContentStore.addBin(doc.map, bytes);
    final old = doc.map.backgroundImage;
    doc.map.backgroundImage = MapBackgroundImage(
      binId: id,
      tile: tile ?? old?.tile ?? BackgroundTile.center,
      transparency: old?.transparency,
    );
  });
}

void updateBackgroundImage(MapDocument doc,
    {BackgroundTile? tile, int? transparency}) {
  final bg = doc.map.backgroundImage;
  if (bg == null) return;
  doc.mutate('Hintergrundbild', () {
    final b = doc.map.backgroundImage!;
    if (tile != null) b.tile = tile;
    if (transparency != null) b.transparency = transparency;
  });
}

void removeBackgroundImage(MapDocument doc) {
  if (doc.map.backgroundImage == null) return;
  doc.mutate('Hintergrundbild entfernen', () => doc.map.backgroundImage = null);
}

Future<void> showBackgroundDialog(BuildContext context, MapDocument doc) =>
    showDialog<void>(
      context: context,
      useSafeArea: !isCompact(context),
      builder: (_) => BackgroundDialog(doc: doc),
    );

class BackgroundDialog extends StatefulWidget {
  const BackgroundDialog({super.key, required this.doc});
  final MapDocument doc;

  @override
  State<BackgroundDialog> createState() => _BackgroundDialogState();
}

class _BackgroundDialogState extends State<BackgroundDialog> {
  String? _error;

  /// Transparenz während des Ziehens (erst beim Loslassen ein Undo-Schritt).
  double? _dragTransparency;

  Future<void> _pickFile() async {
    final f = await pickImageFile(
      title: 'Hintergrundbild',
      onError: (m) => setState(() => _error = m),
    );
    if (f == null || !mounted) return;
    if (await ContentStore.imageSize(f.bytes) == null) {
      if (!mounted) return;
      setState(() => _error =
          '„${f.name}" ist kein lesbares Bild – bitte PNG, JPG, GIF oder BMP wählen.');
      return;
    }
    setBackgroundImage(widget.doc, f.bytes);
    if (mounted) setState(() => _error = null);
  }

  Future<void> _pickCollection() async {
    final bytes = await showImageCollection(context,
        title: 'Hintergrund aus der Sammlung', backgroundsFirst: true);
    if (bytes != null) setBackgroundImage(widget.doc, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: widget.doc,
      builder: (context, _) {
        final map = widget.doc.map;
        final bg = map.backgroundImage;
        final transparency =
            _dragTransparency ?? (bg?.transparency ?? 0).toDouble();
        return AreoleDialogFrame(
          title: 'Map-Hintergrund',
          subtitle: 'Farbe, Bild oder Wasserzeichen hinter der Map',
          icon: Icons.wallpaper_rounded,
          maxWidth: 560,
          maxHeight: 720,
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(AreoleSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Hintergrundfarbe', style: t.titleSmall),
                const SizedBox(height: AreoleSpace.s),
                ColorSwatches(
                  keyPrefix: 'bg-color',
                  colors: kPaleColors,
                  selected: map.backgroundColor,
                  nullLabel: 'Wie Map-Design',
                  onPick: (c) => setBackgroundColor(widget.doc, c),
                ),
                const SizedBox(height: AreoleSpace.l),
                Text('Hintergrundbild', style: t.titleSmall),
                const SizedBox(height: AreoleSpace.s),
                Wrap(spacing: AreoleSpace.s, runSpacing: AreoleSpace.s, children: [
                  OutlinedButton.icon(
                    key: const Key('bg-collection'),
                    onPressed: _pickCollection,
                    icon: const Icon(Icons.collections_outlined, size: 18),
                    label: const Text('Aus der Sammlung …'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('bg-file'),
                    onPressed: _pickFile,
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: const Text('Aus Datei …'),
                  ),
                  if (bg != null)
                    TextButton.icon(
                      key: const Key('bg-remove'),
                      onPressed: () => removeBackgroundImage(widget.doc),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Entfernen'),
                    ),
                ]),
                if (_error != null) ...[
                  const SizedBox(height: AreoleSpace.s),
                  Text(_error!, style: t.bodySmall?.copyWith(color: p.warning)),
                ],
                if (bg != null) ...[
                  const SizedBox(height: AreoleSpace.l),
                  DropdownButtonFormField<BackgroundTile>(
                    key: const Key('bg-tile'),
                    initialValue: bg.tile,
                    decoration: const InputDecoration(
                        labelText: 'Anordnung', isDense: true),
                    items: [
                      for (final e in tileLabels.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) {
                      if (v != null) updateBackgroundImage(widget.doc, tile: v);
                    },
                  ),
                  const SizedBox(height: AreoleSpace.l),
                  Row(children: [
                    Text('Durchsichtigkeit', style: t.bodyMedium),
                    const Spacer(),
                    Text('${transparency.round()} %',
                        style: t.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()])),
                  ]),
                  Slider(
                    key: const Key('bg-transparency'),
                    value: transparency,
                    max: 95,
                    divisions: 19,
                    onChanged: (v) => setState(() => _dragTransparency = v),
                    onChangeEnd: (v) {
                      _dragTransparency = null;
                      updateBackgroundImage(widget.doc,
                          transparency: v.round());
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Schließen'),
            ),
          ],
        );
      },
    );
  }
}
