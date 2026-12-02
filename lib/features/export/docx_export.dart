// Word-Export (.docx, Office Open XML) ohne Office: Gliederung als
// Überschriften 1–9, Notizen als Absätze, Markierungen als Text
// (wie in der Referenz „Exportieren → Microsoft Word").

import 'dart:typed_data';

import '../../format/office/ooxml.dart';
import '../../model/mind_map.dart';
import 'outline_model.dart';

class DocxOptions {
  const DocxOptions({
    this.numbering = true,
    this.includeNotes = true,
    this.includeMarkers = true,
    this.visibleOnly = false,
    this.title,
  });

  /// Gliederungsnummern „1.2.3" vor den Überschriften.
  final bool numbering;
  final bool includeNotes;
  final bool includeMarkers;
  final bool visibleOnly;

  /// Dokumenttitel (Standard: Text des Hauptthemas).
  final String? title;
}

class DocxExport {
  DocxExport._();

  static Uint8List export(MindMap map, {DocxOptions options = const DocxOptions(), DateTime? now}) {
    final outline = buildOutline(map, visibleOnly: options.visibleOnly);
    final title = options.title ?? map.root.text;
    final body = StringBuffer();
    for (final e in outline) {
      if (e.level == 0) {
        body.write(_para(e.text, style: 'Title'));
      } else {
        final level = e.level.clamp(1, 9);
        final box = options.includeMarkers ? checkboxOf(e.topic) : '';
        final label = box.isEmpty ? e.text : '$box ${e.text}';
        final text = options.numbering && e.number.isNotEmpty
            ? '${e.number}  $label'
            : label;
        body.write(_para(text, style: 'Heading$level'));
      }
      final markers = e.markersWithoutProgress;
      if (options.includeMarkers && markers.isNotEmpty) {
        body.write(_para(markers.join(' · '), style: 'Markers'));
      }
      final link = e.topic.hyperlink?.url;
      if (link != null && link.isNotEmpty) {
        body.write(_para('Link: $link', style: 'Markers'));
      }
      if (options.includeNotes) {
        final notes = e.notes;
        if (notes != null) {
          for (final line in notes.split('\n')) {
            body.write(_para(line, style: 'Notes'));
          }
        }
      }
    }
    final created = (now ?? DateTime.now()).toUtc();
    final files = <String, String>{
      '[Content_Types].xml': _contentTypes,
      '_rels/.rels': _rels,
      'word/_rels/document.xml.rels': _docRels,
      'word/document.xml': _document(body.toString()),
      'word/styles.xml': _styles,
      'word/settings.xml': _settings,
      'docProps/core.xml': ooxmlCoreProps(title, created),
      'docProps/app.xml': _app,
    };
    return buildOoxmlPackage(files, time: created);
  }

  static String _para(String text, {required String style}) {
    final runs = StringBuffer();
    // Tabs und Zeilenumbrüche im Thementext als Word-Elemente.
    final lines = text.split(RegExp(r'\r?\n'));
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) runs.write('<w:r><w:br/></w:r>');
      final parts = lines[i].split('\t');
      for (var j = 0; j < parts.length; j++) {
        if (j > 0) runs.write('<w:r><w:tab/></w:r>');
        if (parts[j].isEmpty) continue;
        runs.write('<w:r><w:t xml:space="preserve">${ooxmlEscape(parts[j])}</w:t></w:r>');
      }
    }
    return '<w:p><w:pPr><w:pStyle w:val="$style"/></w:pPr>$runs</w:p>';
  }

  static String _document(String body) =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:document xmlns:w="$_w" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<w:body>$body'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1417" w:right="1417" w:bottom="1134" w:left="1417" '
      'w:header="708" w:footer="708" w:gutter="0"/></w:sectPr>'
      '</w:body></w:document>';

  static const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

  static const _contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
      '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
      '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
      '</Types>';

  static const _rels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
      '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
      '</Relationships>';

  static const _docRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/>'
      '</Relationships>';

  static const _app =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
      '<Application>Areole Mindmap</Application></Properties>';

  static const _settings =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:settings xmlns:w="$_w"><w:defaultTabStop w:val="708"/>'
      '<w:characterSpacingControl w:val="doNotCompress"/></w:settings>';

  /// Formatvorlagen im INTSODE-Stil: Tinte für Text, Signalblau für
  /// Überschriften 1, Muted für Markierungen.
  static String get _styles {
    final headings = StringBuffer();
    const sizes = [32, 28, 26, 24, 22, 22, 22, 22, 22];
    const colors = ['009FE3', '101820', '101820', '2E3338', '2E3338', '2E3338', '2E3338', '2E3338', '2E3338'];
    for (var i = 1; i <= 9; i++) {
      headings.write('<w:style w:type="paragraph" w:styleId="Heading$i">'
          '<w:name w:val="heading $i"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>'
          '<w:uiPriority w:val="9"/><w:qFormat/>'
          // „Mit nächstem Absatz zusammenhalten" nur für Ebene 1–2: In
          // Packlisten ist jeder Punkt eine Überschrift – eine durchgehende
          // keepNext-Kette würde ganze Äste auf die nächste Seite schieben.
          '<w:pPr>${i <= 2 ? '<w:keepNext/>' : ''}'
          '<w:spacing w:before="${i == 1 ? 360 : (i == 2 ? 160 : 40)}" w:after="${i <= 2 ? 60 : 20}"/>'
          '<w:ind w:left="${(i - 1) * 284}"/><w:outlineLvl w:val="${i - 1}"/></w:pPr>'
          '<w:rPr>${i <= 3 ? '<w:b/>' : ''}<w:color w:val="${colors[i - 1]}"/>'
          '<w:sz w:val="${sizes[i - 1]}"/></w:rPr></w:style>');
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<w:styles xmlns:w="$_w">'
        '<w:docDefaults><w:rPrDefault><w:rPr>'
        '<w:rFonts w:ascii="Inter" w:hAnsi="Inter" w:eastAsia="Inter" w:cs="Arial"/>'
        '<w:color w:val="2E3338"/><w:sz w:val="21"/><w:lang w:val="de-DE"/>'
        '</w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="80" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
        '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/>'
        '<w:next w:val="Normal"/><w:qFormat/><w:pPr><w:spacing w:after="240"/></w:pPr>'
        '<w:rPr><w:b/><w:color w:val="101820"/><w:sz w:val="44"/></w:rPr></w:style>'
        '$headings'
        '<w:style w:type="paragraph" w:customStyle="1" w:styleId="Markers"><w:name w:val="Markierungen"/>'
        '<w:basedOn w:val="Normal"/><w:pPr><w:spacing w:after="40"/></w:pPr>'
        '<w:rPr><w:color w:val="6B7378"/><w:sz w:val="18"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:customStyle="1" w:styleId="Notes"><w:name w:val="Notizen"/>'
        '<w:basedOn w:val="Normal"/><w:pPr><w:spacing w:after="60"/><w:ind w:left="284"/></w:pPr>'
        '<w:rPr><w:i/><w:color w:val="2E3338"/></w:rPr></w:style>'
        '</w:styles>';
  }
}

/// Text für XML-Inhalte und -Attribute (inkl. Entfernen verbotener Zeichen).
/// Weiterleitung auf [ooxmlEscape] (format/office/ooxml.dart).
String xmlEscape(String s) => ooxmlEscape(s);
