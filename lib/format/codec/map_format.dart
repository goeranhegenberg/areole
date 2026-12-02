// Schnittstelle für Dateiformate (Konverter). Reines Dart, ohne `dart:io`:
// alles arbeitet auf Bytes, damit es auf Windows, Linux, Android und im Web
// gleich läuft. Dateien, Sperren, Sicherungen und Dialoge erledigt die
// Datei-Schicht der App (`lib/features/files`), nicht das Format.
//
// Ein Format-Paket (`lib/format/<id>/`) liefert genau eine Unterklasse von
// [MapFormat] und trägt sie mit einer Zeile in `format_list.dart` ein.
// Anleitung: `docs/formats/README.md`.
//
//   final format = MapFormats.instance.detect(bytes, fileName: 'x.xmind');
//   final map = format!.read(bytes, title: 'x');
//   final losses = format.losses(map);        // vor dem Speichern zeigen
//   final out = format.write(map, original: bytes);

import 'dart:typed_data';

import '../../model/mind_map.dart';
import 'map_features.dart';
import 'sidecar_files.dart';

export 'map_features.dart';
export 'sidecar_files.dart';

/// Angaben für einen Schreibvorgang.
class MapWriteOptions {
  const MapWriteOptions({
    this.previewPng,
    this.userName,
    this.userEmail,
    this.now,
    this.generator,
    this.sidecars,
    this.textExtras = true,
  });

  /// Neu gerenderte Vorschau (PNG), null = bisherige behalten bzw. keine.
  final Uint8List? previewPng;

  /// Bearbeiter (für Formate, die ihn ablegen), null = unverändert.
  final String? userName;
  final String? userEmail;

  /// Zeitpunkt für Änderungsdaten (Standard: jetzt).
  final DateTime? now;

  /// Erzeuger-Kennung, z. B. `Areole 1.0.1` (null = Standard des Formats).
  final String? generator;

  /// Dateien neben der Map (Desktop), null = keine (Android, Web). Formate,
  /// die Bilder als eigene Dateien ablegen (Freeplane), schreiben sie
  /// darüber; ohne gehen sie verloren und stehen auf der Verlustliste.
  final SidecarFiles? sidecars;

  /// Text-Formate (Mermaid, PlantUML): Areole-Zusatzdaten als Kommentar
  /// mitschreiben (Standard). Aus = nur, was das Format selbst zeigt.
  final bool textExtras;
}

/// Wie sicher ein Format seinen Inhalt erkannt hat (0 … 1).
abstract final class SniffScore {
  /// Gehört nicht zu diesem Format.
  static const none = 0.0;

  /// Nur die Endung passt (Inhalt nicht prüfbar, z. B. reiner Text).
  static const extensionOnly = 0.2;

  /// Inhalt sieht danach aus (z. B. Markdown-Überschriften).
  static const likely = 0.6;

  /// Eindeutige Kennung im Inhalt (ZIP-Eintrag, XML-Wurzel, Magic).
  static const certain = 1.0;
}

/// Ein Dateiformat, das Areole lesen und/oder schreiben kann.
abstract class MapFormat {
  const MapFormat();

  /// Kurze, stabile Kennung (`'xmind'`, `'freeplane'` …). Nie ändern: sie
  /// steht in [ForeignSource.formatId] und in Einstellungen.
  String get id;

  /// Anzeigename, z. B. „XMind".
  String get name;

  /// Endungen ohne Punkt, klein geschrieben; die erste ist der Standard.
  List<String> get extensions;

  /// MIME-Typen; der erste ist der Standard (Android, Web-Download).
  List<String> get mimeTypes;

  /// Kann Areole dieses Format öffnen?
  bool get canRead;

  /// Kann Areole in dieses Format speichern?
  bool get canWrite;

  /// Darf Strg+S eine so geöffnete Datei direkt zurückschreiben? Sonst öffnet
  /// sie als neue, ungespeicherte Map (z. B. Vorlagen).
  bool get saveInPlace => canWrite;

  /// Was nach Schreiben und erneutem Lesen erhalten bleibt. Grundlage der
  /// Standard-Verlustliste [losses]; der Test-Bausatz prüft, dass genau die
  /// übrigen Merkmale verloren gehen.
  Set<MapFeature> get writableFeatures;

  /// Hinweis, wenn das Format nicht schreibbar ist (z. B. „Das Programm liest
  /// auch .mmap und .xmind"). null = keiner.
  String? get saveHint => null;

  /// Anzeige mit Endung, z. B. „XMind (.xmind)".
  String get label => '$name (.${extensions.first})';

  /// Erkennt den Inhalt (Ergebnis siehe [SniffScore]). [fileName] ist nur ein
  /// Hinweis – Endungen fehlen oft (Messenger, Android) oder stimmen nicht.
  /// Für den Blick ins ZIP oder auf den Textanfang: `SniffInfo.of(bytes)`.
  double sniff(Uint8List bytes, {String? fileName});

  /// Liest [bytes]. [title] = Name für das Hauptthema, falls die Datei keinen
  /// vorgibt (meist der Dateiname ohne Endung). [sidecars] = Dateien neben
  /// der Map (Desktop); Formate ohne Nachbardateien übergehen sie. Wirft
  /// [FormatException] mit einer verständlichen Meldung bei kaputten oder
  /// fremden Dateien.
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars});

  /// Schreibt [map]. [original] = Bytes der Datei beim Öffnen bzw. letzten
  /// Speichern (falls vorhanden) – Formate, die unbekannte Teile nicht im
  /// Modell halten, holen sie von dort.
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  });

  /// Was beim Schreiben von [map] mit [options] verloren ginge (leer =
  /// nichts). Von [options] zählt, was den Inhalt ändert: Nachbardateien
  /// ([MapWriteOptions.sidecars]) und Text-Zusatzdaten
  /// ([MapWriteOptions.textExtras]). Standard: alle genutzten Merkmale
  /// außerhalb von [writableFeatures].
  List<FormatLoss> losses(MindMap map,
          {MapWriteOptions options = const MapWriteOptions()}) =>
      lossesOutside(map, writableFeatures);

  /// Kann dieses Format Areole-Zusatzdaten abschalten
  /// ([MapWriteOptions.textExtras])? Dann bietet „Speichern unter" ein
  /// Häkchen dafür an.
  bool get hasTextExtras => false;

  /// Hinweise beim Öffnen von [map] (gerade gelesen): was Areole erhält,
  /// aber nicht anzeigt, z. B. „1 weiteres Blatt (Areole zeigt Blatt 1)".
  /// Die Shell zeigt sie als ausblendbares Banner über der Fläche.
  List<String> openNotes(MindMap map) => const [];

  /// Nach dem Speichern: Quellen (Rohdaten, Medien) der gerade geschriebenen
  /// Datei [written] in das weiterbearbeitete Modell [target] übernehmen,
  /// damit das nächste Speichern gleich bleibt. Standard: Zuordnung über IDs.
  void adopt(MindMap target, Uint8List written) =>
      adoptByIds(target, read(written));

  @override
  String toString() => 'MapFormat($id)';
}

/// Fehler: Datei gehört zu einem Format, das (noch) nicht unterstützt wird.
class UnsupportedFormatException implements Exception {
  UnsupportedFormatException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Verluste durch einen Probe-Rundlauf: [map] in [format] schreiben, wieder
/// lesen und vergleichen ([changedFeatures]). Für Formate, deren Grenzen vom
/// Inhalt abhängen (Text-Formate: Zeilenumbrüche, Sonderzeichen am
/// Zeilenanfang …). [shape] beschreibt eine bekannte Umformung der Baumform
/// (z. B. freie Zweige → Hauptzweige), [notes] Zusätze je Merkmal. Von
/// [options] zählt nur [MapWriteOptions.textExtras] – die Probe schreibt nie
/// Nachbardateien.
List<FormatLoss> lossesByRoundTrip(
  MapFormat format,
  MindMap map, {
  MindMap Function(MindMap map)? shape,
  Map<MapFeature, String> notes = const {},
  MapWriteOptions options = const MapWriteOptions(),
}) {
  final MindMap back;
  try {
    final probe = MapWriteOptions(textExtras: options.textExtras);
    back = format.read(format.write(map, options: probe), title: map.root.text);
  } on Object {
    return lossesOutside(map, format.writableFeatures);
  }
  final changed = changedFeatures(map, back, shapeOf: shape?.call(map));
  return [
    for (final f in MapFeature.values)
      if (changed.contains(f))
        FormatLoss(f, changedCount(map, back, f), note: notes[f]),
  ];
}

/// Umformung für Formate ohne freie Zweige: sie werden weitere Hauptzweige
/// (Kopie; für [lossesByRoundTrip] und den Test-Bausatz).
MindMap floatingAsMainBranches(MindMap map) {
  final copy = map.deepCopy();
  copy.root.children.addAll(copy.floatingTopics);
  copy.floatingTopics = [];
  return copy;
}

/// Übernimmt die Quellen aus [written] (frisch gelesen) in [target]: Themen,
/// Bilder, Anhänge, Verbindungen und Umrandungen per ID, dazu Quelle und
/// Paket der Map. Grundlage für [MapFormat.adopt].
void adoptByIds(MindMap target, MindMap written) {
  final topics = <String, Topic>{for (final t in written.allTopicsDeep) t.id: t};
  for (final t in target.allTopicsDeep) {
    final w = topics[t.id];
    if (w == null) continue;
    t.source = w.source;
    final img = t.image, wImg = w.image;
    if (img != null && wImg != null && img.binId == wImg.binId) {
      img.source = wImg.source;
    }
    if (t.attachments.length == w.attachments.length) {
      for (var i = 0; i < t.attachments.length; i++) {
        if (t.attachments[i].binId == w.attachments[i].binId) {
          t.attachments[i].source = w.attachments[i].source;
        }
      }
    }
    final n = t.numbering, wn = w.numbering;
    if (n != null && wn != null) n.source = wn.source;
  }
  final rels = {for (final r in written.relationships) r.id: r};
  for (final r in target.relationships) {
    final w = rels[r.id];
    if (w != null) r.source = w.source;
  }
  final bounds = {for (final b in written.boundaries) b.topicId: b};
  for (final b in target.boundaries) {
    final w = bounds[b.topicId];
    if (w != null) b.source = w.source;
  }
  final markers = target.markerList, wMarkers = written.markerList;
  if (markers != null && wMarkers != null) markers.source = wMarkers.source;
  target
    ..source = written.source
    ..package = written.package ?? target.package;
}

/// Alle Themen einer Map inklusive Anmerkungen (Callouts) und ihrer Kinder.
extension MindMapDeepTopics on MindMap {
  Iterable<Topic> get allTopicsDeep sync* {
    Iterable<Topic> walk(Topic t) sync* {
      yield t;
      for (final c in t.callouts) {
        yield* walk(c);
      }
      for (final c in t.children) {
        yield* walk(c);
      }
    }

    yield* walk(root);
    for (final f in floatingTopics) {
      yield* walk(f);
    }
  }
}
