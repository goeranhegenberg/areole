// Pack & Go wie in der Referenz: ein ZIP mit der Map und allen verknüpften
// lokalen Dateien und Maps (erste Ebene), optional mit Kennwort (AES-256,
// öffnet mit 7-Zip/WinZip) und Kommentar. Die Links der eingepackten Map
// zeigen danach relativ auf `Verknüpfte Dateien/…`, damit das entpackte
// Paket auf jedem Rechner funktioniert.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../model/mind_map.dart';
import '../content/link_target.dart';
import 'local_files_stub.dart' if (dart.library.io) 'local_files_io.dart' as files;

/// Unterordner der verknüpften Dateien im ZIP.
const packLinkedFolder = 'Verknüpfte Dateien';

/// Eine verknüpfte Datei (gleicher Pfad von mehreren Zweigen = ein Eintrag).
class PackLink {
  PackLink(this.path, this.zipName);

  /// Absoluter Pfad auf der Platte.
  final String path;

  /// Name im ZIP (unter [packLinkedFolder]).
  final String zipName;
  final List<Topic> topics = [];

  /// Größe in Bytes, null = nicht gefunden.
  int? size;
}

class PackAndGo {
  PackAndGo._();

  /// Alle Datei-Links der Map (keine Webadressen, E-Mails, Zweig-Links,
  /// Ordner). [mapPath] = Pfad der Map (für relative Links).
  static List<PackLink> linkedFiles(MindMap map, {String? mapPath}) {
    final byPath = <String, PackLink>{};
    final used = <String>{};
    for (final t in map.allTopics) {
      final url = t.hyperlink?.url.trim();
      if (url == null || url.isEmpty) continue;
      if (LinkTarget.kindOf(url) != LinkKind.file) continue;
      if (url.contains('#')) continue; // Zweig in einer anderen Map: Datei davor
      if (!p.isAbsolute(_plain(url)) && mapPath == null) continue;
      final path = LinkTarget.resolvePath(url, mapPath: mapPath);
      final key = path.toLowerCase();
      final link = byPath.putIfAbsent(key, () {
        var name = p.basename(path);
        final base = p.basenameWithoutExtension(name), ext = p.extension(name);
        for (var i = 2; !used.add(name.toLowerCase()); i++) {
          name = '$base ($i)$ext';
        }
        return PackLink(path, name);
      });
      link.topics.add(t);
    }
    return byPath.values.toList();
  }

  static String _plain(String url) =>
      url.toLowerCase().startsWith('file:') ? Uri.parse(url).toFilePath() : url;

  /// Größen der Dateien nachschlagen (fehlende bleiben null).
  static Future<void> probe(List<PackLink> links) async {
    // Alle Dateien zugleich abfragen statt eine nach der anderen.
    await Future.wait([
      for (final l in links)
        files.localFileSize(l.path).then((size) => l.size = size),
    ]);
  }

  /// Baut das ZIP. [writeMap] schreibt die (umgeschriebene) Map im Format
  /// der Datei; [mapFileName] ist ihr Name im ZIP.
  static Future<Uint8List> build(
    MindMap map, {
    required String mapFileName,
    required Uint8List Function(MindMap map) writeMap,
    String? mapPath,
    String? password,
    String? comment,
    Future<Uint8List?> Function(String path)? readFile,
  }) async {
    final read = readFile ?? files.readLocalFile;
    final copy = map.deepCopy();
    final links = linkedFiles(copy, mapPath: mapPath);
    final archive = Archive();
    final missing = <String>[];
    final packed = <ArchiveFile>[];
    // Alle Dateien zugleich lesen; Reihenfolge im ZIP wie die Links.
    final contents = await Future.wait([for (final l in links) read(l.path)]);
    for (var i = 0; i < links.length; i++) {
      final l = links[i];
      final bytes = contents[i];
      if (bytes == null) {
        missing.add(l.path);
        continue;
      }
      packed.add(ArchiveFile.bytes('$packLinkedFolder/${l.zipName}', bytes));
      for (final t in l.topics) {
        t.hyperlink = Hyperlink(url: '$packLinkedFolder/${l.zipName}', absolute: false);
      }
    }
    final mapBytes = writeMap(copy);
    archive.addFile(ArchiveFile.bytes(mapFileName, mapBytes));
    packed.forEach(archive.addFile);
    final info = StringBuffer()
      ..writeln('Pack & Go – erstellt mit Areole Mindmap')
      ..writeln()
      ..writeln('Map: $mapFileName')
      ..writeln('Verknüpfte Dateien: ${links.length - missing.length}');
    if (missing.isNotEmpty) {
      info.writeln('Nicht gefunden (Link unverändert): ${missing.length}');
      for (final m in missing) {
        info.writeln('  $m');
      }
    }
    if (comment != null && comment.trim().isNotEmpty) {
      info
        ..writeln()
        ..writeln(comment.trim());
    }
    archive.addFile(ArchiveFile.bytes('Lies mich.txt', utf8.encode(info.toString().replaceAll('\n', '\r\n'))));
    if (comment != null && comment.trim().isNotEmpty) archive.comment = comment.trim();
    final pw = password == null || password.isEmpty ? null : password;
    return Uint8List.fromList(ZipEncoder(password: pw).encode(archive));
  }
}
