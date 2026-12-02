// Gemeinsame Abbildung SimpleMind-XML ↔ Areole-Modell (Reader und Writer
// nutzen dieselben Regeln, damit der Writer „unverändert“ erkennt).

import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'smmx_icons.dart';
import 'smmx_text.dart';
import 'smmx_util.dart';

const smmxFormatId = 'simplemind';

/// Merker, mit dem Areole Positionen kennzeichnet, die es selbst gesetzt hat.
/// SimpleMind verwirft unbekannte Attribute beim Speichern – danach gelten
/// seine Positionen. Werte:
/// - `true`: von Areole berechnet, ohne Offset in Areole,
/// - `<x>|<y>` bzw. `pin:<x>|<y>`: Areoles Offset in mm (genau, damit ein
///   Rundlauf durch Areole nichts rundet), mit Pin. Hauptzweige ohne Pin
///   ordnet Areole selbst an (der Offset gibt dort nur die Seite vor).
const smmxAutoAttribute = 'areole-auto';

/// Offsets (mm) und Pin aus einem Merker.
class SmmxOffset {
  const SmmxOffset(this.x, this.y, {this.pinned = false});
  final double x, y;
  final bool pinned;
}

/// Offset aus dem Merker (null = kein Offset-Merker).
SmmxOffset? smmxMarkerOffset(String? marker) {
  if (marker == null) return null;
  final pinned = marker.startsWith('pin:');
  final parts = (pinned ? marker.substring(4) : marker).split('|');
  if (parts.length != 2) return null;
  final x = double.tryParse(parts[0]), y = double.tryParse(parts[1]);
  return x == null || y == null ? null : SmmxOffset(x, y, pinned: pinned);
}

String smmxMarkerFor(double x, double y, {bool pinned = false}) =>
    '${pinned ? 'pin:' : ''}$x|$y';

/// Quelle eines Themas.
class SmmxTopicSource {
  SmmxTopicSource(
    this.element, {
    this.parentId,
    this.offsetX,
    this.offsetY,
    this.pinned = false,
  });

  /// Original-Element `<topic>` (nie verändern – der Writer kopiert).
  final XmlElement element;

  /// Areole-ID des Elternthemas beim Lesen (null = Wurzel).
  final String? parentId;

  /// Offsets, die der Reader daraus abgeleitet hat (mm), und der Pin.
  final double? offsetX, offsetY;
  final bool pinned;

  /// Merker [smmxAutoAttribute] der Datei.
  String? get marker => element.getAttribute(smmxAutoAttribute);

  double? get x => parseNum(element.getAttribute('x'));
  double? get y => parseNum(element.getAttribute('y'));
}

/// Quelle einer Anmerkung (`<children><text>` = Label in SimpleMind).
class SmmxLabelSource {
  SmmxLabelSource(this.element, {this.offsetX, this.offsetY});
  final XmlElement element;
  final double? offsetX, offsetY;
}

/// Quelle der Map: das ganze Dokument (Meta, Gruppenränder …) und die
/// Zuordnung Datei-ID → Areole-ID.
class SmmxMapSource {
  SmmxMapSource(this.document, this.idByFileId);
  final XmlDocument document;
  final Map<String, String> idByFileId;
}

/// Medienspeicher einer SimpleMind-Map (IDs = Bildnamen, SHA-1).
class SmmxMedia extends MemoryMedia {}

// ---------------------------------------------------------------- Formen

const smmxShapes = {
  TopicShape.rectangle: 'sbsRectangle',
  TopicShape.roundedRectangle: 'sbsRoundRect',
  TopicShape.ellipse: 'sbsEllipse',
  TopicShape.capsule: 'sbsHalfRound',
  TopicShape.none: 'sbsNone',
};

TopicShape shapeFromSmmx(String? s) {
  for (final e in smmxShapes.entries) {
    if (e.value == s) return e.key;
  }
  return TopicShape.inherit;
}

// ---------------------------------------------------------------- Anordnung

/// (mode, direction, flow) je Areole-Anordnung; die Wurzel nutzt `free`.
(String, String, String)? smmxLayoutFor(TopicLayout l, {required bool root}) =>
    switch (l) {
      TopicLayout.map =>
        root
            ? ('free', 'manual', 'default')
            : ('strict-horizontal', 'auto', 'auto'),
      TopicLayout.right => ('strict-horizontal', 'right', 'auto'),
      TopicLayout.left => ('strict-horizontal', 'left', 'auto'),
      TopicLayout.treeRight => ('list', 'right', 'auto'),
      TopicLayout.treeLeft => ('list', 'left', 'auto'),
      TopicLayout.orgChartDown => ('top-down', 'bottom', 'ltr'),
      TopicLayout.timeline => ('h-linear', 'alternating', 'auto'),
      _ => null,
    };

/// Modus der Anordnung eines Themas (`<layout mode>`, ältere Dateien auch
/// Attribut `layout`), null = vom Elternthema.
(String, String?)? smmxLayoutOf(XmlElement topic) {
  final l = topic.getElement('layout');
  final mode = l?.getAttribute('mode') ?? topic.getAttribute('layout');
  if (mode == null || mode == 'parent') return null;
  return (mode, l?.getAttribute('direction'));
}

TopicLayout layoutFromSmmx(XmlElement topic, {required bool root}) {
  final l = smmxLayoutOf(topic);
  if (l == null) return TopicLayout.inherit;
  final (mode, dir) = l;
  return switch (mode) {
    'free' => root ? TopicLayout.map : TopicLayout.inherit,
    'strict-horizontal' => switch (dir) {
      'right' => TopicLayout.right,
      'left' => TopicLayout.left,
      'auto' || null => root ? TopicLayout.inherit : TopicLayout.map,
      _ => TopicLayout.inherit,
    },
    'list' => switch (dir) {
      'right' => TopicLayout.treeRight,
      'left' => TopicLayout.treeLeft,
      _ => TopicLayout.inherit,
    },
    'top-down' =>
      dir == 'bottom' || dir == 'auto' || dir == null
          ? TopicLayout.orgChartDown
          : TopicLayout.inherit,
    'h-linear' => TopicLayout.timeline,
    _ => TopicLayout.inherit,
  };
}

/// Ist die Anordnung der Wurzel frei (Positionen aus der Datei)?
bool smmxIsFree(XmlElement root) {
  final l = smmxLayoutOf(root);
  return l == null || l.$1 == 'free';
}

// ---------------------------------------------------------------- Felder

/// Werte eines `<topic>`, die Areole kennt (ohne Kinder, Anmerkungen,
/// Umrandung, Position). [media] liefert die Bildgröße.
Topic smmxTopicFields(
  XmlElement e,
  String id, {
  required bool root,
  MapMedia? media,
}) {
  final t = Topic(id: id);
  final rawText = e.getAttribute('text');
  if (rawText == null) {
    t.textMissing = true;
  } else {
    final st = smmxReadText(rawText, e.getAttribute('textfmt'));
    t
      ..text = st.text
      ..fontRanges = st.ranges;
  }
  final style = e.getElement('style');
  t.shape = shapeFromSmmx(style?.getAttribute('borderstyle'));
  final font = style?.getElement('font');
  final scale = parseNum(font?.getAttribute('scale'));
  t.font = FontSpec(
    bold: _flag(font?.getAttribute('bold')),
    italic: _flag(font?.getAttribute('italic')),
    underline: _flag(font?.getAttribute('underline')),
    strikethrough: _flag(font?.getAttribute('strikethrough')),
    size: scale == null ? null : roundTo(scale * 10),
    color: readRgb(style?.getElement('textcolor')),
  );
  t.fillColor = readRgb(
    style?.getElement('fillcolor') ?? e.getElement('fillcolor'),
  );
  t.lineColor = readRgb(
    style?.getElement('strokecolor') ?? e.getElement('strokecolor'),
  );

  final icon = e.getAttribute('icon');
  final iconName = icon == null ? null : smmxIconName(icon);
  final urn = iconName == null ? null : simplemindIcons.toAreole(iconName);
  if (urn != null) t.icons = [urn];

  t.task = TaskInfo(percentage: smmxPercentage(e), dueDate: smmxDate(e));
  t.collapsed = smTrue(e.getAttribute('collapsed'));
  t.hidden = smTrue(e.getAttribute('hidden'));

  final note = e.getElement('note');
  if (note != null) {
    final content = smmxNoteContent(note.innerText);
    if (content.isNotEmpty) {
      t.notesXhtml = smmxNoteToXhtml(content, note.getAttribute('textfmt'));
    }
  }
  t.hyperlink = smmxLink(e.getElement('link'));

  final img = e.getElement('embedded-image');
  final name = img?.getAttribute('name');
  if (img != null && name != null && media?.read(name) != null) {
    final scale = parseNum(img.getAttribute('scale')) ?? smmxImageUnit;
    double? w, h;
    final size = imagePixelSize(media!.read(name)!);
    if (size != null && scale != smmxImageUnit) {
      final f = scale / smmxImageUnit / smmxPxPerMm;
      w = roundTo(size.w * f);
      h = roundTo(size.h * f);
    }
    t.image = TopicImage(
      binId: name,
      width: w,
      height: h,
      source: ForeignSource(smmxFormatId, img),
    );
  }
  t.layout = layoutFromSmmx(e, root: root);
  return t;
}

bool? _flag(String? s) => s == null ? null : smTrue(s);

/// Fortschritt: `checkbox-mode` = checkbox (0/100), progress (Wert),
/// roll-up-progress (aus den Unterthemen, in Areole null).
int? smmxPercentage(XmlElement e) {
  final mode = e.getAttribute('checkbox-mode');
  final box = smTrue(e.getAttribute('checkbox'));
  if (mode == 'roll-up-progress') return null;
  if (mode == 'progress') {
    return (parseNum(e.getAttribute('progress')) ?? 0).round().clamp(0, 100);
  }
  if (mode == 'checkbox' || (mode == null && box)) {
    return smTrue(e.getAttribute('checked')) ? 100 : 0;
  }
  return null;
}

/// Datum `dd-mm-yyyy` als Fälligkeit.
DateTime? smmxDate(XmlElement e) {
  final m = RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{4})$')
      .firstMatch(e.getAttribute('date') ?? '');
  if (m == null) return null;
  return DateTime(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
}

String smmxDateString(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.year.toString().padLeft(4, '0')}';

final _scheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*:');

Hyperlink? smmxLink(XmlElement? link) {
  if (link == null) return null;
  final url = link.getAttribute('urllink') ?? link.getAttribute('diagramref');
  if (url == null || url.isEmpty) return null;
  final absolute =
      _scheme.hasMatch(url) || url.startsWith('/') || url.startsWith(r'\\');
  return Hyperlink(url: url, absolute: absolute);
}

/// Text einer Beschriftung bzw. eines Labels (`<text><note>`).
String smmxLabelText(XmlElement text) {
  final note = text.getElement('note');
  if (note == null) return '';
  final content = smmxNoteContent(note.innerText);
  return note.getAttribute('textfmt') == 'rtf1'
      ? smmxParseMarkup(content).text
      : content;
}

/// Bytes eines Bildes aus dem Archiv (`images/<name>.png`).
Uint8List? smmxImageEntry(Map<String, Uint8List> entries, String name) {
  final direct = entries['images/$name.png'];
  if (direct != null) return direct;
  for (final e in entries.entries) {
    if (e.key.startsWith('images/$name.')) return e.value;
  }
  return null;
}
