// FreeMind/Freeplane (.mm) schreiben. Reines Dart.
//
// Gelesene Knoten werden kopiert und nur dort geändert, wo das Modell vom
// nativen Inhalt abweicht – alles Unbekannte (Stile, bedingte Formate,
// Skripte, LaTeX, Lesezeichen, Zusammenfassungen …) bleibt stehen. Neue
// Dateien bekommen das Freeplane-Format (`freeplane 1.12.15`) mit den
// FreeMind-Seitenangaben `left`/`right`, die beide Programme lesen. Was
// Freeplane nicht (genau) trägt, landet unsichtbar im Attribut `AREOLE`.

import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'freeplane_extras.dart';
import 'freeplane_html.dart';
import 'freeplane_icons.dart';
import 'freeplane_native.dart';
import 'freeplane_package.dart';
import 'freeplane_reader.dart';
import 'freeplane_xml.dart';

/// Freeplane-ID zu jeder Areole-ID (gültige IDs bleiben, andere werden
/// `ID_<Prüfsumme>`), in Baumreihenfolge eindeutig gemacht.
Map<String, String> freeplaneIds(MindMap map) {
  final out = <String, String>{};
  final used = <String>{};
  for (final t in map.allTopicsDeepFp) {
    if (out.containsKey(t.id)) continue;
    var id = isFreeplaneId(t.id) ? t.id : 'ID_${int.parse(checksum(t.id), radix: 16)}';
    var n = 1;
    final base = id;
    while (used.contains(id)) {
      id = '${base}_${n++}';
    }
    used.add(id);
    out[t.id] = id;
  }
  return out;
}

/// Taugt [id] als Knoten-ID in Freeplane (Link `#ID`, `DESTINATION`)?
bool isFreeplaneId(String id) =>
    RegExp(r'^[A-Za-z_][A-Za-z0-9_.:+/=-]{0,127}$').hasMatch(id);

class FreeplaneWriter {
  FreeplaneWriter(this.map, {this.files});

  final MindMap map;
  final SidecarFiles? files;

  late final Map<String, String> _ids = freeplaneIds(map);
  String _fp(String id) => _ids[id] ?? id;

  final _relsFrom = <String, List<Relationship>>{};
  final _boundsOf = <String, List<Boundary>>{};
  final _incoming = <String>{};
  late bool _newSides;

  /// Nur Werte schreiben, die auch FreeMind 1.0 versteht (neue Maps,
  /// FreeMind-Dateien, noch nie von Freeplane gespeicherte Areole-Dateien).
  late bool _freemind;
  FreeplanePackage? get _pkg {
    final p = map.package;
    return p is FreeplanePackage ? p : null;
  }

  Uint8List write() {
    for (final r in map.relationships) {
      (_relsFrom[r.fromId] ??= []).add(r);
      _incoming.add(r.toId);
    }
    for (final b in map.boundaries) {
      (_boundsOf[b.topicId] ??= []).add(b);
    }
    final src = map.source is ForeignSource
        ? (map.source! as ForeignSource).formatId == freeplaneId
            ? (map.source! as ForeignSource).raw
            : null
        : null;
    final XmlElement mapEl;
    if (src is XmlElement && src.name.local == 'map') {
      mapEl = src.copy();
      _newSides = src.descendantElements
          .any((e) => e.getAttribute('POSITION')?.contains('_or_') ?? false);
      // Erst eine von Freeplane gespeicherte Datei (mit Map-Stil) darf
      // Freeplane-Werte bekommen; FreeMind-Dateien und Areole-eigene nicht.
      final root = kid(src, 'node');
      _freemind = !(src.getAttribute('version') ?? '').startsWith('freeplane') ||
          root == null ||
          hook(root, 'MapStyle') == null;
    } else {
      mapEl = XmlElement(XmlName.qualified('map'), [
        XmlAttribute(XmlName.qualified('version'), freeplaneWriteVersion),
      ], [
        XmlComment(freeplaneComment),
      ]);
      _newSides = false;
      _freemind = true;
    }
    final rootEl = _node(map.root, FpPlace.root, callout: false);
    _patchMap(rootEl);
    // Hauptknoten an die Stelle des alten setzen.
    final at = mapEl.children.indexWhere((c) => c is XmlElement && c.name.local == 'node');
    removeKids(mapEl, (c) => c.name.local == 'node');
    if (at < 0) {
      mapEl.children.add(rootEl);
    } else {
      mapEl.children.insert(at.clamp(0, mapEl.children.length), rootEl);
    }
    // Areole-Zusatzdaten der Map.
    final native = MindMap(root: Topic(id: ''));
    readNativeMap(native, rootEl);
    final extras = mapExtras(map, native);
    setAttr(mapEl, extrasAttribute, extras.isEmpty ? null : encodeExtras(extras));
    final doc = XmlDocument([mapEl]);
    return Uint8List.fromList(utf8.encode(writeMm(doc)));
  }

  // ------------------------------------------------------------ Knoten

  XmlElement _node(Topic t, FpPlace place, {required bool callout}) {
    final src = _source(t);
    final e = src is XmlElement && src.name.local == 'node'
        ? src.copy()
        : XmlElement(XmlName.qualified('node'));
    final origChildren = [
      for (final c in e.childElements)
        if (c.name.local == 'node') c,
    ];
    final childIndex = e.children.indexWhere((c) => c is XmlElement && c.name.local == 'node');
    removeKids(e, (c) => c.name.local == 'node');
    e.setAttribute('ID', _fp(t.id));

    final model = FpItem(t, rels: _relsFrom[t.id] ?? [], bounds: _boundsOf[t.id] ?? []);
    final before = readNative(e, place);
    bool changed(List<String> keys) {
      for (final k in keys) {
        final f = topicFields.firstWhere((f) => f.key == k);
        if (jsonEncode(f.get(model, _fp)) != jsonEncode(f.get(before, (s) => s))) return true;
      }
      return false;
    }

    if (changed(['text', 'ranges'])) {
      // Text mit „=" am Anfang hält Freeplane für eine Formel (Groovy) –
      // außer der Knoten hat das Format „Text" (NO_FORMAT). Formeln aus
      // Freeplane bleiben Formeln.
      final wasFormula = before.topic.text.startsWith('=');
      _text(e, t);
      if (t.text.startsWith('=') && !wasFormula) e.setAttribute('FORMAT', 'NO_FORMAT');
    }
    if (changed(['font'])) _font(e, t.font);
    if (changed(['colors'])) _colors(e, t);
    if (changed(['shape'])) setAttr(e, 'STYLE', shapeToFp(t.shape, freemind: _freemind));
    if (changed(['branch'])) _branch(e, t);
    if (changed(['layout'])) setAttr(e, 'CHILD_NODES_LAYOUT', layoutToFp(t.layout));
    if (changed(['collapsed'])) {
      setAttr(e, 'FOLDED', t.collapsed && place != FpPlace.root ? 'true' : null);
    }
    if (changed(['notes'])) _notes(e, t.notesXhtml);
    if (changed(['link'])) _link(e, t.hyperlink);
    if (changed(['tags'])) setAttr(e, 'TAGS', t.tags.isEmpty ? null : t.tags.join('\n'));
    final imageChanged = _image(e, t);
    if (changed(['icons', 'task']) || imageChanged) _icons(e, t);
    if (changed(['task'])) _reminder(e, t.task.dueDate);
    if (changed(['properties'])) _properties(e, t.properties);
    if (changed(['offset'])) _position(e, t, place);
    if (place == FpPlace.floating) _floating(e);
    if (changed(['relationships'])) _arrows(e, model.rels);
    if (changed(['boundaries'])) _cloud(e, model.bounds);

    // Anmerkungen: die erste schlichte als Freeplane-Details, die übrigen als
    // Unterknoten mit Kennzeichen.
    final callouts = List.of(t.callouts);
    final details = callouts.isNotEmpty && _detailsOnly(callouts.first) ? callouts.removeAt(0) : null;
    _details(e, details);

    // Unterknoten
    final kidsOut = <XmlElement>[];
    final childPlace = place == FpPlace.root ? FpPlace.main : FpPlace.deep;
    if (place == FpPlace.root) {
      final mains = [for (final c in t.children) _node(c, FpPlace.main, callout: false)];
      final floats = [for (final f in map.floatingTopics) _node(f, FpPlace.floating, callout: false)];
      // Reihenfolge freier und gewöhnlicher Knoten wie in der Datei.
      for (final o in origChildren) {
        final list = isFloatingNode(o) ? floats : mains;
        if (list.isNotEmpty) kidsOut.add(list.removeAt(0));
      }
      kidsOut
        ..addAll(mains)
        ..addAll(floats);
    } else {
      kidsOut.addAll([for (final c in t.children) _node(c, childPlace, callout: false)]);
    }
    kidsOut.addAll([for (final c in callouts) _node(c, childPlace, callout: true)]);

    // Zusatzdaten (was Freeplane nicht genau trägt).
    final after = readNative(e, place);
    final extras = topicExtras(model, after, _fp);
    if (callout) extras[calloutKey] = true;
    setAttr(e, extrasAttribute, extras.isEmpty ? null : encodeExtras(extras));

    if (childIndex < 0 || childIndex > e.children.length) {
      e.children.addAll(kidsOut);
    } else {
      e.children.insertAll(childIndex, kidsOut);
    }
    return e;
  }

  Object? _source(Topic t) {
    final s = t.source;
    return s is ForeignSource && s.formatId == freeplaneId ? s.raw : null;
  }

  void _text(XmlElement e, Topic t) {
    e.removeAttribute('LOCALIZED_TEXT');
    removeKids(e, (c) => c.name.local == 'richcontent' && c.getAttribute('TYPE') == 'NODE');
    if (t.fontRanges.isEmpty) {
      e.setAttribute('TEXT', t.text);
    } else {
      e.removeAttribute('TEXT');
      e.children.insert(0, richcontent('NODE', richToHtml(t.text, t.fontRanges)));
    }
  }

  void _font(XmlElement e, FontSpec f) {
    setAttr(e, 'COLOR', f.color == null ? null : fpOpaque(f.color!));
    removeKids(e, (c) => c.name.local == 'font');
    String? b(bool? v) => v?.toString();
    final attrs = {
      'NAME': f.family,
      'SIZE': f.size == null ? null : '${f.size!.round()}',
      'BOLD': b(f.bold),
      'ITALIC': b(f.italic),
      'UNDERLINED': b(f.underline),
      'STRIKETHROUGH': b(f.strikethrough),
    };
    if (attrs.values.every((v) => v == null)) return;
    final font = XmlElement(XmlName.qualified('font'));
    for (final a in attrs.entries) {
      if (a.value != null) font.setAttribute(a.key, a.value);
    }
    insertBeforeNodes(e, font);
  }

  XmlElement _edge(XmlElement e) {
    final edge = kid(e, 'edge');
    if (edge != null) return edge;
    final n = XmlElement(XmlName.qualified('edge'));
    insertBeforeNodes(e, n);
    return n;
  }

  void _dropEmptyEdge(XmlElement e) {
    final edge = kid(e, 'edge');
    if (edge != null && edge.attributes.isEmpty && edge.children.isEmpty) {
      e.children.remove(edge);
    }
  }

  void _colors(XmlElement e, Topic t) {
    setAttr(e, 'BACKGROUND_COLOR', t.fillColor == null ? null : fpOpaque(t.fillColor!));
    setAttr(_edge(e), 'COLOR', t.lineColor == null ? null : fpOpaque(t.lineColor!));
    _dropEmptyEdge(e);
  }

  void _branch(XmlElement e, Topic t) {
    setAttr(_edge(e), 'STYLE', branchToFp(t.branchLine, freemind: _freemind));
    _dropEmptyEdge(e);
    setAttr(e, 'MAX_WIDTH', t.width == null ? null : fpLength(t.width!, unit: 'mm'));
  }

  void _notes(XmlElement e, String? xhtml) {
    final old = kid(e, 'richcontent', attr: 'TYPE', value: 'NOTE');
    final idx = old == null ? -1 : e.children.indexOf(old);
    if (old != null) e.children.remove(old);
    if (xhtml == null) return;
    final rc = richcontent('NOTE', noteToHtml(xhtml));
    if (idx >= 0) {
      e.children.insert(idx, rc);
    } else {
      insertBeforeNodes(e, rc);
    }
  }

  void _link(XmlElement e, Hyperlink? l) {
    if (l == null) {
      e.removeAttribute('LINK');
      return;
    }
    final target = topicIdOfLink(l.url);
    e.setAttribute('LINK', target == null ? l.url : '#${_fp(target)}');
  }

  void _icons(XmlElement e, Topic t) {
    final hasImage = imageHook(e) != null;
    final (names, tenth) = iconsToFp(t, extendedAllowed: !hasImage);
    final at = e.children.indexWhere((c) => c is XmlElement && c.name.local == 'icon');
    removeKids(e, (c) => c.name.local == 'icon');
    removeKids(e, (c) =>
        c.name.local == 'hook' &&
        c.getAttribute('NAME') == 'ExternalObject' &&
        extendedProgressOf(c.getAttribute('URI')) != null);
    final icons = [
      for (final n in names) XmlElement(XmlName.qualified('icon'), [XmlAttribute(XmlName.qualified('BUILTIN'), n)]),
    ];
    if (at >= 0 && at <= e.children.length) {
      e.children.insertAll(at, icons);
    } else {
      for (final i in icons) {
        insertBeforeNodes(e, i);
      }
    }
    if (tenth != null) {
      insertBeforeNodes(
          e,
          XmlElement(XmlName.qualified('hook'), [
            XmlAttribute(XmlName.qualified('URI'), extendedProgressUri(tenth)),
            XmlAttribute(XmlName.qualified('SIZE'), '1.0'),
            XmlAttribute(XmlName.qualified('NAME'), 'ExternalObject'),
          ]));
    }
  }

  void _reminder(XmlElement e, DateTime? due) {
    final old = hook(e, 'plugins/TimeManagementReminder.xml');
    final oldAt = old == null ? null : kid(old, 'Parameters')?.getAttribute('REMINDUSERAT');
    final at = due?.millisecondsSinceEpoch.toString();
    if (oldAt == at) return;
    if (due == null) {
      if (old != null) e.children.remove(old);
      return;
    }
    if (old != null) {
      final p = kid(old, 'Parameters');
      if (p != null) {
        p.setAttribute('REMINDUSERAT', at);
        return;
      }
      e.children.remove(old);
    }
    insertBeforeNodes(
        e,
        XmlElement(XmlName.qualified('hook'), [
          XmlAttribute(XmlName.qualified('NAME'), 'plugins/TimeManagementReminder.xml'),
        ], [
          XmlElement(XmlName.qualified('Parameters'), [XmlAttribute(XmlName.qualified('REMINDUSERAT'), at!)]),
        ]));
  }

  void _properties(XmlElement e, List<CustomProperty> props) {
    final old = kids(e, 'attribute').toList();
    final at = old.isEmpty ? -1 : e.children.indexOf(old.first);
    removeKids(e, (c) => c.name.local == 'attribute');
    final out = <XmlElement>[];
    for (final (i, p) in props.indexed) {
      // Unveränderte Attribute bleiben wörtlich (Format, Darstellung).
      if (i < old.length) {
        final o = propertyFromFp(old[i]);
        if (o.name == p.name && o.value == p.value && o.type == p.type) {
          out.add(old[i]);
          continue;
        }
      }
      final a = XmlElement(XmlName.qualified('attribute'));
      propertyToFp(p).forEach(a.setAttribute);
      out.add(a);
    }
    if (at >= 0 && at <= e.children.length) {
      e.children.insertAll(at, out);
    } else {
      for (final a in out) {
        insertBeforeNodes(e, a);
      }
    }
  }

  void _position(XmlElement e, Topic t, FpPlace place) {
    String side(bool right) => _newSides
        ? (right ? 'bottom_or_right' : 'top_or_left')
        : (right ? 'right' : 'left');
    final free = hook(e, 'FreeNode');
    void setFree(bool on) {
      if (on && free == null) {
        insertBeforeNodes(e, XmlElement(XmlName.qualified('hook'), [XmlAttribute(XmlName.qualified('NAME'), 'FreeNode')]));
      } else if (!on && free != null) {
        e.children.remove(free);
      }
    }

    void gaps(double? x, double? y) {
      for (final n in ['HGAP', 'VSHIFT']) {
        e.removeAttribute(n);
      }
      setAttr(e, 'HGAP_QUANTITY', x == null ? null : fpLength(x, unit: 'px'));
      setAttr(e, 'VSHIFT_QUANTITY', y == null ? null : fpLength(y, unit: 'px'));
    }

    switch (place) {
      case FpPlace.root:
        return;
      case FpPlace.floating:
        gaps(t.offsetX ?? 0, t.offsetY ?? 0);
      case FpPlace.main || FpPlace.deep:
        final x = t.offsetX;
        if (t.offsetPinned) {
          setFree(true);
          gaps(x, t.offsetY);
        } else if (free != null) {
          setFree(false);
          gaps(null, null);
        }
        if (place == FpPlace.main) {
          setAttr(e, 'POSITION', x == null ? null : side(x >= 0));
        }
    }
  }

  /// Freier Knoten am Hauptthema: `FreeNode` + Stil „Frei schwebend".
  void _floating(XmlElement e) {
    if (hook(e, 'FreeNode') == null) {
      insertBeforeNodes(e, XmlElement(XmlName.qualified('hook'), [XmlAttribute(XmlName.qualified('NAME'), 'FreeNode')]));
    }
    if (e.getAttribute('LOCALIZED_STYLE_REF') == null && e.getAttribute('STYLE_REF') == null) {
      e.setAttribute('LOCALIZED_STYLE_REF', 'defaultstyle.floating');
    }
  }

  void _arrows(XmlElement e, List<Relationship> rels) {
    final old = kids(e, 'arrowlink').toList();
    final at = old.isEmpty ? -1 : e.children.indexOf(old.first);
    removeKids(e, (c) => c.name.local == 'arrowlink');
    final out = <XmlElement>[];
    for (final r in rels) {
      final s = r.source;
      final src = s is ForeignSource && s.formatId == freeplaneId && s.raw is XmlElement
          ? (s.raw as XmlElement)
          : null;
      final a = src?.copy() ?? XmlElement(XmlName.qualified('arrowlink'));
      final before = src == null ? null : relationshipFromFp(src, r.fromId, 0);
      final want = relationshipToFp(r, _fp(r.toId), freemind: _freemind);
      final have = before == null
          ? null
          : relationshipToFp(before, a.getAttribute('DESTINATION') ?? '', freemind: _freemind);
      for (final w in want.entries) {
        if (have != null && have[w.key] == w.value) continue;
        setAttr(a, w.key, w.value);
      }
      out.add(a);
    }
    if (at >= 0 && at <= e.children.length) {
      e.children.insertAll(at, out);
    } else {
      for (final a in out) {
        insertBeforeNodes(e, a);
      }
    }
  }

  void _cloud(XmlElement e, List<Boundary> bounds) {
    final old = kid(e, 'cloud');
    if (bounds.isEmpty) {
      if (old != null) e.children.remove(old);
      return;
    }
    final b = bounds.first;
    final c = old ?? XmlElement(XmlName.qualified('cloud'));
    final before = old == null ? null : boundaryToFp(boundaryFromFp(old, b.topicId));
    for (final w in boundaryToFp(b).entries) {
      if (before != null && before[w.key] == w.value) continue;
      setAttr(c, w.key, w.value);
    }
    if (old == null) insertBeforeNodes(e, c);
  }

  /// Taugt die Anmerkung als Freeplane-Details (nur Text/Zeichenformat)?
  bool _detailsOnly(Topic c) {
    if (c.children.isNotEmpty || c.callouts.isNotEmpty || c.textMissing) return false;
    if (c.text.isEmpty) return false;
    if (_incoming.contains(c.id) || _relsFrom.containsKey(c.id) || _boundsOf.containsKey(c.id)) {
      return false;
    }
    if (c.image != null || c.attachments.isNotEmpty) return false;
    final item = FpItem(c), blank = FpItem(Topic(id: c.id));
    for (final f in topicFields) {
      if (f.key == 'text' || f.key == 'ranges') continue;
      if (jsonEncode(f.get(item, _fp)) != jsonEncode(f.get(blank, _fp))) return false;
    }
    // Rundlauf des Texts muss stimmen (Leerzeilen am Ende u. Ä.).
    final rich = htmlToRich(richToHtml(c.text, c.fontRanges));
    if (rich.text != c.text) return false;
    String enc(List<FontRange> r) =>
        jsonEncode([for (final x in r) [x.from, x.to, x.font.bold, x.font.italic, x.font.underline,
          x.font.strikethrough, x.font.family, x.font.size, x.font.color]]);
    return enc(rich.ranges) == enc(c.fontRanges);
  }

  void _details(XmlElement e, Topic? c) {
    final old = kid(e, 'richcontent', attr: 'TYPE', value: 'DETAILS');
    if (c == null) {
      if (old != null) e.children.remove(old);
      return;
    }
    if (old != null) {
      final html = htmlOf(old);
      final rich = html == null ? RichText(plainOf(old), []) : htmlToRich(html);
      final same = rich.text == c.text &&
          jsonEncode([for (final r in rich.ranges) [r.from, r.to]]) ==
              jsonEncode([for (final r in c.fontRanges) [r.from, r.to]]);
      if (same) return;
    }
    final rc = richcontent('DETAILS', richToHtml(c.text, c.fontRanges));
    final hidden = old?.getAttribute('HIDDEN');
    if (hidden != null) rc.setAttribute('HIDDEN', hidden);
    if (old != null) {
      final i = e.children.indexOf(old);
      e.children[i] = rc;
    } else {
      insertBeforeNodes(e, rc);
    }
  }

  /// Bild schreiben (als Nachbardatei). Liefert, ob sich der Bild-Hook
  /// geändert hat.
  bool _image(XmlElement e, Topic t) {
    final old = imageHook(e);
    final img = t.image;
    if (img == null) {
      // Nicht geladene Bilder bleiben, gelöschte verschwinden.
      final unloaded = _pkg?.unloadedImages.contains(e.getAttribute('ID')) ?? false;
      if (old != null && !unloaded) {
        e.children.remove(old);
        return true;
      }
      return false;
    }
    final s = img.source;
    final ref = s is ForeignSource && s.formatId == freeplaneId && s.raw is FpImageRef
        ? s.raw as FpImageRef
        : null;
    if (ref != null && old != null && old.getAttribute('URI') == ref.uri) return false;
    final bytes = map.media?.read(img.binId);
    final mime = map.media?.mimeTypeOf(img.binId);
    final uri = bytes == null
        ? null
        : files?.write('bild-${_fp(t.id).replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}'
            '.${extensionForMediaType(mime)}', bytes, mimeType: mime);
    if (old != null) e.children.remove(old);
    if (uri == null) return old != null;
    insertBeforeNodes(
        e,
        XmlElement(XmlName.qualified('hook'), [
          XmlAttribute(XmlName.qualified('URI'), uri),
          XmlAttribute(XmlName.qualified('SIZE'), '1.0'),
          XmlAttribute(XmlName.qualified('NAME'), 'ExternalObject'),
        ]));
    return true;
  }

  // ------------------------------------------------------------ Map

  void _patchMap(XmlElement rootEl) {
    final native = MindMap(root: Topic(id: ''));
    readNativeMap(native, rootEl);
    final created = map.metadata.created;
    if (created != native.metadata.created) {
      setAttr(rootEl, 'CREATED', created?.millisecondsSinceEpoch.toString());
    }
    final style = hook(rootEl, 'MapStyle');
    if (style == null) return; // Neue Maps: Freeplane ergänzt seinen Stil.
    if (map.backgroundColor != native.backgroundColor) {
      setAttr(style, 'background', map.backgroundColor == null ? null : fpOpaque(map.backgroundColor!));
    }
    final tagsSame = jsonEncode(_sorted(map.tagColors)) == jsonEncode(_sorted(native.tagColors));
    if (!tagsSame) {
      var tags = kid(style, 'tags');
      if (tags == null) {
        tags = XmlElement(XmlName.qualified('tags'));
        style.children.add(tags);
      }
      tags.attributes.removeWhere((a) => a.name.local.startsWith('tagcolor'));
      var n = 1;
      for (final e in map.tagColors.entries) {
        final c = fpColor(e.value);
        tags.setAttribute('tagcolor${n++}', '${e.key}${c.length == 7 ? '${c}ff' : c}');
      }
    }
  }

  Map<String, int> _sorted(Map<String, int> m) =>
      {for (final k in (m.keys.toList()..sort())) k: m[k]!};
}
