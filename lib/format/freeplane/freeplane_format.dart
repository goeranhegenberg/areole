// FreeMind/Freeplane (.mm) – Lesen und Schreiben.
//
// Liest FreeMind 0.9/1.0 und Freeplane 1.x (XML, Wurzel `<map version="…">`)
// und schreibt in den Dialekt der Datei zurück; neue Maps bekommen
// `freeplane 1.12.15` mit Seitenangaben `left`/`right` (öffnet Freeplane
// direkt und FreeMind 1.0.1 nach einer Rückfrage). Abbildung und Abnahme:
// `docs/formats/freeplane.md`.
//
// Was Freeplane nicht (genau) trägt, legt Areole unsichtbar im XML-Attribut
// `AREOLE` ab (`freeplane_extras.dart`) – Freeplane behält es beim Speichern.
// Bilder sind in Freeplane Nachbardateien; das Format bleibt bytebasiert und
// liest/schreibt sie über [SidecarFiles] (`read(sidecars:)`,
// `MapWriteOptions.sidecars`).

import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'freeplane_package.dart';
import 'freeplane_reader.dart';
import 'freeplane_writer.dart';

export 'freeplane_package.dart' show FreeplanePackage;

class FreeplaneFormat extends MapFormat {
  const FreeplaneFormat();

  @override
  String get id => freeplaneId;

  @override
  String get name => 'FreeMind/Freeplane';

  @override
  List<String> get extensions => const ['mm'];

  @override
  List<String> get mimeTypes => const ['application/x-freemind'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  /// Alles außer Anhängen; Bilder nur mit Nachbardateien (siehe [losses]).
  @override
  Set<MapFeature> get writableFeatures => MapFeature.all
      .difference({MapFeature.attachments, MapFeature.images});

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    if (info.xmlRoot != 'map') return SniffScore.none;
    final attrs = info.xmlRootAttributes;
    final version = attrs['version'];
    if (version == null) return SniffScore.none;
    // WiseMapping schreibt ebenfalls `<map …>`, aber mit Namensraum.
    if (attrs.keys.any((k) => k.startsWith('xmlns'))) return 0.4;
    if (version.startsWith('freeplane') || RegExp(r'^\d+\.\d').hasMatch(version)) {
      return SniffScore.certain;
    }
    return 0.9;
  }

  /// [sidecars] lädt Bilder, die neben der Map liegen (Desktop).
  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      FreeplaneReader(bytes, title: title, files: sidecars).read();

  /// [MapWriteOptions.sidecars] legt Bilder als Dateien neben die Map
  /// (Desktop). Ohne (Android, Web) gehen neue Bilder verloren.
  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      FreeplaneWriter(map, files: options.sidecars).write();

  /// Verluste per Probe-Rundlauf: Anhänge immer; Bilder nur ohne
  /// Nachbardateien und nur, wenn sie nicht schon als Datei neben der Map
  /// liegen.
  @override
  List<FormatLoss> losses(MindMap map,
      {MapWriteOptions options = const MapWriteOptions()}) {
    final all = lossesByRoundTrip(this, map, notes: {
      MapFeature.images: 'Freeplane speichert Bilder als Dateien neben der Map',
      MapFeature.attachments: 'FreeMind/Freeplane kennen keine Anhänge',
    });
    if (options.sidecars == null) return all;
    return [for (final l in all) if (l.feature != MapFeature.images) l];
  }

  /// Bilder, deren Datei neben der Map fehlt oder nicht lesbar ist (auf
  /// Android und im Web immer), zeigt Areole nicht an.
  @override
  List<String> openNotes(MindMap map) {
    final pkg = map.package;
    if (pkg is! FreeplanePackage || pkg.unloadedImages.isEmpty) return const [];
    final n = pkg.unloadedImages.length;
    return [
      n == 1
          ? '1 Bild (Datei neben der Map) wird nicht angezeigt – '
              'der Verweis bleibt erhalten'
          : '$n Bilder (Dateien neben der Map) werden nicht angezeigt – '
              'die Verweise bleiben erhalten',
    ];
  }

  /// Quellen der geschriebenen Datei übernehmen. Die Zuordnung läuft über
  /// die Freeplane-IDs, die der Writer vergeben hat; Bilder und Medien des
  /// Modells bleiben.
  @override
  void adopt(MindMap target, Uint8List written) {
    final back = read(written);
    final ids = freeplaneIds(target);
    final topics = {for (final t in back.allTopicsDeepFp) t.id: t};
    for (final t in target.allTopicsDeepFp) {
      final w = topics[ids[t.id] ?? t.id];
      if (w == null) continue;
      t.source = w.source;
      final img = t.image, el = (w.source as ForeignSource?)?.raw;
      if (img != null && el is XmlElement) {
        final h = imageHook(el);
        if (h != null) {
          img.source = ForeignSource(freeplaneId, FpImageRef(h.getAttribute('URI')!, h.getAttribute('SIZE')));
        }
      }
    }
    // Verbindungen und Umrandungen je Knoten in Reihenfolge.
    final relsBack = <String, List<Relationship>>{};
    for (final r in back.relationships) {
      (relsBack[r.fromId] ??= []).add(r);
    }
    final relsTarget = <String, List<Relationship>>{};
    for (final r in target.relationships) {
      (relsTarget[r.fromId] ??= []).add(r);
    }
    for (final e in relsTarget.entries) {
      final w = relsBack[ids[e.key] ?? e.key] ?? const [];
      for (var i = 0; i < e.value.length && i < w.length; i++) {
        e.value[i].source = w[i].source;
      }
    }
    final boundsBack = {for (final b in back.boundaries) b.topicId: b};
    for (final b in target.boundaries) {
      final w = boundsBack[ids[b.topicId] ?? b.topicId];
      if (w != null) b.source = w.source;
    }
    target.source = back.source;
    // Bilder, die das Modell hält, gelten als geladen.
    final unloaded = {...(back.package! as FreeplanePackage).unloadedImages}
      ..removeAll([
        for (final t in target.allTopicsDeepFp)
          if (t.image != null) ids[t.id] ?? t.id,
      ]);
    final pkg = target.package;
    if (pkg is FreeplanePackage) {
      pkg.unloadedImages
        ..clear()
        ..addAll(unloaded);
    }
  }
}
