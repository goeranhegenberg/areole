// Map-Designs der Referenz (`.mmas`) lesen, schreiben und zuweisen.
//
// Aufbau (aus den 20 mitgelieferten Designs der Referenz 17 und einem per COM
// exportierten Design gelernt): ZIP wie .mmap mit `Document.xml`, dessen
// Wurzel `ap:Style` genau eine `ap:StyleGroup` und optional eine
// `ap:DocumentGroup` enthält (XSD `ap:Style`), dazu `Preview.png`, `xsd/*` und
// – bei Hintergrundbildern – `bin/<GUID>.bin`.
//
// Zuweisen ersetzt wie die Referenz die ganze StyleGroup der Map (auch die
// Teile, die Areole nicht kennt); am Zweig gesetzte Formate bleiben.

import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_background.dart';
import 'mmap_ids.dart';
import 'mmap_package.dart';
import 'mmap_structure.dart';
import 'mmap_writer.dart';
import 'mmap_xml.dart';

/// Ein gelesenes Map-Design.
class MapDesignFile {
  MapDesignFile({
    required this.styleGroup,
    required this.style,
    this.backgroundColor,
    this.backgroundImage,
    this.backgroundBytes,
    this.preview,
  });

  /// Die vollständige `ap:StyleGroup` (ohne Hintergrundbild).
  final XmlElement styleGroup;
  final MapStyle style;
  final Argb? backgroundColor;
  final MapBackgroundImage? backgroundImage;
  final Uint8List? backgroundBytes;
  final Uint8List? preview;
}

/// Liest eine `.mmas`-Datei. Wirft [FormatException] bei fremden Dateien.
MapDesignFile readMmas(Uint8List bytes) {
  final pkg = MmapPackage.decode(bytes);
  final root = pkg.document.rootElement;
  final sg = apChild(root, 'StyleGroup');
  if (sg == null) {
    throw const FormatException(
        'Die Datei enthält kein Map-Design (ap:StyleGroup fehlt).');
  }
  final style = readMapStyle(root) ?? MapStyle();
  final bg = readBackgroundImage(sg);
  final copy = sg.copy();
  removeApChildren(copy, 'BackgroundImageData');
  return MapDesignFile(
    styleGroup: copy,
    style: style,
    backgroundColor:
        parseMmColor(apChild(sg, 'BackgroundFill')?.getAttribute('FillColor')),
    backgroundImage: bg,
    backgroundBytes: bg == null ? null : pkg.binBytes(bg.binId),
    preview: pkg.entry(MmapPackage.previewEntry)?.bytes,
  );
}

/// Weist das Design [d] der Map zu (Aufrufer: ein Undo-Schritt). Das
/// Hintergrundbild kommt über [addBin] in den Medienspeicher der Map.
void applyMmas(
  MindMap map,
  MapDesignFile d, {
  required String Function(Uint8List bytes) addBin,
}) {
  map
    ..styleOverride = d.styleGroup.copy()
    ..style = d.style.copy()
    // Klassische Darstellung = Design der Datei.
    ..designId = null
    ..backgroundColor = d.backgroundColor;
  final bg = d.backgroundImage, bytes = d.backgroundBytes;
  map.backgroundImage = bg == null || bytes == null
      ? null
      : MapBackgroundImage(
          binId: addBin(bytes),
          tile: bg.tile,
          transparency: bg.transparency,
        );
}

/// Schreibt das Design von [map] als `.mmas` (StyleGroup wie in der .mmap,
/// Hintergrundbild als Bin, [preview] als Vorschau).
Uint8List writeMmas(MindMap map, {Uint8List? preview}) {
  final mapPkg = MmapPackage.decode(
      MmapWriter.write(map, MmapWriteOptions(previewPng: preview)));
  final sg = apChild(mapPkg.document.rootElement, 'StyleGroup')?.copy() ??
      newAp('StyleGroup');
  final stamp = formatMmDate(DateTime.now());
  final docGroup = newAp('DocumentGroup')
    ..children.addAll([
      newAp('Version', {'Dirty': dirtyTrue, 'Major': '1'}),
      newAp('DateTimeStamps',
          {'Dirty': dirtyTrue, 'Created': stamp, 'LastModified': stamp}),
      newAp('PreviewImageData', {
        'ImageType': '${kUrn}PngImage',
        'Dirty': dirtyTrue,
        'CustomImageType': '',
      })
        ..children.add(newCorUri('${mmarchPrefix}Preview.png')),
    ]);
  final root = XmlElement(
    XmlName.qualified('ap:Style'),
    [
      XmlAttribute(XmlName.parts('Dirty'), bitsetZero),
      XmlAttribute(XmlName.parts('OId'), newMmapId()),
      XmlAttribute(XmlName.parts('Gen'), bitsetZero),
      for (final a in mapPkg.document.rootElement.attributes)
        if (a.name.prefix == 'xmlns' || a.name.qualified.startsWith('xsi:'))
          a.copy(),
    ],
    [sg, docGroup],
  );
  final doc = XmlDocument([
    XmlProcessing('xml', 'version="1.0" encoding="UTF-8" standalone="no"'),
    root,
  ]);
  final xml = Uint8List.fromList(utf8.encode(doc.toXmlString()));
  final bin = map.backgroundImage == null
      ? null
      : binIdFromUri(corUriText(apChild(sg, 'BackgroundImageData')) ?? '');
  return mapPkg.encode(
    replacements: {MmapPackage.documentEntry: xml},
    keep: (e) =>
        !e.name.startsWith('bin/') ||
        e.isDirectory ||
        (bin != null && e.name == 'bin/$bin.bin'),
  );
}
