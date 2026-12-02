// Alle Dateiformate von Areole – je Format eine Import-Zeile und eine
// Listen-Zeile, beide alphabetisch nach Pfad bzw. Format-ID. Ein neues Format
// fügt genau diese zwei Zeilen hinzu, sonst nichts (Anleitung:
// docs/formats/README.md). Die Plätze der geplanten Formate (xmind,
// freeplane, mermaid, plantuml, simplemind, canvas) stehen schon hier; ihre
// Pakete ändern nur die Datei in ihrem eigenen Ordner.

import 'areole/areole_format.dart';
import 'canvas/canvas_format.dart';
import 'codec/map_format.dart';
import 'freeplane/freeplane_format.dart';
import 'markdown/markdown_codec.dart';
import 'mmap/mmap_format.dart';
import 'office/docx_format.dart';
import 'opml/opml_codec.dart';
import 'project/project_formats.dart';
import 'simplemind/simplemind_format.dart';
import 'text/text_codec.dart';
import 'textformats/mermaid_format.dart';
import 'textformats/plantuml_format.dart';
import 'xmind/xmind_format.dart';

/// Registrierte Formate (Reihenfolge = Anzeige in Dialogen).
const List<MapFormat> registeredFormats = [
  AreoleFormat(), // areole
  CanvasFormat(), // canvas
  DocxFormat(), // docx
  FreeplaneFormat(), // freeplane
  MarkdownCodec(), // markdown
  MermaidFormat(), // mermaid
  MmapFormat(), // mmap
  MmapTemplateFormat(), // mmat
  MpxFormat(), // mpx
  MspdiFormat(), // mspdi
  OpmlCodec(), // opml
  PlantumlFormat(), // plantuml
  SimplemindFormat(), // simplemind
  TextCodec(), // text
  XmindFormat(), // xmind
];
