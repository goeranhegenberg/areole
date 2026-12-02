// Seitenleisten-Register „Format" (Referenz: Entwurf-Register + Dialog
// „Zweig formatieren"). Zeigt je nach Auswahl:
//  * Zweig(e): Form, Füll-/Linienfarbe, Linien zu Unterzweigen, Layout,
//    Schrift, Breite, Abstände, Nummerierung, Sortieren, Pinsel, Zurücksetzen
//  * Verbindung: Beschriftung, Farbe, Linienform, Pfeile, Strichart, Breite
//  * Umrandung: Form, Farben, Strichart, Breite
// und immer oben das Map-Design. Auf dem Handy erscheint derselbe Inhalt im
// Bottom-Sheet.

import 'package:flutter/material.dart';

import '../../canvas/canvas_controller.dart';
import '../../design/areole_theme.dart';
import '../../design/color_swatches.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import '../shell/core_commands.dart';
import '../structure/structure_ops.dart';
import 'design_gallery.dart';
import 'format_ops.dart';

/// Gemeinsamer Pinsel aller Maps (Referenz: ein Pinsel pro Sitzung).
final FormatBrush formatBrush = FormatBrush();

class FormatPanel extends StatelessWidget {
  const FormatPanel({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    final doc = ctx.doc;
    final canvas = ctx.canvas;
    if (doc == null || canvas == null || ctx.workspace.showingStart) {
      return _Empty(text: 'Keine Map geöffnet');
    }
    return ListenableBuilder(
      listenable: Listenable.merge([doc, canvas]),
      builder: (context, _) {
        final st = canvas.structure;
        final rel = st.selectedRelationship;
        final bnd = st.selectedBoundary;
        final topics = doc.selectedTopics;
        return ListView(
          key: const Key('format-panel'),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            DesignBadge(
              design: canvas.design,
              onTap: () => showDesignGallery(context, doc),
            ),
            const SizedBox(height: 14),
            if (rel != null)
              ..._relationshipSection(context, doc, canvas, rel)
            else if (bnd != null)
              ..._boundarySection(context, doc, bnd)
            else if (topics.isNotEmpty)
              ..._topicSection(context, doc, canvas, topics)
            else
              _Hint(
                'Zweig, Verbindung oder Umrandung auswählen, um sie zu '
                'formatieren.',
              ),
          ],
        );
      },
    );
  }

  // ------------------------------------------------------------ Zweige

  List<Widget> _topicSection(
    BuildContext context,
    MapDocument doc,
    MapCanvasController canvas,
    List<Topic> topics,
  ) {
    final t = topics.last;
    final isRoot = doc.isRoot(t);
    final box = canvas.layout[t.id];
    T? same<T>(T? Function(Topic) f) {
      final v = f(topics.first);
      return topics.every((x) => f(x) == v) ? v : null;
    }

    final numberOwner = numberingOwner(doc, t);
    final numbering = numberOwner?.numbering;
    return [
      _Title(
        topics.length == 1
            ? (t.text.isEmpty ? '(ohne Text)' : t.text)
            : '${topics.length} Zweige',
        subtitle: topics.length == 1 ? _kindLabel(doc, t) : 'Mehrfachauswahl',
      ),
      _Section(
        title: 'Form',
        child: _Choices<TopicShape>(
          keyPrefix: 'shape',
          selected: same((x) => x.shape),
          options: const [
            (TopicShape.inherit, 'Design', Icons.auto_awesome_outlined),
            (TopicShape.roundedRectangle, 'Abgerundet', Icons.crop_square_rounded),
            (TopicShape.rectangle, 'Rechteck', Icons.crop_din_outlined),
            (TopicShape.capsule, 'Kapsel', Icons.smart_button_outlined),
            (TopicShape.ellipse, 'Oval', Icons.circle_outlined),
            (TopicShape.hexagon, 'Sechseck', Icons.hexagon_outlined),
            (TopicShape.octagon, 'Achteck', Icons.stop_outlined),
            (TopicShape.circle, 'Kreis', Icons.radio_button_unchecked_rounded),
            (TopicShape.diamond, 'Raute (Entscheidung)', Icons.diamond_outlined),
            (TopicShape.data, 'Daten', Icons.input_rounded),
            (TopicShape.database, 'Datenbank', Icons.storage_rounded),
            (TopicShape.predefinedProcess, 'Vordefinierter Vorgang',
                Icons.view_week_outlined),
            (TopicShape.document, 'Dokument', Icons.description_outlined),
            (TopicShape.line, 'Linie', Icons.horizontal_rule_rounded),
            (TopicShape.none, 'Ohne', Icons.text_fields_rounded),
          ],
          onSelect: (s) => setShape(doc, s),
        ),
      ),
      _Section(
        title: 'Füllfarbe',
        child: _Swatches(
          keyPrefix: 'fill',
          colors: kFormatPaleColors + kFormatStrongColors,
          selected: same((x) => x.fillColor),
          onPick: (c) => setFillColor(doc, c),
        ),
      ),
      _Section(
        title: 'Linienfarbe',
        child: _Swatches(
          keyPrefix: 'line',
          colors: kFormatStrongColors,
          selected: same((x) => x.lineColor),
          onPick: (c) => setLineColor(doc, c),
        ),
      ),
      _Section(
        title: 'Linien zu Unterzweigen',
        child: _Choices<BranchLineStyle?>(
          keyPrefix: 'branch',
          selected: same((x) => x.branchLine),
          nullSelectable: true,
          options: const [
            (null, 'Design', Icons.auto_awesome_outlined),
            (BranchLineStyle.curve, 'Kurve', Icons.gesture_rounded),
            (BranchLineStyle.straight, 'Gerade', Icons.trending_flat_rounded),
            (BranchLineStyle.arc, 'Bogen', Icons.turn_right_rounded),
            (BranchLineStyle.roundedElbow, 'Winkel rund', Icons.subdirectory_arrow_right_rounded),
            (BranchLineStyle.elbow, 'Winkel', Icons.keyboard_return_rounded),
            (BranchLineStyle.angle, 'Schräg', Icons.call_split_rounded),
            (BranchLineStyle.none, 'Keine', Icons.block_rounded),
          ],
          onSelect: (s) => setBranchLine(doc, s),
        ),
      ),
      _Section(
        title: isRoot ? 'Layout der Map' : 'Layout der Unterzweige',
        child: _Choices<TopicLayout>(
          keyPrefix: 'layout',
          selected: topics.length == 1 ? effectiveLayout(doc, t) : null,
          options: [
            for (final e in layoutLabels.entries)
              (e.key, e.value, layoutIcons[e.key] ?? Icons.hub_outlined),
          ],
          onSelect: (l) => setLayoutForSelection(doc, l),
        ),
      ),
      _Section(
        title: 'Schrift',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _Stepper(
                  key: const Key('font-size'),
                  value: same((x) => x.font.size),
                  unit: 'pt',
                  placeholder: 'Design',
                  min: 6,
                  max: 72,
                  step: 1,
                  base: _basePt(box?.kind),
                  onChanged: (v) => setFontSize(doc, v),
                ),
                const Spacer(),
                for (final (what, icon, get) in <(FontToggle, IconData, bool? Function(Topic))>[
                  (FontToggle.bold, Icons.format_bold_rounded, (x) => x.font.bold),
                  (FontToggle.italic, Icons.format_italic_rounded, (x) => x.font.italic),
                  (FontToggle.underline, Icons.format_underlined_rounded, (x) => x.font.underline),
                  (FontToggle.strikethrough, Icons.format_strikethrough_rounded, (x) => x.font.strikethrough),
                ])
                  _ToggleIcon(
                    key: Key('font-${what.name}'),
                    icon: icon,
                    on: topics.every((x) => get(x) ?? false),
                    onTap: () => doc.toggleFont(what),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            _Swatches(
              keyPrefix: 'font',
              colors: kFormatStrongColors,
              selected: same((x) => x.font.color),
              onPick: (c) => setFontColor(doc, c),
            ),
          ],
        ),
      ),
      _Section(
        title: 'Breite und Abstände',
        child: Column(
          children: [
            _LabeledStepper(
              label: 'Breite',
              child: _Stepper(
                key: const Key('width'),
                value: same((x) => x.width),
                unit: 'mm',
                placeholder: 'Auto',
                min: 10,
                max: 170,
                step: 5,
                base: 50,
                onChanged: (v) => setWidth(doc, v),
              ),
            ),
            _LabeledStepper(
              label: 'Zu Unterzweigen',
              child: _Stepper(
                key: const Key('child-spacing'),
                value: same((x) => x.childSpacing),
                unit: 'mm',
                placeholder: 'Design',
                min: 2,
                max: 60,
                step: 1,
                base: isRoot ? 17 : 8,
                onChanged: (v) => setChildSpacing(doc, v),
              ),
            ),
            _LabeledStepper(
              label: 'Zwischen Unterzweigen',
              child: _Stepper(
                key: const Key('sibling-spacing'),
                value: same((x) => x.siblingSpacing),
                unit: 'mm',
                placeholder: 'Design',
                min: 0,
                max: 30,
                step: 0.5,
                base: isRoot ? 6 : 1,
                onChanged: (v) => setSiblingSpacing(doc, v),
              ),
            ),
          ],
        ),
      ),
      _Section(
        title: 'Nummerierung',
        trailing: numberOwner != null && !identical(numberOwner, t)
            ? 'ab „${numberOwner.text}"'
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Choices<NumberingScheme?>(
              keyPrefix: 'numbering',
              nullSelectable: true,
              selected: _schemeOf(numbering),
              options: [
                (null, 'Keine', Icons.format_list_bulleted_rounded),
                for (final s in NumberingScheme.values)
                  (s, s.label, Icons.format_list_numbered_rounded),
              ],
              onSelect: (s) => setNumbering(
                doc,
                s,
                topicId: (numberOwner ?? t).id,
                depth: numbering?.depth ?? 2,
                fullNumbers: (numbering?.repeat ?? 3) == 3,
              ),
            ),
            if (numbering != null) ...[
              const SizedBox(height: 8),
              _LabeledStepper(
                label: 'Ebenen',
                child: _Stepper(
                  key: const Key('numbering-depth'),
                  value: numbering.depth.toDouble(),
                  unit: '',
                  placeholder: '',
                  min: 1,
                  max: 5,
                  step: 1,
                  base: 2,
                  resettable: false,
                  onChanged: (v) => setNumbering(
                    doc,
                    _schemeOf(numbering) ?? NumberingScheme.decimal,
                    topicId: numberOwner!.id,
                    depth: (v ?? 2).round(),
                    fullNumbers: numbering.repeat == 3,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      _Section(
        title: 'Unterzweige sortieren',
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final k in SortKey.values)
              _Action(
                key: Key('sort-${k.name}'),
                label: k.label,
                icon: Icons.sort_rounded,
                onTap: t.children.length < 2
                    ? null
                    : () => sortSubtopics(doc, k, topicId: t.id),
              ),
          ],
        ),
      ),
      _Section(
        title: 'Werkzeuge',
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _Action(
              key: const Key('format-brush'),
              label: formatBrush.active ? 'Pinsel aktiv' : 'Format übertragen',
              icon: Icons.format_paint_outlined,
              highlighted: formatBrush.active,
              onTap: () {
                if (formatBrush.active) {
                  formatBrush.stop();
                } else {
                  formatBrush.pick(t);
                }
                canvas.refresh();
              },
            ),
            _Action(
              key: const Key('format-reset'),
              label: 'Formatierung löschen',
              icon: Icons.format_clear_rounded,
              onTap: () => resetFormatting(doc),
            ),
            if (topics.any((x) => hasManualPosition(doc, x)))
              _Action(
                key: const Key('position-reset'),
                label: 'Position zurücksetzen',
                icon: Icons.restart_alt_rounded,
                onTap: () => resetPositions(doc, topics),
              ),
          ],
        ),
      ),
    ];
  }

  static double _basePt(Object? kind) => switch ('$kind') {
        'TopicKind.central' => 15,
        'TopicKind.main' => 11,
        _ => 10,
      };

  static NumberingScheme? _schemeOf(TopicNumbering? n) {
    if (n == null) return null;
    for (final s in NumberingScheme.values) {
      var ok = true;
      for (var i = 0; i < s.styles.length && i < n.styles.length; i++) {
        if (s.styles[i] != n.styles[i]) ok = false;
      }
      if (ok) return s;
    }
    return NumberingScheme.decimal;
  }

  static String _kindLabel(MapDocument doc, Topic t) {
    if (doc.isRoot(t)) return 'Hauptthema';
    if (doc.calloutOwnerOf(t) != null) return 'Anmerkung';
    if (doc.isFloating(t)) return 'Freie Anmerkung';
    final p = doc.parentOf(t);
    if (p != null && doc.isRoot(p)) return 'Hauptzweig';
    return 'Unterzweig';
  }

  // ------------------------------------------------------------ Verbindung

  List<Widget> _relationshipSection(
    BuildContext context,
    MapDocument doc,
    MapCanvasController canvas,
    Relationship r,
  ) {
    final design = canvas.design;
    final from = doc.findById(r.fromId)?.text ?? '?';
    final to = doc.findById(r.toId)?.text ?? '?';
    void up(String label, void Function(Relationship r) f) =>
        updateRelationship(doc, r.id, label, f);
    return [
      _Title('Verbindung', subtitle: '$from → $to'),
      _Section(
        title: 'Beschriftung',
        child: _LabelField(
          key: ValueKey('rel-label-${r.id}'),
          initial: r.label,
          onSubmit: (v) => up('Beschriftung', (x) => x.label = v.trim()),
        ),
      ),
      _Section(
        title: 'Farbe',
        child: _Swatches(
          keyPrefix: 'rel-color',
          colors: kFormatStrongColors,
          selected: r.color,
          onPick: (c) => up('Verbindungsfarbe', (x) => x.color = c),
        ),
      ),
      _Section(
        title: 'Form',
        child: _Choices<RelationshipLineShape>(
          keyPrefix: 'rel-shape',
          selected: r.lineShape ?? design.layout.relationshipShape,
          options: const [
            (RelationshipLineShape.bezier, 'Bézier', Icons.gesture_rounded),
            (RelationshipLineShape.straight, 'Gerade', Icons.trending_flat_rounded),
            (RelationshipLineShape.curved, 'Gekrümmt', Icons.redo_rounded),
            (RelationshipLineShape.angled, 'Winklig', Icons.show_chart_rounded),
            (RelationshipLineShape.rightAngle, 'Rechtwinklig', Icons.turn_sharp_right_rounded),
          ],
          onSelect: (s) => up('Verbindungsform', (x) => x.lineShape = s),
        ),
      ),
      _Section(
        title: 'Anfang',
        child: _arrowChoices(
          'rel-start',
          r.startArrow ?? design.relationshipStart,
          (a) => up('Pfeil am Anfang', (x) => x.startArrow = a),
        ),
      ),
      _Section(
        title: 'Ende',
        child: _arrowChoices(
          'rel-end',
          r.endArrow ?? design.relationshipEnd,
          (a) => up('Pfeil am Ende', (x) => x.endArrow = a),
        ),
      ),
      _Section(
        title: 'Strichart und Breite',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _dashChoices(
              'rel-dash',
              r.dash ?? design.relationshipDash,
              (d) => up('Strichart', (x) => x.dash = d),
            ),
            const SizedBox(height: 8),
            _LabeledStepper(
              label: 'Breite',
              child: _Stepper(
                key: const Key('rel-width'),
                value: r.lineWidth,
                unit: 'pt',
                placeholder: 'Design',
                min: 0.5,
                max: 6,
                step: 0.5,
                base: 1.5,
                onChanged: (v) => up('Linienbreite', (x) => x.lineWidth = v),
              ),
            ),
          ],
        ),
      ),
      _Section(
        title: 'Aktionen',
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _Action(
              key: const Key('rel-reverse'),
              label: 'Umkehren',
              icon: Icons.swap_horiz_rounded,
              onTap: () => reverseRelationship(doc, r.id),
            ),
            _Action(
              key: const Key('rel-auto'),
              label: 'Automatisch anpassen',
              icon: Icons.auto_fix_high_outlined,
              highlighted: !r.manualRoute,
              onTap: r.manualRoute ? () => autoRouteRelationship(doc, r.id) : null,
            ),
            _Action(
              key: const Key('rel-delete'),
              label: 'Löschen',
              icon: Icons.delete_outline_rounded,
              onTap: () => deleteRelationship(doc, r.id),
            ),
          ],
        ),
      ),
    ];
  }

  // ------------------------------------------------------------ Umrandung

  List<Widget> _boundarySection(
    BuildContext context,
    MapDocument doc,
    Boundary b,
  ) {
    final owner = doc.findById(b.topicId)?.text ?? '';
    void up(String label, void Function(Boundary b) f) =>
        updateBoundary(doc, b.topicId, label, f);
    return [
      _Title('Umrandung', subtitle: 'um „$owner"'),
      _Section(
        title: 'Form',
        child: _Choices<BoundaryShape>(
          keyPrefix: 'bnd-shape',
          selected: b.shape ?? BoundaryShape.curvedLine,
          options: boundaryShapeOptions,
          onSelect: (s) => up('Umrandungsform', (x) => x.shape = s),
        ),
      ),
      _Section(
        title: 'Linienfarbe',
        child: _Swatches(
          keyPrefix: 'bnd-line',
          colors: kFormatStrongColors,
          selected: b.lineColor,
          onPick: (c) => up('Linienfarbe', (x) => x.lineColor = c),
        ),
      ),
      _Section(
        title: 'Füllfarbe',
        child: _Swatches(
          keyPrefix: 'bnd-fill',
          colors: kFormatPaleColors + kFormatStrongColors,
          selected: b.fillColor,
          onPick: (c) => up('Füllfarbe', (x) => x.fillColor = c),
        ),
      ),
      _Section(
        title: 'Strichart und Breite',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _dashChoices(
              'bnd-dash',
              b.dash,
              (d) => up('Strichart', (x) => x.dash = d),
            ),
            const SizedBox(height: 8),
            _LabeledStepper(
              label: 'Breite',
              child: _Stepper(
                key: const Key('bnd-width'),
                value: b.lineWidth,
                unit: 'pt',
                placeholder: 'Design',
                min: 0.5,
                max: 6,
                step: 0.5,
                base: 1,
                onChanged: (v) => up('Linienbreite', (x) => x.lineWidth = v),
              ),
            ),
          ],
        ),
      ),
      _Section(
        title: 'Aktionen',
        child: _Action(
          key: const Key('bnd-delete'),
          label: 'Umrandung löschen',
          icon: Icons.delete_outline_rounded,
          onTap: () => deleteBoundary(doc, b.topicId),
        ),
      ),
    ];
  }

  Widget _arrowChoices(String key, ArrowHead sel, ValueChanged<ArrowHead> on) =>
      _Choices<ArrowHead>(
        keyPrefix: key,
        selected: sel,
        options: const [
          (ArrowHead.none, 'Ohne', Icons.remove_rounded),
          (ArrowHead.arrow, 'Pfeil', Icons.play_arrow_rounded),
          (ArrowHead.openArrow, 'Offen', Icons.chevron_right_rounded),
          (ArrowHead.stealth, 'Spitz', Icons.navigation_rounded),
          (ArrowHead.diamond, 'Raute', Icons.diamond_outlined),
          (ArrowHead.oval, 'Punkt', Icons.circle),
        ],
        onSelect: on,
      );

  Widget _dashChoices(String key, LineDash? sel, ValueChanged<LineDash> on) =>
      _Choices<LineDash>(
        keyPrefix: key,
        selected: sel,
        options: const [
          (LineDash.solid, 'Durchgehend', Icons.horizontal_rule_rounded),
          (LineDash.roundDot, 'Gepunktet', Icons.more_horiz_rounded),
          (LineDash.dash, 'Gestrichelt', Icons.line_style_rounded),
          (LineDash.dashDot, 'Strich-Punkt', Icons.linear_scale_rounded),
          (LineDash.longDash, 'Lang', Icons.drag_handle_rounded),
        ],
        onSelect: on,
      );
}

/// Umrandungsformen wie in der Referenz (Kontextmenü „Umrandungsform").
const boundaryShapeOptions = <(BoundaryShape, String, IconData)>[
  (BoundaryShape.curvedLine, 'Gekrümmt', Icons.blur_circular_outlined),
  (BoundaryShape.lines, 'Gerade', Icons.pentagon_outlined),
  (BoundaryShape.rectangle, 'Rechteck', Icons.crop_din_outlined),
  (BoundaryShape.curvedRectangle, 'Abgerundet', Icons.crop_square_rounded),
  (BoundaryShape.scallops, 'Wolke', Icons.cloud_outlined),
  (BoundaryShape.waves, 'Wellen', Icons.waves_rounded),
  (BoundaryShape.zigzag, 'Zickzack', Icons.timeline_rounded),
  (BoundaryShape.summaryCurve, 'Klammer', Icons.data_object_rounded),
  (BoundaryShape.summaryElbow, 'Eckig', Icons.data_array_rounded),
  (BoundaryShape.summaryArc, 'Bogen', Icons.arrow_right_rounded),
  (BoundaryShape.summaryShearedElbow, 'Winkel', Icons.chevron_right_rounded),
];

// ---------------------------------------------------------------------------
// Bausteine
// ---------------------------------------------------------------------------

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Text(
          text,
          style: TextStyle(
            fontFamily: kAreoleFont,
            color: context.palette.textMuted,
          ),
        ),
      );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        border: Border.all(color: p.chromeLine),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.spa_outlined, size: 16, color: p.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title, {this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (subtitle != null)
            Text(
              subtitle!.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 10.5,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w600,
                color: p.textMuted,
              ),
            ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: p.textBody,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    trailing!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 11,
                      color: p.textMuted,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// Auswahl als kleine Pillen mit Symbol (aktive in Signalblau).
class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.keyPrefix,
    required this.options,
    required this.selected,
    required this.onSelect,
    this.nullSelectable = false,
  });

  final String keyPrefix;
  final List<(T, String, IconData)> options;
  final T? selected;
  final ValueChanged<T> onSelect;
  final bool nullSelectable;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (value, label, icon) in options)
          Builder(builder: (context) {
            final on = value == selected && (value != null || nullSelectable);
            return Tooltip(
              message: label,
              waitDuration: const Duration(milliseconds: 600),
              child: InkWell(
                key: Key('$keyPrefix-${value is Enum ? value.name : value}'),
                borderRadius: BorderRadius.circular(AreoleRadius.pill),
                onTap: () => onSelect(value),
                child: AnimatedContainer(
                  duration: AreoleMotion.fast,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: on ? p.accentSoft : p.chrome,
                    borderRadius: BorderRadius.circular(AreoleRadius.pill),
                    border: Border.all(
                      color: on ? p.accent : p.chromeLine,
                      width: on ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 14, color: on ? p.accent : p.textMuted),
                      const SizedBox(width: 5),
                      Text(
                        label,
                        style: TextStyle(
                          fontFamily: kAreoleFont,
                          fontSize: 11.5,
                          fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                          color: on ? p.text : p.textBody,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

/// Farbfelder des Format-Registers; das erste Feld „Design" setzt die Farbe
/// zurück (null).
class _Swatches extends StatelessWidget {
  const _Swatches({
    required this.keyPrefix,
    required this.colors,
    required this.selected,
    required this.onPick,
  });

  final String keyPrefix;
  final List<int> colors;
  final int? selected;
  final ValueChanged<int?> onPick;

  @override
  Widget build(BuildContext context) => ColorSwatches(
    keyPrefix: keyPrefix,
    colors: colors,
    selected: selected,
    onPick: onPick,
    nullLabel: 'Wie Map-Design',
    nullIcon: Icons.auto_awesome_outlined,
    size: 26,
  );
}

class _ToggleIcon extends StatelessWidget {
  const _ToggleIcon({
    super.key,
    required this.icon,
    required this.on,
    required this.onTap,
  });
  final IconData icon;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: on ? p.accentSoft : null,
            borderRadius: BorderRadius.circular(AreoleRadius.m),
            border: Border.all(color: on ? p.accent : p.chromeLine),
          ),
          child: Icon(icon, size: 17, color: on ? p.accent : p.textBody),
        ),
      ),
    );
  }
}

class _LabeledStepper extends StatelessWidget {
  const _LabeledStepper({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
            ),
            child,
          ],
        ),
      );
}

/// − Wert + mit „Zurück zum Design" (×). null = Design/Auto.
class _Stepper extends StatelessWidget {
  const _Stepper({
    super.key,
    required this.value,
    required this.unit,
    required this.placeholder,
    required this.min,
    required this.max,
    required this.step,
    required this.base,
    required this.onChanged,
    this.resettable = true,
  });

  final double? value;
  final String unit;
  final String placeholder;
  final double min;
  final double max;
  final double step;

  /// Startwert, wenn noch nichts gesetzt ist.
  final double base;
  final ValueChanged<double?> onChanged;
  final bool resettable;

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = value;
    Widget btn(IconData icon, String key, VoidCallback? onTap) => InkWell(
          key: Key('${(this.key as ValueKey?)?.value ?? 'stepper'}-$key'),
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          onTap: onTap,
          child: SizedBox(
            width: 26,
            height: 28,
            child: Icon(icon,
                size: 16, color: onTap == null ? p.chromeLine : p.textBody),
          ),
        );
    return Container(
      height: 30,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(color: p.chromeLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.remove_rounded, 'minus',
              () => onChanged(((v ?? base) - step).clamp(min, max))),
          SizedBox(
            width: 58,
            child: Text(
              v == null ? placeholder : '${_fmt(v)} $unit'.trim(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                fontFeatures: kTabularFigures,
                color: v == null ? p.textMuted : p.text,
              ),
            ),
          ),
          btn(Icons.add_rounded, 'plus',
              () => onChanged(((v ?? base) + step).clamp(min, max))),
          if (resettable)
            btn(Icons.close_rounded, 'reset', v == null ? null : () => onChanged(null)),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.highlighted = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onTap != null;
    return InkWell(
      borderRadius: BorderRadius.circular(AreoleRadius.m),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: highlighted ? p.accentSoft : p.chromeRaised,
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          border: Border.all(color: highlighted ? p.accent : p.chromeLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 15,
                color: !enabled
                    ? p.textMuted.withValues(alpha: 0.5)
                    : (highlighted ? p.accent : p.textBody)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: enabled ? p.text : p.textMuted.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabelField extends StatefulWidget {
  const _LabelField({super.key, required this.initial, required this.onSubmit});
  final String initial;
  final ValueChanged<String> onSubmit;

  @override
  State<_LabelField> createState() => _LabelFieldState();
}

class _LabelFieldState extends State<_LabelField> {
  late final TextEditingController _c =
      TextEditingController(text: widget.initial);
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _c.text != widget.initial) {
        widget.onSubmit(_c.text);
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        key: const Key('rel-label-field'),
        controller: _c,
        focusNode: _focus,
        decoration: const InputDecoration(
          isDense: true,
          hintText: 'z. B. „gehört zu"',
        ),
        onSubmitted: widget.onSubmit,
      );
}
