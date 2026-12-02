// Dateien neben der Map auf dem Desktop (Windows, Linux, macOS).
//
// · [DiskSidecars] setzt `SidecarFiles` der Format-Schicht um: Freeplane-
//   Bilder liest es relativ zum Ordner der Map (auch `file:`-URIs und
//   absolute Pfade) und legt neue in `<map>_dateien/` ab. Es merkt sich, was
//   es gelesen hat – „Speichern unter" in einen anderen Ordner kopiert diese
//   Dateien mit ([copyReadFilesTo]), damit die Verweise am Ziel stimmen.
// · [canvasVaultResolver] löst `file`-Knoten einer `.canvas` im Obsidian-
//   Vault auf (Ordner mit `.obsidian` über der Datei, sonst ihr Ordner).
//
// Android und Web haben keine Nachbardateien (SAF bzw. Browser geben keinen
// Zugriff auf Geschwisterdateien) – dort gibt es diese Klassen nicht.

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../format/codec/sidecar_files.dart';

/// Größte Nachbardatei, die Areole liest (Bilder/Anhänge landen im Speicher).
const kMaxSidecarBytes = 64 * 1024 * 1024;

class DiskSidecars implements SidecarFiles {
  DiskSidecars(this.mapPath);

  /// Pfad der Map (die Datei muss noch nicht existieren).
  final String mapPath;

  /// Relative Verweise (mit `/`), die beim Lesen gefunden wurden.
  final Set<String> readRelative = {};

  /// Ordner für neue Nachbardateien, relativ zur Map.
  String get folderName => '${p.basenameWithoutExtension(mapPath)}_dateien';

  String get _dir => p.dirname(mapPath);

  @override
  Uint8List? read(String uri) {
    var path = uri;
    var relative = false;
    try {
      if (path.startsWith('file:')) {
        path = Uri.parse(path).toFilePath();
      } else if (!p.isAbsolute(path)) {
        relative = true;
        path = p.join(_dir, Uri.decodeFull(path));
      }
    } on FormatException {
      return null;
    } on UnsupportedError {
      return null;
    }
    final f = File(path);
    try {
      if (!f.existsSync() || f.lengthSync() > kMaxSidecarBytes) return null;
      final bytes = f.readAsBytesSync();
      if (relative) readRelative.add(uri);
      return bytes;
    } on FileSystemException {
      return null;
    }
  }

  @override
  String? write(String suggestedName, Uint8List bytes, {String? mimeType}) {
    final name = p.basename(suggestedName);
    final rel = '$folderName/$name';
    final f = File(p.join(_dir, folderName, name));
    try {
      // Unveränderte Bilder nicht neu schreiben (Änderungszeit bleibt).
      if (f.existsSync() && _same(f.readAsBytesSync(), bytes)) return rel;
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(bytes, flush: true);
      return rel;
    } on FileSystemException {
      return null;
    }
  }

  /// Kopiert die gelesenen relativen Nachbardateien neben [target] (gleicher
  /// relativer Pfad), wenn [target] in einem anderen Ordner liegt. Verweise,
  /// die aus dem Ordner herausführen (`../`), bleiben, wie sie sind;
  /// vorhandene Dateien am Ziel werden nicht überschrieben. Liefert die Zahl
  /// der kopierten Dateien.
  int copyReadFilesTo(DiskSidecars target) {
    if (p.equals(p.normalize(p.absolute(_dir)),
        p.normalize(p.absolute(target._dir)))) {
      return 0;
    }
    var n = 0;
    for (final uri in readRelative) {
      final rel = p.normalize(Uri.decodeFull(uri));
      if (p.isAbsolute(rel) || rel.split(RegExp(r'[\\/]')).contains('..')) {
        continue;
      }
      final from = File(p.join(_dir, rel));
      final to = File(p.join(target._dir, rel));
      try {
        if (!from.existsSync() || to.existsSync()) continue;
        to.parent.createSync(recursive: true);
        from.copySync(to.path);
        target.readRelative.add(uri);
        n++;
      } on FileSystemException {
        // Fehlt dann am Ziel – das Bild bleibt im Modell und in der Quelle.
      }
    }
    return n;
  }

  static bool _same(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Vault einer `.canvas`-Datei: der nächste Ordner über ihr, der `.obsidian`
/// enthält, sonst ihr eigener Ordner.
String canvasVaultOf(String canvasPath) {
  final start = p.dirname(p.absolute(canvasPath));
  var dir = start;
  while (true) {
    if (Directory(p.join(dir, '.obsidian')).existsSync()) return dir;
    final parent = p.dirname(dir);
    if (parent == dir) return start;
    dir = parent;
  }
}

/// Auflöser für `withCanvasFiles`: Pfade wie im `file`-Knoten (relativ zum
/// Vault, `/` als Trenner). Pfade außerhalb des Vaults liefern null.
Uint8List? Function(String vaultPath) canvasVaultResolver(String canvasPath) {
  final vault = p.normalize(canvasVaultOf(canvasPath));
  return (vaultPath) {
    final full = p.normalize(p.join(vault, vaultPath));
    if (!p.isWithin(vault, full)) return null;
    final f = File(full);
    try {
      if (!f.existsSync() || f.lengthSync() > kMaxSidecarBytes) return null;
      return f.readAsBytesSync();
    } on FileSystemException {
      return null;
    }
  };
}
