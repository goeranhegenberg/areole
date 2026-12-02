// Bilder auf der Map wie die Referenz 17: „Freies Bild einfügen" (Bild ohne
// Zweig, frei verschiebbar) und Bild aus der eigenen Sammlung am Zweig.
//
// Format (per COM mit Referenz 17 erzeugt): ein freies Bild ist eine freie
// Anmerkung (`ap:FloatingTopics` am Hauptthema) mit `ap:OneImage`, leerem
// `ap:Text` und eigenem `ap:Offset`; Areole setzt zusätzlich die Form
// `LabelFloatingTopicShape=None` und eine durchsichtige Füllung
// (`FillColor="00000000"`), damit weder Rahmen noch Kasten das Bild umgeben.

import 'dart:typed_data';

import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';
import '../content/content_actions.dart';
import '../content/pick_image.dart';
import '../content/content_store.dart';
import '../shell/commands.dart';
import 'image_collection.dart';

/// Ist [t] ein freies Bild (freie Anmerkung nur mit Bild)?
bool isFreeImage(MindMap map, Topic t) =>
    t.image != null &&
    t.text.trim().isEmpty &&
    t.children.isEmpty &&
    map.floatingTopics.contains(t);

/// Legt [bytes] als freies Bild an (Mitte bei [centerMm], mm relativ zur Mitte
/// des Hauptthemas). Liefert die ID oder null (kein lesbares Bild).
Future<String?> insertFreeImage(
  MapDocument doc,
  Uint8List bytes, {
  required ({double x, double y}) centerMm,
}) async {
  final px = await ContentStore.imageSize(bytes);
  if (px == null) return null;
  final mm = ContentStore.imageSizeMm(px, maxMm: 60);
  final id = newMmapId();
  doc.mutate('Freies Bild einfügen', () {
    final binId = ContentStore.addBin(doc.map, bytes);
    final t = Topic(id: id, text: '')
      ..image = TopicImage(binId: binId, width: mm.width, height: mm.height)
      ..shape = TopicShape.none
      // Durchsichtige Füllung: kein Kasten hinter dem Bild.
      ..fillColor = 0x00000000
      // Freie Anmerkungen hängen mit der linken unteren Ecke am Offset.
      ..offsetX = centerMm.x - mm.width / 2
      ..offsetY = centerMm.y + mm.height / 2;
    doc.map.floatingTopics.add(t);
  });
  doc.select(id);
  return id;
}

/// Mitte des sichtbaren Ausschnitts in mm (relativ zur Mitte des Hauptthemas).
({double x, double y}) viewCenterMm(CommandContext c) {
  final canvas = c.canvas;
  if (canvas == null) return (x: 0, y: 60);
  final r = canvas.viewport.visibleMapRect;
  final f = canvas.mmPerPx;
  return (x: r.center.dx * f, y: r.center.dy * f);
}

Future<void> pickFreeImageFromFile(CommandContext c) async {
  final doc = c.doc;
  if (doc == null) return;
  final f =
      await pickImageFile(title: 'Freies Bild einfügen', onError: c.toast);
  if (f == null) return;
  final id = await insertFreeImage(doc, f.bytes, centerMm: viewCenterMm(c));
  if (id == null) {
    c.toast('„${f.name}" ist kein lesbares Bild (PNG, JPG, GIF, BMP).');
  }
}

Future<void> pickFreeImageFromCollection(CommandContext c) async {
  final doc = c.doc;
  if (doc == null) return;
  final bytes = await showImageCollection(c.context,
      title: 'Freies Bild aus der Sammlung');
  if (bytes == null) return;
  await insertFreeImage(doc, bytes, centerMm: viewCenterMm(c));
}

/// Bild aus der Sammlung am gewählten Zweig (ersetzt ein vorhandenes).
Future<void> pickTopicImageFromCollection(CommandContext c) async {
  final doc = c.doc;
  final t = doc?.primary;
  if (doc == null || t == null) return;
  final bytes = await showImageCollection(c.context);
  if (bytes == null) return;
  await ContentActions.setImage(doc, t.id, bytes);
}
