// Markierungsliste (`ap:MarkersSetGroup`) lesen und verlustfrei schreiben.
//
// Lesen: alle bekannten Abschnitte in [MarkerList]. Schreiben: Ist die Liste
// im Modell inhaltlich gleich der aus der Datei gelesenen, bleibt das XML
// unberührt. Sonst wird die Gruppe neu zusammengesetzt - vorhandene Einträge
// (Zuordnung über die `OId`) werden kopiert und nur an geänderten Feldern
// gepatcht, unbekannte Abschnitte (Kategorien, Tags …) unverändert übernommen.

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../stock_icons.dart';
import 'mmap_annotations.dart';
import 'mmap_ids.dart';
import 'mmap_xml.dart';

/// XSD-Reihenfolge der Kinder von `ap:MarkersSetGroup`.
const markersSetGroupChildOrder = [
  'IconMarkersSets',
  'IconMarkersName',
  'IconMarkers',
  'FillColorMarkersName',
  'FillColorMarkers',
  'TextColorMarkersName',
  'TextColorMarkers',
  'TaskPercentageMarkersName',
  'TaskPercentageMarkers',
  'TaskPriorityMarkersName',
  'TaskPriorityMarkers',
  'TaskCategoryMarkersName',
  'TaskCategoryMarkers',
  'TaskResourceMarkersName',
  'TaskResourceMarkers',
  'TextLabelMarkersSets',
  'TextLabelMarkersName',
  'TextLabelMarkers',
];

abstract final class MmapMarkers {
  /// Liest `ap:MarkersSetGroup` (null = nicht vorhanden).
  static MarkerList? read(XmlElement? group) {
    if (group == null) return null;
    String? name(XmlElement? e) => e?.getAttribute('Name');
    String nameOf(XmlElement e) => name(apChild(e, 'Name')) ?? '';

    IconMarkerDef? icon(XmlElement e) {
      // Eigenes Symbol (`ap:CustomIconMarker`): Kennung custom:<Signatur>.
      final custom = apChild(e, 'OneCustomIcon')?.getAttribute('IconSignature');
      final type = custom != null
          ? customIconKey(custom)
          : apChild(e, 'OneStockIcon')?.getAttribute('IconType');
      if (type == null) return null;
      return IconMarkerDef(
        urn: type,
        name: nameOf(e),
        id: e.getAttribute('OId'),
        source: e,
      );
    }

    List<IconMarkerDef> icons(XmlElement? list) => [
      for (final m in apChildren(list, 'IconMarker')) ?icon(m),
    ];

    List<ColorMarkerDef> colors(XmlElement? list, String marker, String attr) {
      final out = <ColorMarkerDef>[];
      for (final m in apChildren(list, marker)) {
        final c = parseMmColor(apChild(m, attr)?.getAttribute(attr));
        if (c == null) continue;
        out.add(
          ColorMarkerDef(
            color: c,
            name: nameOf(m),
            id: m.getAttribute('OId'),
            source: m,
          ),
        );
      }
      return out;
    }

    final progress = <ValueMarkerDef>[];
    for (final m in apChildren(
      apChild(group, 'TaskPercentageMarkers'),
      'TaskPercentageMarker',
    )) {
      final v = parseMmInt(
        apChild(m, 'TaskPercentage')?.getAttribute('TaskPercentage'),
      );
      if (v == null) continue;
      progress.add(
        ValueMarkerDef(
          value: v,
          name: nameOf(m),
          id: m.getAttribute('OId'),
          source: m,
        ),
      );
    }
    final priorities = <ValueMarkerDef>[];
    for (final m in apChildren(
      apChild(group, 'TaskPriorityMarkers'),
      'TaskPriorityMarker',
    )) {
      final urn = apChild(m, 'TaskPriority')?.getAttribute('TaskPriority');
      final v = urn == null
          ? null
          : int.tryParse(urn.replaceAll(RegExp(r'\D'), ''));
      if (v == null) continue;
      priorities.add(
        ValueMarkerDef(
          value: v,
          name: nameOf(m),
          id: m.getAttribute('OId'),
          source: m,
        ),
      );
    }

    return MarkerList(
      groups: [
        for (final s in apChildren(
          apChild(group, 'IconMarkersSets'),
          'IconMarkersSet',
        ))
          IconMarkerGroup(
            name: nameOf(s),
            markers: icons(apChild(s, 'IconMarkers')),
            exclusive:
                parseMmBool(
                  apChild(
                    s,
                    'IconMarkersSetOptions',
                  )?.getAttribute('MutuallyExclusive'),
                ) ??
                true,
            id: s.getAttribute('OId'),
            source: s,
          ),
      ],
      singleIconsName: name(apChild(group, 'IconMarkersName')),
      singleIcons: icons(apChild(group, 'IconMarkers')),
      fillColorsName: name(apChild(group, 'FillColorMarkersName')),
      fillColors: colors(
        apChild(group, 'FillColorMarkers'),
        'FillColorMarker',
        'FillColor',
      ),
      textColorsName: name(apChild(group, 'TextColorMarkersName')),
      textColors: colors(
        apChild(group, 'TextColorMarkers'),
        'TextColorMarker',
        'TextColor',
      ),
      progressName: name(apChild(group, 'TaskPercentageMarkersName')),
      progress: progress,
      priorityName: name(apChild(group, 'TaskPriorityMarkersName')),
      priorities: priorities,
      resourcesName: name(apChild(group, 'TaskResourceMarkersName')),
      resources: [
        for (final m in apChildren(
          apChild(group, 'TaskResourceMarkers'),
          'TaskResourceMarker',
        ))
          NamedMarkerDef(
            name: nameOf(m),
            id: m.getAttribute('OId'),
            source: m,
            availability: readAvailability(m),
          ),
      ],
      source: group,
    );
  }

  /// Schreibt [list] in das (bereits kopierte) `ap:Map`-Element [map].
  ///
  /// Vergibt fehlende `OId`s direkt im Modell, damit jedes weitere Speichern
  /// dieselben Kennungen schreibt.
  static void write(XmlElement map, MarkerList? list) {
    if (list == null) return;
    _assignIds(list);
    final existing = apChild(map, 'MarkersSetGroup');
    final orig = read(existing);
    if (orig != null && orig.sameAs(list)) return;
    final built = _build(list, existing);
    if (existing != null) {
      final i = map.children.indexOf(existing);
      map.children[i] = built;
    } else {
      insertOrdered(map, built, mapChildOrder);
    }
  }

  static void _assignIds(MarkerList l) {
    for (final g in l.groups) {
      g.id ??= newMmapId();
      for (final m in g.markers) {
        m.id ??= newMmapId();
      }
    }
    for (final m in l.singleIcons) {
      m.id ??= newMmapId();
    }
    for (final m in [...l.fillColors, ...l.textColors]) {
      m.id ??= newMmapId();
    }
    for (final m in [...l.progress, ...l.priorities]) {
      m.id ??= newMmapId();
    }
    for (final m in l.resources) {
      m.id ??= newMmapId();
    }
  }

  /// Verfügbarkeit einer Ressource in Stunden je Woche
  /// (`ap:ResourceAvailability`, andere Einheiten als Woche bleiben unberührt).
  static int? readAvailability(XmlElement resourceMarker) {
    final a = apChild(resourceMarker, 'ResourceAvailability');
    if (a == null) return null;
    final unit = a.getAttribute('AvailabilityUnit') ?? '${kUrn}Week';
    if (unit != '${kUrn}Week') return null;
    return int.tryParse(a.getAttribute('Availability') ?? '') ?? 40;
  }

  /// Schreibt die Verfügbarkeit wie die Referenz:
  /// `<ap:ResourceAvailability AvailabilityUnit="…Week" Dirty="…"
  /// Availability="20" AvailabilityLoad="100"/>` nach `ap:Name`.
  static void _setAvailability(XmlElement e, int? hours) {
    removeApChildren(e, 'ResourceAvailability');
    if (hours == null) return;
    e.children.add(newAp('ResourceAvailability', {
      'AvailabilityUnit': '${kUrn}Week',
      'Dirty': dirtyTrue,
      'Availability': '$hours',
      'AvailabilityLoad': '100',
    }));
  }

  static XmlElement _build(MarkerList l, XmlElement? existing) {
    // Vorhandene Objekte nach OId (auch verschachtelt).
    final byId = <String, XmlElement>{};
    if (existing != null) {
      for (final e in existing.descendantElements) {
        final id = e.getAttribute('OId');
        if (id != null) byId.putIfAbsent(id, () => e);
      }
    }
    final out = existing == null
        ? newAp('MarkersSetGroup')
        : XmlElement(
            existing.name,
            existing.attributes.map((a) => a.copy()),
            const [],
            false,
          );

    XmlElement? keep(String local) => apChild(existing, local)?.copy();

    XmlElement container(String local) {
      final src = apChild(existing, local);
      return src == null
          ? newAp(local)
          : XmlElement(
              src.name,
              src.attributes.map((a) => a.copy()),
              const [],
              false,
            );
    }

    void heading(String local, String? value) {
      if (value == null) return;
      final src = apChild(existing, local);
      final e = src?.copy() ?? newAp(local, {'Dirty': dirtyTrue});
      if (e.getAttribute('Name') != value) e.setAttribute('Name', value);
      out.children.add(e);
    }

    // Symbolgruppen
    if (l.groups.isNotEmpty || apChild(existing, 'IconMarkersSets') != null) {
      final sets = container('IconMarkersSets');
      for (final g in l.groups) {
        sets.children.add(_iconSet(g, byId));
      }
      out.children.add(sets);
    }
    heading('IconMarkersName', l.singleIconsName);
    if (l.singleIcons.isNotEmpty || apChild(existing, 'IconMarkers') != null) {
      final list = container('IconMarkers');
      for (final m in l.singleIcons) {
        final e = _iconMarker(m, byId);
        if (e != null) list.children.add(e);
      }
      out.children.add(list);
    }
    heading('FillColorMarkersName', l.fillColorsName);
    if (l.fillColors.isNotEmpty) {
      final list = container('FillColorMarkers');
      for (final m in l.fillColors) {
        list.children.add(
          _colorMarker(m, 'FillColorMarker', 'FillColor', byId),
        );
      }
      out.children.add(list);
    }
    heading('TextColorMarkersName', l.textColorsName);
    if (l.textColors.isNotEmpty) {
      final list = container('TextColorMarkers');
      for (final m in l.textColors) {
        list.children.add(
          _colorMarker(m, 'TextColorMarker', 'TextColor', byId),
        );
      }
      out.children.add(list);
    }
    heading('TaskPercentageMarkersName', l.progressName);
    if (l.progress.isNotEmpty) {
      final list = container('TaskPercentageMarkers');
      for (final m in l.progress) {
        list.children.add(
          _valueMarker(
            m,
            'TaskPercentageMarker',
            'TaskPercentage',
            '${m.value.clamp(0, 100)}',
            byId,
          ),
        );
      }
      out.children.add(list);
    }
    heading('TaskPriorityMarkersName', l.priorityName);
    if (l.priorities.isNotEmpty) {
      final list = container('TaskPriorityMarkers');
      for (final m in l.priorities) {
        list.children.add(
          _valueMarker(
            m,
            'TaskPriorityMarker',
            'TaskPriority',
            '${kUrn}Prio${m.value.clamp(1, 9)}',
            byId,
          ),
        );
      }
      out.children.add(list);
    }
    for (final local in const [
      'TaskCategoryMarkersName',
      'TaskCategoryMarkers',
    ]) {
      final k = keep(local);
      if (k != null) out.children.add(k);
    }
    heading('TaskResourceMarkersName', l.resourcesName);
    if (l.resources.isNotEmpty) {
      final list = container('TaskResourceMarkers');
      for (final m in l.resources) {
        final src = byId[m.id];
        final e =
            src?.copy() ??
            newAp('TaskResourceMarker', {
              'Dirty': dirtyTrue,
              'OId': m.id!,
              'Gen': bitsetZero,
            });
        _setName(e, m.name);
        if (m.availability != (src == null ? null : readAvailability(src))) {
          _setAvailability(e, m.availability);
        }
        list.children.add(e);
      }
      out.children.add(list);
    }
    for (final local in const [
      'TextLabelMarkersSets',
      'TextLabelMarkersName',
      'TextLabelMarkers',
    ]) {
      final k = keep(local);
      if (k != null) out.children.add(k);
    }
    // Unbekanntes (nicht in der XSD-Liste) ans Ende übernehmen.
    if (existing != null) {
      for (final c in existing.children) {
        if (c is XmlElement &&
            !markersSetGroupChildOrder.contains(c.name.local)) {
          out.children.add(c.copy());
        }
      }
    }
    return out;
  }

  /// Setzt den Namen (`ap:Name Name=…`) als erstes Kind, nur wenn anders.
  static void _setName(XmlElement e, String name) {
    final n = apChild(e, 'Name');
    if (n == null) {
      e.children.insert(0, newAp('Name', {'Dirty': dirtyTrue, 'Name': name}));
    } else if (n.getAttribute('Name') != name) {
      n.setAttribute('Name', name);
    }
  }

  static XmlElement _iconSet(IconMarkerGroup g, Map<String, XmlElement> byId) {
    final src = byId[g.id];
    final e = src == null
        ? newAp('IconMarkersSet', {
            'Dirty': dirtyTrue,
            'OId': g.id!,
            'Gen': bitsetZero,
          })
        : XmlElement(
            src.name,
            src.attributes.map((a) => a.copy()),
            const [],
            false,
          );
    if (src != null) {
      // Alles außer der Symbolliste übernehmen (Name, Optionen, Unbekanntes).
      for (final c in src.children) {
        if (isAp(c, 'IconMarkers')) continue;
        e.children.add(c.copy());
      }
    }
    _setName(e, g.name);
    final list = src != null && apChild(src, 'IconMarkers') != null
        ? XmlElement(
            apChild(src, 'IconMarkers')!.name,
            apChild(src, 'IconMarkers')!.attributes.map((a) => a.copy()),
            const [],
            false,
          )
        : newAp('IconMarkers');
    for (final m in g.markers) {
      final im = _iconMarker(m, byId);
      if (im != null) list.children.add(im);
    }
    insertOrdered(e, list, const [
      'Name',
      'IconMarkers',
      'IconMarkersSetOptions',
    ]);
    final opts = apChild(e, 'IconMarkersSetOptions');
    final current =
        parseMmBool(opts?.getAttribute('MutuallyExclusive')) ?? true;
    if (current != g.exclusive) {
      final o =
          opts ??
          (() {
            final n = newAp('IconMarkersSetOptions', {'Dirty': dirtyTrue});
            insertOrdered(e, n, const [
              'Name',
              'IconMarkers',
              'IconMarkersSetOptions',
            ]);
            return n;
          })();
      o.setAttribute('MutuallyExclusive', formatMmBool(g.exclusive));
    }
    return e;
  }

  static XmlElement? _iconMarker(
    IconMarkerDef m,
    Map<String, XmlElement> byId,
  ) {
    if (isCustomIcon(m.urn)) return _customIconMarker(m, byId);
    // Nur von der XSD erlaubte Stock-Icons (die Referenz lehnt andere ab).
    if (!isMmapStockIcon(m.urn) && m.urn != '${kUrn}Unknown') return null;
    final src = byId[m.id];
    final XmlElement e;
    if (src != null) {
      e = src.copy();
    } else {
      e = XmlElement(
        XmlName.parts('IconMarker', prefix: 'ap', namespaceUri: apNs),
        [
          XmlAttribute(
            XmlName.qualified('xsi:type', namespaceUri: xsiNs),
            'ap:StockIconMarker',
          ),
          XmlAttribute(XmlName.qualified('Dirty'), dirtyTrue),
          XmlAttribute(XmlName.qualified('OId'), m.id!),
          XmlAttribute(XmlName.qualified('Gen'), bitsetZero),
        ],
      );
    }
    _setName(e, m.name);
    final icon = apChild(e, 'OneStockIcon');
    if (icon == null) {
      e.children.add(
        newAp('OneStockIcon', {'IconType': m.urn, 'Dirty': dirtyTrue}),
      );
    } else if (icon.getAttribute('IconType') != m.urn) {
      icon.setAttribute('IconType', m.urn);
    }
    return e;
  }

  /// Eigenes Symbol in der Legende wie die Referenz: `ap:CustomIconMarker`
  /// mit `ap:Name`, `ap:OneCustomIcon` und `ap:CustomIconImageData`.
  static XmlElement _customIconMarker(
    IconMarkerDef m,
    Map<String, XmlElement> byId,
  ) {
    final sig = customIconSignature(m.urn);
    final src = byId[m.id];
    if (src != null &&
        apChild(src, 'OneCustomIcon')?.getAttribute('IconSignature') == sig) {
      final e = src.copy();
      _setName(e, m.name);
      return e;
    }
    final e = XmlElement(
      XmlName.parts('IconMarker', prefix: 'ap', namespaceUri: apNs),
      [
        XmlAttribute(
          XmlName.qualified('xsi:type', namespaceUri: xsiNs),
          'ap:CustomIconMarker',
        ),
        XmlAttribute(XmlName.qualified('Dirty'), dirtyTrue),
        XmlAttribute(XmlName.qualified('OId'), m.id!),
        XmlAttribute(XmlName.qualified('Gen'), bitsetZero),
      ],
    );
    _setName(e, m.name);
    e.children
      ..add(newAp('OneCustomIcon', {'IconSignature': sig, 'Dirty': dirtyTrue}))
      ..add(newCustomIconImageData(sig));
    return e;
  }

  static XmlElement _colorMarker(
    ColorMarkerDef m,
    String local,
    String attr,
    Map<String, XmlElement> byId,
  ) {
    final src = byId[m.id];
    final e =
        src?.copy() ??
        newAp(local, {'Dirty': dirtyTrue, 'OId': m.id!, 'Gen': bitsetZero});
    _setName(e, m.name);
    final value = formatMmColor(m.color);
    final c = apChild(e, attr);
    if (c == null) {
      e.children.add(newAp(attr, {attr: value, 'Dirty': dirtyTrue}));
    } else if (parseMmColor(c.getAttribute(attr)) != m.color) {
      c.setAttribute(attr, value);
    }
    return e;
  }

  static XmlElement _valueMarker(
    ValueMarkerDef m,
    String local,
    String attr,
    String value,
    Map<String, XmlElement> byId,
  ) {
    final src = byId[m.id];
    final e =
        src?.copy() ??
        newAp(local, {'Dirty': dirtyTrue, 'OId': m.id!, 'Gen': bitsetZero});
    _setName(e, m.name);
    final c = apChild(e, attr);
    if (c == null) {
      e.children.add(newAp(attr, {attr: value, 'Dirty': dirtyTrue}));
    } else if (c.getAttribute(attr) != value) {
      c.setAttribute(attr, value);
    }
    return e;
  }
}
