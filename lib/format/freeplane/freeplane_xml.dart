// XML-Hilfen für FreeMind/Freeplane (.mm): tolerant lesen, im Stil der
// Programme schreiben, Farben und Längen umrechnen. Reines Dart.
//
// Beide Programme schreiben reines XML ohne Deklaration. Areole schreibt
// ASCII mit Zeichenreferenzen (`&#xfc;`), so lesen FreeMind (Plattform-
// Kodierung) und Freeplane (UTF-8) dieselben Zeichen.

import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../codec/sniff.dart';

/// Kennung, die Areole in neue Dateien schreibt. Freeplane 1.13 schreibt
/// selbst `freeplane 1.12.15`; FreeMind 1.0.1 öffnet die Datei nach einer
/// Rückfrage („ältere Version … konvertieren?").
const freeplaneWriteVersion = 'freeplane 1.12.15';

/// Kommentar, den Freeplane hinter `<map>` schreibt.
const freeplaneComment =
    'To view this file, download free mind mapping software Freeplane from '
    'https://www.freeplane.org';

/// Liest eine .mm-Datei. Wirft [FormatException] mit Ursache und Ausweg.
XmlDocument parseMm(Uint8List bytes) {
  final text = decodeText(bytes);
  try {
    return XmlDocument.parse(text,
        entityMapping: const XmlDefaultEntityMapping.html5());
  } on XmlException catch (e) {
    throw FormatException(
        'Die Datei ist keine gültige FreeMind/Freeplane-Map (XML-Fehler: '
        '${e.message}). In Freeplane öffnen, neu speichern und erneut versuchen.');
  }
}

// ---------------------------------------------------------------- Schreiben

/// Elemente, deren Inhalt wörtlich (mit Leerraum) geschrieben wird.
const _verbatimRoots = {'richcontent', 'text'};

/// Schreibt [doc] wie Freeplane: ein Element je Zeile, Inhalte von
/// `richcontent` wörtlich, alles außerhalb von ASCII als Zeichenreferenz.
String writeMm(XmlDocument doc) {
  final out = StringBuffer();
  for (final n in doc.children) {
    if (n is XmlElement) {
      _element(out, n, verbatim: false);
      out.write('\n');
    } else if (n is XmlComment) {
      out.write('<!--${n.value}-->\n');
    }
  }
  return out.toString();
}

void _element(StringBuffer out, XmlElement e, {required bool verbatim}) {
  out
    ..write('<')
    ..write(e.name.qualified);
  for (final a in e.attributes) {
    out
      ..write(' ')
      ..write(a.name.qualified)
      ..write('="')
      ..write(escapeAttr(a.value))
      ..write('"');
  }
  final kids = e.children;
  if (kids.isEmpty) {
    out.write('/>');
    return;
  }
  out.write('>');
  final inner = verbatim ||
      _verbatimRoots.contains(e.name.local) ||
      kids.any((k) => (k is XmlText || k is XmlCDATA) && k.value!.trim().isNotEmpty);
  if (inner) {
    for (final k in kids) {
      _node(out, k, verbatim: true);
    }
  } else {
    var first = true;
    for (final k in kids) {
      if (k is XmlText) continue;
      if (first || k is XmlElement || k is XmlComment) out.write('\n');
      first = false;
      _node(out, k, verbatim: false);
    }
    out.write('\n');
  }
  out
    ..write('</')
    ..write(e.name.qualified)
    ..write('>');
}

void _node(StringBuffer out, XmlNode n, {required bool verbatim}) {
  switch (n) {
    case XmlElement():
      _element(out, n, verbatim: verbatim);
    case XmlCDATA():
      out.write(escapeText(n.value));
    case XmlText():
      out.write(escapeText(n.value));
    case XmlComment():
      out.write('<!--${n.value}-->');
    default:
      break;
  }
}

String _ref(int rune) => '&#x${rune.toRadixString(16)};';

/// Attributwert wie Freeplane (Zeilenumbruch als `&#xa;`).
String escapeAttr(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    switch (r) {
      case 0x26:
        b.write('&amp;');
      case 0x3c:
        b.write('&lt;');
      case 0x3e:
        b.write('&gt;');
      case 0x22:
        b.write('&quot;');
      case 0x0a || 0x0d || 0x09:
        b.write(_ref(r));
      default:
        if (r < 0x20) continue; // in XML 1.0 nicht erlaubt
        b.write(r > 0x7e ? _ref(r) : String.fromCharCode(r));
    }
  }
  return b.toString();
}

/// Textinhalt (Zeilenumbrüche bleiben wörtlich).
String escapeText(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    switch (r) {
      case 0x26:
        b.write('&amp;');
      case 0x3c:
        b.write('&lt;');
      case 0x3e:
        b.write('&gt;');
      case 0x0a || 0x0d || 0x09:
        b.writeCharCode(r);
      default:
        if (r < 0x20) continue;
        b.write(r > 0x7e ? _ref(r) : String.fromCharCode(r));
    }
  }
  return b.toString();
}

// ---------------------------------------------------------------- Werte

/// `#rrggbb` bzw. `#rrggbbaa` → ARGB; null bei Unsinn.
Argb? parseFpColor(String? s) {
  if (s == null) return null;
  var h = s.trim();
  if (h.startsWith('#')) h = h.substring(1);
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length == 6) {
    final v = int.tryParse(h, radix: 16);
    return v == null ? null : 0xff000000 | v;
  }
  if (h.length == 8) {
    final v = int.tryParse(h, radix: 16);
    if (v == null) return null;
    return ((v & 0xff) << 24) | (v >> 8);
  }
  return null;
}

/// ARGB → `#rrggbb` (deckend) bzw. `#rrggbbaa`.
String fpColor(Argb argb) {
  final rgb = (argb & 0xffffff).toRadixString(16).padLeft(6, '0');
  final a = (argb >> 24) & 0xff;
  return a == 0xff ? '#$rgb' : '#$rgb${a.toRadixString(16).padLeft(2, '0')}';
}

/// Millimeter je Einheit (Freeplane: px = 1/96 Zoll bei 100 %).
const _mmPer = {
  'mm': 1.0,
  'cm': 10.0,
  'in': 25.4,
  'pt': 25.4 / 72,
  'px': 25.4 / 96,
};

/// Länge wie `30 px`, `24 pt`, `3 cm` oder eine nackte Zahl (alte Dateien:
/// Pixel) in mm; null bei Unsinn.
double? parseFpLength(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^\s*(-?[0-9]*\.?[0-9]+)\s*([a-z]*)\s*$').firstMatch(s);
  if (m == null) return null;
  final v = double.tryParse(m.group(1)!);
  if (v == null) return null;
  final unit = m.group(2)!.isEmpty ? 'px' : m.group(2)!;
  final f = _mmPer[unit];
  return f == null ? null : v * f;
}

/// mm → `12.5 pt` (gerundet auf 2 Stellen).
String fpLength(double mm, {String unit = 'pt'}) {
  final v = mm / _mmPer[unit]!;
  return '${trimNum(v)} $unit';
}

/// Zahl ohne überflüssige Nachkommastellen (`12`, `12.5`).
String trimNum(double v) {
  final r = (v * 100).roundToDouble() / 100;
  return r == r.roundToDouble() ? r.toInt().toString() : r.toString();
}

/// Kinder-Elemente mit lokalem Namen [name].
Iterable<XmlElement> kids(XmlElement e, String name) =>
    e.childElements.where((c) => c.name.local == name);

/// Erstes Kind-Element [name] (optional mit Attribut-Bedingung).
XmlElement? kid(XmlElement e, String name, {String? attr, String? value}) {
  for (final c in kids(e, name)) {
    if (attr == null || c.getAttribute(attr) == value) return c;
  }
  return null;
}

/// `hook` mit `NAME=[name]`.
XmlElement? hook(XmlElement e, String name) => kid(e, 'hook', attr: 'NAME', value: name);

/// Setzt [name] auf [value] bzw. entfernt es (null).
void setAttr(XmlElement e, String name, String? value) {
  if (value == null) {
    e.removeAttribute(name);
  } else {
    e.setAttribute(name, value);
  }
}

/// Fügt [child] vor dem ersten `node`-Kind ein (Freeplane schreibt
/// Eigenschaften vor die Unterknoten).
void insertBeforeNodes(XmlElement parent, XmlNode child) {
  final i = parent.children
      .indexWhere((c) => c is XmlElement && c.name.local == 'node');
  if (i < 0) {
    parent.children.add(child);
  } else {
    parent.children.insert(i, child);
  }
}

/// Entfernt alle Kinder, auf die [test] passt.
void removeKids(XmlElement e, bool Function(XmlElement c) test) {
  e.children.removeWhere((c) => c is XmlElement && test(c));
}

/// Deckende Farbe für die Datei: halbtransparente Farben auf Weiß gemischt
/// (FreeMind kennt kein Alpha). Den genauen Wert hält Areole in den Extras.
String fpOpaque(Argb argb) {
  final a = ((argb >> 24) & 0xff) / 255;
  int mix(int shift) => (((argb >> shift) & 0xff) * a + 255 * (1 - a)).round();
  return fpColor(0xff000000 | (mix(16) << 16) | (mix(8) << 8) | mix(0));
}
