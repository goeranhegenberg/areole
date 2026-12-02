// Gemeinsamer Speicher für Bilder und Anhänge einer Map – unabhängig vom
// Dateiformat. Reines Dart, keine Flutter-Imports.
//
// `TopicImage.binId` und `Attachment.binId` verweisen auf einen Eintrag
// dieses Speichers. Welche Klasse ihn umsetzt, entscheidet das Format, aus
// dem die Map stammt (`MindMap.package`):
//   - .mmap: `MmapPackage` (Einträge `bin/<id>.bin` im ZIP),
//   - .areole: `AreolePackage` (Einträge `media/<id>.<ext>`),
//   - Fremdformate und neue Maps: [MemoryMedia] oder eine Unterklasse.
// Wer Bilder liest oder ablegt (Map-Fläche, Export, Seitenleiste), kennt nur
// diese Schnittstelle: `map.media?.read(id)` bzw. `map.ensureMedia().add(…)`.

import 'dart:math';
import 'dart:typed_data';

import 'mind_map.dart';

/// Ein Medium (Bild oder Anhang) mit Bytes und optionalen Angaben.
class MediaItem {
  MediaItem(this.bytes, {this.mimeType, this.name});

  final Uint8List bytes;

  /// MIME-Typ, falls bekannt (`image/png` …); null = aus den Bytes raten.
  final String? mimeType;

  /// Ursprünglicher Dateiname (Anhänge), falls bekannt.
  final String? name;
}

/// Speicher für Bilder und Anhänge einer Map.
abstract interface class MapMedia {
  /// Bytes zum Eintrag [id], null wenn es ihn nicht gibt.
  Uint8List? read(String id);

  /// Legt [bytes] ab und liefert die ID für `binId`. Neue IDs sind GUIDs in
  /// Großbuchstaben (`13B0432C-70F2-458F-B552-BEB4E6C557C3`) – so passen sie
  /// in jedes Format (.mmap verlangt `bin/<GUID>.bin`). [id] erzwingt eine
  /// bestimmte ID (beim Lesen einer Datei).
  String add(Uint8List bytes, {String? mimeType, String? name, String? id});

  /// Alle IDs im Speicher.
  Iterable<String> get ids;

  /// MIME-Typ des Eintrags (gespeichert oder aus den Bytes erkannt).
  String? mimeTypeOf(String id);
}

/// Einfacher Speicher im Arbeitsspeicher (neue Maps, Fremdformate).
class MemoryMedia implements MapMedia {
  MemoryMedia([Map<String, MediaItem>? items]) : items = items ?? {};

  /// Einträge je ID (Reihenfolge = Einfügereihenfolge).
  final Map<String, MediaItem> items;

  @override
  Uint8List? read(String id) => items[id]?.bytes;

  @override
  String add(Uint8List bytes, {String? mimeType, String? name, String? id}) {
    final key = id ?? newMediaId();
    items[key] = MediaItem(bytes, mimeType: mimeType, name: name);
    return key;
  }

  @override
  Iterable<String> get ids => items.keys;

  @override
  String? mimeTypeOf(String id) {
    final item = items[id];
    if (item == null) return null;
    return item.mimeType ?? sniffMediaType(item.bytes);
  }
}

final _random = Random.secure();

/// Neue Medien-ID: zufällige GUID (Version 4) in Großbuchstaben.
String newMediaId() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}'
      '-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Taugt [id] als Medien-ID in jedem Format (Buchstaben, Ziffern, `-`, `_`,
/// `.`; kein Pfadtrenner, nicht leer, höchstens 128 Zeichen)?
bool isSafeMediaId(String id) =>
    id.isNotEmpty &&
    id.length <= 128 &&
    !id.startsWith('.') &&
    RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(id);

/// MIME-Typ aus den ersten Bytes (Bilder und ein paar Dokumente), sonst
/// `application/octet-stream`.
String sniffMediaType(List<int> b) {
  bool starts(List<int> sig, [int at = 0]) {
    if (b.length < at + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (b[at + i] != sig[i]) return false;
    }
    return true;
  }

  if (starts([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (starts([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (starts([0x47, 0x49, 0x46, 0x38])) return 'image/gif';
  if (starts([0x42, 0x4D])) return 'image/bmp';
  if (starts([0x52, 0x49, 0x46, 0x46]) && starts([0x57, 0x45, 0x42, 0x50], 8)) {
    return 'image/webp';
  }
  if (starts([0x25, 0x50, 0x44, 0x46])) return 'application/pdf';
  if (starts([0x01, 0x00, 0x00, 0x00]) && starts([0x20, 0x45, 0x4D, 0x46], 40)) {
    return 'image/emf';
  }
  if (starts([0xD7, 0xCD, 0xC6, 0x9A])) return 'image/wmf';
  if (starts([0x00, 0x00, 0x01, 0x00]) && b.length >= 22) {
    return 'image/vnd.microsoft.icon';
  }
  if (starts([0x50, 0x4B, 0x03, 0x04])) return 'application/zip';
  final head = String.fromCharCodes(b.take(256)).trimLeft().toLowerCase();
  if (head.startsWith('<svg') || (head.startsWith('<?xml') && head.contains('<svg'))) {
    return 'image/svg+xml';
  }
  return 'application/octet-stream';
}

/// MIME-Typ eines Rasterbilds für Ziele, die nur PNG, JPEG, GIF und BMP
/// kennen (Office-Pakete, SVG/PDF-Einbettung); alles andere gilt als PNG.
String rasterMediaType(List<int> b) => switch (sniffMediaType(b)) {
      final m && ('image/jpeg' || 'image/gif' || 'image/bmp') => m,
      _ => 'image/png',
    };

/// Breite × Höhe eines PNG/JPEG/GIF/BMP in Pixeln aus dem Dateikopf (ohne
/// Dekodieren), null = unbekannt.
({int w, int h})? imagePixelSize(List<int> b) {
  int be16(int o) => (b[o] << 8) | b[o + 1];
  int be32(int o) =>
      (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
  int le16(int o) => b[o] | (b[o + 1] << 8);
  int le32(int o) =>
      b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);
  try {
    if (b.length > 24 && b[0] == 0x89 && b[1] == 0x50) {
      return (w: be32(16), h: be32(20));
    }
    if (b.length > 10 && b[0] == 0x47 && b[1] == 0x49) {
      return (w: le16(6), h: le16(8));
    }
    if (b.length > 26 && b[0] == 0x42 && b[1] == 0x4D) {
      // Negative Höhe = von oben nach unten gespeichert.
      return (w: le32(18), h: le32(22).toSigned(32).abs());
    }
    if (b.length > 4 && b[0] == 0xFF && b[1] == 0xD8) {
      var o = 2;
      while (o + 9 < b.length) {
        // Füllbytes zwischen den Segmenten überspringen.
        if (b[o] != 0xFF) {
          o++;
          continue;
        }
        final m = b[o + 1];
        // Marker ohne Länge (SOI, TEM, RST0–7).
        if (m == 0xD8 || m == 0x01 || (m >= 0xD0 && m <= 0xD7)) {
          o += 2;
          continue;
        }
        // SOF0–SOF15 außer DHT (C4), JPG (C8), DAC (CC).
        if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
          return (w: be16(o + 7), h: be16(o + 5));
        }
        o += 2 + be16(o + 2);
      }
    }
  } on RangeError {
    return null;
  }
  return null;
}

/// Übliche Dateiendung (ohne Punkt) zu einem MIME-Typ, sonst `bin`.
String extensionForMediaType(String? mime) => switch (mime) {
      'image/png' => 'png',
      'image/jpeg' => 'jpg',
      'image/gif' => 'gif',
      'image/bmp' => 'bmp',
      'image/webp' => 'webp',
      'image/svg+xml' => 'svg',
      'image/emf' => 'emf',
      'image/wmf' => 'wmf',
      'image/vnd.microsoft.icon' => 'ico',
      'application/pdf' => 'pdf',
      'application/zip' => 'zip',
      'text/plain' => 'txt',
      _ => 'bin',
    };

/// Zugriff auf den Medienspeicher einer Map.
extension MindMapMedia on MindMap {
  /// Speicher der Map, null wenn das Paket keine Medien kennt.
  MapMedia? get media {
    final p = package;
    return p is MapMedia ? p : null;
  }

  /// Speicher der Map; ohne Paket wird ein [MemoryMedia] angelegt.
  MapMedia ensureMedia({MapMedia Function()? create}) {
    final existing = media;
    if (existing != null) return existing;
    final m = create?.call() ?? MemoryMedia();
    package = m;
    return m;
  }

  /// Alle Medien-IDs, auf die Zweige verweisen (Bilder und Anhänge).
  Set<String> get referencedMediaIds {
    final ids = <String>{};
    void walk(Topic t) {
      final img = t.image?.binId;
      if (img != null) ids.add(img);
      for (final a in t.attachments) {
        ids.add(a.binId);
      }
      t.children.forEach(walk);
      t.callouts.forEach(walk);
    }

    walk(root);
    floatingTopics.forEach(walk);
    final bg = backgroundImage?.binId;
    if (bg != null) ids.add(bg);
    return ids;
  }
}
