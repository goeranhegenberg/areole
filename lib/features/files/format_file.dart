// Eine geöffnete Datei in einem anderen Format als .mmap (.areole, OPML,
// Markdown, Text, XMind, Freeplane …) auf dem Desktop.
//
// Wie `MmapFile`: Speichern legt vorher eine Sicherung in `<appSupport>/backups`
// an und schreibt atomar (Temp-Datei + Umbenennen). Sperrdateien gibt es nur
// für .mmap (die Fremdprogramme kennen keine). Die Bytes beim Öffnen bzw.
// letzten Speichern bleiben als `original` für den Writer erhalten – Formate,
// die unbekannte Teile nicht im Modell halten, holen sie von dort.
//
// Nachbardateien (Freeplane-Bilder) laufen über [DiskSidecars]; eine
// `.canvas` löst ihre Datei-Knoten im Obsidian-Vault auf.

import 'dart:io';
import 'dart:typed_data';

import '../../format/canvas/canvas_format.dart';
import '../../format/canvas/canvas_source.dart' show canvasFormatId;
import '../../format/codec/map_format.dart';
import '../../format/mmap/mmap_file.dart';
import '../../model/mind_map.dart';
import 'disk_sidecars.dart';

class FormatFile {
  FormatFile._(this.path, this.format, this.original, this.config,
      this.sidecars);

  /// Pfad der Datei.
  String path;

  /// Format der Datei (am Inhalt erkannt bzw. beim Speichern gewählt).
  final MapFormat format;

  /// Bytes beim Öffnen bzw. nach dem letzten Speichern.
  Uint8List original;
  final MmapFileConfig config;

  /// Dateien neben der Map (null = keine, z. B. auf Android).
  final DiskSidecars? sidecars;
  DateTime? _knownModified;

  /// Liest [bytes] der Datei [path] in [format]: mit Nachbardateien
  /// ([sidecars]) und – für `.canvas` – mit Dateien aus dem Vault.
  static MindMap readAt(String path, MapFormat format, Uint8List bytes,
      {String? title, SidecarFiles? sidecars}) {
    MindMap read() => format.read(bytes, title: title, sidecars: sidecars);
    if (format.id == canvasFormatId) {
      return withCanvasFiles(canvasVaultResolver(path), read);
    }
    return read();
  }

  /// Öffnet [path] (schon gelesene [bytes]) im Format [format].
  static Future<(FormatFile, MindMap)> open(
    String path,
    MapFormat format,
    Uint8List bytes, {
    required MmapFileConfig config,
    String? title,
    bool sidecars = true,
  }) async {
    final files = sidecars ? DiskSidecars(path) : null;
    final map = readAt(path, format, bytes, title: title, sidecars: files);
    final f = FormatFile._(path, format, bytes, config, files)
      .._knownModified = await File(path).lastModified();
    return (f, map);
  }

  /// Legt [path] neu an (bzw. ersetzt die Datei) mit [map] im Format [format].
  /// [copyFrom] = Nachbardateien der bisherigen Datei („Speichern unter"):
  /// liegt [path] in einem anderen Ordner, werden sie mitkopiert.
  static Future<FormatFile> create(
    String path,
    MapFormat format,
    MindMap map, {
    required MmapFileConfig config,
    Uint8List? previewPng,
    bool sidecars = true,
    DiskSidecars? copyFrom,
    bool textExtras = true,
  }) async {
    final files = sidecars ? DiskSidecars(path) : null;
    if (files != null) copyFrom?.copyReadFilesTo(files);
    final f = FormatFile._(path, format, Uint8List(0), config, files);
    await f.save(map, previewPng: previewPng, textExtras: textExtras);
    return f;
  }

  /// Speichert [map]: Sicherung, atomar schreiben, Quellen übernehmen.
  Future<void> save(MindMap map,
      {Uint8List? previewPng, bool textExtras = true}) async {
    final now = DateTime.now();
    final bytes = format.write(
      map,
      original: original.isEmpty ? null : original,
      options: MapWriteOptions(
        previewPng: previewPng,
        userName: config.userName,
        userEmail: config.userEmail,
        now: now,
        sidecars: sidecars,
        textExtras: textExtras,
      ),
    );
    final target = File(path);
    if (await target.exists()) await MmapFile.backupFile(target, config, now);
    await writeFileAtomic(path, bytes);
    original = bytes;
    format.adopt(map, bytes);
    map.metadata.modified = DateTime(
        now.year, now.month, now.day, now.hour, now.minute, now.second);
    _knownModified = await target.lastModified();
  }

  /// Wurde die Datei seit dem Öffnen/Speichern von außen verändert?
  Future<bool> changedOnDisk() async {
    final f = File(path);
    if (!await f.exists()) return true;
    return (await f.lastModified()) != _knownModified;
  }
}
