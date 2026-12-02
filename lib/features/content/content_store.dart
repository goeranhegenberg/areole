// Binärinhalte am Zweig: Bilder und Anhänge liegen im Medienspeicher der Map
// (`MapMedia`: bei .mmap `bin/<GUID>.bin`, bei .areole `media/…`, sonst im
// Speicher). Hier werden sie abgelegt, gelesen, für die Map-Fläche dekodiert
// und zum Öffnen temporär entpackt.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../format/mmap/mmap_template.dart';
import '../../model/mind_map.dart';

abstract final class ContentStore {
  /// Medienspeicher der Map; neue Maps (ohne Paket) bekommen das
  /// .mmap-Template, damit Bilder einen Platz haben. Der .mmap-Writer
  /// behandelt die Map dann wie eine gelesene Datei (Zentralthema ohne Quelle
  /// wird neu gebaut); alle anderen Formate lesen die Medien über `MapMedia`.
  static MapMedia ensurePackage(MindMap map) {
    final existing = map.media;
    if (existing != null) return existing;
    final pkg = MmapTemplate.package(rootText: map.root.text);
    map.package = pkg;
    map.metadata.created ??= DateTime.now();
    return pkg;
  }

  /// Legt [bytes] im Medienspeicher ab und liefert die ID (GUID).
  static String addBin(MindMap map, Uint8List bytes, {String? name}) =>
      ensurePackage(map).add(bytes, name: name);

  /// Inhalt eines Mediums, null wenn nicht vorhanden.
  static Uint8List? binBytes(MindMap map, String binId) =>
      map.media?.read(binId);

  /// Pixelmaß eines Bildes (null = kein lesbares Bild).
  static Future<ui.Size?> imageSize(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final s = ui.Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      codec.dispose();
      return s;
    } catch (_) {
      return null;
    }
  }

  /// Bildgröße in mm (Referenz: `ImageSize`) für ein Bild mit [px]
  /// Pixeln: 96 dpi, höchstens [maxMm] breit/hoch.
  static ui.Size imageSizeMm(ui.Size px, {double maxMm = 50}) {
    const mmPerPx = 25.4 / 96;
    var w = px.width * mmPerPx, h = px.height * mmPerPx;
    final f = [1.0, maxMm / w, maxMm / h].reduce((a, b) => a < b ? a : b);
    w *= f;
    h *= f;
    double r(double v) => (v * 100).roundToDouble() / 100;
    return ui.Size(r(w), r(h));
  }

  /// Schreibt einen Anhang in einen temporären Ordner (zum Öffnen mit der
  /// Standard-App) und liefert den Pfad.
  static Future<String> extractAttachment(
    MindMap map,
    Attachment a, {
    Directory? tempRoot,
  }) async {
    final bytes = binBytes(map, a.binId);
    if (bytes == null) {
      throw StateError(
        'Der Anhang „${a.name}" fehlt in der Datei (bin/${a.binId}.bin). '
        'Bitte erneut anhängen.',
      );
    }
    final root = tempRoot ?? await getTemporaryDirectory();
    final dir = Directory(p.join(root.path, 'areole_anhaenge', a.binId));
    await dir.create(recursive: true);
    final name = safeFileName(a.name.isEmpty ? 'anhang.bin' : a.name);
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Dateiname ohne Pfadanteile und Zeichen, die Windows nicht erlaubt.
  static String safeFileName(String name) {
    final base = name.split(RegExp(r'[\\/]')).last;
    final cleaned = base.replaceAll(RegExp(r'[<>:"|?*\x00-\x1f]'), '_').trim();
    return cleaned.isEmpty ? 'anhang.bin' : cleaned;
  }

  /// [name] als Dateiname: Zeichen, die Windows nicht erlaubt (auch
  /// Schrägstriche), werden zu `_`.
  static String cleanFileName(String name) =>
      name.trim().replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');

  /// Erste freie Datei `name.ext`, `name (2).ext` … in [dir] (nie
  /// überschreiben). [name] wird mit [cleanFileName] bereinigt.
  static File freeFile(Directory dir, String name, String ext) {
    final safe = cleanFileName(name);
    var file = File(p.join(dir.path, '$safe.$ext'));
    for (var i = 2; file.existsSync(); i++) {
      file = File(p.join(dir.path, '$safe ($i).$ext'));
    }
    return file;
  }
}
