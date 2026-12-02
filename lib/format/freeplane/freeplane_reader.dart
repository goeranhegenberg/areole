// FreeMind 0.9/1.0 und Freeplane 1.x lesen (`.mm`). Reines Dart.
//
// Jedes Modellobjekt behält sein Original-Element als Quelle
// (`ForeignSource('freeplane', XmlElement)`); der Writer kopiert es und
// ändert nur, was sich im Modell geändert hat.

import 'dart:math';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'freeplane_extras.dart';
import 'freeplane_html.dart';
import 'freeplane_icons.dart';
import 'freeplane_native.dart';
import 'freeplane_package.dart';
import 'freeplane_xml.dart';

/// Format-ID in `ForeignSource`.
const freeplaneId = 'freeplane';

/// Endung der Details-Anmerkung an der Knoten-ID.
const detailsSuffix = '.details';

class FreeplaneReader {
  FreeplaneReader(this.bytes, {this.title, this.files});

  final Uint8List bytes;
  final String? title;
  final SidecarFiles? files;

  final _ids = <String>{};
  final _rels = <Relationship>[];
  final _bounds = <Boundary>[];
  late final FreeplanePackage _package = FreeplanePackage();
  final _random = Random();

  MindMap read() {
    final doc = parseMm(bytes);
    final mapEl = doc.rootElement;
    if (mapEl.name.local != 'map') {
      throw FormatException(
          'Keine FreeMind/Freeplane-Map: Die Datei beginnt mit <${mapEl.name.local}> '
          'statt <map>.');
    }
    final rootEl = kid(mapEl, 'node');
    if (rootEl == null) {
      throw const FormatException(
          'Die Map ist leer (kein <node>). In Freeplane öffnen, ein Thema anlegen '
          'und neu speichern.');
    }
    final floating = <Topic>[];
    final root = _topic(rootEl, FpPlace.root, floating);
    if (root.text.isEmpty && title != null && rootEl.getAttribute('TEXT') == null &&
        kid(rootEl, 'richcontent', attr: 'TYPE', value: 'NODE') == null &&
        rootEl.getAttribute('LOCALIZED_TEXT') == null) {
      root.text = title!;
    }
    final map = MindMap(root: root, source: ForeignSource(freeplaneId, mapEl))
      ..floatingTopics = floating
      ..relationships = _rels
      ..boundaries = _bounds
      ..package = _package;
    readNativeMap(map, rootEl);
    applyMapExtras(map, decodeExtras(mapEl.getAttribute(extrasAttribute)));
    // Verbindungen zu Knoten, die es nicht gibt, zeigt Areole nicht an (sie
    // bleiben als `arrowlink` in der Quelle).
    final known = {for (final t in map.allTopicsDeepFp) t.id};
    map.relationships.removeWhere((r) => !known.contains(r.toId));
    return map;
  }

  String _uniqueId(String? id) {
    var v = id ?? '';
    if (v.isEmpty || _ids.contains(v)) {
      do {
        v = 'ID_${_random.nextInt(1 << 31)}';
      } while (_ids.contains(v));
    }
    _ids.add(v);
    return v;
  }

  Topic _topic(XmlElement e, FpPlace place, List<Topic> floating) {
    final item = readNative(e, place);
    final t = item.topic;
    final id = _uniqueId(e.getAttribute('ID'));
    if (id != t.id) {
      // Doppelte/fehlende ID: Verbindungen dieses Knotens mitziehen.
      for (final r in item.rels) {
        r.fromId = id;
      }
      for (final b in item.bounds) {
        b.topicId = id;
      }
      t.id = id;
    }
    t.source = ForeignSource(freeplaneId, e);
    final extras = decodeExtras(e.getAttribute(extrasAttribute));
    _image(e, t, id);
    applyTopicExtras(item, extras);
    for (final (i, r) in item.rels.indexed) {
      final links = kids(e, 'arrowlink').toList();
      if (r.source == null && i < links.length) {
        r.source = ForeignSource(freeplaneId, links[i]);
      }
    }
    final cloud = kid(e, 'cloud');
    for (final b in item.bounds) {
      if (b.source == null && cloud != null) b.source = ForeignSource(freeplaneId, cloud);
    }
    _rels.addAll(item.rels);
    _bounds.addAll(item.bounds);
    // Details → erste Anmerkung (Callout).
    final details = kid(e, 'richcontent', attr: 'TYPE', value: 'DETAILS');
    if (details != null) {
      final c = _details(details, id);
      if (c != null) t.callouts.add(c);
    }
    for (final c in kids(e, 'node')) {
      final childPlace = switch (place) {
        FpPlace.root => isFloatingNode(c) ? FpPlace.floating : FpPlace.main,
        _ => FpPlace.deep,
      };
      final child = _topic(c, childPlace, floating);
      final isCallout = decodeExtras(c.getAttribute(extrasAttribute))[calloutKey] == true;
      if (isCallout) {
        t.callouts.add(child);
      } else if (childPlace == FpPlace.floating) {
        floating.add(child);
      } else {
        t.children.add(child);
      }
    }
    return t;
  }

  Topic? _details(XmlElement rc, String ownerId) {
    final html = htmlOf(rc);
    final RichText rich;
    if (html != null) {
      rich = htmlToRich(html);
    } else {
      rich = RichText(plainOf(rc), []);
    }
    if (rich.text.isEmpty && rich.ranges.isEmpty) return null;
    return Topic(id: _uniqueId('$ownerId$detailsSuffix'), text: rich.text)
      ..fontRanges = rich.ranges
      ..source = ForeignSource(freeplaneId, rc);
  }

  void _image(XmlElement e, Topic t, String id) {
    final h = imageHook(e);
    if (h == null) return;
    final uri = h.getAttribute('URI')!;
    final data = files?.read(uri);
    if (data == null) {
      _package.unloadedImages.add(id);
      return;
    }
    final binId = _package.add(data, mimeType: sniffMediaType(data));
    t.image = TopicImage(
      binId: binId,
      source: ForeignSource(freeplaneId, FpImageRef(uri, h.getAttribute('SIZE'))),
    );
  }
}

/// Bild-Hook eines Knotens (kein erweiterter Fortschritt), sonst null.
XmlElement? imageHook(XmlElement e) {
  for (final h in kids(e, 'hook')) {
    if (h.getAttribute('NAME') != 'ExternalObject') continue;
    final uri = h.getAttribute('URI');
    if (uri == null || uri.isEmpty) continue;
    if (extendedProgressOf(uri) != null) continue;
    return h;
  }
  return null;
}

/// Werte der ganzen Map, die Freeplane selbst trägt: Erstelldatum (am
/// Hauptknoten), Hintergrund und Tag-Farben (im Map-Stil).
void readNativeMap(MindMap map, XmlElement rootEl) {
  final created = int.tryParse(rootEl.getAttribute('CREATED') ?? '');
  final modified = int.tryParse(rootEl.getAttribute('MODIFIED') ?? '');
  map.metadata
    ..created = created == null ? null : DateTime.fromMillisecondsSinceEpoch(created)
    ..modified = modified == null ? null : DateTime.fromMillisecondsSinceEpoch(modified);
  final style = hook(rootEl, 'MapStyle');
  map.backgroundColor = parseFpColor(style?.getAttribute('background'));
  final tags = style == null ? null : kid(style, 'tags');
  map.tagColors = {};
  for (final a in tags?.attributes ?? const <XmlAttribute>[]) {
    if (!a.name.local.startsWith('tagcolor')) continue;
    final i = a.value.lastIndexOf('#');
    if (i <= 0) continue;
    final c = parseFpColor(a.value.substring(i));
    if (c != null) map.tagColors[a.value.substring(0, i)] = c;
  }
}

extension FpDeepTopics on MindMap {
  /// Alle Zweige inklusive Anmerkungen und freier Zweige.
  Iterable<Topic> get allTopicsDeepFp sync* {
    Iterable<Topic> walk(Topic t) sync* {
      yield t;
      for (final c in t.callouts) {
        yield* walk(c);
      }
      for (final c in t.children) {
        yield* walk(c);
      }
    }

    yield* walk(root);
    for (final f in floatingTopics) {
      yield* walk(f);
    }
  }
}
