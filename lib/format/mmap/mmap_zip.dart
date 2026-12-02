// ZIP-Hülle einer .mmap auf Byte-Ebene.
//
// Die Referenz legt in jeder Datei Informationen ab, die ein gewöhnlicher
// ZIP-Leser verwirft: im lokalen Kopf von `Document.xml` steht ein
// Zusatzfeld (Kennung `MJHI`, 1068 Byte) mit den Versionen der
// Namensräume, mit denen die Datei geschrieben wurde. Fehlt es, lehnt die
// Referenz manche Dateien beim Öffnen ab („Unable to create document").
//
// Deshalb liest Areole das ZIP selbst: jeder Eintrag behält seinen lokalen
// Kopf samt Daten und seinen Eintrag im Inhaltsverzeichnis Byte für Byte.
// Unveränderte Einträge werden beim Speichern roh übernommen, geänderte neu
// komprimiert – mit den Kopffeldern (Versionen, Attribute, Zusatzfeld,
// Kommentar) des Originals. Neue Einträge bekommen die Kopffelder, die die
// Referenz schreibt.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'format_ids.dart';

/// Ein Eintrag, wie er im ZIP steht.
class ZipRecord {
  ZipRecord({
    required this.nameBytes,
    this.versionMadeBy = 20,
    this.versionNeededLocal = 20,
    this.versionNeededCentral = 0,
    this.flags = 0,
    this.method = 8,
    this.dosTime = 0,
    this.dosDate = 0,
    this.crc32 = 0,
    this.compressedSize = 0,
    this.uncompressedSize = 0,
    this.internalAttr = 0,
    this.externalAttr = 0,
    Uint8List? localExtra,
    Uint8List? centralExtra,
    Uint8List? commentBytes,
    this.localRaw,
    this.centralRaw,
    this.dataOffset = 0,
  }) : localExtra = localExtra ?? Uint8List(0),
       centralExtra = centralExtra ?? Uint8List(0),
       commentBytes = commentBytes ?? Uint8List(0);

  final Uint8List nameBytes;
  int versionMadeBy;
  int versionNeededLocal;
  int versionNeededCentral;
  int flags;
  int method;
  int dosTime;
  int dosDate;
  int crc32;
  int compressedSize;
  int uncompressedSize;
  int internalAttr;
  int externalAttr;
  Uint8List localExtra;
  Uint8List centralExtra;
  Uint8List commentBytes;

  /// Lokaler Kopf + Daten (+ Datendeskriptor) genau wie gelesen.
  final Uint8List? localRaw;

  /// Eintrag im Inhaltsverzeichnis genau wie gelesen.
  final Uint8List? centralRaw;

  /// Beginn der komprimierten Daten in [localRaw].
  final int dataOffset;

  String get name => (flags & 0x800) != 0
      ? utf8.decode(nameBytes, allowMalformed: true)
      : latin1.decode(nameBytes);

  String get comment => (flags & 0x800) != 0
      ? utf8.decode(commentBytes, allowMalformed: true)
      : latin1.decode(commentBytes);

  bool get isDirectory => name.endsWith('/');

  /// Komprimierte Daten (nur bei gelesenen Einträgen).
  Uint8List get rawData {
    final raw = localRaw!;
    return Uint8List.sublistView(raw, dataOffset, dataOffset + compressedSize);
  }

  /// Ausgepackter Inhalt.
  Uint8List decompress() {
    if (method == 0) return Uint8List.fromList(rawData);
    if (method == 8) {
      return Inflate(rawData, uncompressedSize: uncompressedSize).getBytes();
    }
    throw FormatException('ZIP-Kompression $method wird nicht unterstützt.');
  }

  /// Leere Kopie der Kopffelder (für einen neu geschriebenen Eintrag).
  ZipRecord template() => ZipRecord(
    nameBytes: nameBytes,
    versionMadeBy: versionMadeBy,
    versionNeededLocal: versionNeededLocal,
    versionNeededCentral: versionNeededCentral,
    // Datendeskriptor (Bit 3) schreiben wir nie.
    flags: flags & ~0x8,
    method: method,
    dosTime: dosTime,
    dosDate: dosDate,
    internalAttr: internalAttr,
    externalAttr: externalAttr,
    localExtra: localExtra,
    centralExtra: centralExtra,
    commentBytes: commentBytes,
  );
}

/// Gelesenes ZIP: Einträge in Reihenfolge des Inhaltsverzeichnisses.
class ZipContents {
  ZipContents(this.records, this.commentBytes);
  final List<ZipRecord> records;
  final Uint8List commentBytes;
}

const _sigLocal = 0x04034b50;
const _sigCentral = 0x02014b50;
const _sigEnd = 0x06054b50;
const _sigDescriptor = 0x08074b50;

/// Liest [bytes] als ZIP. Wirft [FormatException] bei ZIP64, Verschlüsselung
/// oder kaputten Strukturen (der Aufrufer fällt dann auf den
/// Standard-Leser zurück).
ZipContents readZipRecords(Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  int u16(int o) => d.getUint16(o, Endian.little);
  int u32(int o) => d.getUint32(o, Endian.little);
  void need(int end) {
    if (end > bytes.length) {
      throw const FormatException('ZIP endet zu früh.');
    }
  }

  // Ende des Inhaltsverzeichnisses (von hinten suchen, Kommentar ≤ 64 KiB).
  var eocd = -1;
  final stop = bytes.length - 22 - 0xFFFF;
  for (var i = bytes.length - 22; i >= 0 && i >= stop; i--) {
    if (u32(i) == _sigEnd && i + 22 + u16(i + 20) == bytes.length) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw const FormatException('Kein ZIP-Inhaltsverzeichnis.');
  final count = u16(eocd + 10);
  final cdSize = u32(eocd + 12);
  final cdOffset = u32(eocd + 16);
  if (count == 0xFFFF || cdOffset == 0xFFFFFFFF) {
    throw const FormatException('ZIP64 wird hier nicht gelesen.');
  }
  need(cdOffset + cdSize);
  final comment = Uint8List.fromList(
    bytes.sublist(eocd + 22, eocd + 22 + u16(eocd + 20)),
  );

  final records = <ZipRecord>[];
  var p = cdOffset;
  for (var n = 0; n < count; n++) {
    need(p + 46);
    if (u32(p) != _sigCentral) {
      throw const FormatException('ZIP-Inhaltsverzeichnis ist beschädigt.');
    }
    final flags = u16(p + 8);
    if ((flags & 0x1) != 0) {
      throw const FormatException('Verschlüsselte ZIP-Einträge.');
    }
    final nameLen = u16(p + 28), extraLen = u16(p + 30), commLen = u16(p + 32);
    final cEnd = p + 46 + nameLen + extraLen + commLen;
    need(cEnd);
    final compressed = u32(p + 20), uncompressed = u32(p + 24);
    final offset = u32(p + 42);
    if (compressed == 0xFFFFFFFF ||
        uncompressed == 0xFFFFFFFF ||
        offset == 0xFFFFFFFF) {
      throw const FormatException('ZIP64 wird hier nicht gelesen.');
    }
    // Lokaler Kopf.
    need(offset + 30);
    if (u32(offset) != _sigLocal) {
      throw const FormatException('Lokaler ZIP-Kopf fehlt.');
    }
    final lNameLen = u16(offset + 26), lExtraLen = u16(offset + 28);
    final dataStart = offset + 30 + lNameLen + lExtraLen;
    var end = dataStart + compressed;
    need(end);
    if ((u16(offset + 6) & 0x8) != 0) {
      // Datendeskriptor (mit oder ohne Signatur).
      end += (end + 4 <= bytes.length && u32(end) == _sigDescriptor) ? 16 : 12;
      need(end);
    }
    records.add(
      ZipRecord(
        nameBytes: Uint8List.fromList(bytes.sublist(p + 46, p + 46 + nameLen)),
        versionMadeBy: u16(p + 4),
        versionNeededCentral: u16(p + 6),
        versionNeededLocal: u16(offset + 4),
        flags: flags,
        method: u16(p + 10),
        dosTime: u16(p + 12),
        dosDate: u16(p + 14),
        crc32: u32(p + 16),
        compressedSize: compressed,
        uncompressedSize: uncompressed,
        internalAttr: u16(p + 36),
        externalAttr: u32(p + 38),
        localExtra: Uint8List.fromList(
          bytes.sublist(
            offset + 30 + lNameLen,
            offset + 30 + lNameLen + lExtraLen,
          ),
        ),
        centralExtra: Uint8List.fromList(
          bytes.sublist(p + 46 + nameLen, p + 46 + nameLen + extraLen),
        ),
        commentBytes: Uint8List.fromList(
          bytes.sublist(p + 46 + nameLen + extraLen, cEnd),
        ),
        // Ansichten ohne Kopie: die Bytes der Datei werden nie verändert
        // (der Writer kopiert den Zentralkopf, bevor er ihn anpasst).
        localRaw: Uint8List.sublistView(bytes, offset, end),
        centralRaw: Uint8List.sublistView(bytes, p, cEnd),
        dataOffset: dataStart - offset,
      ),
    );
    p = cEnd;
  }
  return ZipContents(records, comment);
}

/// Ein zu schreibender Eintrag: entweder roh übernommen ([record] mit
/// `localRaw`, [data] null) oder neu mit den Kopffeldern aus [record].
class ZipOut {
  ZipOut.raw(this.record) : data = null;
  ZipOut.fresh(this.record, this.data);
  final ZipRecord record;
  final Uint8List? data;
}

/// Schreibt die Einträge als ZIP (Kopffelder wie gelesen bzw. vorgegeben).
Uint8List writeZipRecords(
  List<ZipOut> entries,
  Uint8List comment, {
  int level = 6,
}) {
  final out = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  var offset = 0;
  for (final e in entries) {
    final r = e.record;
    if (e.data == null) {
      final local = r.localRaw!;
      out.add(local);
      final c = Uint8List.fromList(r.centralRaw!);
      ByteData.sublistView(c).setUint32(42, offset, Endian.little);
      central.add(c);
      offset += local.length;
      continue;
    }
    final data = e.data!;
    final stored = r.method == 0;
    final packed = stored ? data : Deflate(data, level: level).getBytes();
    final crc = getCrc32(data);
    final h = ByteData(30);
    h
      ..setUint32(0, _sigLocal, Endian.little)
      ..setUint16(4, r.versionNeededLocal, Endian.little)
      ..setUint16(6, r.flags, Endian.little)
      ..setUint16(8, stored ? 0 : 8, Endian.little)
      ..setUint16(10, r.dosTime, Endian.little)
      ..setUint16(12, r.dosDate, Endian.little)
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, packed.length, Endian.little)
      ..setUint32(22, data.length, Endian.little)
      ..setUint16(26, r.nameBytes.length, Endian.little)
      ..setUint16(28, r.localExtra.length, Endian.little);
    final c = ByteData(46);
    c
      ..setUint32(0, _sigCentral, Endian.little)
      ..setUint16(4, r.versionMadeBy, Endian.little)
      ..setUint16(6, r.versionNeededCentral, Endian.little)
      ..setUint16(8, r.flags, Endian.little)
      ..setUint16(10, stored ? 0 : 8, Endian.little)
      ..setUint16(12, r.dosTime, Endian.little)
      ..setUint16(14, r.dosDate, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, packed.length, Endian.little)
      ..setUint32(24, data.length, Endian.little)
      ..setUint16(28, r.nameBytes.length, Endian.little)
      ..setUint16(30, r.centralExtra.length, Endian.little)
      ..setUint16(32, r.commentBytes.length, Endian.little)
      ..setUint16(34, 0, Endian.little)
      ..setUint16(36, r.internalAttr, Endian.little)
      ..setUint32(38, r.externalAttr, Endian.little)
      ..setUint32(42, offset, Endian.little);
    out
      ..add(h.buffer.asUint8List())
      ..add(r.nameBytes)
      ..add(r.localExtra)
      ..add(packed);
    central
      ..add(c.buffer.asUint8List())
      ..add(r.nameBytes)
      ..add(r.centralExtra)
      ..add(r.commentBytes);
    offset += 30 + r.nameBytes.length + r.localExtra.length + packed.length;
  }
  final cd = central.takeBytes();
  final end = ByteData(22)
    ..setUint32(0, _sigEnd, Endian.little)
    ..setUint16(8, entries.length, Endian.little)
    ..setUint16(10, entries.length, Endian.little)
    ..setUint32(12, cd.length, Endian.little)
    ..setUint32(16, offset, Endian.little)
    ..setUint16(20, comment.length, Endian.little);
  out
    ..add(cd)
    ..add(end.buffer.asUint8List())
    ..add(comment);
  return out.takeBytes();
}

/// DOS-Zeit/-Datum aus den Feldern von [t] (die Referenz schreibt UTC).
(int time, int date) dosDateTime(DateTime t) => (
  (t.hour << 11) | (t.minute << 5) | (t.second ~/ 2),
  ((t.year - 1980).clamp(0, 127) << 9) | (t.month << 5) | t.day,
);

/// DOS-Zeit/-Datum als [DateTime] mit denselben Feldern (Ortszeit-Objekt).
DateTime dosToDateTime(int time, int date) => DateTime(
  ((date >> 9) & 0x7f) + 1980,
  (date >> 5) & 0xf,
  date & 0x1f,
  (time >> 11) & 0x1f,
  (time >> 5) & 0x3f,
  (time & 0x1f) * 2,
);

/// Kopffeld-Vorgaben der Referenz für einen neuen Eintrag [name].
ZipRecord newZipRecord(String name, {String comment = '', DateTime? time}) {
  final (t, d) = dosDateTime(time ?? DateTime.now().toUtc());
  final ascii =
      name.codeUnits.every((c) => c < 0x80) &&
      comment.codeUnits.every((c) => c < 0x80);
  final lower = name.toLowerCase();
  return ZipRecord(
    nameBytes: Uint8List.fromList(utf8.encode(name)),
    flags: ascii ? 0 : 0x800,
    method: name.endsWith('/') ? 0 : 8,
    dosTime: t,
    dosDate: d,
    // Die Referenz markiert XML/XSD als Text.
    internalAttr: lower.endsWith('.xml') || lower.endsWith('.xsd') ? 1 : 0,
    commentBytes: Uint8List.fromList(utf8.encode(comment)),
  );
}

/// Zusatzfeld `MJHI` im lokalen Kopf von `Document.xml`, wie Referenz 17
/// es für neue Dateien schreibt: Kennung, Anzahl, dann je Namensraum
/// 265 Byte (Länge, URI null-terminiert auf 255 Byte, Versionsnummern).
Uint8List documentHeaderInfo() {
  const entries = [
    (deltaNs, 1, 17),
    (corNs, 1, 17),
    (priNs, 4, 17),
    (internalSchemaUri, 0, 0),
  ];
  final b = ByteData(8 + entries.length * 265);
  final tag = ascii.encode('MJHI');
  for (var i = 0; i < 4; i++) {
    b.setUint8(i, tag[i]);
  }
  b.setUint32(4, entries.length, Endian.little);
  var o = 8;
  for (final (uri, major, build) in entries) {
    b.setUint16(o, 265, Endian.little);
    final u = ascii.encode(uri);
    for (var i = 0; i < u.length && i < 254; i++) {
      b.setUint8(o + 2 + i, u[i]);
    }
    b.setUint16(o + 257, major, Endian.little);
    b.setUint16(o + 263, build, Endian.little);
    o += 265;
  }
  return b.buffer.asUint8List();
}
