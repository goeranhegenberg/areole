// Gemeinsame Bausteine für Office-Open-XML-Pakete (Word, Excel, PowerPoint):
// ZIP bauen, XML-Text maskieren, Kern-Eigenschaften. Reines Dart, ohne
// Office – die Dateien entstehen direkt aus Bytes.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../model/map_media.dart';

// Weiterleitung: der Bildkopf-Parser lebt jetzt in model/map_media.dart.
export '../../model/map_media.dart' show imagePixelSize;

/// Text für XML-Inhalte und -Attribute (verbotene Steuerzeichen entfernt).
String ooxmlEscape(String s) => s
    .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F￾￿]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// XML-Deklaration, wie Office sie schreibt.
const ooxmlDecl = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

/// Packt [parts] (Pfad → Text oder Bytes) als ZIP. `[Content_Types].xml`
/// kommt zuerst (manche Leser erwarten das), sonst bleibt die Reihenfolge.
Uint8List buildOoxmlPackage(Map<String, Object> parts, {DateTime? time}) {
  final archive = Archive();
  final names = [
    if (parts.containsKey('[Content_Types].xml')) '[Content_Types].xml',
    ...parts.keys.where((k) => k != '[Content_Types].xml'),
  ];
  final stamp = (time ?? DateTime.now());
  for (final name in names) {
    final v = parts[name]!;
    final bytes = v is String ? utf8.encode(v) : v as List<int>;
    final f = ArchiveFile(name, bytes.length, bytes)
      ..lastModTime = stamp.millisecondsSinceEpoch ~/ 1000;
    archive.addFile(f);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// `docProps/core.xml` mit Titel, Erzeuger und Zeitpunkt.
String ooxmlCoreProps(String title, DateTime created, {String? author}) {
  final iso = '${created.toUtc().toIso8601String().split('.').first}Z';
  return '$ooxmlDecl'
      '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" '
      'xmlns:dcmitype="http://purl.org/dc/dcmitype/" '
      'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
      '<dc:title>${ooxmlEscape(title)}</dc:title>'
      '<dc:creator>${ooxmlEscape(author ?? 'Areole Mindmap')}</dc:creator>'
      '<cp:lastModifiedBy>Areole Mindmap</cp:lastModifiedBy>'
      '<dcterms:created xsi:type="dcterms:W3CDTF">$iso</dcterms:created>'
      '<dcterms:modified xsi:type="dcterms:W3CDTF">$iso</dcterms:modified>'
      '</cp:coreProperties>';
}

/// `docProps/app.xml` (Erzeuger-Kennung).
String ooxmlAppProps({String extra = ''}) => '$ooxmlDecl'
    '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" '
    'xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">'
    '<Application>Areole Mindmap</Application>$extra</Properties>';

/// Beziehungen eines Teils: Liste aus (Id, Typ-Kürzel oder volle URI, Ziel).
String ooxmlRels(List<(String id, String type, String target)> rels) {
  final sb = StringBuffer('$ooxmlDecl'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
  for (final (id, type, target) in rels) {
    final uri = type.startsWith('http') ? type : '$relNs/$type';
    sb.write('<Relationship Id="$id" Type="$uri" Target="${ooxmlEscape(target)}"/>');
  }
  sb.write('</Relationships>');
  return sb.toString();
}

/// Namensraum der Office-Beziehungstypen.
const relNs = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Beziehungstyp der Kern-Eigenschaften (anderer Namensraum).
const relCoreProps =
    'http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties';

/// Erkennt den Bildtyp an der Signatur (Endung und MIME-Typ fürs Paket);
/// Unbekanntes gilt als PNG.
({String ext, String mime}) imageKind(List<int> b) {
  final mime = rasterMediaType(b);
  return (ext: mime == 'image/jpeg' ? 'jpeg' : extensionForMediaType(mime), mime: mime);
}
