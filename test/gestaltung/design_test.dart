// Map-Designs: .mmas der Referenz lesen/zuweisen, eigenes Design schreiben,
// Design-Editor, Zweigstil übernehmen/zurücksetzen – jeweils mit .mmap-Runde.

import 'dart:io';

import 'package:areole/canvas/map_design.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/content/content_store.dart';
import 'package:areole/features/gestaltung/design_editor.dart';
import 'package:areole/features/gestaltung/design_files.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/mmap/mmas_format.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

Topic _t(String text) => Topic(id: newMmapId(), text: text);

MindMap _sample() {
  final m = MmapTemplate.newMap(rootText: 'Projekt');
  m.root.children.addAll([
    _t('Planung')..children.addAll([_t('Ziele'), _t('Budget')..children.add(_t('Angebote'))]),
    _t('Umsetzung'),
  ]);
  return m;
}

void main() {
  final refStyles = installedDesignDir();

  test('Alle installierten Designs der Referenz lesen und zuweisen', () {
    final files = refStyles!
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.mmas'))
        .toList();
    expect(files.length, greaterThanOrEqualTo(20));
    for (final f in files) {
      final d = readMmas(f.readAsBytesSync());
      final doc = MapDocument(map: _sample());
      doc.mutate('Design', () {
        applyMmas(doc.map, d, addBin: (b) => ContentStore.addBin(doc.map, b));
      });
      final back = MmapReader.read(MmapWriter.write(doc.map));
      expect(back.style!.sameAs(d.style), isTrue, reason: f.path);
      expect(back.backgroundColor, d.backgroundColor, reason: f.path);
      expect(back.backgroundImage != null, d.backgroundImage != null,
          reason: f.path);
      // Ganze StyleGroup wie im Design (auch unbekannte Teile).
      final xml = MmapWriter.writeDocumentXml(doc.map);
      expect(xml, contains('<ap:Structure '), reason: f.path);
    }
  }, skip: refStyles == null ? 'Referenz nicht installiert' : null);

  test('Weltraum-Design: dunkler Hintergrund mit Bild', () {
    final f = File('${refStyles!.path}/Motiv - Weltraum.mmas');
    final d = readMmas(f.readAsBytesSync());
    expect(d.backgroundColor, 0xff003366);
    expect(d.backgroundImage!.tile, BackgroundTile.noFlip);
    expect(d.backgroundBytes, isNotNull);
    expect(d.style.central.shape, TopicShape.circle);
    expect(d.style.central.fontFamily, 'Verdana');
  }, skip: refStyles == null ? 'Referenz nicht installiert' : null);

  test('Eigenes Design als .mmas schreiben und wieder zuweisen', () {
    final doc = MapDocument(map: _sample());
    editLevel(doc, DesignLevel.main, 'Füllfarbe', (d) => d.fillColor = 0xffffcccc);
    editLevel(doc, DesignLevel.main, 'Form', (d) => d.shape = TopicShape.capsule);
    editLevel(doc, DesignLevel.sub, 'Schrift', (d) {
      d
        ..fontFamily = 'Georgia'
        ..fontSize = 11
        ..bold = true;
    });
    editMapStyle(doc, 'Verbindung', (s) => s.relationshipColor = 0xff2eb100);
    doc.mutate('Hintergrund', () => doc.map.backgroundColor = 0xfffdf1e7);
    final mmas = writeMmas(doc.map);
    // Wurzel ap:Style mit StyleGroup + DocumentGroup wie die Referenz.
    final read = readMmas(mmas);
    expect(read.style.main.fillColor, 0xffffcccc);
    expect(read.style.main.shape, TopicShape.capsule);
    expect(read.style.sub.fontFamily, 'Georgia');
    expect(read.style.relationshipColor, 0xff2eb100);
    expect(read.backgroundColor, 0xfffdf1e7);
    final other = MapDocument(map: _sample());
    other.mutate('Design', () {
      applyMmas(other.map, read,
          addBin: (b) => ContentStore.addBin(other.map, b));
    });
    final back = MmapReader.read(MmapWriter.write(other.map));
    expect(back.style!.main.fillColor, 0xffffcccc);
    expect(back.style!.sub.bold, isTrue);
    expect(resolveDesign(back).isClassic, isTrue);
  });

  test('Editor stellt Areole-Design auf das Design der Datei um', () {
    final doc = MapDocument(map: _sample()..designId = MapDesigns.kaktus.id);
    editLevel(doc, DesignLevel.central, 'Füllfarbe', (d) => d.fillColor = 0xff101820);
    expect(doc.map.designId, isNull);
    expect(doc.map.style!.main.shape, TopicShape.capsule);
    doc.undo();
    expect(doc.map.designId, MapDesigns.kaktus.id);
  });

  test('Zweigstil übernehmen und Ebene zurücksetzen', () {
    final doc = MapDocument(map: _sample());
    final planung = doc.map.root.children.first;
    final umsetzung = doc.map.root.children.last;
    doc.mutate('Format', () {
      planung
        ..fillColor = 0xffe2f4fd
        ..shape = TopicShape.hexagon;
      umsetzung.lineColor = 0xffe10000;
    });
    doc.select(planung.id);
    expect(designLevelOf(doc.map, planung), DesignLevel.main);
    expect(designLevelOf(doc.map, planung.children.last.children.single),
        DesignLevel.deep);
    takeTopicStyleToLevel(doc);
    expect(doc.map.style!.main.fillColor, 0xffe2f4fd);
    expect(doc.map.style!.main.shape, TopicShape.hexagon);
    expect(planung.fillColor, isNull);
    expect(umsetzung.lineColor, 0xffe10000);
    expect(resetLevelTopics(doc, DesignLevel.main), 2);
    expect(umsetzung.lineColor, isNull);
    final xml = MmapWriter.writeDocumentXml(doc.map);
    expect(xml, contains('SubTopicShape="${kUrn}Hexagon"'));
    final back = MmapReader.read(MmapWriter.write(doc.map));
    expect(back.style!.main.shape, TopicShape.hexagon);
  });
}
