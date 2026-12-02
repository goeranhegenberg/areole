// Schreibt das Areole-Modell verlustfrei als .mmap-Datei.
//
// Prinzip: Für jedes Modellobjekt mit `source` wird das Original-Element
// kopiert und nur dort gepatcht, wo sich der Modellwert vom aus der Quelle
// gelesenen Wert unterscheidet. Unbekannte Elemente, Attribute, Namespaces
// (cor:Custom, Add-in-Daten …) und ZIP-Einträge bleiben so erhalten.
// Neue Objekte bekommen Elemente im Stil von Referenz 17
// (`OId` = Base64-GUID, `Dirty`, `Gen`, `ap:TopicViewGroup ViewIndex="0"`).

import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../../model/task_schedule.dart';
import '../../model/words.dart';
import '../model_compare.dart';
import '../notes_xhtml.dart';
import '../stock_icons.dart';
import 'mmap_background.dart';
import 'mmap_annotations.dart';
import 'mmap_ids.dart';
import 'mmap_input.dart';
import 'mmap_markers.dart';
import 'mmap_package.dart';
import 'mmap_planning.dart';
import 'mmap_reader.dart';
import 'mmap_structure.dart';
import 'mmap_template.dart';
import 'mmap_views.dart';
import 'mmap_xml.dart';

/// Einstellungen für einen Schreibvorgang.
class MmapWriteOptions {
  const MmapWriteOptions({
    this.previewPng,
    this.userName,
    this.userEmail,
    this.now,
  });

  /// Neue Vorschau (`Preview.png`); null = alte Vorschau behalten.
  final Uint8List? previewPng;

  /// Name für `Creator`/`LastModificator` neuer Maps (sonst
  /// Anmeldename o. ä.); bei gelesenen Dateien bleibt der eingetragene Name.
  final String? userName;

  final String? userEmail;

  /// Zeitpunkt für `LastModified` (Standard: jetzt).
  final DateTime? now;
}

class MmapWriter {
  MmapWriter._(this._map, this._options)
      : _isNew = _map.package is! MmapPackage,
        _package = _map.package is MmapPackage
            ? _map.package as MmapPackage
            : MmapTemplate.package(userName: _options.userName ?? '');

  /// Schreibt [map] als .mmap-Bytes.
  ///
  /// Wirft [ArgumentError], wenn `previewPng` kein PNG von mindestens
  /// 16×16 Pixeln ist - Referenz 17 hängt sonst beim Öffnen der Datei.
  static Uint8List write(MindMap map,
      [MmapWriteOptions options = const MmapWriteOptions()]) {
    final png = options.previewPng;
    if (png != null && !isUsablePreview(png)) {
      throw ArgumentError.value(
        '${png.length} Bytes',
        'previewPng',
        'Vorschau muss ein PNG mit mindestens 16×16 Pixeln sein '
            '(sonst lässt sich die Datei nicht überall öffnen). Ohne Vorschau speichern '
            'behält die bisherige.',
      );
    }
    final w = MmapWriter._(map, options).._importMedia();
    final xml = w._buildXml();
    return w._encode(xml);
  }

  /// Ist [png] ein PNG mit mindestens 16×16 Pixeln (laut IHDR)?
  static bool isUsablePreview(Uint8List png) {
    const signature = [137, 80, 78, 71, 13, 10, 26, 10];
    if (png.length < 24) return false;
    for (var i = 0; i < signature.length; i++) {
      if (png[i] != signature[i]) return false;
    }
    final header = ByteData.sublistView(png, 16, 24);
    return header.getUint32(0) >= 16 && header.getUint32(4) >= 16;
  }

  /// Nur das `Document.xml` (für Tests und Diagnose).
  static String writeDocumentXml(MindMap map,
          [MmapWriteOptions options = const MmapWriteOptions()]) =>
      MmapWriter._(map, options)._buildXml();

  final MindMap _map;
  final MmapWriteOptions _options;
  final bool _isNew;
  final MmapPackage _package;

  /// Medien-ID der Map → Bin-ID in der Datei (nur bei Medien aus einem
  /// anderen Speicher, deren ID kein gültiger Dateiname ist).
  final _binIds = <String, String>{};

  /// Map aus einem anderen Format (oder neue Map mit eigenem Medienspeicher):
  /// Bilder und Anhänge, auf die Zweige verweisen, kommen als
  /// `bin/<id>.bin` in das neue Paket. Gelesene .mmap-Dateien sind nie
  /// betroffen (ihr Paket ist der Speicher) – sie bleiben byte-gleich.
  void _importMedia() {
    if (!_isNew) return;
    final media = _map.media;
    if (media == null) return;
    for (final id in _map.referencedMediaIds) {
      final bytes = media.read(id);
      if (bytes == null) continue;
      final binId = isSafeMediaId(id) ? id : newGuidString();
      if (binId != id) _binIds[id] = binId;
      _package.addBin(bytes, binId: binId);
    }
  }

  String _binUri(String id) => uriForBinId(_binIds[id] ?? id);

  /// Ausgabe-OId je Thema (Identität, nicht Gleichheit).
  final _outIds = Map<Topic, String>.identity();

  /// Modell-ID → Ausgabe-OId (für Relationships/Umrandungen).
  final _idRemap = <String, String>{};
  final _usedIds = <String>{};
  late final Map<String, Boundary> _boundaryByTopic = {
    for (final b in _map.boundaries) b.topicId: b,
  };

  DateTime get _now => _options.now ?? DateTime.now();

  // -------------------------------------------------------------------------
  // Dokument
  // -------------------------------------------------------------------------

  String _buildXml() {
    final srcDoc = _package.document;
    final srcMap = _map.source is XmlElement && !_isNew
        ? _map.source as XmlElement
        : srcDoc.rootElement;

    _map.visitTopics((t, _, _) => _assignId(t));

    final out = XmlElement(
      srcMap.name,
      srcMap.attributes.map((a) => a.copy()),
      const [],
      false,
    );
    var hasOneTopic = false;
    for (final c in srcMap.children) {
      if (isAp(c, 'OneTopic')) {
        hasOneTopic = true;
        out.children.add(_buildOneTopic(c as XmlElement));
      } else if (isAp(c, 'Relationships')) {
        continue;
      } else {
        out.children.add(c.copy());
      }
    }
    if (!hasOneTopic) {
      insertOrdered(out, _buildOneTopic(null), mapChildOrder);
    }

    _writeRelationships(out, apChild(srcMap, 'Relationships'));
    _writeDocumentGroup(out);
    MmapMarkers.write(out, _map.markerList);
    if (_isNew) _writeTagColors(out);
    _replaceStyleGroup(out);
    _writeBackground(out);
    patchMapStyle(out, _map.style);
    patchDesignId(out, _map.designId, readDesignId(out));
    patchMapViews(out, _map);
    _dedupeObjectIds(out);
    _cleanSelection(out);

    final doc = XmlDocument([
      for (final n in srcDoc.children)
        if (n == srcDoc.rootElement) out else n.copy(),
    ]);
    return doc.toXmlString();
  }

  void _assignId(Topic t) {
    var id = t.id;
    if (!isValidOId(id) || _usedIds.contains(id)) id = newMmapId();
    _usedIds.add(id);
    _outIds[t] = id;
    _idRemap.putIfAbsent(t.id, () => id);
  }

  /// `ap:OneTopic` mit dem Zentralthema; andere Kinder des Originals
  /// (unbekannte Elemente neuerer Versionen, Leerraum) bleiben stehen.
  XmlElement _buildOneTopic(XmlElement? src) {
    final root = _buildTopic(_map.root, isRoot: true);
    final children = <XmlNode>[];
    var placed = false;
    for (final c in src?.children ?? const <XmlNode>[]) {
      if (!placed && isAp(c, 'Topic')) {
        children.add(root);
        placed = true;
      } else {
        children.add(c.copy());
      }
    }
    if (!placed) children.insert(0, root);
    return XmlElement(
      src?.name ?? XmlName.parts('OneTopic', prefix: 'ap', namespaceUri: apNs),
      src?.attributes.map((a) => a.copy()) ?? const [],
      children,
      false,
    );
  }

  // -------------------------------------------------------------------------
  // Themen
  // -------------------------------------------------------------------------

  /// [inRollup]: liegt unter einem Aufrollen-Zweig; [clearRollup]: das
  /// Aufrollen eines Oberzweigs wurde ausgeschaltet.
  XmlElement _buildTopic(
    Topic t, {
    bool isRoot = false,
    bool inRollup = false,
    bool clearRollup = false,
  }) {
    final src = t.source is XmlElement ? t.source as XmlElement : null;
    final orig =
        src != null ? MmapReader.readTopicFields(src) : Topic(id: '', text: '');
    final rollupOff = clearRollup || (orig.task.rollup && !t.task.rollup);
    final childInRollup = inRollup || t.task.rollup;
    final XmlElement e;
    if (src != null) {
      e = XmlElement(src.name, src.attributes.map((a) => a.copy()), const [],
          false);
      for (final c in src.children) {
        if (isAp(c, 'SubTopics') ||
            isAp(c, 'FloatingTopics') ||
            isAp(c, 'OneBoundary')) {
          continue;
        }
        e.children.add(c.copy());
      }
    } else {
      // Zweig ohne `ap:Text` (Hauptthema mit Platzhalter) bleibt ohne Text.
      e = _newTopicElement(_outIds[t]!, t.text,
          withText: !(t.textMissing && t.text.isEmpty));
    }
    e.setAttribute('OId', _outIds[t]);

    if (t.children.isNotEmpty) {
      insertOrdered(
        e,
        _container(apChild(src, 'SubTopics'), 'SubTopics',
            [
              for (final c in t.children)
                _buildTopic(c,
                    inRollup: childInRollup, clearRollup: rollupOff),
            ]),
        topicChildOrder,
      );
    }
    final floating = [
      if (isRoot) ..._map.floatingTopics,
      ...t.callouts,
    ];
    if (floating.isNotEmpty) {
      insertOrdered(
        e,
        _container(apChild(src, 'FloatingTopics'), 'FloatingTopics',
            [for (final c in floating) _buildTopic(c)]),
        topicChildOrder,
      );
    }
    final boundary = _boundaryByTopic[t.id];
    if (boundary != null) {
      insertOrdered(e, _buildBoundary(boundary), topicChildOrder);
    }

    _patchTopic(e, t, orig);
    if (t.task.rollup != orig.task.rollup) patchTaskRollup(e, t.task.rollup);
    if (!t.task.rollup) {
      patchRollupBranchMark(e, inBranch: inRollup, clear: clearRollup);
    }
    if (isRoot) {
      // Reihenfolge wie die Referenz: HighlightRollupOnly vor Calendar.
      patchTaskHighlights(
        e,
        all: _map.taskHighlights,
        colors: _map.taskHighlightColors,
        origAll: src != null && readTaskHighlightAll(src),
        origColors: src == null
            ? TaskHighlightColors.standard
            : readTaskHighlightColors(src),
      );
      patchMapCalendar(
          e, _map.calendar, src == null ? null : readMapCalendar(src));
    }
    return e;
  }

  /// Container (`SubTopics`/`FloatingTopics`) mit den Attributen des Originals.
  XmlElement _container(
      XmlElement? src, String local, List<XmlElement> children) {
    final c = XmlElement(
      src?.name ?? XmlName.parts(local, prefix: 'ap', namespaceUri: apNs),
      src?.attributes.map((a) => a.copy()) ?? const [],
      const [],
      false,
    );
    c.children.addAll(children);
    return c;
  }

  /// Neues Thema wie Referenz 17 es anlegt.
  XmlElement _newTopicElement(String oid, String text, {bool withText = true}) {
    final e = newAp('Topic', {'Dirty': dirtyTrue, 'OId': oid, 'Gen': bitsetZero});
    e.children.add(newAp('TopicViewGroup', {'ViewIndex': '0'}));
    if (withText) e.children.add(_newText(text));
    return e;
  }

  XmlElement _newText(String text) => newAp('Text', {
        'Dirty': dirtyTrue,
        'PlainText': text,
        'ReadOnly': 'false',
      })
        ..children.add(newAp('Font'));

  XmlElement _ensureText(XmlElement topic) => ensureApChild(
        topic,
        'Text',
        topicChildOrder,
        create: () => _newText(''),
      );

  void _patchTopic(XmlElement e, Topic t, Topic o) {
    if (t.text != o.text) {
      final text = _ensureText(e);
      text.setAttribute('PlainText', t.text);
      // Rechtschreib-Ausnahmen beziehen sich auf alte Zeichenpositionen.
      removeApChildren(text, 'IgnoreSpellingRange');
    }
    if (!fontEquals(t.font, o.font)) {
      final text = _ensureText(e);
      var font = apChild(text, 'Font');
      if (font == null) {
        font = newAp('Font');
        text.children.insert(0, font);
      }
      _applyFont(font, t.font, o.font);
    }
    if (!fontRangesEqual(t.fontRanges, o.fontRanges)) {
      final text = _ensureText(e);
      removeApChildren(text, 'FontRange');
      for (final r in t.fontRanges) {
        final el = newAp('FontRange');
        _applyFont(el, r.font, FontSpec());
        el.setAttribute('From', '${r.from}');
        el.setAttribute('To', '${r.to}');
        insertOrdered(text, el, textChildOrder);
      }
    }
    if (t.notesXhtml != o.notesXhtml) _patchNotes(e, t.notesXhtml);
    if (!hyperlinkEquals(t.hyperlink, o.hyperlink)) {
      final link = t.hyperlink;
      if (link == null) {
        removeApChildren(e, 'Hyperlink');
      } else {
        final h = ensureApChild(e, 'Hyperlink', topicChildOrder);
        h.setAttribute('Url', link.url);
        h.setAttribute('Absolute', formatMmBool(link.absolute));
      }
    }
    if (!attachmentsEqual(t.attachments, o.attachments)) {
      _patchAttachments(e, t.attachments);
    }
    if (!imageEquals(t.image, o.image)) _patchImage(e, t.image);
    if (t.imagePosition != o.imagePosition) {
      _patchImagePosition(e, t.imagePosition);
    }
    if (!listEquals(t.icons, o.icons)) {
      patchTopicIcons(e, t.icons, isMmapStockIcon);
    }
    if (!commentsEqual(t.comments, o.comments)) patchComments(e, t.comments);
    if (!listEquals(t.tags, o.tags)) _patchTags(e, t.tags);
    if (!taskEquals(t.task, o.task)) _patchTask(e, t.task, o.task);
    if (!propertiesEqual(t.properties, o.properties)) {
      _patchProperties(e, t.properties);
    }
    if (!listEquals(t.formulas, o.formulas)) _patchFormulas(e, t.formulas);
    if (!smartFillEquals(t.smartFill, o.smartFill)) {
      _patchSmartFill(e, t.smartFill);
    }
    if (t.fillColor != o.fillColor || t.lineColor != o.lineColor) {
      if (t.fillColor == null && t.lineColor == null) {
        removeApChildren(e, 'Color');
      } else {
        final c = ensureApChild(e, 'Color', topicChildOrder);
        if (t.fillColor != o.fillColor) {
          c.setAttribute('FillColor',
              t.fillColor == null ? null : formatMmColor(t.fillColor!));
        }
        if (t.lineColor != o.lineColor) {
          c.setAttribute('LineColor',
              t.lineColor == null ? null : formatMmColor(t.lineColor!));
        }
      }
    }
    if (t.shape != o.shape) _patchShape(e, t.shape, _shapeElementOf(t));
    if (t.layout != o.layout) _patchLayout(e, t.layout);
    if (t.collapsed != o.collapsed) {
      var group = MmapReader.topicViewGroup(e);
      if (group == null) {
        group = newAp('TopicViewGroup', {'ViewIndex': '0'});
        insertOrdered(e, group, topicChildOrder);
      }
      final c = ensureApChild(group, 'Collapsed', topicViewGroupChildOrder,
          create: () => newAp('Collapsed', {'Collapsed': 'false', 'Dirty': dirtyTrue}));
      c.setAttribute('Collapsed', formatMmBool(t.collapsed));
    }
    if (t.hidden != o.hidden || t.faded != o.faded) {
      // Filterzustand wie in der Referenz (`ap:Visibility` im TopicViewGroup).
      var group = MmapReader.topicViewGroup(e);
      if (group == null) {
        group = newAp('TopicViewGroup', {'ViewIndex': '0'});
        insertOrdered(e, group, topicChildOrder);
      }
      final v = ensureApChild(group, 'Visibility', topicViewGroupChildOrder,
          create: () => newAp('Visibility', {
                'Dirty': dirtyTrue,
                'Hidden': 'false',
                'Faded': 'false',
                'Condensed': 'false',
              }));
      v.setAttribute('Hidden', formatMmBool(t.hidden));
      v.setAttribute('Faded', formatMmBool(t.faded));
    }
    if (t.offsetX != o.offsetX || t.offsetY != o.offsetY) {
      if (t.offsetX == null && t.offsetY == null) {
        removeApChildren(e, 'Offset');
      } else {
        final off = ensureApChild(e, 'Offset', topicChildOrder);
        off.setAttribute('CX', formatMmFloat(t.offsetX ?? 0));
        off.setAttribute('CY', formatMmFloat(t.offsetY ?? 0));
      }
    }
    if (t.offsetPinned != o.offsetPinned) {
      final off = apChild(e, 'Offset');
      // Wie die Referenz: OffsetPriority="0" = frei positioniert.
      off?.setAttribute('OffsetPriority', t.offsetPinned ? '0' : null);
    }
    patchNumbering(e, t.numbering, o.numbering);
    patchTopicFormat(e, t, o);
    patchTopicViews(e, t, o);
    patchInputFields(e, t, o);
  }

  /// Setzt nur die Font-Attribute, die sich gegenüber [old] geändert haben.
  void _applyFont(XmlElement el, FontSpec f, FontSpec old) {
    void set(String name, Object? value, Object? oldValue, String Function() fmt) {
      if (value == oldValue && el.getAttribute(name) != null) return;
      if (value == oldValue && value == null) return;
      el.setAttribute(name, value == null ? null : fmt());
    }

    set('Color', f.color, old.color, () => formatMmColor(f.color!));
    set('Size', f.size, old.size, () => formatMmFloat(f.size!));
    set('Name', f.family, old.family, () => f.family!);
    set('Bold', f.bold, old.bold, () => formatMmBool(f.bold!));
    set('Italic', f.italic, old.italic, () => formatMmBool(f.italic!));
    set('Underline', f.underline, old.underline,
        () => formatMmBool(f.underline!));
    set('Strikethrough', f.strikethrough, old.strikethrough,
        () => formatMmBool(f.strikethrough!));
  }

  void _patchNotes(XmlElement e, String? xhtml) {
    if (xhtml == null) {
      final group = apChild(e, 'NotesGroup');
      if (group == null) return;
      removeApChildren(group, 'NotesXhtmlData');
      if (!hasChildElements(group)) removeApChildren(e, 'NotesGroup');
      return;
    }
    final group = ensureApChild(e, 'NotesGroup', topicChildOrder,
        create: () => newAp('NotesGroup'));
    final data = ensureApChild(group, 'NotesXhtmlData', notesGroupChildOrder);
    data.children
      ..clear()
      ..addAll(_parseNotes(xhtml));
    data.isSelfClosing = false;
    data.setAttribute('PreviewPlainText', notesPreviewText(xhtml));
  }

  List<XmlNode> _parseNotes(String xhtml) {
    var source = xhtml.trim();
    if (!source.startsWith('<')) {
      source = notesFromPlainText(xhtml);
    } else if (!source.startsWith('<html')) {
      source = '<html xmlns="$xhtmlNs">$source</html>';
    }
    try {
      return XmlDocumentFragment.parse(source)
          .children
          .map((n) => n.copy())
          .toList();
    } on XmlException {
      return XmlDocumentFragment.parse(notesFromPlainText(xhtml))
          .children
          .map((n) => n.copy())
          .toList();
    }
  }

  void _patchAttachments(XmlElement e, List<Attachment> attachments) {
    final group = apChild(e, 'AttachmentGroup');
    if (attachments.isEmpty) {
      if (group == null) return;
      removeApChildren(group, 'AttachmentData');
      if (!hasChildElements(group)) removeApChildren(e, 'AttachmentGroup');
      return;
    }
    final g = group ??
        ensureApChild(e, 'AttachmentGroup', topicChildOrder,
            create: () => newAp('AttachmentGroup'));
    removeApChildren(g, 'AttachmentData');
    for (var i = 0; i < attachments.length; i++) {
      final a = attachments[i];
      final XmlElement el;
      if (a.source is XmlElement) {
        el = (a.source as XmlElement).copy();
        el.setAttribute('FileName', a.name);
        _setCorUri(el, _binUri(a.binId));
      } else {
        el = newAp('AttachmentData', {
          'Dirty': dirtyTrue,
          'Index': '$i',
          'FileName': a.name,
          'AttachmentId': newMmapId(),
        })
          ..children.add(newCorUri(_binUri(a.binId)));
      }
      g.children.insert(i, el);
    }
  }

  /// Ersetzt den Inhalt von `cor:Uri` (bzw. `cor:Base64`) unter [parent].
  void _setCorUri(XmlElement parent, String uri) {
    if (corUriText(parent) == uri) return;
    parent.children.removeWhere((c) =>
        c is XmlElement &&
        c.name.namespaceUri == corNs &&
        (c.name.local == 'Uri' || c.name.local == 'Base64'));
    parent.children.add(newCorUri(uri));
  }

  void _patchImage(XmlElement e, TopicImage? image) {
    if (image == null) {
      removeApChildren(e, 'OneImage');
      return;
    }
    final one = ensureApChild(e, 'OneImage', topicChildOrder,
        create: () => newAp('OneImage'));
    final XmlElement img;
    if (image.source is XmlElement) {
      img = (image.source as XmlElement).copy();
    } else {
      img = newAp('Image', {'Dirty': dirtyTrue, 'OId': newMmapId(), 'Gen': bitsetZero});
      img.children.add(newAp('ImageData', {
        'ImageType': '${kUrn}PngImage',
        'Dirty': dirtyTrue,
        'CustomImageType': '',
      }));
    }
    final data = ensureApChild(img, 'ImageData',
        ['ImageViewGroup', 'ImageData', 'ImageSize', 'AlternateImageData'],
        create: () => newAp('ImageData',
            {'ImageType': '${kUrn}PngImage', 'Dirty': dirtyTrue}));
    _setCorUri(data, _binUri(image.binId));
    if (image.width == null && image.height == null) {
      removeApChildren(img, 'ImageSize');
    } else {
      final size = ensureApChild(img, 'ImageSize',
          ['ImageViewGroup', 'ImageData', 'ImageSize', 'AlternateImageData']);
      size.setAttribute(
          'Width', image.width == null ? null : formatMmFloat(image.width!));
      size.setAttribute(
          'Height', image.height == null ? null : formatMmFloat(image.height!));
    }
    one.children
      ..removeWhere((c) => isAp(c, 'Image'))
      ..add(img);
  }

  /// Bildlage in `ap:TopicLayout` (andere Attribute bleiben erhalten).
  void _patchImagePosition(XmlElement e, ImagePosition? position) {
    var el = apChild(e, 'TopicLayout');
    if (position == null) {
      if (el == null) return;
      el.removeAttribute('TopicTextAndImagePosition');
      if (!hasOtherAttributes(el, const {'Dirty'})) {
        removeApChildren(e, 'TopicLayout');
      }
      return;
    }
    el ??= ensureApChild(e, 'TopicLayout', topicChildOrder,
        create: () => newAp('TopicLayout', {'Dirty': dirtyTrue}));
    el.setAttribute('TopicTextAndImagePosition', urnForImagePosition(position));
  }

  void _patchTags(XmlElement e, List<String> tags) {
    final labels = apChild(e, 'TextLabels');
    if (tags.isEmpty) {
      removeApChildren(e, 'TextLabels');
      return;
    }
    final setIds = <String, String?>{
      for (final l in apChildren(labels, 'TextLabel'))
        l.getAttribute('TextLabelName') ?? '': l.getAttribute('SetId'),
    };
    final el = labels ?? ensureApChild(e, 'TextLabels', topicChildOrder);
    removeApChildren(el, 'TextLabel');
    for (final tag in tags) {
      final setId = setIds[tag];
      el.children.add(newAp('TextLabel', {
        'TextLabelName': tag,
        'SetId': ?setId,
      }));
    }
  }

  static const _taskFlagAttributes = {
    'Dirty',
    'TaskPriorityReadOnly',
    'DurationReadOnly',
    'StartDateReadOnly',
    'DeadlineDateReadOnly',
    'TaskPercentageReadOnly',
    'ResourcesReadOnly',
    'MilestoneReadOnly',
    'EffortReadOnly',
    'DurationUnit',
    'EffortUnit',
  };

  /// Schreibgeschützte Felder aufgerollter Zweige (Referenz 17).
  static const _rollupReadOnly = [
    'DurationReadOnly',
    'StartDateReadOnly',
    'DeadlineDateReadOnly',
    'TaskPercentageReadOnly',
    'MilestoneReadOnly',
    'EffortReadOnly',
  ];

  void _patchTask(XmlElement e, TaskInfo t, TaskInfo o) {
    var el = apChild(e, 'Task');
    if (el == null) {
      if (t.isEmpty) return;
      el = newAp('Task', {
        if (t.percentage != null) 'TaskPercentage': '${t.percentage}',
        'Dirty': dirtyTrue,
        for (final f in _taskFlagAttributes)
          if (f.endsWith('ReadOnly')) f: 'false',
      });
      insertOrdered(e, el, topicChildOrder);
    }
    if (t.percentage != o.percentage) {
      el.setAttribute('TaskPercentage', t.percentage?.toString());
    }
    if (t.priority != o.priority) {
      el.setAttribute('TaskPriority',
          t.priority == null ? null : '${kUrn}Prio${t.priority}');
    }
    if (t.startDate != o.startDate) {
      el.setAttribute(
          'StartDate', t.startDate == null ? null : formatMmDate(t.startDate!));
    }
    if (t.dueDate != o.dueDate) {
      el.setAttribute(
          'DeadlineDate', t.dueDate == null ? null : formatMmDate(t.dueDate!));
    }
    // Die Referenz rechnet Fällig = Start + Dauer: bei geänderter Aufgabe die
    // Dauer passend zu den Terminen schreiben (sonst verschiebt die Referenz
    // das Fälligkeitsdatum beim Öffnen).
    final changed =
        t.startDate != o.startDate ||
        t.dueDate != o.dueDate ||
        t.durationMinutes != o.durationMinutes;
    final duration = changed
        ? consistentDurationMinutes(t, _map.workCalendar)
        : t.durationMinutes;
    if (duration != o.durationMinutes) {
      el.removeAttribute('DurationHours');
      el.setAttribute('DurationMinutes', duration?.toString());
    }
    if (t.effortMinutes != o.effortMinutes) {
      el.setAttribute('EffortMinutes', t.effortMinutes?.toString());
    }
    if (!listEquals(t.resources, o.resources)) {
      el.setAttribute(
          'Resources', t.resources.isEmpty ? null : t.resources.join('; '));
    }
    // Belastung je Ressource parallel zu `Resources` (Referenz:
    // `ResourcesLoad="100,50"`); alles 100 % = ohne Attribut.
    if (!listEquals(t.resources, o.resources) ||
        !listEquals(
          [for (final r in t.resources) t.loadOf(r)],
          [for (final r in t.resources) o.loadOf(r)],
        )) {
      final loads = [for (final r in t.resources) t.loadOf(r)];
      el.setAttribute(
        'ResourcesLoad',
        loads.every((v) => v == 100) ? null : loads.join(','),
      );
    }
    if (t.milestone != o.milestone) {
      el.setAttribute('Milestone', t.milestone ? 'true' : null);
    }
    if (t.computed != o.computed) _patchComputed(el, t);
    if (t.isEmpty && !hasOtherAttributes(el, _taskFlagAttributes)) {
      removeApChildren(e, 'Task');
    }
  }

  /// Aufgerollte Werte schreibt die Referenz schreibgeschützt und in Minuten
  /// (`DurationUnit`/`EffortUnit` = Minute); Priorität und Ressourcen bleiben
  /// bearbeitbar.
  void _patchComputed(XmlElement el, TaskInfo t) {
    final ro = formatMmBool(t.computed);
    for (final f in _rollupReadOnly) {
      el.setAttribute(f, ro);
    }
    if (t.computed) {
      el.setAttribute('DurationUnit', '${kUrn}Minute');
      if (t.effortMinutes != null) {
        el.setAttribute('EffortUnit', '${kUrn}Minute');
      }
    }
  }

  void _patchProperties(XmlElement e, List<CustomProperty> props) {
    final group = apChild(e, 'BusinessDataGroup');
    final data = apChild(group, 'CustomPropertiesBusinessData');
    final list = apChild(data, 'CustomPropertyGroup');
    final existing = <String, XmlElement>{
      for (final p in apChildren(list, 'CustomProperty'))
        p.getAttribute('CustomPropertyName') ?? '': p,
    };
    if (props.isEmpty) {
      if (group == null) return;
      removeApChildren(group, 'CustomPropertiesBusinessData');
      group.children.removeWhere((c) =>
          isAp(c, 'BusinessData') &&
          (c as XmlElement).getAttribute('BusinessDataType') ==
              '${kUrn}CustomProperties');
      if (!hasChildElements(group)) removeApChildren(e, 'BusinessDataGroup');
      return;
    }
    final g = group ??
        ensureApChild(e, 'BusinessDataGroup', topicChildOrder,
            create: () => newAp('BusinessDataGroup'));
    if (apChild(g, 'BusinessData') == null) {
      insertOrdered(
        g,
        newAp('BusinessData', {
          'BusinessDataType': '${kUrn}CustomProperties',
          'Uri':
              customPropertiesUri,
          'Dirty': dirtyTrue,
        }),
        businessDataGroupChildOrder,
      );
    }
    final d = data ??
        ensureApChild(g, 'CustomPropertiesBusinessData',
            businessDataGroupChildOrder);
    final l = list ??
        ensureApChild(d, 'CustomPropertyGroup', const ['CustomPropertyGroup'],
            create: () => newAp('CustomPropertyGroup'));
    removeApChildren(l, 'CustomProperty');
    for (var i = 0; i < props.length; i++) {
      final p = props[i];
      final old = existing[p.name];
      final XmlElement el;
      if (old != null) {
        el = old.copy();
        final was = MmapReader.readProperty(old);
        final value = apChild(el, 'CustomPropertyValue');
        final n = double.tryParse(p.value.replaceAll(',', '.'));
        if (was.type == p.type &&
            (p.type == 'number' || p.type == 'currency') &&
            value != null &&
            n != null) {
          // Nur die Zahl ändern: Währungs-/Zahlformat der Datei bleibt.
          if (was.value != p.value) {
            value.setAttribute('Number', formatMmFloat(n));
          }
        } else if (was.value != p.value || was.type != p.type) {
          el.children.removeWhere((c) => isAp(c, 'CustomPropertyValue'));
          el.children.insert(0, _propertyValue(p));
        }
      } else {
        el = newAp('CustomProperty', {
          'ReadOnly': 'false',
          'CustomPropertyUri': 'urn:uuid:${newGuidString()}',
          'CustomPropertyName': p.name,
          'Basic': 'true',
          'Calculated': 'false',
          'IsFormulaTarget': 'false',
        })
          ..children.add(_propertyValue(p));
      }
      l.children.insert(i, el);
    }
  }

  /// Formeln (`ap:TopicFormulas`) und die Kennzeichnung ihrer Ziel-
  /// Eigenschaften (`IsFormulaTarget`, `ReadOnly`) wie Referenz 17.
  /// Smart Fill (`ap:ConditionalRules`) wie Referenz 17 schreibt.
  void _patchSmartFill(XmlElement e, List<SmartFillRule> rules) {
    removeApChildren(e, 'ConditionalRules');
    if (rules.isEmpty) return;
    insertOrdered(
      e,
      newAp('ConditionalRules', {'Dirty': dirtyTrue})
        ..children.addAll([
          for (final r in rules)
            newAp('ConditionalRule', {
              'FormulaText': r.formulaText,
              'FormulaVersion': '2',
              'TargetTopicFillColor': formatMmColor(r.color),
            }),
        ]),
      topicChildOrder,
    );
  }

  void _patchFormulas(XmlElement e, List<String> formulas) {
    if (formulas.isEmpty) {
      removeApChildren(e, 'TopicFormulas');
    } else {
      final group = ensureApChild(e, 'TopicFormulas', topicChildOrder,
          create: () => newAp('TopicFormulas', {'Dirty': dirtyTrue}));
      removeApChildren(group, 'Formula');
      for (final f in formulas) {
        group.children.add(
            newAp('Formula', {'FormulaText': f, 'FormulaVersion': '2'}));
      }
    }
    final targets = {
      for (final f in formulas)
        if (RegExp(r'^\s*\[([^\]]+)\]\s*=').firstMatch(f) case final m?)
          m.group(1)!.trim(),
    };
    final list = apPath(e, [
      'BusinessDataGroup',
      'CustomPropertiesBusinessData',
      'CustomPropertyGroup',
    ]);
    for (final p in apChildren(list, 'CustomProperty')) {
      final target = targets.contains(p.getAttribute('CustomPropertyName'));
      if ((p.getAttribute('IsFormulaTarget') == 'true') != target) {
        p.setAttribute('IsFormulaTarget', formatMmBool(target));
        p.setAttribute('ReadOnly', formatMmBool(target));
      }
    }
  }

  XmlElement _propertyValue(CustomProperty p) {
    switch (p.type) {
      case 'number':
      case 'currency':
        final n = double.tryParse(p.value.replaceAll(',', '.'));
        return newAp('CustomPropertyValue', {
          if (n != null) 'Number': formatMmFloat(n),
          'Type': '${kUrn}Number',
          'Format': p.type == 'currency' ? '${kUrn}Currency' : '${kUrn}Real',
        });
      case 'date':
        final d = DateTime.tryParse(p.value);
        return newAp('CustomPropertyValue', {
          if (d != null) 'DateTime': formatMmDate(d),
          'Type': '${kUrn}DateTime',
          'Format': '${kUrn}Date',
        });
      case 'boolean':
        return newAp('CustomPropertyValue', {
          'Integer': p.value == 'true' ? '1' : '0',
          'Type': '${kUrn}Integer',
          'Format': '${kUrn}Boolean',
        });
      default:
        return newAp('CustomPropertyValue', {
          'Text': p.value,
          'Type': '${kUrn}Text',
          'Format': '${kUrn}Text',
        })
          ..children.add(newAp('TextFormat', {'MaximumLength': '4294967295'}));
    }
  }

  /// Freie Anmerkungen und Anmerkungen tragen ihre Form in
  /// `LabelFloatingTopicShape` bzw. `CalloutFloatingTopicShape` (Referenz).
  late final Set<Topic> _floating = Set.identity()..addAll(_map.floatingTopics);
  late final Set<Topic> _callouts = Set.identity()
    ..addAll([for (final t in _map.allTopics) ...t.callouts]);

  String _shapeElementOf(Topic t) => _floating.contains(t)
      ? 'LabelFloatingTopicShape'
      : _callouts.contains(t)
          ? 'CalloutFloatingTopicShape'
          : 'SubTopicShape';

  void _patchShape(XmlElement e, TopicShape shape, String local) {
    // Vorhandene Formangabe der Datei hat Vorrang (auch bei SubTopicShape an
    // einer freien Anmerkung).
    for (final l in const [
      'SubTopicShape',
      'LabelFloatingTopicShape',
      'CalloutFloatingTopicShape',
    ]) {
      if (apChild(e, l) != null) {
        local = l;
        break;
      }
    }
    final urn = local == 'CalloutFloatingTopicShape'
        ? urnForCalloutShape(shape)
        : urnForShape(shape);
    var el = apChild(e, local);
    if (urn == null) {
      if (el == null) return;
      el.removeAttribute(local);
      el.removeAttribute('Vertical$local');
      if (!hasOtherAttributes(el, const {'Dirty'})) {
        removeApChildren(e, local);
      }
      return;
    }
    el ??= ensureApChild(e, local, topicChildOrder);
    el.setAttribute(local, urn);
    if (el.getAttribute('Vertical$local') != null) {
      el.setAttribute('Vertical$local', urn);
    }
  }

  void _patchLayout(XmlElement e, TopicLayout layout) {
    final values = layoutAttributeValues(layout);
    var el = apChild(e, 'SubTopicsShape');
    if (el == null) {
      if (values.isEmpty) return;
      el = ensureApChild(e, 'SubTopicsShape', topicChildOrder);
    }
    for (final a in layoutAttributes) {
      el.setAttribute(a, values[a]);
    }
    if (!hasOtherAttributes(el, const {'Dirty'})) {
      removeApChildren(e, 'SubTopicsShape');
    }
  }

  // -------------------------------------------------------------------------
  // Umrandungen und Beziehungen
  // -------------------------------------------------------------------------

  XmlElement _buildBoundary(Boundary b) {
    var src = b.source is XmlElement ? b.source as XmlElement : null;
    if (src != null && isAp(src, 'Boundary')) {
      src = newAp('OneBoundary', {'Dirty': dirtyTrue})..children.add(src.copy());
    }
    final orig = src != null ? MmapReader.readBoundary(src, b.topicId) : null;
    final XmlElement one;
    if (src != null) {
      one = src.copy();
    } else {
      var id = b.id ?? '';
      if (!isValidOId(id) || _usedIds.contains(id)) id = newMmapId();
      _usedIds.add(id);
      one = newAp('OneBoundary', {'Dirty': dirtyTrue})
        ..children.add(
          newAp('Boundary', {'Dirty': dirtyTrue, 'OId': id, 'Gen': bitsetZero})
            ..children.add(newAp('BoundaryViewGroup', {'ViewIndex': '0'})),
        );
    }
    final boundary = apChild(one, 'Boundary')!;
    patchBoundaryDetails(boundary, b, orig);
    // Zusammenfassung: Unterbaum aus dem Modell (Quelle je Zweig bleibt).
    final summary = b.summary;
    setSummaryTopicElement(
        boundary, summary == null ? null : _buildTopic(summary));
    if (b.fillColor != orig?.fillColor || b.lineColor != orig?.lineColor) {
      final c = ensureApChild(boundary, 'Color', boundaryChildOrder);
      if (b.fillColor != orig?.fillColor) {
        c.setAttribute(
            'FillColor', b.fillColor == null ? null : formatMmColor(b.fillColor!));
      }
      if (b.lineColor != orig?.lineColor) {
        c.setAttribute(
            'LineColor', b.lineColor == null ? null : formatMmColor(b.lineColor!));
      }
      if (!hasOtherAttributes(c, const {'Dirty'})) {
        removeApChildren(boundary, 'Color');
      }
    }
    return one;
  }

  void _writeRelationships(XmlElement out, XmlElement? src) {
    // Endpunkte dürfen alles sein, was eine OId trägt: Zweige, Umrandungen,
    // Zusammenfassungen, Beschriftungen anderer Verbindungen, Zweige in
    // unbekannten Containern. Nur Verbindungen zu Objekten, die es in der
    // Ausgabe nicht mehr gibt (gelöscht), fallen weg - sonst verwirren sie
    // die Referenz.
    Set<String> oids(Iterable<XmlElement> roots) => {
          for (final r in roots)
            for (final e in [r, ...r.descendantElements])
              if (e.getAttribute('OId') case final id? when id.isNotEmpty) id,
        };
    final inMap = oids([out]);
    var rels = [
      for (final r in _map.relationships)
        (
          _buildRelationship(r, _idRemap[r.fromId] ?? r.fromId,
              _idRemap[r.toId] ?? r.toId),
          _idRemap[r.fromId] ?? r.fromId,
          _idRemap[r.toId] ?? r.toId,
        ),
    ];
    // Bis nichts mehr wegfällt: fällt eine Verbindung weg, verschwindet
    // auch ihre Beschriftung als möglicher Endpunkt.
    while (true) {
      final present = {...inMap, ...oids([for (final r in rels) r.$1])};
      final kept = [
        for (final r in rels)
          if (present.contains(r.$2) && present.contains(r.$3)) r,
      ];
      if (kept.length == rels.length) break;
      rels = kept;
    }
    // Unbekannte Kinder des Containers (neuere Versionen) bleiben stehen;
    // die Verbindungen kommen an die Stelle der ersten alten.
    final children = <XmlNode>[];
    var placed = false;
    for (final c in src?.children ?? const <XmlNode>[]) {
      if (isAp(c, 'Relationship')) {
        if (!placed) children.addAll([for (final r in rels) r.$1]);
        placed = true;
      } else if (c is! XmlText || c.value.trim().isNotEmpty) {
        children.add(c.copy());
      }
    }
    if (!placed) children.addAll([for (final r in rels) r.$1]);
    if (!children.any((c) => c is XmlElement)) return;
    final container = XmlElement(
      src?.name ??
          XmlName.parts('Relationships', prefix: 'ap', namespaceUri: apNs),
      src?.attributes.map((a) => a.copy()) ?? const [],
      children,
      false,
    );
    insertOrdered(out, container, mapChildOrder);
  }

  XmlElement _buildRelationship(Relationship r, String from, String to) {
    final src = r.source is XmlElement ? r.source as XmlElement : null;
    final orig = src != null ? MmapReader.readRelationship(src) : null;
    final XmlElement el;
    if (src != null) {
      el = src.copy();
    } else {
      el = newAp('Relationship', {'Dirty': dirtyTrue, 'OId': '', 'Gen': bitsetZero});
      el.children.add(newAp('RelationshipViewGroup', {'ViewIndex': '0'}));
      el.children.add(newAp('AutoRoute', {'Dirty': dirtyTrue, 'AutoRouting': 'true'}));
    }
    var id = r.id;
    if (!isValidOId(id) || _usedIds.contains(id)) id = newMmapId();
    _usedIds.add(id);
    el.setAttribute('OId', id);
    _setConnection(el, '0', from);
    _setConnection(el, '1', to);
    patchRelationshipDetails(el, r, orig);

    if (r.label != (orig?.label ?? '')) {
      if (r.label.isEmpty) {
        removeApChildren(el, 'FloatingTopics');
      } else {
        final topic = apPath(el, ['FloatingTopics', 'Topic']);
        if (topic != null) {
          _ensureText(topic).setAttribute('PlainText', r.label);
        } else {
          final oid = newMmapId();
          _usedIds.add(oid);
          final ft = ensureApChild(el, 'FloatingTopics', relationshipChildOrder,
              create: () => newAp('FloatingTopics'));
          ft.children.add(_newTopicElement(oid, r.label));
        }
      }
    }
    if (r.color != orig?.color) {
      if (r.color == null) {
        apChild(el, 'Color')?.removeAttribute('LineColor');
        final c = apChild(el, 'Color');
        if (c != null && !hasOtherAttributes(c, const {'Dirty'})) {
          removeApChildren(el, 'Color');
        }
      } else {
        ensureApChild(el, 'Color', relationshipChildOrder)
            .setAttribute('LineColor', formatMmColor(r.color!));
      }
    }
    return el;
  }

  void _setConnection(XmlElement rel, String index, String oid) {
    XmlElement? group;
    for (final g in apChildren(rel, 'ConnectionGroup')) {
      if (g.getAttribute('Index') == index) group = g;
    }
    if (group == null) {
      group = newAp('ConnectionGroup', {'Index': index})
        ..children.add(newAp('Connection', {'Dirty': dirtyTrue}));
      // ConnectionGroup 1 nach ConnectionGroup 0.
      final groups = apChildren(rel, 'ConnectionGroup').toList();
      if (groups.isEmpty) {
        insertOrdered(rel, group, relationshipChildOrder);
      } else {
        final last = groups.last;
        rel.children.insert(rel.children.indexOf(last) + 1, group);
      }
    }
    final conn = ensureApChild(group, 'Connection', const ['Connection', 'ConnectionStyle']);
    final ref = ensureApChild(conn, 'ObjectReference', const ['ObjectReference'],
        create: () => newAp('ObjectReference', {'OIdRef': oid}));
    if (ref.getAttribute('OIdRef') != oid) ref.setAttribute('OIdRef', oid);
  }

  // -------------------------------------------------------------------------
  // Map-Ebene
  // -------------------------------------------------------------------------

  void _writeDocumentGroup(XmlElement out) {
    final dg = ensureApChild(out, 'DocumentGroup', mapChildOrder,
        create: () => newAp('DocumentGroup'));
    final orig = MmapReader.readMetadata(dg);
    final m = _map.metadata;
    XmlElement child(String local, [Map<String, String> attrs = const {}]) =>
        ensureApChild(dg, local, documentGroupChildOrder,
            create: () => newAp(local, {'Dirty': dirtyTrue, ...attrs}));

    if (m.title != orig.title) {
      child('Description').setAttribute('Subject', m.title);
    }
    if (m.description != orig.description) {
      child('Description').setAttribute('Comments', m.description);
    }
    if (m.author != orig.author) {
      child('Author', {'UserName': '', 'UserEmail': ''})
          .setAttribute('UserName', m.author ?? '');
    }
    if (m.company != orig.company) {
      child('CreatorCompany').setAttribute('Name', m.company);
    }
    if (m.keywords != orig.keywords) {
      child('Keywords').setAttribute('Keywords', m.keywords);
    }
    final stamps = child('DateTimeStamps');
    if (_isNew && m.created == null) {
      stamps.setAttribute('Created', formatMmDate(_now));
    } else if (m.created != orig.created && m.created != null) {
      stamps.setAttribute('Created', formatMmDate(m.created!));
    }
    stamps.setAttribute('LastModified', formatMmDate(_now));

    // Bearbeiter: neue Maps bekommen den Autor aus dem Ursprungsformat bzw.
    // den Anmeldenamen; gelesene Dateien behalten ihren eingetragenen Namen.
    final user = _isNew
        ? (m.author?.trim().isNotEmpty == true
            ? m.author!.trim()
            : _options.userName)
        : null;
    if (user != null) {
      final who = child('LastModificator', {'UserName': '', 'UserEmail': ''});
      who.setAttribute('UserName', user);
      if (_options.userEmail != null) {
        who.setAttribute('UserEmail', _options.userEmail);
      }
      if (_isNew) {
        child('Creator', {'UserName': '', 'UserEmail': ''})
            .setAttribute('UserName', user);
      }
    }

    // Statistik: Die Referenz zählt je nach Dokumentart leicht anders
    // (z. B. Map-Parts). Deshalb nur um die Differenz zwischen Quelle und
    // Ausgabe korrigieren - unveränderte Maps behalten ihre Werte exakt.
    final stats = apChild(dg, 'Statistics');
    if (stats != null) {
      final src = _isNew ? null : _sourceMapElement;
      final outStats = _MapStats.of(out);
      final srcStats = src == null ? null : _MapStats.ofSource(src);
      void stat(String name, String local) {
        final old = parseMmInt(stats.getAttribute(name));
        if (old == null) return;
        final value = srcStats == null
            ? outStats.count(local)
            : old + outStats.count(local) - srcStats.count(local);
        final clamped = value < 0 ? 0 : value;
        if (clamped != old) stats.setAttribute(name, '$clamped');
      }

      stat('NumberOfTopics', 'Topic');
      stat('NumberOfRelationships', 'Relationship');
      stat('NumberOfBoundaries', 'Boundary');
      stat('NumberOfNotes', 'NotesXhtmlData');
      stat('NumberOfHyperlinks', 'Hyperlink');
      stat('NumberOfPictures', 'OneImage');
      // Wörter: bei geänderten Texten neu zählen wie die Referenz (der alte
      // Wert kann aus einer Vorlage stammen und ist dann falsch).
      final oldWords = parseMmInt(stats.getAttribute('NumberOfWords'));
      if (oldWords != null) {
        final words = outStats.words;
        if (srcStats == null || words != srcStats.words) {
          if (words != oldWords) {
            stats.setAttribute('NumberOfWords', '$words');
          }
        }
      }
    }
  }

  /// Farben der Tags (`ap:TextLabelMarkers`) – nur bei Maps ohne .mmap-Quelle
  /// (aus .areole oder einem anderen Format); gelesene Dateien behalten ihre.
  void _writeTagColors(XmlElement out) {
    if (_map.tagColors.isEmpty) return;
    final group = ensureApChild(out, 'MarkersSetGroup', mapChildOrder,
        create: () => newAp('MarkersSetGroup'));
    if (apChild(group, 'TextLabelMarkers') != null) return;
    final list = newAp('TextLabelMarkers');
    for (final e in _map.tagColors.entries) {
      list.children.add(newAp('TextLabelMarker',
          {'Dirty': dirtyTrue, 'OId': newMmapId(), 'Gen': bitsetZero})
        ..children.add(newAp('Name', {'Dirty': dirtyTrue, 'Name': e.key}))
        ..children.add(newAp('TextLabelColor',
            {'Dirty': dirtyTrue, 'FillColor': formatMmColor(e.value)})));
    }
    insertOrdered(group, list, markersSetGroupChildOrder);
  }

  XmlElement get _sourceMapElement => _map.source is XmlElement
      ? _map.source as XmlElement
      : _package.document.rootElement;

  /// Zugewiesenes Map-Design (.mmas): ganze StyleGroup ersetzen.
  void _replaceStyleGroup(XmlElement out) {
    final o = _map.styleOverride;
    if (o is! XmlElement) return;
    final fresh = o.copy();
    final old = apChild(out, 'StyleGroup');
    if (old != null) {
      out.children[out.children.indexOf(old)] = fresh;
    } else {
      insertOrdered(out, fresh, mapChildOrder);
    }
  }

  void _writeBackground(XmlElement out) {
    if (_map.backgroundImage != null ||
        apPath(out, ['StyleGroup', 'BackgroundImageData']) != null) {
      final sg = ensureApChild(out, 'StyleGroup', mapChildOrder,
          create: () => newAp('StyleGroup'));
      patchBackgroundImage(sg, _map.backgroundImage, _binUri);
    }
    final style = apChild(out, 'StyleGroup');
    final orig = parseMmColor(
        apChild(style, 'BackgroundFill')?.getAttribute('FillColor'));
    if (_map.backgroundColor == orig) return;
    final s = style ??
        ensureApChild(out, 'StyleGroup', mapChildOrder,
            create: () => newAp('StyleGroup'));
    if (_map.backgroundColor == null) {
      apChild(s, 'BackgroundFill')?.removeAttribute('FillColor');
      return;
    }
    ensureApChild(s, 'BackgroundFill', styleGroupChildOrder)
        .setAttribute('FillColor', formatMmColor(_map.backgroundColor!));
  }

  /// Kopierte Themen (Kopieren/Einfügen) bringen Unterobjekte mit gleicher
  /// OId mit (Bild, Umrandung …) - Duplikate bekommen eine neue OId.
  void _dedupeObjectIds(XmlElement out) {
    final seen = <String>{};
    for (final e in out.descendantElements) {
      final id = e.getAttribute('OId');
      if (id == null || id.isEmpty) continue;
      if (seen.add(id)) continue;
      String fresh;
      do {
        fresh = newMmapId();
      } while (seen.contains(fresh));
      seen.add(fresh);
      e.setAttribute('OId', fresh);
    }
  }

  /// Entfernt Auswahl-Verweise auf gelöschte Objekte.
  void _cleanSelection(XmlElement out) {
    final ids = {
      for (final e in out.descendantElements)
        if (e.getAttribute('OId') != null) e.getAttribute('OId')!,
    };
    for (final view in apChildren(out, 'MapViewGroup')) {
      for (final sel in apChildren(view, 'Selection').toList()) {
        sel.children.removeWhere((c) =>
            isAp(c, 'ObjectReference') &&
            !ids.contains((c as XmlElement).getAttribute('OIdRef')));
        if (!hasChildElements(sel)) view.children.remove(sel);
      }
    }
  }

  // -------------------------------------------------------------------------
  // ZIP
  // -------------------------------------------------------------------------

  static final _binRef = RegExp(r'mmarch://(bin/[^<"\s]+)');

  Uint8List _encode(String xml) {
    final referenced = {for (final m in _binRef.allMatches(xml)) m.group(1)!};
    // Eigene Symbole: fehlende `ico/`-Einträge anlegen (wie die Referenz).
    ensureCustomIconEntries(_package, _map.customIcons, xml);
    final originalXml = _package.entry(MmapPackage.documentEntry)?.bytes;
    final wasReferenced = originalXml == null
        ? <String>{}
        : {
            for (final m
                in _binRef.allMatches(utf8.decode(originalXml, allowMalformed: true)))
              m.group(1)!,
          };
    final replacements = <String, Uint8List>{
      MmapPackage.documentEntry: Uint8List.fromList(utf8.encode(xml)),
      if (_options.previewPng != null)
        MmapPackage.previewEntry: _options.previewPng!,
    };
    return _package.encode(
      replacements: replacements,
      keep: (e) {
        if (e.isDirectory || !e.name.startsWith('bin/')) return true;
        if (referenced.contains(e.name)) return true;
        // Verwaiste Bilder/Anhänge und unbenutzte neue Bins fallen weg.
        // Bins, die schon das Original nicht referenziert hat, gehören zu
        // Daten, die Areole nicht kennt - die bleiben.
        if (wasReferenced.contains(e.name)) return false;
        return !_package.addedBins.contains(e.name);
      },
    );
  }
}

/// Zähler eines Map-Elements für `ap:Statistics` aus einem Durchlauf:
/// `ap:`-Elemente je lokalem Namen und Wörter aller Zweigtexte (wie
/// `NumberOfWords` der Referenz).
class _MapStats {
  _MapStats.of(XmlElement root) {
    for (final e in root.descendantElements) {
      if (e.name.namespaceUri != apNs) continue;
      final local = e.name.local;
      _counts[local] = (_counts[local] ?? 0) + 1;
      if (local == 'Text') {
        final p = e.getAttribute('PlainText');
        if (p != null) words += wordCount(p);
      }
    }
  }

  /// Zähler der Quelldatei; die Quelle ist für den Writer unveränderlich
  /// (er kopiert nur aus ihr), daher je Element einmal zählen.
  static _MapStats ofSource(XmlElement source) =>
      _sourceCache[source] ??= _MapStats.of(source);

  static final _sourceCache = Expando<_MapStats>('MmapSourceStats');

  final _counts = <String, int>{};
  var words = 0;

  int count(String local) => _counts[local] ?? 0;
}
