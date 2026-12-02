// ZIP-Hülle einer .mmap-Datei.
//
// Eine .mmap ist ein ZIP mit `Document.xml`, `Preview.png`, `xsd/*.xsd` und
// optional `bin/<GUID>.bin` (Bilder, Anhänge). Die Referenz schreibt pro
// Eintrag einen Kommentar (`mmarch://Preview.png`, bei den XSDs die
// Namespace-URI), einen Archiv-Kommentar mit ihrer Version (`17.2.208`) und
// im lokalen Kopf von `Document.xml` ein Zusatzfeld (siehe mmap_zip.dart).
// Alles das wird beim Speichern unverändert übernommen: unveränderte
// Einträge Byte für Byte, geänderte mit den Kopffeldern des Originals.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../model/map_media.dart';
import 'mmap_ids.dart';
import 'mmap_zip.dart';

/// Ein Eintrag im ZIP (Datei oder Verzeichnis), so wie er gelesen wurde.
class MmapZipEntry {
  MmapZipEntry({
    required this.name,
    this.bytes,
    this.comment,
    this.lastModTime,
    this.isDirectory = false,
    this.compression,
    this.record,
    this.localExtra,
  }) : _readBytes = bytes;

  final String name;

  /// Inhalt (null bei Verzeichnissen).
  Uint8List? bytes;

  /// Eintragskommentar (z. B. `mmarch://Preview.png`).
  String? comment;

  /// Sekunden seit Epoche (DOS-Zeitfelder als Ortszeit gelesen).
  int? lastModTime;
  final bool isDirectory;
  CompressionType? compression;

  /// Kopf und Daten genau wie gelesen (null bei neuen Einträgen).
  final ZipRecord? record;

  /// Zusatzfeld des lokalen Kopfs für einen neuen Eintrag (`Document.xml`
  /// neuer Maps bekommt das Feld der Referenz).
  final Uint8List? localExtra;

  /// Inhalt beim Lesen – unverändert ⇒ der Eintrag wird roh übernommen.
  final Uint8List? _readBytes;
  String? _readComment;

  /// Kann der Eintrag Byte für Byte übernommen werden?
  bool get unchanged =>
      record?.localRaw != null &&
      identical(bytes, _readBytes) &&
      comment == _readComment;

  MmapZipEntry copy() => MmapZipEntry(
        name: name,
        bytes: bytes,
        comment: comment,
        lastModTime: lastModTime,
        isDirectory: isDirectory,
        compression: compression,
        record: record,
        localExtra: localExtra,
      ).._readComment = _readComment;
}

/// Opake Paketdaten einer gelesenen .mmap (liegt in `MindMap.package`).
///
/// Zugleich der Medienspeicher der Map ([MapMedia]): Bilder und Anhänge sind
/// die Einträge `bin/<id>.bin`.
class MmapPackage implements MapMedia {
  MmapPackage({
    required this.entries,
    required this.document,
    this.archiveComment,
  });

  /// Name des Hauptdokuments im ZIP.
  static const documentEntry = 'Document.xml';

  /// Name der Vorschau im ZIP.
  static const previewEntry = 'Preview.png';

  /// Alle ZIP-Einträge in Originalreihenfolge.
  final List<MmapZipEntry> entries;

  /// Geparstes `Document.xml` (Quelle aller `source`-Elemente).
  final XmlDocument document;

  /// Archiv-Kommentar (Version der Referenz, z. B. `17.2.208`).
  String? archiveComment;

  /// Archiv-Kommentar beim Lesen (Text und Bytes) – unverändert ⇒ roh.
  (String?, Uint8List?) _readComment = (null, null);

  /// Über [addBin] hinzugefügte Einträge (unbenutzte verwirft der Writer).
  final Set<String> addedBins = {};

  /// Liest ein .mmap-ZIP.
  ///
  /// Wirft [FormatException], wenn das ZIP kein `Document.xml` enthält.
  static MmapPackage decode(Uint8List bytes) {
    List<MmapZipEntry> entries;
    String? archiveComment;
    Uint8List? rawComment;
    try {
      final zip = readZipRecords(bytes);
      entries = [
        for (final r in zip.records)
          MmapZipEntry(
            name: r.name,
            bytes: r.isDirectory ? null : r.decompress(),
            comment: r.commentBytes.isEmpty ? null : r.comment,
            lastModTime: dosToDateTime(r.dosTime, r.dosDate)
                    .millisecondsSinceEpoch ~/
                1000,
            isDirectory: r.isDirectory,
            compression:
                r.method == 0 ? CompressionType.none : CompressionType.deflate,
            record: r,
          ).._readComment = r.commentBytes.isEmpty ? null : r.comment,
      ];
      rawComment = zip.commentBytes;
      archiveComment = rawComment.isEmpty
          ? null
          : utf8.decode(rawComment, allowMalformed: true);
    } on Object {
      // Ungewöhnliches ZIP (ZIP64, verschlüsselt …): Standard-Leser, beim
      // Speichern werden alle Einträge neu geschrieben.
      final (e, c) = _decodeWithArchive(bytes);
      entries = e;
      archiveComment = c;
    }
    final doc = entries
        .where((e) => e.name == documentEntry && e.bytes != null)
        .firstOrNull;
    if (doc == null) {
      throw const FormatException(
          'In der .mmap fehlt Document.xml - ist das wirklich eine .mmap-Mindmap?');
    }
    final XmlDocument xml;
    try {
      xml = XmlDocument.parse(_decodeUtf8(doc.bytes!));
    } on XmlException catch (e) {
      throw FormatException('Document.xml ist kein gültiges XML: $e');
    }
    return MmapPackage(
      entries: entries,
      document: xml,
      archiveComment: archiveComment,
    ).._readComment = (archiveComment, rawComment);
  }

  static (List<MmapZipEntry>, String?) _decodeWithArchive(Uint8List bytes) {
    final decoder = ZipDecoder();
    final Archive archive;
    try {
      archive = decoder.decodeBytes(bytes);
    } on Object catch (e) {
      throw FormatException('Datei ist kein gültiges .mmap-ZIP ($e).');
    }
    final comments = <String, String>{
      for (final h in decoder.directory.fileHeaders)
        if (h.fileComment.isNotEmpty) h.filename: h.fileComment,
    };
    final entries = <MmapZipEntry>[
      for (final f in archive)
        MmapZipEntry(
          name: f.name,
          bytes: f.isFile ? (f.readBytes() ?? Uint8List(0)) : null,
          comment: comments[f.name],
          lastModTime: f.lastModTime,
          isDirectory: !f.isFile,
          compression: f.compression,
        ),
    ];
    final comment = decoder.directory.zipFileComment;
    return (entries, comment.isEmpty ? null : comment);
  }

  static String _decodeUtf8(Uint8List bytes) {
    var start = 0;
    if (bytes.length >= 3 &&
        bytes[0] == 0xef &&
        bytes[1] == 0xbb &&
        bytes[2] == 0xbf) {
      start = 3;
    }
    return utf8.decode(bytes.sublist(start), allowMalformed: true);
  }

  MmapZipEntry? entry(String name) =>
      entries.where((e) => e.name == name).firstOrNull;

  /// Bytes eines Bildes/Anhangs (`bin/<binId>.bin`) oder null.
  Uint8List? binBytes(String binId) => entry('bin/$binId.bin')?.bytes;

  /// Alle Bin-IDs im Paket.
  Iterable<String> get binIds => entries
      .where((e) => e.name.startsWith('bin/') && e.name.endsWith('.bin'))
      .map((e) => e.name.substring(4, e.name.length - 4));

  /// Legt Binärdaten (Bild/Anhang) ab und liefert die neue Bin-ID.
  ///
  /// Nicht referenzierte Bins verwirft der Writer beim Speichern.
  String addBin(Uint8List bytes, {String? binId}) {
    final id = binId ?? newGuidString();
    final name = 'bin/$id.bin';
    entries.removeWhere((e) => e.name == name);
    addedBins.add(name);
    entries.add(MmapZipEntry(
      name: name,
      bytes: bytes,
      comment: 'mmarch://$name',
      lastModTime: zipNow(),
    ));
    return id;
  }

  // ------------------------------------------------------------ MapMedia

  @override
  Uint8List? read(String id) => binBytes(id);

  @override
  String add(Uint8List bytes, {String? mimeType, String? name, String? id}) =>
      addBin(bytes, binId: id);

  @override
  Iterable<String> get ids => binIds;

  @override
  String? mimeTypeOf(String id) {
    final b = binBytes(id);
    return b == null ? null : sniffMediaType(b);
  }

  /// Ersetzt die Vorschau (z. B. nach dem Speichern mit neuem Rendering).
  void setPreview(Uint8List png) {
    final e = entry(previewEntry);
    if (e != null) {
      e.bytes = png;
      e.lastModTime = zipNow();
    } else {
      entries.add(MmapZipEntry(
        name: previewEntry,
        bytes: png,
        comment: 'mmarch://$previewEntry',
        lastModTime: zipNow(),
      ));
    }
  }

  /// Baut das ZIP. [replacements] ersetzt Inhalte einzelner Einträge;
  /// [keep] entscheidet, ob ein Eintrag überhaupt geschrieben wird.
  ///
  /// Unveränderte Einträge werden Byte für Byte übernommen, geänderte mit
  /// den Kopffeldern des Originals (Versionen, Attribute, Zusatzfeld,
  /// Kommentar) neu komprimiert, neue mit den Kopffeldern der Referenz.
  Uint8List encode({
    Map<String, Uint8List> replacements = const {},
    bool Function(MmapZipEntry entry)? keep,
  }) {
    final now = DateTime.now().toUtc();
    final written = <String>{};
    final out = <ZipOut>[];
    for (final e in entries) {
      if (keep != null && !keep(e)) continue;
      written.add(e.name);
      final replaced = replacements[e.name];
      if (replaced == null && e.unchanged) {
        out.add(ZipOut.raw(e.record!));
        continue;
      }
      final tmpl = e.record;
      final ZipRecord r;
      if (tmpl != null) {
        r = tmpl.template();
        if (e.comment != (tmpl.commentBytes.isEmpty ? null : tmpl.comment)) {
          r.commentBytes = Uint8List.fromList(utf8.encode(e.comment ?? ''));
        }
      } else {
        r = newZipRecord(
          e.name,
          comment: e.comment ?? '',
          time: e.lastModTime == null
              ? now
              : DateTime.fromMillisecondsSinceEpoch(e.lastModTime! * 1000),
        );
        if (e.localExtra != null) r.localExtra = e.localExtra!;
      }
      r.method =
          e.isDirectory || e.compression == CompressionType.none ? 0 : 8;
      if (replaced != null ||
          (tmpl != null && !identical(e.bytes, e._readBytes))) {
        final (t, d) = dosDateTime(now);
        r
          ..dosTime = t
          ..dosDate = d;
      }
      out.add(ZipOut.fresh(
        r,
        e.isDirectory ? Uint8List(0) : (replaced ?? e.bytes ?? Uint8List(0)),
      ));
    }
    for (final r in replacements.entries) {
      if (written.contains(r.key)) continue;
      out.add(ZipOut.fresh(
          newZipRecord(r.key, comment: 'mmarch://${r.key}', time: now),
          r.value));
    }
    final (readText, readBytes) = _readComment;
    final comment = readBytes != null && archiveComment == readText
        ? readBytes
        : Uint8List.fromList(utf8.encode(archiveComment ?? ''));
    return writeZipRecords(out, comment);
  }

  /// Zeitstempel für neue ZIP-Einträge. Die Referenz legt die DOS-Zeit in UTC
  /// ab; der Encoder rechnet in Ortszeit - also UTC-Felder als Ortszeit.
  static int zipNow() {
    final u = DateTime.now().toUtc();
    return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second)
            .millisecondsSinceEpoch ~/
        1000;
  }
}
