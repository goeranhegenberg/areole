// Vorlage für neue, leere Maps.
//
// Abgeleitet aus einer echten Datei von Referenz 17 (siehe
// mmap_template_data.dart): gleiche ZIP-Struktur, Eintragskommentare,
// XSDs, Stil-Defaults und Marker-Sets - damit die Referenz eine in Areole
// angelegte Map ohne Rückfrage öffnet.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_ids.dart';
import 'mmap_package.dart';
import 'mmap_reader.dart';
import 'mmap_template_data.dart';
import 'mmap_xml.dart';
import 'mmap_zip.dart';

/// Version, die die Referenz als Archiv-Kommentar einträgt.
const mmapTemplateVersion = '17.2.208';

class MmapTemplate {
  MmapTemplate._();

  /// Neues Paket einer leeren Map (frische OIds, Zeitstempel jetzt).
  static MmapPackage package({
    String rootText = 'Hauptthema',
    String userName = '',
    DateTime? now,
  }) {
    String attr(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('"', '&quot;')
        .replaceAll('<', '&lt;');
    final xml = mmapTemplateDocument
        .replaceAll('@MAP_OID@', newMmapId())
        .replaceAll('@ROOT_OID@', newMmapId())
        .replaceAll('@ROOT_TEXT@', attr(rootText))
        .replaceAll('@USER@', attr(userName))
        .replaceAll('@NOW@', formatMmDate(now ?? DateTime.now()));
    final time = MmapPackage.zipNow();
    MmapZipEntry xsd(String name, String gz, String ns) => MmapZipEntry(
          name: 'xsd/$name',
          bytes: Uint8List.fromList(
              const GZipDecoder().decodeBytes(base64.decode(gz))),
          comment: ns,
          lastModTime: time,
        );
    final entries = [
      MmapZipEntry(
        name: MmapPackage.documentEntry,
        bytes: Uint8List.fromList(utf8.encode(xml)),
        lastModTime: time,
        // Versionen der Namensräume wie die Referenz (ZIP-Zusatzfeld).
        localExtra: documentHeaderInfo(),
      ),
      xsd(xsdDeltaFile, mmapXsdDeltaGz,
          deltaNs),
      xsd(xsdApplicationFile, mmapXsdApplicationGz, apNs),
      MmapZipEntry(
        name: 'xsd/',
        isDirectory: true,
        lastModTime: time,
        compression: CompressionType.none,
      ),
      xsd(xsdCoreFile, mmapXsdCoreGz, corNs),
      MmapZipEntry(
        name: 'bin/',
        isDirectory: true,
        lastModTime: time,
        compression: CompressionType.none,
      ),
      xsd(xsdPrimitiveFile, mmapXsdPrimitiveGz, priNs),
      MmapZipEntry(
        name: MmapPackage.previewEntry,
        bytes: base64.decode(mmapBlankPreviewPng),
        comment: 'mmarch://${MmapPackage.previewEntry}',
        lastModTime: time,
      ),
    ];
    return MmapPackage(
      entries: entries,
      document: XmlDocument.parse(xml),
      archiveComment: mmapTemplateVersion,
    );
  }

  /// Neue leere Map mit Zentralthema [rootText] - der empfohlene Weg für
  /// „Neue Map", weil Zentralthema und Stile bereits .mmap-konform sind.
  /// Wie eine neue Map der Referenz hebt sie Aufgaben in allen Zweigen hervor
  /// (der Writer ergänzt beim Speichern `HighlightRollupOnly="0"`).
  static MindMap newMap({String rootText = 'Hauptthema', String userName = ''}) =>
      MmapReader.readPackage(package(rootText: rootText, userName: userName))
        ..taskHighlights = true;
}
