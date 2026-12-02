// Design-Editor wie „Design bearbeiten" der Referenz 17 (Entwurf → Map-Design
// ▾): Standardformat je Ebene (Hauptthema, Hauptzweig, Unterzweig, ab Ebene 3,
// Anmerkung, freie Anmerkung) – Form, Farben, Schrift, Linie zu den
// Unterzweigen – sowie Verbindungen, Umrandungen und Hintergrund. Die Werte
// landen in der `ap:StyleGroup` der Map (klassische Darstellung), die Map
// zeigt jede Änderung sofort, je Änderung ein Undo-Schritt.
//
// Dazu „Zweigstil übernehmen" (Format eines Zweigs wird Standard seiner
// Ebene, Referenz: Zweigformat als Standard speichern) und „Ebene
// zurücksetzen" (alle Zweige der Ebene folgen wieder dem Design).

import 'package:flutter/material.dart';

import '../../canvas/map_design.dart';
import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../export/dialog_frame.dart';
import 'background_dialog.dart';
import '../../design/color_swatches.dart';

/// Ebene/Objektart eines Standardformats (wie die Gruppen der StyleGroup).
enum DesignLevel {
  central('Hauptthema'),
  main('Hauptzweige'),
  sub('Unterzweige'),
  deep('Ab Ebene 3'),
  callout('Anmerkungen'),
  floating('Freie Anmerkungen');

  const DesignLevel(this.label);
  final String label;

  TopicStyleDefaults of(MapStyle s) => switch (this) {
        central => s.central,
        main => s.main,
        sub => s.sub,
        deep => s.deep,
        callout => s.callout,
        floating => s.floating,
      };
}

/// Ebene von [t] in [map] (für „Zweigstil übernehmen/zurücksetzen").
DesignLevel designLevelOf(MindMap map, Topic t) {
  if (t == map.root) return DesignLevel.central;
  for (final f in map.floatingTopics) {
    if (f == t) return DesignLevel.floating;
  }
  for (final x in map.allTopics) {
    if (x.callouts.contains(t)) return DesignLevel.callout;
  }
  var depth = 0;
  Topic? cur = t;
  while (cur != null && cur != map.root) {
    cur = map.parentOf(cur);
    depth++;
    if (cur != null && map.floatingTopics.contains(cur)) {
      return DesignLevel.deep;
    }
  }
  return switch (depth) {
    1 => DesignLevel.main,
    2 => DesignLevel.sub,
    _ => DesignLevel.deep,
  };
}

/// Alle Zweige der Ebene [level].
Iterable<Topic> topicsOfLevel(MindMap map, DesignLevel level) => [
      for (final t in map.allTopics)
        if (designLevelOf(map, t) == level) t,
      if (level == DesignLevel.callout)
        for (final t in map.allTopics) ...t.callouts,
    ];

/// Stellt die Map auf das Design der Datei um (Areole-Designs werden dabei
/// in die StyleGroup übernommen) und liefert deren Format.
MapStyle _ensureFileStyle(MindMap m) {
  final active = MapDesigns.byId(m.designId);
  if (active != null && !active.isClassic) {
    m.style = active.toMapStyle(m.style);
  }
  m.designId = null;
  return m.style ??= MapStyle();
}

/// Ändert das Standardformat einer Ebene (ein Undo-Schritt).
void editLevel(MapDocument doc, DesignLevel level, String label,
    void Function(TopicStyleDefaults d) change) {
  doc.mutate('Design: $label', () {
    change(level.of(_ensureFileStyle(doc.map)));
  });
}

void editMapStyle(
    MapDocument doc, String label, void Function(MapStyle s) change) {
  doc.mutate('Design: $label', () => change(_ensureFileStyle(doc.map)));
}

/// Format des gewählten Zweigs wird Standard seiner Ebene; der Zweig (und
/// alle gewählten derselben Ebene) folgen danach dem Design.
bool takeTopicStyleToLevel(MapDocument doc) {
  final t = doc.primary;
  if (t == null) return false;
  final level = designLevelOf(doc.map, t);
  doc.mutate('Zweigstil übernehmen', () {
    final d = level.of(_ensureFileStyle(doc.map));
    if (t.fillColor != null) d.fillColor = t.fillColor;
    if (t.lineColor != null) d.lineColor = t.lineColor;
    if (t.font.color != null) d.fontColor = t.font.color;
    if (t.font.size != null) d.fontSize = t.font.size;
    if (t.font.family != null) d.fontFamily = t.font.family;
    if (t.font.bold != null) d.bold = t.font.bold;
    if (t.shape != TopicShape.inherit) d.shape = t.shape;
    if (t.branchLine != null) d.branchLine = t.branchLine;
    _clearFormat(t);
  });
  return true;
}

/// Alle Zweige der Ebene von [level] folgen wieder dem Design.
int resetLevelTopics(MapDocument doc, DesignLevel level) {
  final ids = [for (final t in topicsOfLevel(doc.map, level)) t.id];
  if (ids.isEmpty) return 0;
  doc.mutate('Ebene zurücksetzen', () {
    for (final t in topicsOfLevel(doc.map, level)) {
      _clearFormat(t);
    }
  });
  return ids.length;
}

void _clearFormat(Topic t) {
  t
    ..fillColor = null
    ..lineColor = null
    ..shape = TopicShape.inherit
    ..branchLine = null
    ..font.color = null
    ..font.size = null
    ..font.family = null
    ..font.bold = null
    ..font.italic = null;
}

/// Schriften im Editor (Systemschriften wie in der Referenz, Inter gebündelt).
const _families = [
  'Segoe UI',
  'Inter',
  'Arial',
  'Verdana',
  'Calibri',
  'Georgia',
  'Times New Roman',
  'Consolas',
];

const _shapes = <(TopicShape?, String)>[
  (null, 'Standard'),
  (TopicShape.roundedRectangle, 'Abgerundet'),
  (TopicShape.rectangle, 'Rechteck'),
  (TopicShape.capsule, 'Kapsel'),
  (TopicShape.ellipse, 'Oval'),
  (TopicShape.circle, 'Kreis'),
  (TopicShape.hexagon, 'Sechseck'),
  (TopicShape.octagon, 'Achteck'),
  (TopicShape.diamond, 'Raute'),
  (TopicShape.line, 'Linie'),
  (TopicShape.none, 'Ohne'),
];

const branchLineLabels = {
  BranchLineStyle.none: 'Keine Linie',
  BranchLineStyle.straight: 'Gerade',
  BranchLineStyle.arc: 'Bogen',
  BranchLineStyle.curve: 'Kurve',
  BranchLineStyle.elbow: 'Winkelform',
  BranchLineStyle.roundedElbow: 'Abgerundete Winkelform',
  BranchLineStyle.shearedElbow: 'Eckige Winkelform',
  BranchLineStyle.angle: 'Winkel',
};

const _dashLabels = {
  LineDash.solid: 'Durchgezogen',
  LineDash.roundDot: 'Gepunktet',
  LineDash.squareDot: 'Eckig gepunktet',
  LineDash.dash: 'Gestrichelt',
  LineDash.dashDot: 'Strich-Punkt',
  LineDash.longDash: 'Lang gestrichelt',
};

const _boundaryLabels = {
  BoundaryShape.curvedLine: 'Gekrümmte Linien',
  BoundaryShape.lines: 'Linien',
  BoundaryShape.rectangle: 'Rechteck',
  BoundaryShape.curvedRectangle: 'Abgerundetes Rechteck',
  BoundaryShape.waves: 'Wellen',
  BoundaryShape.scallops: 'Bögen',
  BoundaryShape.zigzag: 'Zickzack',
};

Future<void> showDesignEditor(BuildContext context, MapDocument doc,
    {VoidCallback? onSaveDesign}) =>
    showDialog<void>(
      context: context,
      useSafeArea: !isCompact(context),
      builder: (_) => DesignEditor(doc: doc, onSaveDesign: onSaveDesign),
    );

class DesignEditor extends StatefulWidget {
  const DesignEditor({super.key, required this.doc, this.onSaveDesign});
  final MapDocument doc;
  final VoidCallback? onSaveDesign;

  @override
  State<DesignEditor> createState() => _DesignEditorState();
}

class _DesignEditorState extends State<DesignEditor> {
  late DesignLevel _level = widget.doc.primary == null
      ? DesignLevel.main
      : designLevelOf(widget.doc.map, widget.doc.primary!);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final doc = widget.doc;
    return ListenableBuilder(
      listenable: doc,
      builder: (context, _) {
        final active = MapDesigns.byId(doc.map.designId);
        final areoleDesign = active != null && !active.isClassic;
        // Wirksame Werte (Datei über dem Standard der Referenz).
        final eff = classicDesignFor(doc.map.style).layout.topicStyles!;
        final d = _level.of(eff);
        final own = doc.map.style == null ? null : _level.of(doc.map.style!);

        Widget section(String title, Widget child) => Padding(
              padding: const EdgeInsets.only(top: AreoleSpace.l),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.titleSmall),
                  const SizedBox(height: AreoleSpace.s),
                  child,
                ],
              ),
            );
        void edit(String label, void Function(TopicStyleDefaults d) f) =>
            editLevel(doc, _level, label, f);

        return AreoleDialogFrame(
          title: 'Map-Design bearbeiten',
          subtitle: 'Standardformat je Ebene – gilt für alle Zweige ohne '
              'eigenes Format',
          icon: Icons.palette_outlined,
          maxWidth: 640,
          maxHeight: 820,
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(AreoleSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (areoleDesign)
                  Container(
                    margin: const EdgeInsets.only(bottom: AreoleSpace.m),
                    padding: const EdgeInsets.all(AreoleSpace.m),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(AreoleRadius.m),
                    ),
                    child: Text(
                      'Die Map nutzt das Areole-Design „${active.name}". '
                      'Die erste Änderung übernimmt es in das Design der Datei '
                      '(klassische Darstellung wie die Referenz).',
                      style: t.bodySmall,
                    ),
                  ),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final l in DesignLevel.values)
                    ChoiceChip(
                      key: Key('design-level-${l.name}'),
                      label: Text(l.label),
                      selected: _level == l,
                      onSelected: (_) => setState(() => _level = l),
                    ),
                ]),
                section(
                  'Form',
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final (s, label) in _shapes)
                      ChoiceChip(
                        key: Key('design-shape-${s?.name ?? 'std'}'),
                        label: Text(label),
                        selected: (own?.shape) == s,
                        onSelected: (_) =>
                            edit('Form', (d) => d.shape = s),
                      ),
                  ]),
                ),
                section(
                  'Füllfarbe',
                  ColorSwatches(
                    keyPrefix: 'design-fill',
                    colors: kPaleColors + kStrongColors,
                    selected: d.fillColor,
                    nullLabel: 'Ohne Füllung',
                    onPick: (c) =>
                        edit('Füllfarbe', (d) => d.fillColor = c ?? 0x00000000),
                  ),
                ),
                section(
                  'Linienfarbe (Rand und Linie zum Zweig)',
                  ColorSwatches(
                    keyPrefix: 'design-line',
                    colors: kStrongColors,
                    selected: d.lineColor,
                    onPick: (c) => edit('Linienfarbe', (d) => d.lineColor = c),
                  ),
                ),
                section(
                  'Schrift',
                  Wrap(
                    spacing: AreoleSpace.m,
                    runSpacing: AreoleSpace.s,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 200,
                        child: DropdownButtonFormField<String>(
                          key: Key('design-font-${_level.name}-${doc.revision}'),
                          initialValue: _families.contains(d.fontFamily)
                              ? d.fontFamily
                              : null,
                          isDense: true,
                          decoration: const InputDecoration(
                              labelText: 'Schriftart', isDense: true),
                          items: [
                            for (final f in _families)
                              DropdownMenuItem(value: f, child: Text(f)),
                          ],
                          onChanged: (f) =>
                              edit('Schriftart', (d) => d.fontFamily = f),
                        ),
                      ),
                      SizedBox(
                        width: 110,
                        child: DropdownButtonFormField<double>(
                          key: Key('design-size-${_level.name}-${doc.revision}'),
                          initialValue: d.fontSize,
                          isDense: true,
                          decoration: const InputDecoration(
                              labelText: 'Größe', isDense: true),
                          items: [
                            for (final s in const [
                              8.0, 9.0, 10.0, 11.0, 12.0, 14.0, 16.0, 18.0,
                              20.0, 24.0, 28.0,
                            ])
                              DropdownMenuItem(
                                  value: s, child: Text('${s.toInt()} pt')),
                            if (d.fontSize != null &&
                                !const [8.0, 9.0, 10.0, 11.0, 12.0, 14.0, 16.0,
                                  18.0, 20.0, 24.0, 28.0]
                                    .contains(d.fontSize))
                              DropdownMenuItem(
                                  value: d.fontSize,
                                  child: Text('${d.fontSize} pt')),
                          ],
                          onChanged: (s) =>
                              edit('Schriftgröße', (d) => d.fontSize = s),
                        ),
                      ),
                      FilterChip(
                        key: const Key('design-bold'),
                        label: const Text('Fett'),
                        selected: d.bold ?? false,
                        onSelected: (v) => edit('Fett', (d) => d.bold = v),
                      ),
                    ],
                  ),
                ),
                section(
                  'Schriftfarbe',
                  ColorSwatches(
                    keyPrefix: 'design-text',
                    colors: kStrongColors,
                    selected: d.fontColor,
                    onPick: (c) => edit('Schriftfarbe', (d) => d.fontColor = c),
                  ),
                ),
                if (_level.index <= DesignLevel.deep.index)
                  section(
                    'Linie zu den Unterzweigen',
                    DropdownButtonFormField<BranchLineStyle>(
                      key: Key('design-branchline-${_level.name}-${doc.revision}'),
                      initialValue: d.branchLine,
                      isDense: true,
                      decoration: const InputDecoration(isDense: true),
                      items: [
                        for (final e in branchLineLabels.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) =>
                          edit('Linienform', (d) => d.branchLine = v),
                    ),
                  ),
                const Divider(height: AreoleSpace.xl * 2),
                Text('Ganze Map', style: t.titleMedium),
                section(
                  'Verbindungen',
                  Wrap(spacing: AreoleSpace.m, runSpacing: AreoleSpace.s, children: [
                    ColorSwatches(
                      keyPrefix: 'design-rel',
                      colors: kStrongColors.take(10).toList(),
                      selected: eff.relationshipColor,
                      onPick: (c) => editMapStyle(
                          doc, 'Verbindungsfarbe', (s) => s.relationshipColor = c),
                    ),
                    SizedBox(
                      width: 220,
                      child: DropdownButtonFormField<LineDash>(
                        key: Key('design-rel-dash-${_level.name}-${doc.revision}'),
                        initialValue: _dashLabels.containsKey(eff.relationshipDash)
                            ? eff.relationshipDash
                            : null,
                        isDense: true,
                        decoration: const InputDecoration(
                            labelText: 'Strichart', isDense: true),
                        items: [
                          for (final e in _dashLabels.entries)
                            DropdownMenuItem(value: e.key, child: Text(e.value)),
                        ],
                        onChanged: (v) => editMapStyle(
                            doc, 'Strichart', (s) => s.relationshipDash = v),
                      ),
                    ),
                  ]),
                ),
                section(
                  'Umrandungen',
                  SizedBox(
                    width: 260,
                    child: DropdownButtonFormField<BoundaryShape>(
                      key: Key('design-boundary-${_level.name}-${doc.revision}'),
                      initialValue: _boundaryLabels.containsKey(eff.boundaryShape)
                          ? eff.boundaryShape
                          : null,
                      isDense: true,
                      decoration: const InputDecoration(isDense: true),
                      items: [
                        for (final e in _boundaryLabels.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => editMapStyle(
                          doc, 'Umrandung', (s) => s.boundaryShape = v),
                    ),
                  ),
                ),
                const SizedBox(height: AreoleSpace.l),
                Wrap(spacing: AreoleSpace.s, runSpacing: AreoleSpace.s, children: [
                  OutlinedButton.icon(
                    key: const Key('design-background'),
                    onPressed: () => showBackgroundDialog(context, doc),
                    icon: const Icon(Icons.wallpaper_rounded, size: 18),
                    label: const Text('Map-Hintergrund …'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('design-reset-level'),
                    onPressed: () => resetLevelTopics(doc, _level),
                    icon: const Icon(Icons.format_clear_rounded, size: 18),
                    label: Text('${_level.label}: eigene Formate entfernen'),
                  ),
                ]),
              ],
            ),
          ),
          actions: [
            if (widget.onSaveDesign != null)
              TextButton.icon(
                key: const Key('design-save'),
                onPressed: widget.onSaveDesign,
                icon: const Icon(Icons.save_alt_rounded, size: 18),
                label: const Text('Als Map-Design speichern …'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Schließen'),
            ),
          ],
        );
      },
    );
  }
}
