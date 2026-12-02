// Vorlagen-Logik ohne UI:
//  * Referenz-Vorlagen (.mmat) als neue Map öffnen,
//  * „Neue Reise aus alter Reise" (Konzept §1.2): Kopie mit allen Haken auf 0,
//    Dateiname `JJJJ_Name.mmap` im selben Ordner,
//  * eigene Vorlagen speichern und auflisten („Als Vorlage speichern").

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../format/mmap/format_ids.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../format/mmap/mmap_package.dart';
import '../../format/mmap/mmap_reader.dart';
import '../../format/mmap/mmap_writer.dart';
import '../../model/mind_map.dart';

/// Liest eine Referenz-Vorlage (`.mmat`, Wurzel `ap:MapTemplate`) oder
/// Map als **neue** Map: Wurzel wird `ap:Map`, die Map bekommt eine eigene
/// OId. So schreibt „Speichern unter" eine echte .mmap.
MindMap mapFromTemplateBytes(Uint8List bytes) {
  final pkg = MmapPackage.decode(bytes);
  final doc = pkg.document;
  final old = doc.rootElement;
  if (old.name.namespaceUri == apNs && old.name.local != 'Map') {
    final fresh = XmlElement(
      XmlName.parts('Map', prefix: old.name.prefix, namespaceUri: apNs),
      old.attributes.map((a) => a.copy()),
      old.children.map((c) => c.copy()),
      false,
    );
    old.replace(fresh);
  }
  doc.rootElement.setAttribute('OId', newMmapId());
  final map = MmapReader.readPackage(pkg);
  _fillDefaultTexts(map, doc.rootElement);
  return map;
}

/// Leere Vorlagen-Themen zeigt die Referenz mit dem Standardtext des
/// Map-Designs („Hauptthema", „Hauptzweig"). Areole übernimmt ihn als Text,
/// damit die neue Map genauso aussieht.
void _fillDefaultTexts(MindMap map, XmlElement mapEl) {
  String? defaultText(String group) {
    for (final g in mapEl.descendantElements) {
      if (g.name.local != group || g.name.namespaceUri != apNs) continue;
      for (final d in g.descendantElements) {
        if (d.name.local == 'DefaultText') {
          final t = d.getAttribute('PlainText');
          if (t == null || t.trim().isEmpty) continue;
          // Die Referenz setzt „Satzstil" beim Anzeigen um („c" → „C").
          return d.getAttribute('TextCapitalization') ==
                  '${kUrn}SentenceStyle'
              ? t[0].toUpperCase() + t.substring(1)
              : t;
        }
      }
    }
    return null;
  }

  // Flussdiagramm/Konzept-Map: das leere Hauptthema bleibt unsichtbar.
  final flowchart = map.style?.flowchart == true;
  if (map.root.text.trim().isEmpty && !flowchart) {
    map.root.text = defaultText('RootTopicDefaultsGroup') ?? 'Hauptthema';
  }
  final main = defaultText('RootSubTopicDefaultsGroup');
  for (final t in map.root.children) {
    if (t.text.trim().isEmpty && main != null) t.text = main;
  }
  final label = defaultText('LabelTopicDefaultsGroup');
  for (final t in map.floatingTopics) {
    // Leerzeichen-Themen (Bahnen der Schwimmbahn-Vorlagen) bleiben leer.
    if (t.text.isEmpty && label != null) t.text = label;
  }
}

/// Wie [mapFromTemplateBytes] für eine Datei.
Future<MindMap> mapFromTemplateFile(String path) async =>
    mapFromTemplateBytes(await File(path).readAsBytes());

// ------------------------------------------------------------ Neue Reise

/// Jahr + Name aus einem Dateinamen nach der Konvention `JJJJ_Name`.
class TripName {
  const TripName(this.year, this.name);
  final int? year;
  final String name;

  static final _pattern = RegExp(r'^((?:19|20)\d{2})[_\- ]+(.+)$');

  static TripName parse(String fileOrPath) {
    final base = p.basenameWithoutExtension(fileOrPath).trim();
    final m = _pattern.firstMatch(base);
    if (m == null) return TripName(null, base);
    return TripName(int.parse(m.group(1)!), m.group(2)!.trim());
  }

  /// Dateiname `JJJJ_Name.mmap` (Windows-verbotene Zeichen ersetzt).
  String fileName() {
    final clean = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n]+'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final n = clean.isEmpty ? 'Reise' : clean;
    return year == null ? '$n.mmap' : '${year}_$n.mmap';
  }
}

/// Vorschlag für die neue Reise: nächstes Jahr nach der alten, mindestens
/// das aktuelle Jahr, gleicher Name.
TripName suggestNextTrip(String oldPath, {DateTime? now}) {
  final old = TripName.parse(oldPath);
  final thisYear = (now ?? DateTime.now()).year;
  final year = old.year == null
      ? thisYear
      : (old.year! + 1 > thisYear ? old.year! + 1 : thisYear);
  return TripName(year, old.name);
}

/// Alle Themen inkl. Callouts und freier Anmerkungen.
Iterable<Topic> everyTopic(MindMap map) sync* {
  Iterable<Topic> walk(Topic t) sync* {
    yield t;
    for (final c in t.callouts) {
      yield* walk(c);
    }
    for (final c in t.children) {
      yield* walk(c);
    }
  }

  yield* walk(map.root);
  for (final f in map.floatingTopics) {
    yield* walk(f);
  }
}

/// Setzt alle Haken zurück: jeder Fortschrittsmarker wird 0 %. Liefert die
/// Zahl der zurückgesetzten Zweige (die vorher > 0 % waren).
int resetProgress(MindMap map) {
  var n = 0;
  for (final t in everyTopic(map)) {
    final pct = t.task.percentage;
    if (pct != null && pct != 0) {
      t.task.percentage = 0;
      n++;
    }
  }
  return n;
}

/// Ergebnis von [newTripFromBytes].
class NewTrip {
  NewTrip(this.map, this.resetCount, this.title);
  final MindMap map;
  final int resetCount;
  final String title;
}

/// Kopie der alten Reise als neue Map: frische Map-OId, alle Haken auf 0,
/// Hauptthema mit neuer Jahreszahl (falls die alte drinstand).
NewTrip newTripFromBytes(Uint8List oldBytes, TripName target,
    {int? oldYear}) {
  final map = mapFromTemplateBytes(oldBytes);
  final reset = resetProgress(map);
  if (oldYear != null && target.year != null) {
    map.root.text =
        map.root.text.replaceAll('$oldYear', '${target.year}');
  }
  map.metadata.title = null;
  return NewTrip(map, reset, p.basenameWithoutExtension(target.fileName()));
}

/// Schreibt die neue Reise nach [path] (nie überschreiben).
Future<void> writeNewTrip(String path, MindMap map,
    {Uint8List? previewPng}) async {
  final f = File(path);
  if (await f.exists()) {
    throw FileSystemException('Die Datei gibt es schon – bitte anderen Namen '
        'wählen, damit die alte Liste nicht überschrieben wird.', path);
  }
  await f.writeAsBytes(
      MmapWriter.write(map, MmapWriteOptions(previewPng: previewPng)),
      flush: true);
}

// ------------------------------------------------------------ Eigene Vorlagen

/// Eigene Vorlagen als .mmap-Dateien in einem Ordner
/// (Standard: `<AppSupport>/Vorlagen`).
class UserTemplateStore {
  UserTemplateStore(this.dir);
  final Directory dir;

  Future<List<File>> list() async {
    if (!await dir.exists()) return const [];
    final files = await dir
        .list()
        .where((e) =>
            e is File &&
            const ['.mmap', '.mmat'].contains(p.extension(e.path).toLowerCase()))
        .cast<File>()
        .toList();
    files.sort((a, b) => p.basename(a.path).toLowerCase()
        .compareTo(p.basename(b.path).toLowerCase()));
    return files;
  }

  /// Speichert [map] als Vorlage [name] (Haken auf 0, eigene OId).
  /// Gibt den Pfad zurück; vorhandene Vorlage gleichen Namens wird ersetzt.
  Future<String> save(MindMap map, String name, {Uint8List? previewPng}) async {
    await dir.create(recursive: true);
    final clean = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n]+'), '_')
        .trim();
    final path = p.join(dir.path, '${clean.isEmpty ? 'Vorlage' : clean}.mmap');
    // Über Bytes kopieren, damit das offene Dokument unberührt bleibt.
    final copy = mapFromTemplateBytes(
        MmapWriter.write(map, MmapWriteOptions(previewPng: previewPng)));
    resetProgress(copy);
    await File(path).writeAsBytes(
        MmapWriter.write(copy, MmapWriteOptions(previewPng: previewPng)),
        flush: true);
    return path;
  }

  Future<void> delete(String path) async {
    final f = File(path);
    if (p.isWithin(dir.path, path) && await f.exists()) await f.delete();
  }
}

/// Vorschaubild (`Preview.png`) aus einer .mmap/.mmat, null = keins.
Uint8List? previewOf(Uint8List bytes) {
  try {
    return MmapPackage.decode(bytes).entry(MmapPackage.previewEntry)?.bytes;
  } catch (_) {
    return null;
  }
}
