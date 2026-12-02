// Eigene Symbole (Referenz: „Benutzerdefiniertes Symbol hinzufügen"): ein
// Bild wird zum Symbol der Markierungsliste (Gruppe „Eigene Symbole") und
// – bei Auswahl – gleich an die gewählten Zweige gesetzt. In der .mmap landet
// es wie in der Referenz als `ico/<CRC32>-….ico` (siehe mmap_annotations).

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../design/icons/custom_icons.dart';
import '../../document/map_document.dart';
import '../../format/mmap/mmap_annotations.dart' show customIconSignatureFor;
import '../../model/mind_map.dart';
import '../../render/picture_png.dart';
import '../content/pick_image.dart';
import 'marker_actions.dart';

/// Name der Gruppe für neue eigene Symbole.
const customIconGroupName = 'Eigene Symbole';

/// Kantenlänge, auf die große Bilder verkleinert werden (Symbole sind 16 px).
const customIconMaxSize = 32;

/// Anzeigename eines Symbols der Markierungsliste.
String iconMarkerLabel(IconMarkerDef m, String Function(String) stockLabel) {
  if (m.name.trim().isNotEmpty) return markerDisplayName(m.name);
  return isCustomIcon(m.urn) ? 'Eigenes Symbol' : stockLabel(m.urn);
}

/// Bild → PNG mit höchstens [customIconMaxSize] px Kantenlänge. PNG-Dateien,
/// die schon klein genug sind, bleiben byte-gleich (gleiche Signatur wie in
/// der Referenz). Null = kein lesbares Bild.
Future<Uint8List?> normalizeIconImage(Uint8List bytes) async {
  try {
    final probe = await ui.instantiateImageCodec(bytes);
    final frame = await probe.getNextFrame();
    final img = frame.image;
    final isPng = bytes.length > 8 && bytes[1] == 0x50 && bytes[2] == 0x4E;
    if (isPng &&
        img.width <= customIconMaxSize &&
        img.height <= customIconMaxSize) {
      img.dispose();
      return bytes;
    }
    final scale = [
      1.0,
      customIconMaxSize / img.width,
      customIconMaxSize / img.height,
    ].reduce((a, b) => a < b ? a : b);
    final w = (img.width * scale).round().clamp(1, customIconMaxSize);
    final h = (img.height * scale).round().clamp(1, customIconMaxSize);
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawImageRect(
      img,
      ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    try {
      return await recordingToPng(rec, w, h);
    } finally {
      img.dispose();
    }
  } on Object {
    return null;
  }
}

/// Legt [png] als eigenes Symbol an (ein Undo-Schritt): Bilddaten in der
/// Map, Eintrag in der Gruppe „Eigene Symbole" (falls neu), an alle
/// ausgewählten Zweige. Liefert die Kennung `custom:<Signatur>`.
String addCustomIcon(MapDocument doc, Uint8List png, {String name = ''}) {
  final sig = customIconSignatureFor(png);
  final key = customIconKey(sig);
  editMarkerList(doc, 'Eigenes Symbol', (l) {
    doc.map.customIcons[sig] = png;
    final known =
        l.groups.any((g) => g.contains(key)) ||
        l.singleIcons.any((m) => m.urn == key);
    if (!known) {
      var g = l.groups.where((g) => g.name == customIconGroupName).firstOrNull;
      if (g == null) {
        g = IconMarkerGroup(name: customIconGroupName, exclusive: false);
        l.groups.add(g);
      }
      g.markers.add(IconMarkerDef(urn: key, name: name));
    }
    for (final t in doc.selectedTopics) {
      if (!t.icons.contains(key)) t.icons = [...t.icons, key];
    }
  });
  CustomIcons.register({sig: png});
  return key;
}

/// Bilddatei wählen und als eigenes Symbol anlegen.
Future<void> pickCustomIcon(
  MapDocument doc,
  void Function(String message) toast,
) async {
  final f = await pickImageFile(
    title: 'Eigenes Symbol (Bild)',
    onError: toast,
    extensions: const ['png', 'ico', 'jpg', 'jpeg', 'gif', 'bmp', 'webp'],
  );
  if (f == null) return;
  final name = f.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
  final png = await normalizeIconImage(f.bytes);
  if (png == null) {
    toast('„$name" ist kein lesbares Bild (PNG, ICO, JPG, GIF, BMP).');
    return;
  }
  addCustomIcon(doc, png, name: name);
  toast(
    doc.selection.isEmpty
        ? 'Eigenes Symbol „$name" in der Markierungsliste.'
        : 'Eigenes Symbol „$name" gesetzt und in der Markierungsliste.',
  );
}
