// PowerPoint-Schreiber (.pptx, PresentationML) ohne Office. Folien mit Titel,
// Aufzählung (ein- oder zweispaltig), Bild, Sprechernotizen, Foliennummer.
// Zu lange Aufzählungen werden erst verkleinert, dann zweispaltig gesetzt und
// zuletzt auf Folgefolien „(Forts.)" verteilt – [PptxWriter.plan] rechnet das
// aus, Vorschau und Datei nutzen dasselbe Ergebnis. Reines Dart.

import 'dart:math' as math;
import 'dart:typed_data';

import 'ooxml.dart';
import 'xlsx_writer.dart' show officeColorScheme, officeFontScheme, officeFormatScheme;

/// Ein Aufzählungspunkt. [level] 0 = oberste Ebene.
class PptxBullet {
  const PptxBullet(this.text, {this.level = 0, this.prefix, this.done = false});
  final String text;
  final int level;

  /// Vorangestelltes Zeichen statt Aufzählungszeichen (z. B. ☐/☑).
  final String? prefix;

  /// Erledigt: grau und durchgestrichen.
  final bool done;
}

enum PptxSlideKind {
  /// Titelfolie (Hauptthema, Untertitel).
  title,

  /// Titel + Inhalt (Aufzählung und/oder Bild, Notiztext).
  content,
}

/// Eine Folie, wie die Map sie beschreibt (vor dem Einpassen).
class PptxSlide {
  PptxSlide({
    required this.title,
    this.kind = PptxSlideKind.content,
    this.kicker,
    this.subtitle,
    this.bullets = const [],
    this.body,
    this.image,
    this.imageOnly = false,
    this.notes,
    this.link,
  });

  final String title;
  final PptxSlideKind kind;

  /// Kleine Zeile über dem Titel (z. B. Pfad „Kleidung ›").
  final String? kicker;

  /// Untertitel der Titelfolie.
  final String? subtitle;
  final List<PptxBullet> bullets;

  /// Fließtext statt Aufzählung (Notiz in der Folie), null = keiner.
  final String? body;

  /// PNG/JPEG des Bildes (Map, Zweig oder Bild am Zweig).
  final Uint8List? image;

  /// Bild füllt die Inhaltsfläche (Map-Übersicht).
  final bool imageOnly;

  /// Sprechernotizen (Klartext).
  final String? notes;

  /// Link am Titel (http, mailto, Datei).
  final String? link;
}

/// Eingepasste Folie: Spalten mit Punkten und Schriftgröße.
class PptxPlannedSlide {
  PptxPlannedSlide(this.source, this.columns, this.fontScale, {this.part = 1, this.parts = 1});
  final PptxSlide source;
  final List<List<PptxBullet>> columns;
  final double fontScale;
  final int part;
  final int parts;

  String get title => parts > 1 ? '${source.title} ($part/$parts)' : source.title;
}

class PptxWriter {
  PptxWriter._();

  // Maße in EMU (16:9, 13,333 × 7,5 Zoll).
  static const slideW = 12192000;
  static const slideH = 6858000;
  static const _in = 914400;
  static const _marginX = 548640; // 0,6"
  static const _titleY = 457200;
  static const _titleH = 868680;
  static const _bodyY = 1600200;
  static const _footerY = 6400800;
  static const _bodyH = _footerY - _bodyY - 91440;
  static const _contentW = slideW - 2 * _marginX;
  static const _gap = 365760;

  /// Grundschriftgrößen je Ebene in pt.
  static const _sizes = [20.0, 18.0, 16.0, 15.0, 14.0];

  /// Folien einpassen: verkleinern, zweispaltig, Folgefolien.
  static List<PptxPlannedSlide> plan(List<PptxSlide> slides) {
    final out = <PptxPlannedSlide>[];
    for (final s in slides) {
      if (s.kind == PptxSlideKind.title || s.bullets.isEmpty) {
        out.add(PptxPlannedSlide(s, const [], 1));
        continue;
      }
      final hasImage = s.image != null && !s.imageOnly;
      final width = hasImage ? (_contentW - _gap) / 2 : _contentW.toDouble();
      PptxPlannedSlide? fit;
      for (final scale in const [1.0, 0.88, 0.76]) {
        if (_height(s.bullets, width, scale) <= _bodyH) {
          fit = PptxPlannedSlide(s, [s.bullets], scale);
          break;
        }
      }
      if (fit == null && !hasImage) {
        final colW = (_contentW - _gap) / 2;
        for (final scale in const [0.88, 0.76, 0.66]) {
          final cols = _split(s.bullets, colW, scale, 2);
          if (cols != null) {
            fit = PptxPlannedSlide(s, cols, scale);
            break;
          }
        }
      }
      if (fit != null) {
        out.add(fit);
        continue;
      }
      // Auf Folgefolien verteilen (zweispaltig ohne Bild, sonst einspaltig).
      final cols = hasImage ? 1 : 2;
      final colW = hasImage ? width : (_contentW - _gap) / 2;
      const scale = 0.66;
      final pages = <List<List<PptxBullet>>>[];
      var rest = s.bullets;
      while (rest.isNotEmpty) {
        final page = <List<PptxBullet>>[];
        for (var c = 0; c < cols && rest.isNotEmpty; c++) {
          final n = _take(rest, colW, scale);
          page.add(rest.sublist(0, n));
          rest = rest.sublist(n);
        }
        pages.add(page);
      }
      for (var i = 0; i < pages.length; i++) {
        out.add(PptxPlannedSlide(s, pages[i], scale, part: i + 1, parts: pages.length));
      }
    }
    return out;
  }

  static double _fontSize(int level, double scale) =>
      _sizes[level.clamp(0, _sizes.length - 1)] * scale;

  static int _indent(int level) => 342900 * level;

  /// Geschätzte Höhe in EMU (Segoe UI: mittlere Zeichenbreite ≈ 0,5 em).
  static double _bulletHeight(PptxBullet b, double width, double scale) {
    final pt = _fontSize(b.level, scale);
    final avail = width - _indent(b.level) - 285750;
    final charW = pt * 0.52 * 12700;
    final perLine = math.max(8, (avail / charW).floor());
    final text = '${b.prefix ?? ''}${b.text}';
    var lines = 0;
    for (final l in text.split('\n')) {
      lines += math.max(1, (l.length / perLine).ceil());
    }
    final spaceBefore = (b.level == 0 ? 6.0 : 2.0) * scale;
    return (lines * pt * 1.2 + spaceBefore) * 12700;
  }

  static double _height(List<PptxBullet> bullets, double width, double scale) =>
      bullets.fold(0.0, (h, b) => h + _bulletHeight(b, width, scale));

  /// So viele Punkte, wie in eine Spalte passen (mindestens einer).
  static int _take(List<PptxBullet> bullets, double width, double scale) {
    var h = 0.0;
    for (var i = 0; i < bullets.length; i++) {
      h += _bulletHeight(bullets[i], width, scale);
      if (h > _bodyH) return math.max(1, i);
    }
    return bullets.length;
  }

  /// Teilt in [n] Spalten (bevorzugt vor Punkten der obersten Ebene).
  static List<List<PptxBullet>>? _split(
      List<PptxBullet> bullets, double width, double scale, int n) {
    final first = _take(bullets, width, scale);
    if (first >= bullets.length) return [bullets];
    var cut = first;
    for (var i = first; i > first ~/ 2; i--) {
      if (i < bullets.length && bullets[i].level == 0) {
        cut = i;
        break;
      }
    }
    final rest = bullets.sublist(cut);
    if (_height(rest, width, scale) > _bodyH) return null;
    return [bullets.sublist(0, cut), rest];
  }

  // ------------------------------------------------------------ Schreiben

  static Uint8List write(
    List<PptxSlide> slides, {
    String title = 'Areole',
    String? footer,
    bool slideNumbers = true,
    DateTime? now,
  }) {
    final planned = plan(slides);
    final created = now ?? DateTime.now();
    final parts = <String, Object>{};
    final media = <String, Uint8List>{};
    final mediaByData = <Uint8List, String>{};
    var anyNotes = false;
    for (var i = 0; i < planned.length; i++) {
      final n = i + 1;
      final ps = planned[i];
      final rels = <String>[
        '<Relationship Id="rId1" Type="$relNs/slideLayout" '
            'Target="../slideLayouts/slideLayout${ps.source.kind == PptxSlideKind.title ? 1 : 2}.xml"/>',
      ];
      String? imageRel;
      final img = ps.source.image;
      if (img != null) {
        var name = mediaByData[img];
        if (name == null) {
          name = 'image${media.length + 1}.${imageKind(img).ext}';
          media[name] = img;
          mediaByData[img] = name;
        }
        imageRel = 'rId${rels.length + 1}';
        rels.add('<Relationship Id="$imageRel" Type="$relNs/image" Target="../media/$name"/>');
      }
      String? linkRel;
      final link = ps.source.link;
      if (link != null && link.trim().isNotEmpty) {
        linkRel = 'rId${rels.length + 1}';
        rels.add('<Relationship Id="$linkRel" Type="$relNs/hyperlink" '
            'Target="${ooxmlEscape(link.trim())}" TargetMode="External"/>');
      }
      final notes = ps.part == 1 ? ps.source.notes?.trim() : null;
      if (notes != null && notes.isNotEmpty) {
        anyNotes = true;
        rels.add('<Relationship Id="rId${rels.length + 1}" Type="$relNs/notesSlide" '
            'Target="../notesSlides/notesSlide$n.xml"/>');
        parts['ppt/notesSlides/notesSlide$n.xml'] = _notesSlide(notes);
        parts['ppt/notesSlides/_rels/notesSlide$n.xml.rels'] = ooxmlRels([
          ('rId1', 'notesMaster', '../notesMasters/notesMaster1.xml'),
          ('rId2', 'slide', '../slides/slide$n.xml'),
        ]);
      }
      parts['ppt/slides/slide$n.xml'] = _slide(ps,
          imageRel: imageRel,
          linkRel: linkRel,
          number: slideNumbers && ps.source.kind != PptxSlideKind.title ? n : null,
          footer: ps.source.kind == PptxSlideKind.title ? null : footer);
      parts['ppt/slides/_rels/slide$n.xml.rels'] = '$ooxmlDecl'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '${rels.join()}</Relationships>';
    }

    final ct = StringBuffer('$ooxmlDecl'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>');
    for (final ext in {for (final m in media.keys) m.split('.').last}) {
      final mime = switch (ext) {
        'jpeg' => 'image/jpeg',
        'gif' => 'image/gif',
        'bmp' => 'image/bmp',
        _ => 'image/png',
      };
      ct.write('<Default Extension="$ext" ContentType="$mime"/>');
    }
    const pml = 'application/vnd.openxmlformats-officedocument.presentationml';
    ct.write('<Override PartName="/ppt/presentation.xml" ContentType="$pml.presentation.main+xml"/>'
        '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="$pml.slideMaster+xml"/>'
        '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="$pml.slideLayout+xml"/>'
        '<Override PartName="/ppt/slideLayouts/slideLayout2.xml" ContentType="$pml.slideLayout+xml"/>'
        '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>'
        '<Override PartName="/ppt/presProps.xml" ContentType="$pml.presProps+xml"/>'
        '<Override PartName="/ppt/viewProps.xml" ContentType="$pml.viewProps+xml"/>'
        '<Override PartName="/ppt/tableStyles.xml" ContentType="$pml.tableStyles+xml"/>'
        '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>');
    if (anyNotes) {
      ct.write('<Override PartName="/ppt/notesMasters/notesMaster1.xml" ContentType="$pml.notesMaster+xml"/>'
          '<Override PartName="/ppt/theme/theme2.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>');
    }
    for (var i = 1; i <= planned.length; i++) {
      ct.write('<Override PartName="/ppt/slides/slide$i.xml" ContentType="$pml.slide+xml"/>');
      if (parts.containsKey('ppt/notesSlides/notesSlide$i.xml')) {
        ct.write('<Override PartName="/ppt/notesSlides/notesSlide$i.xml" ContentType="$pml.notesSlide+xml"/>');
      }
    }
    ct.write('</Types>');

    final presRels = <(String, String, String)>[
      ('rId1', 'slideMaster', 'slideMasters/slideMaster1.xml'),
      for (var i = 1; i <= planned.length; i++) ('rId${i + 1}', 'slide', 'slides/slide$i.xml'),
    ];
    var next = planned.length + 2;
    final notesRel = anyNotes ? 'rId${next++}' : null;
    if (notesRel != null) presRels.add((notesRel, 'notesMaster', 'notesMasters/notesMaster1.xml'));
    presRels
      ..add(('rId${next++}', 'presProps', 'presProps.xml'))
      ..add(('rId${next++}', 'viewProps', 'viewProps.xml'))
      ..add(('rId${next++}', 'theme', 'theme/theme1.xml'))
      ..add(('rId${next++}', 'tableStyles', 'tableStyles.xml'));

    final pres = StringBuffer('$ooxmlDecl'
        '<p:presentation xmlns:a="$_a" xmlns:r="$relNs" xmlns:p="$_p" saveSubsetFonts="1">'
        '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>');
    if (notesRel != null) {
      pres.write('<p:notesMasterIdLst><p:notesMasterId r:id="$notesRel"/></p:notesMasterIdLst>');
    }
    pres.write('<p:sldIdLst>');
    for (var i = 1; i <= planned.length; i++) {
      pres.write('<p:sldId id="${255 + i}" r:id="rId${i + 1}"/>');
    }
    pres.write('</p:sldIdLst><p:sldSz cx="$slideW" cy="$slideH"/>'
        '<p:notesSz cx="6858000" cy="9144000"/>'
        '<p:defaultTextStyle><a:lvl1pPr><a:defRPr lang="de-DE"/></a:lvl1pPr></p:defaultTextStyle>'
        '</p:presentation>');

    final all = <String, Object>{
      '[Content_Types].xml': ct.toString(),
      '_rels/.rels': ooxmlRels([
        ('rId1', 'officeDocument', 'ppt/presentation.xml'),
        ('rId2', relCoreProps, 'docProps/core.xml'),
        ('rId3', 'extended-properties', 'docProps/app.xml'),
      ]),
      'docProps/core.xml': ooxmlCoreProps(title, created),
      'docProps/app.xml': ooxmlAppProps(extra: '<Slides>${planned.length}</Slides>'),
      'ppt/presentation.xml': pres.toString(),
      'ppt/_rels/presentation.xml.rels': ooxmlRels(presRels),
      'ppt/presProps.xml': '$ooxmlDecl<p:presentationPr xmlns:a="$_a" xmlns:r="$relNs" xmlns:p="$_p"/>',
      'ppt/viewProps.xml': '$ooxmlDecl<p:viewPr xmlns:a="$_a" xmlns:r="$relNs" xmlns:p="$_p">'
          '<p:normalViewPr><p:restoredLeft sz="15620"/><p:restoredTop sz="94660"/></p:normalViewPr>'
          '<p:gridSpacing cx="72008" cy="72008"/></p:viewPr>',
      'ppt/tableStyles.xml': '$ooxmlDecl<a:tblStyleLst xmlns:a="$_a" def="{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}"/>',
      'ppt/theme/theme1.xml': _theme('Areole'),
      'ppt/slideMasters/slideMaster1.xml': _master,
      'ppt/slideMasters/_rels/slideMaster1.xml.rels': ooxmlRels([
        ('rId1', 'slideLayout', '../slideLayouts/slideLayout1.xml'),
        ('rId2', 'slideLayout', '../slideLayouts/slideLayout2.xml'),
        ('rId3', 'theme', '../theme/theme1.xml'),
      ]),
      'ppt/slideLayouts/slideLayout1.xml': _layout('Titelfolie', 'title'),
      'ppt/slideLayouts/_rels/slideLayout1.xml.rels':
          ooxmlRels([('rId1', 'slideMaster', '../slideMasters/slideMaster1.xml')]),
      'ppt/slideLayouts/slideLayout2.xml': _layout('Titel und Inhalt', 'obj'),
      'ppt/slideLayouts/_rels/slideLayout2.xml.rels':
          ooxmlRels([('rId1', 'slideMaster', '../slideMasters/slideMaster1.xml')]),
      if (anyNotes) ...{
        'ppt/notesMasters/notesMaster1.xml': _notesMaster,
        'ppt/notesMasters/_rels/notesMaster1.xml.rels':
            ooxmlRels([('rId1', 'theme', '../theme/theme2.xml')]),
        'ppt/theme/theme2.xml': _theme('Areole Notizen'),
      },
      ...parts,
      for (final m in media.entries) 'ppt/media/${m.key}': m.value,
    };
    return buildOoxmlPackage(all, time: created);
  }

  static const _a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
  static const _p = 'http://schemas.openxmlformats.org/presentationml/2006/main';

  static const _ink = '101820';
  static const _body = '2E3338';
  static const _muted = '6B7378';
  static const _signal = '009FE3';

  static String _xfrm(num x, num y, num w, num h) =>
      '<a:xfrm><a:off x="${x.round()}" y="${y.round()}"/><a:ext cx="${w.round()}" cy="${h.round()}"/></a:xfrm>';

  static const _spTreeHead = '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/>'
      '<a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';

  static String _run(String text,
      {required double pt,
      String color = _body,
      bool bold = false,
      bool strike = false,
      String? link,
      String? font}) {
    final rPr = StringBuffer('<a:rPr lang="de-DE" sz="${(pt * 100).round()}"'
        '${bold ? ' b="1"' : ''}${strike ? ' strike="sngStrike"' : ''} dirty="0">'
        '<a:solidFill><a:srgbClr val="$color"/></a:solidFill>');
    rPr.write('<a:latin typeface="${font ?? '+mn-lt'}"/>');
    if (link != null) rPr.write('<a:hlinkClick r:id="$link"/>');
    rPr.write('</a:rPr>');
    final lines = text.split(RegExp(r'\r?\n'));
    final sb = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) sb.write('<a:br>$rPr</a:br>');
      sb.write('<a:r>$rPr<a:t>${ooxmlEscape(lines[i])}</a:t></a:r>');
    }
    return sb.toString();
  }

  static String _textBox(int id, String name, num x, num y, num w, num h, String paras,
      {String? ph, String anchor = 't', bool autofit = false}) {
    final nv = ph == null ? '<p:cNvSpPr txBox="1"/><p:nvPr/>' : '<p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr>$ph</p:nvPr>';
    return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="${ooxmlEscape(name)}"/>$nv</p:nvSpPr>'
        '<p:spPr>${_xfrm(x, y, w, h)}<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>'
        '<p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0" anchor="$anchor">'
        '${autofit ? '<a:normAutofit/>' : '<a:noAutofit/>'}</a:bodyPr><a:lstStyle/>$paras</p:txBody></p:sp>';
  }

  static String _rect(int id, num x, num y, num w, num h, String color) =>
      '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Akzent $id"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
      '<p:spPr>${_xfrm(x, y, w, h)}<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
      '<a:solidFill><a:srgbClr val="$color"/></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr>'
      '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="de-DE"/></a:p></p:txBody></p:sp>';

  static String _pic(int id, String rel, Uint8List bytes, num x, num y, num w, num h, {bool top = false}) {
    // Seitenverhältnis halten, in der Fläche zentrieren.
    final size = imagePixelSize(bytes);
    var dw = w.toDouble(), dh = h.toDouble();
    if (size != null && size.w > 0 && size.h > 0) {
      final s = math.min(w / size.w, h / size.h);
      // Kleine Bilder nicht über 2× ihrer Pixelgröße bei 96 dpi aufblasen.
      final maxS = 2 * _in / 96;
      final k = math.min(s, maxS);
      dw = size.w * k;
      dh = size.h * k;
    }
    final ox = x + (w - dw) / 2, oy = top ? y.toDouble() : y + (h - dh) / 2;
    return '<p:pic><p:nvPicPr><p:cNvPr id="$id" name="Bild $id"/>'
        '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="$rel"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr>${_xfrm(ox, oy, dw, dh)}<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>';
  }

  static String _bulletParas(List<PptxBullet> bullets, double scale) {
    final sb = StringBuffer();
    for (final b in bullets) {
      final lvl = b.level.clamp(0, 4);
      final pt = _fontSize(lvl, scale);
      final marL = _indent(lvl) + 285750;
      final bu = b.prefix != null
          ? '<a:buNone/>'
          : '<a:buClr><a:srgbClr val="$_signal"/></a:buClr><a:buFont typeface="Arial"/>'
              '<a:buChar char="${lvl == 0 ? '•' : '–'}"/>';
      sb.write('<a:p><a:pPr marL="$marL" lvl="$lvl" indent="-285750">'
          '<a:spcBef><a:spcPts val="${((lvl == 0 ? 6 : 2) * scale * 100).round()}"/></a:spcBef>'
          '$bu</a:pPr>');
      final color = b.done ? _muted : (lvl == 0 ? _ink : _body);
      if (b.prefix != null) {
        sb.write(_run('${b.prefix} ', pt: pt, color: b.done ? _muted : _signal, font: 'Segoe UI Symbol'));
      }
      sb.write(_run(b.text, pt: pt, color: color, strike: b.done));
      sb.write('</a:p>');
    }
    return sb.toString();
  }

  static String _slide(PptxPlannedSlide ps,
      {String? imageRel, String? linkRel, int? number, String? footer}) {
    final s = ps.source;
    final sb = StringBuffer('$ooxmlDecl'
        '<p:sld xmlns:a="$_a" xmlns:r="$relNs" xmlns:p="$_p"><p:cSld><p:spTree>$_spTreeHead');
    var id = 2;
    if (s.kind == PptxSlideKind.title) {
      sb.write(_rect(id++, _marginX, 2286000, 1097280, 64008, _signal));
      sb.write(_textBox(id++, 'Titel', _marginX, 2468880, _contentW, 1463040,
          '<a:p><a:pPr algn="l"/>${_run(s.title, pt: 40, color: _ink, bold: true, link: linkRel, font: '+mj-lt')}</a:p>',
          ph: '<p:ph type="ctrTitle"/>', anchor: 't'));
      if (s.subtitle != null && s.subtitle!.isNotEmpty) {
        sb.write(_textBox(id++, 'Untertitel', _marginX, 4023360, _contentW, 640080,
            '<a:p><a:pPr marL="0" indent="0"><a:buNone/></a:pPr>${_run(s.subtitle!, pt: 18, color: _muted)}</a:p>',
            ph: '<p:ph type="subTitle" idx="1"/>'));
      }
      if (s.image != null && imageRel != null) {
        sb.write(_pic(id++, imageRel, s.image!, slideW - _marginX - 3657600, 4754880, 3657600, 1554480));
      }
    } else {
      if (s.kicker != null && s.kicker!.isNotEmpty) {
        sb.write(_textBox(id++, 'Pfad', _marginX, _titleY - 228600, _contentW, 228600,
            '<a:p>${_run(s.kicker!, pt: 12, color: _muted)}</a:p>'));
      }
      sb.write(_textBox(id++, 'Titel', _marginX, _titleY, _contentW, _titleH,
          '<a:p>${_run(ps.title, pt: 30, color: _ink, bold: true, link: linkRel, font: '+mj-lt')}</a:p>',
          ph: '<p:ph type="title"/>', anchor: 'b'));
      sb.write(_rect(id++, _marginX, _titleY + _titleH + 91440, 731520, 45720, _signal));
      final hasBullets = ps.columns.isNotEmpty && ps.columns.any((c) => c.isNotEmpty);
      final img = s.image;
      if (img != null && imageRel != null && (s.imageOnly || !hasBullets && s.body == null)) {
        sb.write(_pic(id++, imageRel, img, _marginX, _bodyY, _contentW, _bodyH));
      } else {
        final textW = img != null ? (_contentW - _gap) / 2 : _contentW.toDouble();
        if (hasBullets) {
          final colW = ps.columns.length > 1 ? (_contentW - _gap) / 2 : textW;
          for (var c = 0; c < ps.columns.length; c++) {
            sb.write(_textBox(id++, c == 0 ? 'Inhalt' : 'Inhalt $c', _marginX + c * (colW + _gap), _bodyY,
                colW, _bodyH, _bulletParas(ps.columns[c], ps.fontScale),
                ph: c == 0 ? '<p:ph idx="1"/>' : null));
          }
        } else if (s.body != null && s.body!.trim().isNotEmpty) {
          final paras = s.body!
              .trim()
              .split(RegExp(r'\r?\n'))
              .map((l) => '<a:p><a:pPr marL="0" indent="0"><a:spcBef><a:spcPts val="600"/></a:spcBef><a:buNone/></a:pPr>'
                  '${l.isEmpty ? '<a:endParaRPr lang="de-DE" sz="1800"/>' : _run(l, pt: 18)}</a:p>')
              .join();
          sb.write(_textBox(id++, 'Text', _marginX, _bodyY, textW, _bodyH, paras,
              ph: '<p:ph idx="1"/>', autofit: true));
        }
        if (img != null && imageRel != null) {
          sb.write(_pic(id++, imageRel, img, _marginX + textW + _gap, _bodyY,
              _contentW - textW - _gap, _bodyH, top: true));
        }
      }
      if (footer != null && footer.isNotEmpty) {
        sb.write(_textBox(id++, 'Fußzeile', _marginX, _footerY + 91440, _contentW - 1097280, 274320,
            '<a:p>${_run(footer, pt: 10, color: _muted)}</a:p>', anchor: 'ctr'));
      }
    }
    if (number != null) {
      sb.write(_textBox(id++, 'Foliennummer', slideW - _marginX - 914400, _footerY + 91440, 914400, 274320,
          '<a:p><a:pPr algn="r"/><a:fld id="{B6F15528-21DE-4FAA-801E-634DDDAF4B2B}" type="slidenum">'
          '<a:rPr lang="de-DE" sz="1000"><a:solidFill><a:srgbClr val="$_muted"/></a:solidFill></a:rPr>'
          '<a:t>$number</a:t></a:fld></a:p>',
          anchor: 'ctr'));
    }
    sb.write('</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>');
    return sb.toString();
  }

  static String _notesSlide(String notes) {
    final paras = notes
        .split(RegExp(r'\r?\n'))
        .map((l) => '<a:p>${l.isEmpty ? '<a:endParaRPr lang="de-DE"/>' : '<a:r><a:rPr lang="de-DE" dirty="0"/><a:t>${ooxmlEscape(l)}</a:t></a:r>'}</a:p>')
        .join();
    return '$ooxmlDecl<p:notes xmlns:a="$_a" xmlns:r="$relNs" xmlns:p="$_p"><p:cSld><p:spTree>$_spTreeHead'
        '<p:sp><p:nvSpPr><p:cNvPr id="3" name="Folienbildplatzhalter"/><p:cNvSpPr><a:spLocks noGrp="1" noRot="1" noChangeAspect="1"/></p:cNvSpPr>'
        '<p:nvPr><p:ph type="sldImg"/></p:nvPr></p:nvSpPr><p:spPr/></p:sp>'
        '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Notizenplatzhalter"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr>'
        '<p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>'
        '<p:spPr>${_xfrm(685800, 4400550, 5486400, 3600450)}</p:spPr>'
        '<p:txBody><a:bodyPr/><a:lstStyle/>$paras</p:txBody></p:sp>'
        '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:notes>';
  }

  static String _theme(String name) => '$ooxmlDecl'
      '<a:theme xmlns:a="$_a" name="${ooxmlEscape(name)}"><a:themeElements>'
      '$officeColorScheme$officeFontScheme$officeFormatScheme'
      '</a:themeElements><a:objectDefaults/><a:extraClrSchemeLst/></a:theme>';

  static const _clrMap = '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" '
      'accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" '
      'hlink="hlink" folHlink="folHlink"/>';

  static String _lvl(String tag, double pt, String color, {bool bullets = false, bool bold = false}) {
    final sb = StringBuffer();
    for (var i = 1; i <= 9; i++) {
      final marL = bullets ? _indent(i - 1) + 285750 : 0;
      final size = bullets ? _fontSize(i - 1, 1) : pt;
      sb.write('<a:lvl${i}pPr marL="$marL" indent="${bullets ? -285750 : 0}" algn="l">'
          '${bullets ? '<a:buFont typeface="Arial"/><a:buChar char="•"/>' : '<a:buNone/>'}'
          '<a:defRPr sz="${(size * 100).round()}"${bold ? ' b="1"' : ''}>'
          '<a:solidFill><a:srgbClr val="$color"/></a:solidFill>'
          '<a:latin typeface="+${tag == 'title' ? 'mj' : 'mn'}-lt"/></a:defRPr></a:lvl${i}pPr>');
      if (tag == 'title') break;
    }
    return sb.toString();
  }

  static String get _master => '$ooxmlDecl'
      '<p:sldMaster xmlns:a="$_a" xmlns:r="$relNs" xmlns:p="$_p"><p:cSld>'
      '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>'
      '<p:spTree>$_spTreeHead'
      '${_textBox(2, 'Titelplatzhalter', _marginX, _titleY, _contentW, _titleH, '<a:p><a:r><a:rPr lang="de-DE"/><a:t>Titel</a:t></a:r></a:p>', ph: '<p:ph type="title"/>', anchor: 'b')}'
      '${_textBox(3, 'Textplatzhalter', _marginX, _bodyY, _contentW, _bodyH, '<a:p><a:pPr lvl="0"/><a:r><a:rPr lang="de-DE"/><a:t>Text</a:t></a:r></a:p>', ph: '<p:ph type="body" idx="1"/>')}'
      '</p:spTree></p:cSld>$_clrMap'
      '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/><p:sldLayoutId id="2147483650" r:id="rId2"/></p:sldLayoutIdLst>'
      '<p:txStyles><p:titleStyle>${_lvl('title', 30, _ink, bold: true)}</p:titleStyle>'
      '<p:bodyStyle>${_lvl('body', 22, _body, bullets: true)}</p:bodyStyle>'
      '<p:otherStyle><a:lvl1pPr><a:defRPr lang="de-DE"/></a:lvl1pPr></p:otherStyle></p:txStyles>'
      '</p:sldMaster>';

  static String _layout(String name, String type) => '$ooxmlDecl'
      '<p:sldLayout xmlns:a="$_a" xmlns:r="$relNs" xmlns:p="$_p" type="$type" preserve="1">'
      '<p:cSld name="${ooxmlEscape(name)}"><p:spTree>$_spTreeHead'
      '${type == 'title' ? _textBox(2, 'Titel', _marginX, 2468880, _contentW, 1463040, '<a:p><a:r><a:rPr lang="de-DE"/><a:t>Titel</a:t></a:r></a:p>', ph: '<p:ph type="ctrTitle"/>') : _textBox(2, 'Titel', _marginX, _titleY, _contentW, _titleH, '<a:p><a:r><a:rPr lang="de-DE"/><a:t>Titel</a:t></a:r></a:p>', ph: '<p:ph type="title"/>', anchor: 'b')}'
      '${type == 'title' ? _textBox(3, 'Untertitel', _marginX, 4023360, _contentW, 640080, '<a:p><a:r><a:rPr lang="de-DE"/><a:t>Untertitel</a:t></a:r></a:p>', ph: '<p:ph type="subTitle" idx="1"/>') : _textBox(3, 'Inhalt', _marginX, _bodyY, _contentW, _bodyH, '<a:p><a:r><a:rPr lang="de-DE"/><a:t>Text</a:t></a:r></a:p>', ph: '<p:ph idx="1"/>')}'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>';

  static String get _notesMaster => '$ooxmlDecl'
      '<p:notesMaster xmlns:a="$_a" xmlns:r="$relNs" xmlns:p="$_p"><p:cSld>'
      '<p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg><p:spTree>$_spTreeHead'
      '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Folienbildplatzhalter"/><p:cNvSpPr><a:spLocks noGrp="1" noRot="1" noChangeAspect="1"/></p:cNvSpPr>'
      '<p:nvPr><p:ph type="sldImg" idx="2"/></p:nvPr></p:nvSpPr><p:spPr>${_xfrm(381000, 685800, 6096000, 3429000)}'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln w="12700"><a:solidFill><a:prstClr val="black"/></a:solidFill></a:ln></p:spPr></p:sp>'
      '${_textBox(3, 'Notizenplatzhalter', 685800, 4400550, 5486400, 3600450, '<a:p><a:r><a:rPr lang="de-DE"/><a:t>Notizen</a:t></a:r></a:p>', ph: '<p:ph type="body" sz="quarter" idx="1"/>')}'
      '</p:spTree></p:cSld>$_clrMap'
      '<p:notesStyle><a:lvl1pPr marL="0" algn="l"><a:defRPr sz="1200"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill>'
      '<a:latin typeface="+mn-lt"/></a:defRPr></a:lvl1pPr></p:notesStyle></p:notesMaster>';
}
