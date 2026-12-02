// .xmind schreiben (JSON-Format ab XMind 2020).
//
// Aufbau des ZIPs: `content.json` (alle Blätter), `metadata.json`,
// `manifest.json`, `resources/<datei>`, `Thumbnails/thumbnail.png` und der
// Platzhalter `content.xml` für XMind 8 (schreiben alle bekannten Writer mit).
// Mit Quelle (gelesene .xmind) wird Blatt 1 aus den Rohdaten kopiert und nur
// geändert, was Areole kennt; die übrigen Blätter, die Datenstruktur-Version
// und unbekannte ZIP-Einträge bleiben. Was XMind nicht darstellen kann, landet
// als Areole-Zusatzdaten in `extensions` (`xmind_extras.dart`). Reines Dart.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import 'xmind_extras.dart';
import 'xmind_json.dart';
import 'xmind_native.dart';
import 'xmind_package.dart';
import 'xmind_placeholder.dart';

class XmindWriter {
  XmindWriter(this.map, {this.options = const MapWriteOptions()});

  final MindMap map;
  final MapWriteOptions options;
  final media = XmindMedia();
  late final XmindPackage? pkg =
      map.package is XmindPackage ? map.package! as XmindPackage : null;
  /// Umrandungen: am Zweig selbst (Modell), als XMind-Objekt am Träger
  /// (Elternthema bzw. Zweig selbst) und je umrandetem Zweig.
  final Map<String, List<Boundary>> _modelBounds = {};
  final Map<String, List<Map<String, Object?>>> _ownedBounds = {};
  final Map<String, List<Map<String, Object?>>> _targetBounds = {};

  Uint8List write() {
    for (final e in pkg?.resourcePaths.entries ?? const <MapEntry<String, String>>[]) {
      media.register(e.key, e.value);
    }
    final store = map.media;
    final names = <String, String>{};
    _collectAttachmentNames(names);
    for (final id in map.referencedMediaIds) {
      if (media.pathById.containsKey(id)) continue;
      final ext = _extensionFor(id, store, names[id]);
      media.register(id, 'resources/$id.$ext');
    }
    _placeBoundaries();

    final srcSheet = jObj(sourceOf(map.source, xmindFormatId)) ??
        (pkg != null && pkg!.sheets.isNotEmpty ? jObj(pkg!.sheets.first) : null);
    final sheet = _sheet(srcSheet);
    final sheets = <Object?>[
      sheet,
      if (pkg != null) ...pkg!.sheets.skip(1),
    ];
    final content = utf8.encode(jsonEncode(sheets));
    return _zip(content);
  }

  // ------------------------------------------------------------ Blatt

  Map<String, Object?> _sheet(Map<String, Object?>? src) {
    final out = jCopy(src);
    if (src == null) {
      out
        ..['id'] = newXmindId()
        ..['revisionId'] = newXmindId()
        ..['class'] = 'sheet';
    }
    final srcRoot = jObj(sourceOf(map.root.source, xmindFormatId));
    final root = _topic(map.root, root: true);
    if (srcRoot == null) root['class'] = 'topic';
    out['rootTopic'] = root;

    // Titel des Blatts = Titel der Map.
    final title = map.metadata.title;
    final srcTitle = jStr(src?['title']);
    if (title != null && title.isNotEmpty) {
      out['title'] = title;
    } else if (srcTitle == null) {
      out['title'] = map.root.text.trim().isEmpty ? 'Blatt 1' : map.root.text;
    }

    // Verbindungen.
    final relExtras = <String, Object?>{};
    final rels = <Map<String, Object?>>[];
    for (final r in map.relationships) {
      final j = writeNativeRelationship(r);
      rels.add(j);
      final d = deltaOf(relationshipFields(r),
          relationshipFields(readNativeRelationship(j)));
      if (d != null) relExtras[r.id] = d;
    }
    if (rels.isEmpty) {
      out.remove('relationships');
    } else {
      out['relationships'] = rels;
    }

    // Design.
    final theme = writeNativeTheme(
        map.backgroundColor, map.style, jObj(src?['theme']));
    if (theme == null) {
      out.remove('theme');
    } else {
      out['theme'] = theme;
    }

    // Ab Datenstruktur 3: Ebenen-Reihenfolge der frei liegenden Zweige.
    if (src?['arrangeableLayerOrder'] is List) {
      final ids = [map.root.id, for (final f in map.floatingTopics) f.id];
      final old = [for (final v in src!['arrangeableLayerOrder'] as List) '$v'];
      final order = [
        for (final id in old)
          if (ids.contains(id)) id,
        for (final id in ids)
          if (!old.contains(id)) id,
      ];
      out['arrangeableLayerOrder'] = old.join('\u0000') == order.join('\u0000')
          ? src['arrangeableLayerOrder']
          : order;
    }

    // Map-weite Zusatzdaten.
    final native = MindMap(root: Topic(id: 'r'));
    final nativeTheme = readNativeTheme(jObj(out['theme']));
    native
      ..metadata.title = jStr(out['title'])
      ..backgroundColor = nativeTheme.background
      ..style = nativeTheme.style;
    final mapDelta = deltaOf(mapFields(map), mapFields(native));
    putAreoleExtension(
      out,
      mapDelta == null && relExtras.isEmpty
          ? null
          : {
              'map': ?mapDelta,
              if (relExtras.isNotEmpty) 'relationships': relExtras,
            },
    );
    return out;
  }

  // ------------------------------------------------------------ Zweige

  Map<String, Object?> _topic(Topic t,
      {bool root = false, bool floating = false, bool callout = false, int index = 0}) {
    final src = jObj(sourceOf(t.source, xmindFormatId));
    final out = writeNativeTopic(t, src, media,
        floating: floating,
        fallbackPosition: {'x': 0, 'y': jsonNum(300.0 + 60 * index)});

    // Unterzweige, freie Zweige, Anmerkungen.
    final children = jCopy(jObj(src?['children']));
    void put(String key, List<Map<String, Object?>> list) {
      if (list.isEmpty) {
        children.remove(key);
      } else {
        children[key] = list;
      }
    }

    if (!callout) {
      put('attached', [for (final c in t.children) _topic(c)]);
    }
    if (root) {
      put('detached', [
        for (var i = 0; i < map.floatingTopics.length; i++)
          _topic(map.floatingTopics[i], floating: true, index: i),
      ]);
    }
    put('callout', [for (final c in t.callouts) _topic(c, callout: true)]);
    if (children.isEmpty) {
      out.remove('children');
    } else {
      out['children'] = children;
    }

    // Umrandungen: Bereiche über mehrere Zweige bleiben aus der Quelle, die
    // übrigen kommen aus dem Modell (Reihenfolge wie in der Quelle).
    final owned = [...?_ownedBounds[t.id]];
    final nb = <Map<String, Object?>>[];
    for (final b in jObjs(src?['boundaries'])) {
      if (isPartialRange(b['range'])) {
        nb.add(b);
        continue;
      }
      final i = owned.indexWhere((o) => o['id'] == b['id']);
      if (i >= 0) nb.add(owned.removeAt(i));
    }
    nb.addAll(owned);
    final bounds = _modelBounds[t.id] ?? const <Boundary>[];
    if (nb.isEmpty) {
      out.remove('boundaries');
    } else {
      out['boundaries'] = nb;
    }

    // Was XMind nicht trägt: Abweichung zum nativ Zurückgelesenen.
    final back = readNativeTopic(out, media, floating: floating);
    final delta = deltaOf(
      topicFields(t, withChildren: callout, boundaries: bounds),
      topicFields(back, withChildren: callout, boundaries: [
        for (final b in _targetBounds[t.id] ?? const <Map<String, Object?>>[])
          boundaryOfJson(b, t.id),
      ]),
    );
    final refs = delta == null
        ? <String>[]
        : [for (final id in mediaInFields(delta['values'])) media.xapOf(id)];
    putAreoleExtension(out, delta, resourceRefs: refs..sort());
    return out;
  }

  /// Verteilt die Umrandungen: um einen Unterzweig als `(i,i)` am
  /// Elternthema (so legt XMind sie an), am Hauptthema, an freien Zweigen und
  /// wo die Quelle es so hatte als `master` am Zweig selbst.
  void _placeBoundaries() {
    final parent = <String, Topic>{};
    final known = <String>{};
    void walk(Topic t) {
      known.add(t.id);
      for (final c in t.children) {
        parent[c.id] = t;
        walk(c);
      }
      t.callouts.forEach(walk);
    }

    walk(map.root);
    map.floatingTopics.forEach(walk);
    for (final b in map.boundaries) {
      final target = b.topicId;
      if (!known.contains(target)) continue;
      final p = parent[target];
      final raw = boundarySource(b);
      final Map<String, Object?> json;
      String owner;
      if (p == null || raw?['range'] == 'master') {
        owner = target;
        json = writeNativeBoundary(b, 'master');
      } else {
        owner = p.id;
        final i = p.children.indexWhere((c) => c.id == target);
        json = writeNativeBoundary(b, '($i,$i)');
      }
      (_modelBounds[target] ??= []).add(b);
      (_ownedBounds[owner] ??= []).add(json);
      (_targetBounds[target] ??= []).add(json);
    }
  }

  void _collectAttachmentNames(Map<String, String> names) {
    void walk(Topic t) {
      for (final a in t.attachments) {
        names[a.binId] = a.name;
      }
      t.children.forEach(walk);
      t.callouts.forEach(walk);
    }

    walk(map.root);
    map.floatingTopics.forEach(walk);
  }

  static String _extensionFor(String id, MapMedia? store, String? name) {
    final dot = name?.lastIndexOf('.') ?? -1;
    if (name != null && dot > 0 && dot < name.length - 1) {
      final ext = name.substring(dot + 1).toLowerCase();
      if (RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext)) return ext;
    }
    final mime = store?.mimeTypeOf(id);
    final ext = extensionForMediaType(mime);
    return ext == 'bin' && mime == 'image/svg+xml' ? 'svg' : ext;
  }

  // ------------------------------------------------------------ ZIP

  Uint8List _zip(List<int> content) {
    final archive = Archive();
    final now = options.now ?? DateTime.now();
    final time = DateTime(now.year, now.month, now.day, now.hour, now.minute,
                now.second)
            .millisecondsSinceEpoch ~/
        1000;
    final written = <String>[];
    void add(String name, List<int> data) {
      archive.add(ArchiveFile.bytes(name, Uint8List.fromList(data))
        ..lastModTime = time
        ..compression = CompressionType.deflate);
      written.add(name);
    }

    add('content.json', content);
    final metadata = pkg?.entries['metadata.json'];
    if (metadata != null && pkg?.legacy != true) {
      add('metadata.json', metadata);
    } else {
      final g = (options.generator ?? 'Areole').trim();
      final space = g.indexOf(' ');
      add(
          'metadata.json',
          utf8.encode(jsonEncode({
            'dataStructureVersion': xmindNewDataStructureVersion,
            'creator': {
              'name': space < 0 ? g : g.substring(0, space),
              'version': space < 0 ? '1' : g.substring(space + 1),
            },
            'layoutEngineVersion': xmindNewLayoutEngineVersion,
          })));
    }

    // Ressourcen: alle Medien des Modells und alles, worauf die übrigen
    // Rohdaten (weitere Blätter, Zusammenfassungen, Audio …) noch verweisen.
    final contentText = utf8.decode(content);
    final store = map.media;
    final resources = <String, Uint8List>{};
    for (final id in map.referencedMediaIds) {
      final bytes = store?.read(id);
      final path = media.pathById[id];
      if (bytes != null && path != null) resources[path] = bytes;
    }
    for (final e in pkg?.entries.entries ?? const <MapEntry<String, Uint8List>>[]) {
      if (e.key.startsWith('resources/') &&
          !resources.containsKey(e.key) &&
          contentText.contains(e.key)) {
        resources[e.key] = e.value;
      }
    }
    for (final e in pkg?.items.entries ?? const <MapEntry<String, MediaItem>>[]) {
      final path = media.pathById[e.key];
      if (path != null && !resources.containsKey(path) && contentText.contains(path)) {
        resources[path] = e.value.bytes;
      }
    }
    final paths = resources.keys.toList()..sort();
    for (final p in paths) {
      add(p, resources[p]!);
    }

    final thumb = options.previewPng ??
        (pkg?.legacy == true ? null : pkg?.entries['Thumbnails/thumbnail.png']);
    if (thumb != null) add('Thumbnails/thumbnail.png', thumb);

    // Unbekannte Einträge der Quelle (nicht bei XMind 8 – dort gehören sie
    // zum alten Format).
    const known = {'content.json', 'metadata.json', 'manifest.json', 'content.xml'};
    if (pkg != null && !pkg!.legacy) {
      final rest = pkg!.entries.keys
          .where((k) =>
              !known.contains(k) &&
              !k.startsWith('resources/') &&
              k != 'Thumbnails/thumbnail.png')
          .toList()
        ..sort();
      for (final k in rest) {
        add(k, pkg!.entries[k]!);
      }
    }

    add('manifest.json', utf8.encode(_manifest(written)));
    final placeholder = pkg != null && !pkg!.legacy ? pkg!.entries['content.xml'] : null;
    add('content.xml', placeholder ?? utf8.encode(xmind8Placeholder));
    return ZipEncoder().encodeBytes(archive, level: 6);
  }

  String _manifest(List<String> written) {
    final src = jObj(pkg?.manifest?['file-entries']);
    final names = [
      for (final n in written)
        if (n != 'content.xml') n,
    ];
    final srcBytes = pkg?.entries['manifest.json'];
    if (src != null && srcBytes != null && pkg?.legacy != true) {
      final same = src.keys.toSet().containsAll(names) &&
          names.toSet().containsAll(src.keys.where((k) => !k.endsWith('/')));
      if (same) return utf8.decode(srcBytes);
    }
    final entries = <String, Object?>{
      for (final n in names) n: src?[n] ?? <String, Object?>{},
    };
    return jsonEncode({...?pkg?.manifest, 'file-entries': entries});
  }
}
