// Bilder an Zweigen aus dem Medienspeicher der Map (`MapMedia`: .mmap
// `bin/<id>.bin`, .areole `media/…`, andere Formate).
//
// Der MapPainter fragt synchron nach einem `ui.Image`. Noch nicht dekodierte
// Bilder werden im Hintergrund dekodiert; danach zeichnet die Fläche neu.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../canvas/map_painter.dart';
import '../../model/mind_map.dart';
import '../../render/map_image.dart';

/// Dekodierte Bilder eines Pakets (je Bin-ID).
class BinImageCache {
  BinImageCache._();

  static final Expando<BinImageCache> _byPackage = Expando('binImages');

  /// Cache zum Medienspeicher einer Map (Undo-Kopien teilen ihn).
  static BinImageCache of(MapMedia package) =>
      _byPackage[package] ??= BinImageCache._();

  final Map<String, ui.Image?> _images = {};

  /// Bilder, auf die eine Fläche wartet (je Dekodierung ein [onReady]).
  final Set<String> _pending = {};

  /// Laufende Dekodierungen: Fläche und [preload] teilen sie sich.
  final Map<String, Future<void>> _running = {};

  /// Liefert das Bild oder null; startet ggf. das Dekodieren und ruft
  /// danach [onReady] auf.
  ui.Image? lookup(MapMedia package, String binId, VoidCallback onReady) {
    if (_images.containsKey(binId)) return _images[binId];
    if (_pending.add(binId)) {
      final running = _running[binId] ?? _start(package, binId);
      unawaited(running.then((_) => onReady()));
    }
    return null;
  }

  /// Startet das Dekodieren und merkt es als laufend vor (ohne Bilddaten ist
  /// es sofort fertig und gleich im Cache).
  Future<void> _start(MapMedia package, String binId) {
    final f = _decode(package, binId);
    if (!_images.containsKey(binId)) _running[binId] = f;
    return f;
  }

  Future<void> _decode(MapMedia package, String binId) async {
    final bytes = package.read(binId);
    ui.Image? image;
    if (bytes != null && bytes.isNotEmpty) {
      try {
        final codec = await ui.instantiateImageCodec(bytes);
        image = (await codec.getNextFrame()).image;
        codec.dispose();
      } catch (_) {
        image = null; // kein Bildformat (z. B. EMF) → Platzhalter
      }
    }
    _images[binId] = image;
    _pending.remove(binId);
    _running.remove(binId);
  }

  /// Dekodiert alle Bilder einer Map vorab (z. B. vor dem ersten Zeichnen).
  static Future<void> preload(MindMap map) async {
    final package = map.media;
    if (package == null) return;
    final cache = of(package);
    final ids = <String>{};
    map.visitTopics((t, _, _) {
      if (t.image?.binId case final id?) ids.add(id);
    });
    // Alle zugleich; laufende Dekodierungen der Fläche nicht wiederholen.
    await Future.wait([
      for (final id in ids)
        if (!cache._images.containsKey(id))
          cache._running[id] ?? cache._start(package, id),
    ]);
  }
}

/// Resolver für die Map-Fläche: Bild aus dem Paket der aktuellen Map.
/// [repaint] wird gerufen, sobald ein Bild nachträglich dekodiert ist.
TopicImageResolver binImageResolver(
  MindMap Function() map,
  VoidCallback repaint,
) {
  return (topic) {
    final id = topic.image?.binId;
    final package = map().media;
    if (id == null || package == null) return null;
    return BinImageCache.of(package).lookup(package, id, repaint);
  };
}

/// Dateivorschau (`Preview.png`) beim Speichern: wie die Fläche, mit den
/// echten Bildern der Zweige (vorher dekodiert) statt Platzhaltern.
Future<Uint8List> renderPreviewPng(MindMap map) async {
  try {
    await BinImageCache.preload(map);
  } catch (_) {
    // Bilder sind Beiwerk – ohne sie bleibt der Platzhalter.
  }
  return renderMapPng(
    map,
    maxSize: kPreviewMaxSize,
    imageResolver: binImageResolver(() => map, () {}),
  );
}
