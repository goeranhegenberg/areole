// Map-Teile-Bibliothek (Referenz: „Map Parts", `.mmmp`, Wurzel
// `ap:MapPart`): wiederverwendbare Zweige mit Unterzweigen.
//
// Quellen: die Map-Teile der installierten Bibliothek von Referenz 17
// (`<refLibraryPath>\<Sprache>\Map Parts`, nur
// lesen) und eigene Teile unter `<AppSupport>/Map-Teile/<Kategorie>/*.mmmp`
// (im selben Format, also auch in der Referenz nutzbar).
//
// Einfügen kopiert den Teil mit neuen IDs samt Bildern/Anhängen
// (`bin/`), Umrandungen und Verbindungen innerhalb des Teils; die
// .mmap-XML-Quellen bleiben erhalten (Formeln, Eigenschaften-Formate …).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../canvas/drag_drop.dart';
import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../format/mmap/mmap_package.dart';
import '../../format/mmap/mmap_reader.dart';
import '../../format/mmap/mmap_writer.dart';
import '../../format/mmap/mmap_xml.dart' show apNs, refLibraryPath;
import '../../model/mind_map.dart';
import '../../render/map_image.dart';
import '../content/content_store.dart';

/// Ein Map-Teil in der Bibliothek.
class MapPartEntry {
  MapPartEntry({
    required this.name,
    required this.category,
    required this.path,
    required this.installed,
  });

  final String name;
  final String category;
  final String path;

  /// Aus der Referenz-Bibliothek (nur lesen).
  final bool installed;

  Uint8List? _preview;
  bool _previewRead = false;

  /// `Preview.png` aus dem ZIP (null = keine).
  Uint8List? get preview {
    if (_previewRead) return _preview;
    _previewRead = true;
    try {
      final pkg = MmapPackage.decode(File(path).readAsBytesSync());
      _preview = pkg.entry(MmapPackage.previewEntry)?.bytes;
    } catch (_) {
      _preview = null;
    }
    return _preview;
  }
}

/// Kategorien der Referenz-Bibliothek, die Areole bewusst nicht anbietet
/// (Anbindungen an SharePoint/Excel/Dateisystem, CLAUDE.md „Grenzen").
const _skipCategories = {
  'sharepoint',
  'microsoft excel linker',
  'dateiexplorer',
  'file explorer',
};

abstract final class MapPartLibrary {
  /// Ordner der Map-Teile von Referenz 17 (alle Sprachen), falls vorhanden.
  static List<Directory> installedDirs({Map<String, String>? env}) {
    final e = env ?? Platform.environment;
    final local = e['LOCALAPPDATA'];
    if (local == null) return const [];
    final lib = Directory(p.joinAll([local, ...refLibraryPath]));
    if (!lib.existsSync()) return const [];
    return [
      for (final lang in lib.listSync().whereType<Directory>())
        if (Directory(p.join(lang.path, 'Map Parts')).existsSync())
          Directory(p.join(lang.path, 'Map Parts')),
    ];
  }

  /// Alle Map-Teile unter [root] (Unterordner = Kategorie).
  static List<MapPartEntry> scanDir(Directory root, {required bool installed}) {
    if (!root.existsSync()) return const [];
    final out = <MapPartEntry>[];
    for (final f in root.listSync(recursive: true).whereType<File>()) {
      if (p.extension(f.path).toLowerCase() != '.mmmp') continue;
      final rel = p.relative(p.dirname(f.path), from: root.path);
      final category = rel == '.' ? 'Allgemein' : rel.split(p.separator).first;
      if (_skipCategories.contains(category.toLowerCase())) continue;
      out.add(MapPartEntry(
        name: p.basenameWithoutExtension(f.path),
        category: category,
        path: f.path,
        installed: installed,
      ));
    }
    out.sort((a, b) {
      final c = a.category.toLowerCase().compareTo(b.category.toLowerCase());
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return out;
  }

  /// Eigene Teile + Teile der Referenz.
  static List<MapPartEntry> scan({Directory? own, List<Directory>? installed}) => [
    if (own != null) ...scanDir(own, installed: false),
    for (final d in installed ?? installedDirs())
      ...scanDir(d, installed: true),
  ];

  /// Liest einen Map-Teil als Map (Wurzel = der einzufügende Zweig).
  static MindMap read(String path) =>
      MmapReader.read(File(path).readAsBytesSync());

  /// Liest einen Map-Teil aus Bytes.
  static MindMap readBytes(Uint8List bytes) => MmapReader.read(bytes);

  /// Fügt [part] am Ziel [target] ein (wie Ziehen auf der Map: Unterzweig,
  /// davor/danach oder freie Anmerkung). Ein Undo-Schritt; liefert den
  /// neuen Zweig.
  static Topic insert(
    MapDocument doc,
    MindMap part,
    DropPreview target, {
    double mmPerPx = 25.4 / 96,
  }) {
    final targetTopic =
        target.targetId == null ? null : doc.findById(target.targetId!);
    late Topic copy;
    doc.mutate('Map-Teil einfügen', () {
      copy = _copyInto(doc.map, part);
      switch (target.kind) {
        case DropKind.child:
          final parent = targetTopic ?? doc.map.root;
          parent.collapsed = false;
          parent.children.add(copy);
        case DropKind.before:
        case DropKind.after:
          final parent = targetTopic == null ? null : doc.parentOf(targetTopic);
          if (parent == null) {
            doc.map.root.children.add(copy);
          } else {
            final i = parent.children.indexOf(targetTopic!);
            parent.children.insert(
              target.kind == DropKind.before ? i : i + 1,
              copy,
            );
          }
        case DropKind.floating:
          // Zeiger in mm relativ zur Mitte des Hauptthemas (Referenz).
          copy
            ..offsetX = target.pointer.dx * mmPerPx
            ..offsetY = target.pointer.dy * mmPerPx;
          doc.map.floatingTopics.add(copy);
      }
    });
    doc.setSelection([copy.id]);
    return copy;
  }

  /// Unterzweig von [parentId] (Klick in der Galerie).
  static Topic insertUnder(MapDocument doc, MindMap part, String parentId) =>
      insert(doc, part, DropPreview(DropKind.child, parentId, Offset.zero));

  /// Kopie des Teil-Hauptthemas mit neuen IDs; Bins, Umrandungen und
  /// Verbindungen innerhalb des Teils kommen mit.
  static Topic _copyInto(MindMap target, MindMap part) {
    final ids = <String, String>{};
    Topic copy(Topic t) {
      final c = t.deepCopy();
      void remap(Topic x) {
        final n = newMmapId();
        ids[x.id] = n;
        x.id = n;
        x.children.forEach(remap);
        x.callouts.forEach(remap);
      }

      remap(c);
      return c;
    }

    final root = copy(part.root)
      ..offsetX = null
      ..offsetY = null
      ..offsetPinned = false;
    // Bilder und Anhänge in den Medienspeicher der Ziel-Map übernehmen.
    final src = part.media;
    if (src != null) {
      final pkg = ContentStore.ensurePackage(target);
      void bins(Topic t) {
        for (final id in [
          if (t.image != null) t.image!.binId,
          ...t.attachments.map((a) => a.binId),
        ]) {
          final bytes = src.read(id);
          if (bytes != null && pkg.read(id) == null) {
            pkg.add(bytes, id: id);
          }
        }
        t.children.forEach(bins);
        t.callouts.forEach(bins);
      }

      bins(root);
    }
    for (final b in part.boundaries) {
      final id = ids[b.topicId];
      if (id != null) target.boundaries.add(b.copy()..topicId = id);
    }
    for (final r in part.relationships) {
      final from = ids[r.fromId], to = ids[r.toId];
      if (from != null && to != null) {
        target.relationships.add(
          r.copy()
            ..id = newMmapId()
            ..fromId = from
            ..toId = to,
        );
      }
    }
    return root;
  }

  /// Speichert [topic] (mit Unterzweigen) aus [map] als Referenz-Map-Teil
  /// `<dir>/<category>/<name>.mmmp`. [previewPng] = Vorschau (≥ 16×16),
  /// sonst wird der Teil selbst gezeichnet.
  /// Überschreibt nie: gibt es den Namen schon, wird „ (2)" angehängt.
  static Future<File> save(
    MindMap map,
    Topic topic, {
    required Directory dir,
    required String name,
    String category = 'Meine Map-Teile',
    Uint8List? previewPng,
  }) async {
    var preview = previewPng;
    if (preview == null) {
      // Vorschau wie die Referenz (Galerie-Kachel): den Teil selbst zeichnen.
      try {
        preview = await renderMapPng(readBytes(encode(map, topic)));
      } catch (_) {
        preview = null;
      }
    }
    final bytes = encode(map, topic, previewPng: preview);
    final folder =
        Directory(p.join(dir.path, ContentStore.cleanFileName(category)));
    await folder.create(recursive: true);
    final file = ContentStore.freeFile(folder, name, 'mmmp');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// `.mmmp`-Bytes für [topic] (Wurzel `ap:MapPart`).
  static Uint8List encode(MindMap map, Topic topic, {Uint8List? previewPng}) {
    final partMap = MindMap(root: Topic(id: '', text: ''));
    partMap.root = _copyInto(partMap, MindMap(root: topic)
      ..package = map.package
      ..boundaries = map.boundaries
      ..relationships = map.relationships);
    // Callouts, Formeln, Eigenschaften … stecken im kopierten Baum; die
    // XML-Quellen der Themen bleiben, damit Unbekanntes erhalten bleibt.
    final bytes = MmapWriter.write(
      partMap,
      MmapWriteOptions(previewPng: previewPng),
    );
    final pkg = MmapPackage.decode(bytes);
    final old = pkg.document.rootElement;
    final part = XmlElement(
      XmlName.parts('MapPart', prefix: old.name.prefix, namespaceUri: apNs),
      old.attributes.map((a) => a.copy()),
      // XSD `ap:MapPart`: nur OneTopic, Relationships, DocumentGroup
      // (Design, Markierungsliste usw. bringt die Ziel-Map mit).
      [
        for (final c in old.children)
          if (c is! XmlElement ||
              (c.name.namespaceUri == apNs &&
                  const {'OneTopic', 'Relationships', 'DocumentGroup'}
                      .contains(c.name.local)))
            c.copy(),
      ],
      false,
    );
    old.replace(part);
    return pkg.encode(
      replacements: {
        MmapPackage.documentEntry: Uint8List.fromList(
          utf8.encode(pkg.document.toXmlString()),
        ),
      },
    );
  }
}
