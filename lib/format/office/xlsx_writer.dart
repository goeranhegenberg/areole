// Kleiner Excel-Schreiber (.xlsx, SpreadsheetML) ohne Office: Tabellenblätter
// mit echten Zellentypen (Text, Zahl, Datum, Prozent, Wahrheitswert),
// fixierter Kopfzeile, AutoFilter, Spaltenbreiten und Zeilengliederung
// (Excel-Gruppierung „+/−"). Reines Dart.

import 'dart:typed_data';

import '../../model/day_math.dart';
import 'ooxml.dart';

/// Zellformat (Index in `styles.xml`, `cellXfs`).
enum XlsxStyle {
  normal(0),
  header(1),
  date(2),
  dateTime(3),
  percent(4),
  integer(5),
  decimal(6),
  bold(7),
  wrap(8),
  currency(9);

  const XlsxStyle(this.xf);
  final int xf;
}

/// Eine Zelle. [value] ist `String`, `num`, `bool`, `DateTime` oder null.
class XlsxCell {
  const XlsxCell(this.value, {this.style});

  final Object? value;

  /// null = passend zum Typ (Datum → Datumsformat, sonst Standard).
  final XlsxStyle? style;

  XlsxStyle get effectiveStyle {
    if (style != null) return style!;
    final v = value;
    if (v is DateTime) {
      return v.hour == 0 && v.minute == 0 && v.second == 0
          ? XlsxStyle.date
          : XlsxStyle.dateTime;
    }
    if (v is String && v.contains('\n')) return XlsxStyle.wrap;
    return XlsxStyle.normal;
  }
}

class XlsxRow {
  XlsxRow(this.cells, {this.outlineLevel = 0, this.bold = false});
  final List<XlsxCell?> cells;

  /// Gliederungsebene 0–7 (Excel gruppiert Zeilen gleicher Ebene).
  final int outlineLevel;

  /// Text-Zellen ohne eigenes Format fett (z. B. Hauptzweige).
  final bool bold;
}

class XlsxSheet {
  XlsxSheet({
    required this.name,
    this.header = const [],
    List<XlsxRow>? rows,
    this.columnWidths = const {},
    this.autoFilter = true,
  }) : rows = rows ?? [];

  /// Blattname (höchstens 31 Zeichen, ohne `[]:*?/\`).
  final String name;

  /// Kopfzeile (leer = keine).
  final List<String> header;
  final List<XlsxRow> rows;

  /// Spaltenbreite in Zeichen je Spaltenindex (0-basiert); fehlende = Schätzung.
  final Map<int, double> columnWidths;
  final bool autoFilter;
}

class XlsxWriter {
  XlsxWriter._();

  /// Excel-Seriennummer eines Datums (Tage seit 30.12.1899, Uhrzeit als Bruch).
  static double serial(DateTime d) => oleDateSerial(d);

  /// Datum aus einer Excel-Seriennummer.
  static DateTime fromSerial(double serial) => dateFromOleSerial(serial);

  /// Spaltenname `A`, `B`, … `AA` zu einem 0-basierten Index.
  static String columnName(int i) {
    var n = i + 1;
    final sb = StringBuffer();
    while (n > 0) {
      final r = (n - 1) % 26;
      sb.write(String.fromCharCode(65 + r));
      n = (n - 1) ~/ 26;
    }
    return sb.toString().split('').reversed.join();
  }

  static String safeSheetName(String name) {
    var s = name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
    if (s.isEmpty) s = 'Tabelle';
    return s.length > 31 ? s.substring(0, 31) : s;
  }

  /// Blattnamen wie in der Datei: bereinigt ([safeSheetName]) und ohne
  /// Rücksicht auf Groß-/Kleinschreibung eindeutig (`Aufgaben (2)` …).
  static List<String> uniqueSheetNames(List<String> wanted) {
    final seen = <String>{};
    final out = <String>[];
    for (final name in wanted) {
      var n = safeSheetName(name);
      for (var k = 2; !seen.add(n.toLowerCase()); k++) {
        final suffix = ' ($k)';
        n = safeSheetName(
              name.substring(0, name.length.clamp(0, 31 - suffix.length)),
            ) +
            suffix;
      }
      out.add(n);
    }
    return out;
  }

  static Uint8List write(List<XlsxSheet> sheets,
      {String title = 'Areole', DateTime? now}) {
    final strings = <String, int>{};
    final stringList = <String>[];
    int sst(String s) => strings.putIfAbsent(s, () {
          stringList.add(s);
          return stringList.length - 1;
        });
    final parts = <String, Object>{};
    final created = now ?? DateTime.now();
    for (var i = 0; i < sheets.length; i++) {
      parts['xl/worksheets/sheet${i + 1}.xml'] = _sheet(sheets[i], sst, i == 0);
    }
    final ct = StringBuffer('$ooxmlDecl'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>');
    for (var i = 0; i < sheets.length; i++) {
      ct.write('<Override PartName="/xl/worksheets/sheet${i + 1}.xml" '
          'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');
    }
    ct.write('<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>'
        '<Override PartName="/xl/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>'
        '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
        '</Types>');
    final wb = StringBuffer('$ooxmlDecl'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="$relNs"><bookViews><workbookView/></bookViews><sheets>');
    final names = uniqueSheetNames([for (final s in sheets) s.name]);
    for (var i = 0; i < sheets.length; i++) {
      wb.write('<sheet name="${ooxmlEscape(names[i])}" sheetId="${i + 1}" '
          'r:id="rId${i + 1}"/>');
    }
    wb.write('</sheets><definedNames>');
    for (var i = 0; i < sheets.length; i++) {
      final s = sheets[i];
      final cols = _columnCount(s);
      if (!s.autoFilter || s.header.isEmpty || cols == 0) continue;
      // Derselbe (eindeutig gemachte) Name wie im Blatt-Verzeichnis, sonst
      // zeigt der Filterbereich auf ein anderes bzw. kein Blatt.
      final n = ooxmlEscape(names[i].replaceAll("'", "''"));
      wb.write('<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">'
          "'$n'!\$A\$1:\$${columnName(cols - 1)}\$${s.rows.length + 1}</definedName>");
    }
    wb.write('</definedNames></workbook>');
    final wbXml = wb.toString().replaceFirst('<definedNames></definedNames>', '');
    final sstXml = StringBuffer('$ooxmlDecl'
        '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'count="${stringList.length}" uniqueCount="${stringList.length}">');
    for (final s in stringList) {
      sstXml.write('<si><t xml:space="preserve">${ooxmlEscape(s)}</t></si>');
    }
    sstXml.write('</sst>');
    final wbRels = <(String, String, String)>[
      for (var i = 0; i < sheets.length; i++)
        ('rId${i + 1}', 'worksheet', 'worksheets/sheet${i + 1}.xml'),
      ('rId${sheets.length + 1}', 'styles', 'styles.xml'),
      ('rId${sheets.length + 2}', 'sharedStrings', 'sharedStrings.xml'),
      ('rId${sheets.length + 3}', 'theme', 'theme/theme1.xml'),
    ];
    final out = <String, Object>{
      '[Content_Types].xml': ct.toString(),
      '_rels/.rels': ooxmlRels([
        ('rId1', 'officeDocument', 'xl/workbook.xml'),
        ('rId2', relCoreProps, 'docProps/core.xml'),
        ('rId3', 'extended-properties', 'docProps/app.xml'),
      ]),
      'docProps/core.xml': ooxmlCoreProps(title, created),
      'docProps/app.xml': ooxmlAppProps(),
      'xl/workbook.xml': wbXml,
      'xl/_rels/workbook.xml.rels': ooxmlRels(wbRels),
      'xl/styles.xml': _styles,
      'xl/theme/theme1.xml': _theme,
      ...parts,
      'xl/sharedStrings.xml': sstXml.toString(),
    };
    return buildOoxmlPackage(out, time: created);
  }

  static int _columnCount(XlsxSheet s) {
    var n = s.header.length;
    for (final r in s.rows) {
      if (r.cells.length > n) n = r.cells.length;
    }
    return n;
  }

  static String _sheet(XlsxSheet s, int Function(String) sst, bool first) {
    final cols = _columnCount(s);
    final maxLevel = s.rows.fold<int>(0, (m, r) => r.outlineLevel > m ? r.outlineLevel : m);
    final sb = StringBuffer('$ooxmlDecl'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="$relNs">');
    // Gliederungssymbole über den Zeilen (Summenzeile oben wie in einer Map).
    if (maxLevel > 0) {
      sb.write('<sheetPr><outlinePr summaryBelow="0"/></sheetPr>');
    }
    if (cols > 0) {
      final last = s.rows.length + (s.header.isEmpty ? 0 : 1);
      sb.write('<dimension ref="A1:${columnName(cols - 1)}${last < 1 ? 1 : last}"/>');
    }
    sb.write('<sheetViews><sheetView workbookViewId="0"');
    if (s.header.isNotEmpty) {
      sb.write('${first ? ' tabSelected="1"' : ''}><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
          '<selection pane="bottomLeft" activeCell="A2" sqref="A2"/></sheetView>');
    } else {
      sb.write('/>');
    }
    sb.write('</sheetViews><sheetFormatPr defaultRowHeight="15"'
        '${maxLevel > 0 ? ' outlineLevelRow="${maxLevel.clamp(0, 7)}"' : ''}/>');
    if (cols > 0) {
      sb.write('<cols>');
      for (var c = 0; c < cols; c++) {
        final w = s.columnWidths[c] ?? _guessWidth(s, c);
        sb.write('<col min="${c + 1}" max="${c + 1}" width="${w.toStringAsFixed(1)}" customWidth="1"/>');
      }
      sb.write('</cols>');
    }
    sb.write('<sheetData>');
    var r = 1;
    if (s.header.isNotEmpty) {
      sb.write('<row r="1">');
      for (var c = 0; c < s.header.length; c++) {
        sb.write('<c r="${columnName(c)}1" t="s" s="${XlsxStyle.header.xf}">'
            '<v>${sst(s.header[c])}</v></c>');
      }
      sb.write('</row>');
      r++;
    }
    for (final row in s.rows) {
      final lvl = row.outlineLevel.clamp(0, 7);
      sb.write('<row r="$r"${lvl > 0 ? ' outlineLevel="$lvl"' : ''}>');
      for (var c = 0; c < row.cells.length; c++) {
        final cell = row.cells[c];
        if (cell == null || cell.value == null) continue;
        final ref = '${columnName(c)}$r';
        var style = cell.effectiveStyle;
        if (row.bold && cell.style == null && style == XlsxStyle.normal) {
          style = XlsxStyle.bold;
        }
        final st = style == XlsxStyle.normal ? '' : ' s="${style.xf}"';
        final v = cell.value;
        switch (v) {
          case String():
            if (v.isEmpty) continue;
            sb.write('<c r="$ref" t="s"$st><v>${sst(v)}</v></c>');
          case bool():
            sb.write('<c r="$ref" t="b"$st><v>${v ? 1 : 0}</v></c>');
          case num():
            sb.write('<c r="$ref"$st><v>${_num(v)}</v></c>');
          case DateTime():
            sb.write('<c r="$ref"$st><v>${_num(serial(v))}</v></c>');
          default:
            sb.write('<c r="$ref" t="s"$st><v>${sst('$v')}</v></c>');
        }
      }
      sb.write('</row>');
      r++;
    }
    sb.write('</sheetData>');
    if (s.autoFilter && s.header.isNotEmpty && cols > 0) {
      sb.write('<autoFilter ref="A1:${columnName(cols - 1)}${r - 1}"/>');
    }
    sb.write('<pageMargins left="0.7" right="0.7" top="0.78740157499999996" '
        'bottom="0.78740157499999996" header="0.3" footer="0.3"/>'
        '<pageSetup paperSize="9" orientation="landscape"/></worksheet>');
    return sb.toString();
  }

  static String _num(num v) {
    if (v is int) return '$v';
    final d = v.toDouble();
    if (d == d.roundToDouble() && d.abs() < 1e15) return d.toInt().toString();
    return d.toString();
  }

  static double _guessWidth(XlsxSheet s, int c) {
    var w = c < s.header.length ? s.header[c].length + 3.0 : 6.0;
    var n = 0;
    for (final r in s.rows) {
      if (++n > 400) break;
      if (c >= r.cells.length) continue;
      final v = r.cells[c]?.value;
      final len = switch (v) {
        null => 0,
        DateTime() => v.hour == 0 && v.minute == 0 ? 11 : 17,
        bool() => 6,
        num() => 8,
        String() => v.split('\n').fold<int>(0, (m, l) => l.length > m ? l.length : m),
        _ => '$v'.length,
      };
      if (len + 2 > w) w = len + 2.0;
    }
    return w.clamp(6, 60).toDouble();
  }

  /// Zellformate: Inter/Segoe-freundlich mit Calibri als Office-Standard,
  /// Kopfzeile fett auf Hellblau (INTSODE `#E2F4FD`).
  static const _styles = '$ooxmlDecl'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<numFmts count="3">'
      '<numFmt numFmtId="164" formatCode="dd/mm/yyyy"/>'
      '<numFmt numFmtId="165" formatCode="dd/mm/yyyy\\ hh:mm"/>'
      '<numFmt numFmtId="166" formatCode="#,##0.00\\ &quot;€&quot;"/>'
      '</numFmts>'
      '<fonts count="2">'
      '<font><sz val="11"/><color theme="1"/><name val="Calibri"/><family val="2"/><scheme val="minor"/></font>'
      '<font><b/><sz val="11"/><color theme="1"/><name val="Calibri"/><family val="2"/><scheme val="minor"/></font>'
      '</fonts>'
      '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FFE2F4FD"/><bgColor indexed="64"/></patternFill></fill></fills>'
      '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>'
      '<border><left/><right/><top/><bottom style="thin"><color rgb="FF009FE3"/></bottom><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="10">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="9" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="1" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="2" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>'
      '<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '</cellXfs>'
      '<cellStyles count="1"><cellStyle name="Standard" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>';

  static const _theme = '$ooxmlDecl'
      '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Areole">'
      '<a:themeElements>$officeColorScheme$officeFontScheme$officeFormatScheme</a:themeElements>'
      '<a:objectDefaults/><a:extraClrSchemeLst/></a:theme>';
}

/// Farbschema der Office-Pakete (INTSODE: Tinte, Signalblau, Orange).
const officeColorScheme = '<a:clrScheme name="Areole">'
    '<a:dk1><a:srgbClr val="101820"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
    '<a:dk2><a:srgbClr val="2E3338"/></a:dk2><a:lt2><a:srgbClr val="F1F4F6"/></a:lt2>'
    '<a:accent1><a:srgbClr val="009FE3"/></a:accent1><a:accent2><a:srgbClr val="FF7600"/></a:accent2>'
    '<a:accent3><a:srgbClr val="2E9E6A"/></a:accent3><a:accent4><a:srgbClr val="6B7378"/></a:accent4>'
    '<a:accent5><a:srgbClr val="3170AF"/></a:accent5><a:accent6><a:srgbClr val="B0396B"/></a:accent6>'
    '<a:hlink><a:srgbClr val="009FE3"/></a:hlink><a:folHlink><a:srgbClr val="3170AF"/></a:folHlink>'
    '</a:clrScheme>';

/// Schriftschema: Segoe UI (wie die Map im klassischen Design), Calibri für Excel.
const officeFontScheme = '<a:fontScheme name="Areole">'
    '<a:majorFont><a:latin typeface="Segoe UI Semibold"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>'
    '<a:minorFont><a:latin typeface="Segoe UI"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont>'
    '</a:fontScheme>';

/// Formatschema (Pflichtteil eines Designs; schlicht, ohne Effekte).
const officeFormatScheme = '<a:fmtScheme name="Areole">'
    '<a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"><a:tint val="50000"/></a:schemeClr></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"><a:shade val="80000"/></a:schemeClr></a:solidFill></a:fillStyleLst>'
    '<a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
    '<a:ln w="19050"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
    '<a:ln w="28575"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>'
    '<a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle>'
    '<a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>'
    '<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"><a:tint val="95000"/></a:schemeClr></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"><a:shade val="90000"/></a:schemeClr></a:solidFill></a:bgFillStyleLst>'
    '</a:fmtScheme>';
