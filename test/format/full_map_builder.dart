// Testmap, die jedes Modellfeld benutzt (auch die, die in den Packlisten
// nicht vorkommen). Genutzt von Feldtests und der Referenz-Abnahme.

import 'dart:convert';
import 'dart:typed_data';

import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/model/mind_map.dart';

/// Eine Map, die jedes Modellfeld benutzt.
MindMap buildFullMap() {
  final map = MmapTemplate.newMap(rootText: 'Areole Feldtest', userName: 'goeran');
  final pkg = map.package! as MmapPackage;
  final png = base64.decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC');
  final imageId = pkg.addBin(Uint8List.fromList(png));
  final attachmentId = pkg.addBin(Uint8List.fromList(utf8.encode('Hallo Anhang')));

  Topic topic(String text) => Topic(id: newMmapId(), text: text);

  final task = topic('Aufgabe')
    ..task = TaskInfo(
      percentage: 50,
      priority: 2,
      startDate: DateTime(2026, 11, 2, 8),
      dueDate: DateTime(2026, 11, 20, 17, 30),
      durationMinutes: 480,
      effortMinutes: 240,
      resources: ['Göran', 'Elke'],
      milestone: true,
    );
  final styled = topic('Formatiert')
    ..font = FontSpec(
      family: 'Inter',
      size: 12,
      bold: true,
      italic: false,
      underline: true,
      strikethrough: false,
      color: 0xff101820,
    )
    ..fontRanges = [
      FontRange(from: 0, to: 4, font: FontSpec(bold: true, color: 0xff009fe3)),
    ]
    ..fillColor = 0xffe2f4fd
    ..lineColor = 0xff009fe3
    ..shape = TopicShape.capsule
    ..collapsed = true
    ..offsetX = 30
    ..offsetY = -12.5;
  final rich = topic('Mit allem')
    ..notesXhtml = notesFromPlainText('Erste Zeile\nZweite Zeile & mehr')
    ..hyperlink = Hyperlink(url: 'https://intsode.com/areole', absolute: true)
    ..image = TopicImage(binId: imageId, width: 20, height: 20)
    ..attachments = [Attachment(name: 'notiz.txt', binId: attachmentId)]
    ..icons = ['${kUrn}FlagRed', '${kUrn}Check']
    ..tags = ['Göran', 'Packen']
    ..properties = [
      CustomProperty(name: 'Gewicht', value: '1.25', type: 'number'),
      CustomProperty(name: 'Preis', value: '19.9', type: 'currency'),
      CustomProperty(name: 'Kaufdatum', value: '2026-11-02T00:00:00', type: 'date'),
      CustomProperty(name: 'Gepackt', value: 'true', type: 'boolean'),
      CustomProperty(name: 'Laden', value: 'Globetrotter', type: 'text'),
    ]
    ..callouts = [topic('Callout-Hinweis')];
  final layouts = [
    for (final l in TopicLayout.values)
      topic('Layout ${l.name}')
        ..layout = l
        ..children = [topic('a'), topic('b')],
  ];
  map.root.children = [task, styled, rich, ...layouts];
  map.root.layout = TopicLayout.map;
  map.floatingTopics = [topic('Freies Thema')..offsetX = 200..offsetY = 150];
  map.relationships = [
    Relationship(
      id: newMmapId(),
      fromId: task.id,
      toId: rich.id,
      label: 'hängt ab von',
      color: 0xffff7600,
    ),
    Relationship(id: newMmapId(), fromId: styled.id, toId: layouts.first.id),
  ];
  map.boundaries = [
    Boundary(topicId: rich.id, fillColor: 0x33009fe3, lineColor: 0xff009fe3),
  ];
  map.metadata
    ..title = 'Feldtest'
    ..author = 'Göran Hegenberg'
    ..company = 'INTSODE'
    ..keywords = 'Areole; Test'
    ..description = 'Alle Felder einmal';
  map.backgroundColor = 0xfff1f4f6;
  return map;
}
