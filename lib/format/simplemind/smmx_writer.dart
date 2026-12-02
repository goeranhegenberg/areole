// SimpleMind schreiben (.smmx). Reines Dart.
//
// Prinzip wie beim .mmap-Writer: Hat ein Objekt eine SimpleMind-Quelle,
// wird ihr XML kopiert und nur dort geändert, wo das Modell vom aus der
// Quelle gelesenen Wert abweicht – Unbekanntes (Sprachnotizen, Bilder an
// der Fläche, Gruppenränder, Pfade, Stile …) bleibt erhalten. Die Datei-IDs
// vergibt der Writer neu (wie SimpleMind: Baum-Reihenfolge ab 0) und
// schreibt Querverweise und Gruppenränder darauf um.
//
// Positionen (SimpleMind braucht sie, Areole rechnet sie sonst selbst):
// - Quelle vorhanden, Elternthema gleich → Position aus der Datei (bei
//   Unterzweigen relativ zum Elternthema, das sich bewegt haben kann).
// - Hauptzweig/freier Zweig mit Offset → Wurzel + Offset.
// - sonst [SmmxAutoLayout] (Areole-Map-Layout geschätzt), markiert mit
//   `areole-auto="true"`, damit der Reader daraus keine Offsets macht.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'smmx_icons.dart';
import 'smmx_layout.dart';
import 'smmx_model.dart';
import 'smmx_reader.dart';
import 'smmx_text.dart';
import 'smmx_util.dart';

class SmmxWriter {
  SmmxWriter._();

  static Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) => _Writer(map, original, options).run();
}

/// Reihenfolge der Kind-Elemente eines `<topic>` (wie SimpleMind 2.10.1).
const _topicChildOrder = [
  'layout', 'style', 'fillcolor', 'strokecolor', 'embedded-image', 'hull', //
  'parent-relation', 'link', 'children', 'images', 'note', 'voice-memo',
];

const _metaOrder = [
  'guid', 'title', 'images', 'style', 'auto-numbering', 'scrollstate', //
  'selection', 'main-centraltheme',
];

const _managedAttributes = {
  'id', 'parent', 'guid', 'x', 'y', 'palette', 'colorinfo', 'collapsed', //
  'hidden', 'icon', 'checkbox-mode', 'progress', 'checkbox', 'checked', 'date',
  'text', 'textfmt', smmxAutoAttribute,
};

class _Writer {
  _Writer(this.map, this.original, this.options);

  final MindMap map;
  final Uint8List? original;
  final MapWriteOptions options;

  late final SmmxMapSource? mapSrc =
      sourceOf(map.source, smmxFormatId) as SmmxMapSource?;
  final fileIds = Map<Topic, int>.identity();
  final pos = Map<Topic, SmPoint>.identity();
  final marker = Map<Topic, String?>.identity();
  final parents = Map<Topic, Topic?>.identity();
  final images = <String, Uint8List>{};
  SmmxAutoLayout? _layout;
  late SmPoint rootPos;

  SmmxAutoLayout get layout => _layout ??= SmmxAutoLayout(map, root: rootPos);

  SmmxTopicSource? src(Topic t) =>
      sourceOf(t.source, smmxFormatId) as SmmxTopicSource?;

  SmPoint? srcPos(Topic t) {
    final s = src(t);
    final x = s?.x, y = s?.y;
    return x == null || y == null ? null : SmPoint(x, y);
  }

  Uint8List run() {
    _number();
    _positions();
    final doc = _document();
    final xml = '\ufeff${_serialize(doc)}';
    return _zip(utf8.encode(xml));
  }

  // ------------------------------------------------------------ IDs

  void _number() {
    var n = 0;
    void walk(Topic t, Topic? parent) {
      fileIds[t] = n++;
      parents[t] = parent;
      for (final c in t.children) {
        walk(c, t);
      }
    }

    walk(map.root, null);
    for (final f in map.floatingTopics) {
      walk(f, null);
    }
  }

  // ------------------------------------------------------------ Positionen

  late final bool _rootFree = () {
    final mode = _rootLayoutElement()?.getAttribute('mode');
    return mode == null || mode == 'free';
  }();

  void _positions() {
    final root = map.root;
    rootPos = srcPos(root) ?? const SmPoint(500, 500);
    pos[root] = rootPos;
    final mains = root.children;
    for (final m in mains) {
      _placeFree(m, root);
    }
    if (_rootFree) _fixMainOrder(mains);
    for (final m in mains) {
      _placeChildren(m);
    }
    for (final f in map.floatingTopics) {
      _placeFree(f, null);
      _placeChildren(f);
    }
  }

  /// Hauptzweig bzw. freier Zweig ([parent] = Wurzel bzw. null).
  void _placeFree(Topic t, Topic? parent) {
    final s = src(t);
    final sp = srcPos(t);
    final sameParent = s != null && s.parentId == parent?.id;
    final main = parent != null;
    if (t.offsetX != null && t.offsetY != null) {
      if (sameParent &&
          sp != null &&
          s.offsetX == t.offsetX &&
          s.offsetY == t.offsetY &&
          s.pinned == t.offsetPinned) {
        pos[t] = sp;
        marker[t] = s.marker;
      } else if (!main || t.offsetPinned) {
        // Freie Zweige und Hauptzweige mit Pin stehen in Areole genau dort.
        pos[t] =
            rootPos +
            SmPoint(t.offsetX! * smmxPxPerMm, t.offsetY! * smmxPxPerMm);
        marker[t] = smmxMarkerFor(
          t.offsetX!,
          t.offsetY!,
          pinned: t.offsetPinned,
        );
      } else {
        // Ohne Pin ist der Offset nur der Seitenhinweis: anordnen wie Areole.
        _autoPlace(t, hint: true);
      }
      return;
    }
    // Ohne Offset: Datei-Position, wenn der Reader daraus keinen Offset
    // gemacht hat (Wurzel nicht frei bzw. von Areole berechnet). Hatte er
    // einen, wurde er in Areole entfernt → neu anordnen.
    if (sameParent && sp != null && s.offsetX == null) {
      pos[t] = sp;
      marker[t] = s.marker;
      return;
    }
    _autoPlace(t, hint: false);
  }

  void _autoPlace(Topic t, {required bool hint}) {
    final a = layout.positions[t] ?? layout.root;
    pos[t] = rootPos + (a - layout.root);
    marker[t] = hint ? smmxMarkerFor(t.offsetX!, t.offsetY!) : 'true';
  }

  /// SimpleMind-Positionen ohne Merker sortiert der Reader je Seite (rechts
  /// von oben nach unten, links von unten nach oben). Wurden sie in Areole
  /// umsortiert, ordnet der Writer diese Seite neu an (Merker `x|y`).
  void _fixMainOrder(List<Topic> mains) {
    for (final right in [true, false]) {
      final side = [
        for (final m in mains)
          if (marker[m] == null && (pos[m]!.x >= rootPos.x) == right) m,
      ];
      var ok = true;
      for (var i = 1; i < side.length; i++) {
        final a = pos[side[i - 1]]!.y, b = pos[side[i]]!.y;
        if (right ? b < a : b > a) ok = false;
      }
      if (ok) continue;
      for (final m in side) {
        _autoPlace(m, hint: m.offsetX != null && m.offsetY != null);
      }
    }
  }

  void _placeChildren(Topic parent) {
    final pp = pos[parent]!;
    final psp = srcPos(parent);
    for (final c in parent.children) {
      final s = src(c);
      final sp = srcPos(c);
      final kept = s != null && s.parentId == parent.id;
      // Offsets an Unterzweigen trägt SimpleMind nicht – nur der Merker.
      if (c.offsetX != null && c.offsetY != null) {
        final same =
            kept &&
            s.offsetX == c.offsetX &&
            s.offsetY == c.offsetY &&
            s.pinned == c.offsetPinned;
        marker[c] = same
            ? s.marker
            : smmxMarkerFor(c.offsetX!, c.offsetY!, pinned: c.offsetPinned);
      } else if (kept && s.offsetX == null) {
        marker[c] = s.marker;
      }
      if (kept && sp != null && psp != null) {
        pos[c] = pp + (sp - psp);
      } else {
        final a = layout.positions[c], ap = layout.positions[parent];
        pos[c] = a == null || ap == null
            ? pp + const SmPoint(160, 0)
            : pp + (a - ap);
      }
      _placeChildren(c);
    }
  }

  // ------------------------------------------------------------ Dokument

  XmlDocument _document() {
    final srcDoc = mapSrc?.document;
    final srcRoot = srcDoc?.rootElement;
    final root = XmlElement(XmlName.qualified('simplemind-mindmaps'));
    if (srcRoot != null) {
      for (final a in srcRoot.attributes) {
        root.attributes.add(a.copy());
      }
    } else {
      root.attributes.addAll([
        XmlAttribute(XmlName.qualified('generator'), 'Areole'),
        XmlAttribute(XmlName.qualified('gen-version'), _version()),
        XmlAttribute(XmlName.qualified('doc-version'), '3'),
      ]);
    }
    final srcMm = srcRoot?.getElement('mindmap');
    final mm = XmlElement(XmlName.qualified('mindmap'));
    if (srcMm != null) {
      for (final a in srcMm.attributes) {
        mm.attributes.add(a.copy());
      }
    }
    mm.children.add(_meta(srcMm?.getElement('meta')));
    final topics = XmlElement(XmlName.qualified('topics'));
    void walk(Topic t, Topic? parent, int level, int index) {
      topics.children.add(_topic(t, parent, level, index));
      for (var i = 0; i < t.children.length; i++) {
        walk(t.children[i], t, level == -1 ? 2 : level + 1, i);
      }
    }

    walk(map.root, null, 0, 0);
    for (var i = 0; i < map.floatingTopics.length; i++) {
      walk(map.floatingTopics[i], null, -1, i);
    }
    mm.children.add(topics);
    mm.children.add(_relations());
    final groups = _nodeGroups(srcMm?.getElement('node-groups'));
    if (groups != null) mm.children.add(groups);
    // Unbekannte Elemente der Map (nach den bekannten) erhalten.
    for (final e in srcMm?.childElements ?? const <XmlElement>[]) {
      if (!const {
        'meta',
        'topics',
        'relations',
        'node-groups',
      }.contains(e.name.local)) {
        mm.children.add(e.copy());
      }
    }
    root.children.add(mm);
    return XmlDocument([
      XmlProcessing('xml', 'version="1.0" encoding="UTF-8"'),
      XmlDoctype('simplemind-mindmaps'),
      root,
    ]);
  }

  String _version() {
    final g = options.generator;
    final m = g == null ? null : RegExp(r'(\d+\.\d+\.\d+)').firstMatch(g);
    return m?.group(1) ?? '1.0.0';
  }

  XmlElement _meta(XmlElement? srcMeta) {
    final meta = srcMeta?.copy() ?? XmlElement(XmlName.qualified('meta'));
    XmlElement ensure(String name) {
      final e = meta.getElement(name);
      if (e != null) return e;
      final n = XmlElement(XmlName.qualified(name));
      _insertOrdered(meta, n, _metaOrder);
      return n;
    }

    if (meta.getElement('guid') == null) {
      ensure('guid').setAttribute('guid', _hexGuid());
    }
    final title = ensure('title');
    final srcCustom = smTrue(title.getAttribute('customized'));
    final srcTitle = title.getAttribute('text');
    final derived = srcCustom && srcTitle != null
        ? smmxUnescape(srcTitle)
        : null;
    final custom = map.metadata.title;
    if (custom != derived || !srcCustom || srcTitle == null) {
      final text = custom ?? map.root.text;
      title.setAttribute('text', smmxEscape(text));
      if (custom != null) {
        title.setAttribute(
          'customized',
          srcCustom ? title.getAttribute('customized') : 'True',
        );
      } else {
        title.removeAttribute('customized');
      }
    }
    if (images.isNotEmpty || _hasImages()) {
      ensure('images').setAttribute(
        'containsImages',
        meta.getElement('images')?.getAttribute('containsImages') ?? 'True',
      );
    }
    if (meta.getElement('style') == null) {
      ensure('style').setAttribute('key', 'system.natural-material-colors');
    }
    if (meta.getElement('auto-numbering') == null) {
      ensure('auto-numbering').setAttribute('style', 'disabled');
    }
    final sel = meta.getElement('selection');
    if (sel != null) {
      // Datei-IDs der Auswahl auf die neue Nummerierung umschreiben; was
      // es nicht mehr gibt, fällt weg.
      final old = mapSrc?.idByFileId ?? const <String, String>{};
      var ok = true;
      for (final name in const ['id', 'source']) {
        final v = sel.getAttribute(name);
        if (v == null) continue;
        final t = _topicByIdOrNull(old[v] ?? '');
        if (t == null) {
          ok = false;
        } else {
          sel.setAttribute(name, '${fileIds[t]}');
        }
      }
      if (sel.getAttribute('type') == 'node') {
        final t = _topicByIdOrNull(sel.getAttribute('guid') ?? '');
        if (t == null) {
          ok = false;
        } else {
          sel.setAttribute('id', '${fileIds[t]}');
        }
      }
      if (!ok) sel.remove();
    }
    ensure('main-centraltheme').setAttribute('id', '${fileIds[map.root]}');
    return meta;
  }

  bool _hasImages() => fileIds.keys.any((t) => t.image != null);

  Topic? _topicByIdOrNull(String id) {
    for (final t in fileIds.keys) {
      if (t.id == id) return t;
    }
    return null;
  }

  static final _rnd = math.Random();
  String _hexGuid() => List.generate(
    32,
    (_) => _rnd.nextInt(16).toRadixString(16),
  ).join().toUpperCase();

  // ------------------------------------------------------------ Thema

  XmlElement? _rootLayoutElement() {
    final r = map.root;
    final s = src(r);
    if (s != null) {
      final derived = layoutFromSmmx(s.element, root: true);
      if (derived == r.layout) return s.element.getElement('layout');
    }
    final spec = smmxLayoutFor(r.layout, root: true);
    return spec == null ? null : _layoutElement(spec);
  }

  XmlElement _layoutElement((String, String, String) spec) =>
      XmlElement(XmlName.qualified('layout'), [
        XmlAttribute(XmlName.qualified('mode'), spec.$1),
        XmlAttribute(XmlName.qualified('direction'), spec.$2),
        XmlAttribute(XmlName.qualified('flow'), spec.$3),
      ]);

  XmlElement _topic(Topic t, Topic? parent, int level, int index) {
    final s = src(t);
    final srcEl = s?.element;
    final e = srcEl?.copy() ?? XmlElement(XmlName.qualified('topic'));
    final d = srcEl == null
        ? null
        : smmxTopicFields(srcEl, t.id, root: level == 0, media: map.media);
    final attrs = <String, String?>{};
    String? old(String name) => srcEl?.getAttribute(name);

    attrs['id'] = '${fileIds[t]}';
    attrs['parent'] = parent == null ? '-1' : '${fileIds[parent]}';
    attrs['guid'] = t.id;
    final p = pos[t]!;
    attrs['x'] = fmtCoord(p.x);
    attrs['y'] = fmtCoord(p.y);

    // Farben/Palette
    final hasColors =
        t.fillColor != null || t.lineColor != null || t.font.color != null;
    var palette = old('palette');
    var colorinfo = old('colorinfo');
    if (srcEl == null) {
      palette = switch (level) {
        0 || -1 => '1',
        1 => '${2 + index % 8}',
        _ => null,
      };
      colorinfo = palette;
    }
    final colorsChanged =
        d == null ||
        d.fillColor != t.fillColor ||
        d.lineColor != t.lineColor ||
        d.font.color != t.font.color;
    if (colorsChanged) {
      if (hasColors) {
        colorinfo = '-1';
      } else if (colorinfo == '-1') {
        colorinfo = palette;
      }
    }
    attrs['palette'] = palette;
    attrs['colorinfo'] = colorinfo;

    attrs['collapsed'] = _bool(old('collapsed'), t.collapsed, d?.collapsed);
    attrs['hidden'] = _bool(old('hidden'), t.hidden, d?.hidden);
    attrs['icon'] = _icon(t, old('icon'), d);
    _checkbox(attrs, t, srcEl, d);
    final due = t.task.dueDate;
    if (d != null && _sameDate(d.task.dueDate, due)) {
      attrs['date'] = old('date');
    } else {
      attrs['date'] = due == null ? null : smmxDateString(due);
    }
    if (d != null &&
        d.text == t.text &&
        d.textMissing == t.textMissing &&
        _rangesEqual(d.fontRanges, t.fontRanges)) {
      attrs['text'] = old('text');
      attrs['textfmt'] = old('textfmt');
    } else if (t.textMissing && t.text.isEmpty) {
      attrs['text'] = null;
      attrs['textfmt'] = null;
    } else {
      final (text, fmt) = smmxWriteText(t.text, t.fontRanges);
      attrs['text'] = text;
      attrs['textfmt'] = fmt;
    }
    attrs[smmxAutoAttribute] = marker[t];

    // Attribute neu ordnen: bekannte zuerst, unbekannte aus der Quelle danach.
    final unknown = [
      for (final a in e.attributes)
        if (!_managedAttributes.contains(a.name.qualified)) a.copy(),
    ];
    final layoutChanged = d != null && d.layout != t.layout;
    e.attributes.clear();
    for (final entry in attrs.entries) {
      final v = entry.value;
      if (v != null) {
        e.attributes.add(XmlAttribute(XmlName.qualified(entry.key), v));
      }
    }
    for (final a in unknown) {
      if (layoutChanged &&
          (a.name.qualified == 'layout' ||
              a.name.qualified == 'layout-direction')) {
        continue;
      }
      e.attributes.add(a);
    }

    // Elemente
    if (d == null || layoutChanged) {
      final spec = smmxLayoutFor(t.layout, root: level == 0);
      _setChild(e, 'layout', spec == null ? null : _layoutElement(spec));
    }
    _style(e, t, d);
    _image(e, t, d);
    _hull(e, t);
    _link(e, t, d);
    _labels(e, t);
    _note(e, t, d);
    return e;
  }

  String? _bool(String? old, bool value, bool? derived) {
    if (derived != null && derived == value) return old;
    return value ? 'True' : null;
  }

  String? _icon(Topic t, String? old, Topic? d) {
    final mine = [
      for (final i in t.icons)
        if (simplemindIcons.toForeign(i) != null) i,
    ];
    final derived = d?.icons ?? const <String>[];
    if (mine.isNotEmpty && derived.isNotEmpty && mine.first == derived.first) {
      return old;
    }
    if (mine.isNotEmpty) {
      return smmxIconAttribute(simplemindIcons.toForeign(mine.first)!);
    }
    // Areole kennt das Symbol der Quelle nicht (eigenes Symbol …) → bleibt.
    if (derived.isEmpty) return old;
    return null;
  }

  void _checkbox(
    Map<String, String?> attrs,
    Topic t,
    XmlElement? srcEl,
    Topic? d,
  ) {
    const names = ['checkbox-mode', 'progress', 'checkbox', 'checked'];
    final p = t.task.percentage;
    if (srcEl != null && d!.task.percentage == p) {
      for (final n in names) {
        attrs[n] = srcEl.getAttribute(n);
      }
      return;
    }
    for (final n in names) {
      attrs[n] = null;
    }
    if (p == null) return;
    if (p == 0 || p == 100) {
      attrs['checkbox-mode'] = 'checkbox';
      attrs['progress'] = '$p';
      attrs['checkbox'] = 'True';
      if (p == 100) attrs['checked'] = 'True';
    } else {
      attrs['checkbox-mode'] = 'progress';
      attrs['progress'] = '${p.clamp(0, 100)}';
      attrs['checkbox'] = 'True';
    }
  }

  bool _sameDate(DateTime? a, DateTime? b) => a == b;

  bool _rangesEqual(List<FontRange> a, List<FontRange> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x.from != y.from || x.to != y.to || !_fontEq(x.font, y.font)) {
        return false;
      }
    }
    return true;
  }

  bool _fontEq(FontSpec a, FontSpec b) =>
      a.family == b.family &&
      a.size == b.size &&
      a.bold == b.bold &&
      a.italic == b.italic &&
      a.underline == b.underline &&
      a.strikethrough == b.strikethrough &&
      a.color == b.color;

  void _style(XmlElement e, Topic t, Topic? d) {
    final shapeSame = d != null && d.shape == t.shape;
    final f = t.font, df = d?.font;
    final fontSame =
        df != null &&
        df.bold == f.bold &&
        df.italic == f.italic &&
        df.underline == f.underline &&
        df.strikethrough == f.strikethrough &&
        df.size == f.size;
    final fillSame = d != null && d.fillColor == t.fillColor;
    final lineSame = d != null && d.lineColor == t.lineColor;
    final textSame = d != null && d.font.color == t.font.color;
    if (shapeSame && fontSame && fillSame && lineSame && textSame) return;

    final style =
        e.getElement('style') ?? XmlElement(XmlName.qualified('style'));
    if (!shapeSame) {
      final v = smmxShapes[t.shape];
      if (v != null) {
        style.setAttribute('borderstyle', v);
      } else if (d == null || d.shape != TopicShape.inherit) {
        style.removeAttribute('borderstyle');
      }
    }
    if (!fontSame) {
      final font =
          style.getElement('font') ?? XmlElement(XmlName.qualified('font'));
      void b(String name, bool? v) => v == null
          ? font.removeAttribute(name)
          : font.setAttribute(name, v ? 'True' : 'False');
      b('bold', f.bold);
      b('italic', f.italic);
      b('strikethrough', f.strikethrough);
      b('underline', f.underline);
      if (f.size == null) {
        font.removeAttribute('scale');
      } else {
        font.setAttribute('scale', fmtShort(f.size! / 10, 4));
      }
      if (font.attributes.isEmpty && font.children.isEmpty) {
        if (font.parent != null) font.remove();
      } else if (font.parent == null) {
        style.children.insert(0, font);
      }
    }
    const styleOrder = ['font', 'fillcolor', 'strokecolor', 'textcolor'];
    if (!fillSame) {
      _setChild(
        style,
        'fillcolor',
        t.fillColor == null ? null : rgbElement('fillcolor', t.fillColor!),
        styleOrder,
      );
      _setChild(
        e,
        'fillcolor',
        t.fillColor == null ? null : rgbElement('fillcolor', t.fillColor!),
      );
    }
    if (!lineSame) {
      _setChild(
        style,
        'strokecolor',
        t.lineColor == null ? null : rgbElement('strokecolor', t.lineColor!),
        styleOrder,
      );
      _setChild(
        e,
        'strokecolor',
        t.lineColor == null ? null : rgbElement('strokecolor', t.lineColor!),
      );
    }
    if (!textSame) {
      _setChild(
        style,
        'textcolor',
        f.color == null ? null : rgbElement('textcolor', f.color!),
        styleOrder,
      );
    }
    if (style.attributes.isEmpty &&
        style.children.whereType<XmlElement>().isEmpty) {
      if (style.parent != null) style.remove();
    } else if (style.parent == null) {
      _insertOrdered(e, style, _topicChildOrder);
    }
  }

  void _image(XmlElement e, Topic t, Topic? d) {
    final img = t.image;
    final di = d?.image;
    if (img != null &&
        di != null &&
        img.binId == di.binId &&
        img.width == di.width &&
        img.height == di.height) {
      images[img.binId] = map.media!.read(img.binId)!;
      return;
    }
    if (img == null) {
      if (di != null) _setChild(e, 'embedded-image', null);
      return;
    }
    final bytes = map.media?.read(img.binId);
    // SimpleMind zeigt nur PNG (geprüft: JPEG unter .png oder .jpg bleibt
    // leer); andere Bilder gehen verloren (Verlustliste).
    if (bytes == null || sniffMediaType(bytes) != 'image/png') {
      _setChild(e, 'embedded-image', null);
      return;
    }
    final name = RegExp(r'^[0-9a-f]{40}$').hasMatch(img.binId)
        ? img.binId
        : sha1Hex(bytes);
    images[name] = bytes;
    var scale = smmxImageUnit;
    final size = imagePixelSize(bytes);
    if (size != null && size.w > 0 && size.h > 0) {
      if (img.width != null) {
        scale = img.width! * smmxPxPerMm * smmxImageUnit / size.w;
      } else if (img.height != null) {
        scale = img.height! * smmxPxPerMm * smmxImageUnit / size.h;
      }
    }
    final el = XmlElement(XmlName.qualified('embedded-image'), [
      XmlAttribute(XmlName.qualified('name'), name),
      XmlAttribute(XmlName.qualified('scale'), fmtShort(scale, 4)),
    ]);
    _setChild(e, 'embedded-image', el);
  }

  void _hull(XmlElement e, Topic t) {
    final b = map.boundaries.where((b) => b.topicId == t.id).firstOrNull;
    final old = e.getElement('hull');
    if (b == null) {
      if (old != null && smTrue(old.getAttribute('visible'))) old.remove();
      return;
    }
    final srcHull = sourceOf(b.source, smmxFormatId) as XmlElement?;
    final hull =
        srcHull?.copy() ?? old?.copy() ?? XmlElement(XmlName.qualified('hull'));
    hull.setAttribute(
      'visible',
      smTrue(hull.getAttribute('visible'))
          ? hull.getAttribute('visible')
          : 'True',
    );
    if (readRgb(hull.getElement('fillcolor')) != b.fillColor ||
        (b.fillColor == null &&
            hull.getElement('fillcolor') != null &&
            !smTrue(hull.getElement('fillcolor')!.getAttribute('none')))) {
      _setChild(
        hull,
        'fillcolor',
        b.fillColor == null ? null : rgbElement('fillcolor', b.fillColor!),
        const ['fillcolor'],
      );
    }
    _setChild(e, 'hull', hull);
  }

  void _link(XmlElement e, Topic t, Topic? d) {
    final h = t.hyperlink, dh = d?.hyperlink;
    if (d != null && h?.url == dh?.url && h?.absolute == dh?.absolute) return;
    if (h == null || h.url.isEmpty || h.url.startsWith('#')) {
      _setChild(e, 'link', null);
      return;
    }
    _setChild(
      e,
      'link',
      XmlElement(XmlName.qualified('link'), [
        XmlAttribute(XmlName.qualified('urllink'), h.url),
      ]),
    );
  }

  void _labels(XmlElement e, Topic t) {
    final children =
        e.getElement('children')?.copy() ??
        XmlElement(XmlName.qualified('children'));
    final others = [
      for (final c in children.childElements)
        if (c.name.local != 'text') c.copy(),
    ];
    children.children.clear();
    for (var i = 0; i < t.callouts.length; i++) {
      children.children.add(_label(t.callouts[i]));
    }
    children.children.addAll(others);
    _setChild(e, 'children', children.childElements.isEmpty ? null : children);
  }

  XmlElement _label(Topic c) {
    final s = sourceOf(c.source, smmxFormatId);
    final srcEl = s is SmmxLabelSource ? s.element : null;
    final el = srcEl?.copy() ?? XmlElement(XmlName.qualified('text'));
    if (srcEl == null || srcEl.getAttribute('guid') != null) {
      el.setAttribute('guid', c.id);
    }
    String? x, y, mark;
    if (c.offsetX != null && c.offsetY != null) {
      if (s is SmmxLabelSource &&
          s.offsetX == c.offsetX &&
          s.offsetY == c.offsetY) {
        x = srcEl!.getAttribute('x');
        y = srcEl.getAttribute('y');
        mark = srcEl.getAttribute(smmxAutoAttribute);
      } else {
        x = fmtCoord(c.offsetX! * smmxPxPerMm);
        y = fmtCoord(c.offsetY! * smmxPxPerMm);
        mark = smmxMarkerFor(c.offsetX!, c.offsetY!);
      }
    } else if (s is SmmxLabelSource &&
        s.offsetX == null &&
        srcEl!.getAttribute('x') != null) {
      x = srcEl.getAttribute('x');
      y = srcEl.getAttribute('y');
      mark = srcEl.getAttribute(smmxAutoAttribute);
    } else {
      final o = layout.calloutOffsets[c] ?? const SmPoint(0, -45);
      x = fmtCoord(o.x);
      y = fmtCoord(o.y);
      mark = 'true';
    }
    el.setAttribute('x', x);
    el.setAttribute('y', y);
    el.removeAttribute(smmxAutoAttribute);
    if (mark != null) el.setAttribute(smmxAutoAttribute, mark);
    final note = el.getElement('note');
    final derivedText = srcEl == null ? null : smmxLabelText(srcEl);
    final derivedRanges =
        srcEl == null || note?.getAttribute('textfmt') != 'rtf1'
        ? const <FontRange>[]
        : smmxParseMarkup(smmxNoteContent(note!.innerText)).ranges;
    if (derivedText != c.text || !_rangesEqual(derivedRanges, c.fontRanges)) {
      final markup = smmxMarkup(c.text, c.fontRanges);
      _setChild(
        el,
        'note',
        _noteElement(
          markup ?? c.text,
          markup == null ? 'plain' : 'rtf1',
          withFmt: true,
        ),
        const ['note'],
      );
    }
    return el;
  }

  void _note(XmlElement e, Topic t, Topic? d) {
    if (d != null && d.notesXhtml == t.notesXhtml) return;
    final x = t.notesXhtml;
    if (x == null || notesEmpty(x)) {
      _setChild(e, 'note', null);
      return;
    }
    final (content, fmt) = smmxNoteFromXhtml(x);
    _setChild(e, 'note', _noteElement(content, fmt, withFmt: fmt != 'plain'));
  }

  XmlElement _noteElement(String content, String fmt, {required bool withFmt}) {
    final body = content
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .join('\r');
    return XmlElement(
      XmlName.qualified('note'),
      [if (withFmt) XmlAttribute(XmlName.qualified('textfmt'), fmt)],
      [XmlText('\r\n$body\r\n')],
    );
  }

  // ------------------------------------------------------------ Verbindungen

  XmlElement _relations() {
    final rels = XmlElement(XmlName.qualified('relations'));
    final byId = {for (final t in fileIds.keys) t.id: t};
    for (final r in map.relationships) {
      // Aufgaben-Abhängigkeiten (Gantt) kennt SimpleMind nicht.
      if (r.dependency != null) continue;
      final from = byId[r.fromId], to = byId[r.toId];
      if (from == null || to == null) continue;
      final srcEl = sourceOf(r.source, smmxFormatId) as XmlElement?;
      final el = srcEl?.copy() ?? XmlElement(XmlName.qualified('relation'));
      el.setAttribute('guid', r.id);
      el.setAttribute('source', '${fileIds[from]}');
      el.setAttribute('target', '${fileIds[to]}');
      final d = srcEl == null ? null : smmxRelationFields(srcEl);
      final styleSame =
          d != null &&
          d.color == r.color &&
          d.lineShape == r.lineShape &&
          d.startArrow == r.startArrow &&
          d.endArrow == r.endArrow &&
          d.lineWidth == r.lineWidth;
      if (!styleSame) {
        final style =
            el.getElement('style') ?? XmlElement(XmlName.qualified('style'));
        // Nur geänderte Werte anfassen; Unbekanntes (z. B. `singleArrow`)
        // bleibt stehen, solange Areole dort nichts setzt.
        void set(String name, String? v, bool changed) {
          if (!changed) return;
          v == null ? style.removeAttribute(name) : style.setAttribute(name, v);
        }

        set(
          'line-width',
          r.lineWidth?.toStringAsFixed(2),
          d == null || d.lineWidth != r.lineWidth,
        );
        set(
          'path-style',
          smmxPathStyles[r.lineShape],
          d == null || d.lineShape != r.lineShape,
        );
        set(
          'source-arrow',
          smmxArrows[r.startArrow],
          d == null || d.startArrow != r.startArrow,
        );
        set(
          'target-arrow',
          smmxArrows[r.endArrow],
          d == null || d.endArrow != r.endArrow,
        );
        if (d == null || d.color != r.color) {
          _setChild(
            style,
            'color',
            r.color == null ? null : rgbElement('color', r.color!),
            const ['color'],
          );
        }
        if (style.attributes.isEmpty && style.childElements.isEmpty) {
          if (style.parent != null) style.remove();
        } else if (style.parent == null) {
          el.children.insert(0, style);
        }
      }
      if (d == null || d.label != r.label) {
        final children = el.getElement('children');
        final text = children?.findElements('text').firstOrNull;
        if (r.label.isEmpty) {
          text?.remove();
          if (children != null && children.childElements.isEmpty) {
            children.remove();
          }
        } else {
          final t =
              text ??
              XmlElement(XmlName.qualified('text'), [
                XmlAttribute(XmlName.qualified('guid'), '${r.id}-label'),
                XmlAttribute(XmlName.qualified('x'), '0.00'),
                XmlAttribute(XmlName.qualified('y'), '0.00'),
              ]);
          _setChild(
            t,
            'note',
            _noteElement(r.label, 'plain', withFmt: true),
            const ['note'],
          );
          if (text == null) {
            final ch = children ?? XmlElement(XmlName.qualified('children'));
            ch.children.insert(0, t);
            if (children == null) el.children.add(ch);
          }
        }
      }
      rels.children.add(el);
    }
    return rels;
  }

  XmlElement? _nodeGroups(XmlElement? srcGroups) {
    if (srcGroups == null) return null;
    final oldIds = mapSrc?.idByFileId ?? const {};
    final byId = {for (final t in fileIds.keys) t.id: t};
    final out = srcGroups.copy();
    for (final g in out.findElements('node-group').toList()) {
      final topics = g.getElement('topics');
      for (final ref
          in topics?.findElements('topic').toList() ?? const <XmlElement>[]) {
        final t = byId[oldIds[ref.getAttribute('id')]];
        if (t == null) {
          ref.remove();
        } else {
          ref.setAttribute('id', '${fileIds[t]}');
        }
      }
      if (topics == null || topics.findElements('topic').isEmpty) g.remove();
    }
    return out;
  }

  // ------------------------------------------------------------ Hilfen

  void _setChild(
    XmlElement parent,
    String name,
    XmlElement? value, [
    List<String> order = _topicChildOrder,
  ]) {
    final old = parent.getElement(name);
    if (value == null) {
      old?.remove();
      return;
    }
    if (old != null) {
      old.replace(value);
    } else {
      _insertOrdered(parent, value, order);
    }
  }

  void _insertOrdered(XmlElement parent, XmlElement child, List<String> order) {
    final rank = order.indexOf(child.name.local);
    if (rank < 0) {
      parent.children.add(child);
      return;
    }
    final kids = parent.children;
    for (var i = 0; i < kids.length; i++) {
      final k = kids[i];
      if (k is! XmlElement) continue;
      final r = order.indexOf(k.name.local);
      if (r > rank) {
        kids.insert(i, child);
        return;
      }
    }
    kids.add(child);
  }

  // ------------------------------------------------------------ Ausgabe

  /// XML wie SimpleMind: ein Element je Zeile, CRLF, Textinhalt unverändert.
  String _serialize(XmlDocument doc) {
    final out = StringBuffer();
    String attr(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll('\r', '&#13;')
        .replaceAll('\n', '&#10;')
        .replaceAll('\t', '&#9;');
    String text(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
    void el(XmlElement e) {
      out.write('<${e.name.qualified}');
      for (final a in e.attributes) {
        out.write(' ${a.name.qualified}="${attr(a.value)}"');
      }
      final elements = e.children.whereType<XmlElement>().toList();
      final texts = e.children
          .where((c) => c is XmlText || c is XmlCDATA)
          .map((c) => c.value ?? '')
          .join();
      if (elements.isEmpty && texts.isEmpty) {
        out.write('/>\r\n');
        return;
      }
      if (elements.isEmpty) {
        out.write('>${text(texts)}</${e.name.qualified}>\r\n');
        return;
      }
      out.write('>\r\n');
      for (final c in elements) {
        el(c);
      }
      out.write('</${e.name.qualified}>\r\n');
    }

    out.write('<?xml version="1.0" encoding="UTF-8"?>\r\n');
    out.write('<!DOCTYPE simplemind-mindmaps>\r\n');
    el(doc.rootElement);
    return out.toString();
  }

  Uint8List _zip(List<int> xml) {
    final archive = Archive();
    final now = options.now ?? DateTime.now();
    final time =
        ((now.year - 1980).clamp(0, 127) << 25) |
        (now.month << 21) |
        (now.day << 16) |
        (now.hour << 11) |
        (now.minute << 5) |
        (now.second ~/ 2);
    void add(String name, List<int> data, {bool store = false}) {
      archive.add(
        ArchiveFile.bytes(name, Uint8List.fromList(data))
          ..lastModTime = time
          ..compression = store
              ? CompressionType.none
              : CompressionType.deflate,
      );
    }

    add('document/mindmap.xml', xml);
    final written = <String>{'document/mindmap.xml'};
    final names = images.keys.toList()..sort();
    final xmlText = utf8.decode(xml, allowMalformed: true);
    // Bilder: neue/geänderte aus dem Medienspeicher.
    for (final name in names) {
      final path = 'images/$name.png';
      add(path, images[name]!, store: true);
      written.add(path);
    }
    // Übrige Einträge der Originaldatei (andere Bilder, Folien, Vorschauen …),
    // Bilder nur, wenn das XML sie noch nennt.
    final orig = original;
    if (orig != null && SniffInfo.of(orig).isZip) {
      try {
        for (final f in ZipDecoder().decodeBytes(orig).files) {
          if (!f.isFile || written.contains(f.name)) continue;
          if (f.name.startsWith('images/')) {
            final base = f.name.substring(7).split('.').first;
            if (!xmlText.contains(base)) continue;
          }
          add(
            f.name,
            f.readBytes() ?? Uint8List(0),
            store: f.name.startsWith('images/'),
          );
          written.add(f.name);
        }
      } on Object {
        // Original unlesbar – nur das Neue schreiben.
      }
    }
    return Uint8List.fromList(ZipEncoder().encodeBytes(archive, level: 6));
  }
}

/// Ist eine XHTML-Notiz leer?
bool notesEmpty(String xhtml) => smmxNoteFromXhtml(xhtml).$1.trim().isEmpty;
