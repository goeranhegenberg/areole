// Dialog „Konfigurieren" der Analyseansicht (Referenz 17): Name, Typ
// (Quadranten, Bänder, 2 Achsen), Achsen- und Bereichsbeschriftungen,
// Markierung je Bereich.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/icons/stock_icons.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../export/dialog_frame.dart';
import '../filter/criteria_editor.dart'
    show CompactDropdown, CriteriaCheck, SegmentSwitch, criteriaLabelStyle;
import 'analysis_actions.dart';
import 'analysis_logic.dart';
import 'analysis_view.dart' show analysisMarkerIcon;

Future<void> showAnalysisConfigure(
  BuildContext context,
  MapDocument doc,
  int index,
) => showDialog<void>(
  context: context,
  builder: (_) => _ConfigureDialog(doc: doc, index: index),
);

/// Typen im Dialog: Quadranten, Bänder (segmentiert) und 2 Achsen.
enum _Kind { quadrants, bands, twoAxis }

class _ConfigureDialog extends StatefulWidget {
  const _ConfigureDialog({required this.doc, required this.index});
  final MapDocument doc;
  final int index;

  @override
  State<_ConfigureDialog> createState() => _ConfigureDialogState();
}

class _ConfigureDialogState extends State<_ConfigureDialog> {
  late final AnalysisView _v = widget.doc.map.views.analyses[widget.index]
      .copy();
  late final _name = TextEditingController(text: _v.name);
  late final _ctrls = <String, TextEditingController>{
    'xName': TextEditingController(text: _v.x.name),
    'xLow': TextEditingController(text: _v.x.low),
    'xHigh': TextEditingController(text: _v.x.high),
    'yName': TextEditingController(text: _v.y.name),
    'yLow': TextEditingController(text: _v.y.low),
    'yHigh': TextEditingController(text: _v.y.high),
    for (var i = 0; i < 4; i++)
      'area$i': TextEditingController(text: _v.areas[i]),
  };

  _Kind get _kind => _v.type == AnalysisType.twoAxis
      ? _Kind.twoAxis
      : _v.usesBands
      ? _Kind.bands
      : _Kind.quadrants;

  set _kind(_Kind k) {
    switch (k) {
      case _Kind.quadrants:
        _v
          ..type = AnalysisType.segmented
          ..settings = 'markertype=quadrants';
      case _Kind.bands:
        _v
          ..type = AnalysisType.segmented
          ..settings = 'markertype=bands';
      case _Kind.twoAxis:
        _v
          ..type = AnalysisType.twoAxis
          ..settings = 'default=false';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    String t(String k) => _ctrls[k]!.text.trim();
    _v
      ..name = _name.text.trim().isEmpty ? _v.name : _name.text.trim()
      ..x.name = t('xName')
      ..x.low = t('xLow')
      ..x.high = t('xHigh')
      ..y.name = t('yName')
      ..y.low = t('yLow')
      ..y.high = t('yHigh')
      ..areas = [for (var i = 0; i < 4; i++) t('area$i')];
    configureAnalysis(widget.doc, widget.index, _v);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget field(String key, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        key: Key('analysis-cfg-$key'),
        controller: _ctrls[key] ?? _name,
        decoration: InputDecoration(
          isDense: true,
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
    Widget axis(String prefix, String title, AnalysisAxis a) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title.toUpperCase(), style: criteriaLabelStyle(p)),
        const SizedBox(height: 6),
        field('${prefix}Name', 'Achsenbeschriftung'),
        Row(
          children: [
            Expanded(child: field('${prefix}Low', 'Niedrig')),
            const SizedBox(width: 8),
            Expanded(child: field('${prefix}High', 'Hoch')),
          ],
        ),
        CriteriaCheck(
          key: Key('analysis-cfg-${prefix}good'),
          label: 'Hoch ist gut (Pfeil zeigt zu „Hoch")',
          on: a.highIsGood,
          onTap: () => setState(() => a.highIsGood = !a.highIsGood),
        ),
        const SizedBox(height: 10),
      ],
    );
    final n = regionCount(_v);
    final regionNames = _v.usesBands
        ? const ['Band oben rechts', 'Band Mitte', 'Band unten links']
        : const ['Oben links', 'Oben rechts', 'Unten links', 'Unten rechts'];
    return AreoleDialogFrame(
      title: 'Ansicht konfigurieren',
      subtitle: _v.name,
      icon: Icons.tune_rounded,
      maxWidth: 560,
      maxHeight: 760,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        children: [
          TextField(
            key: const Key('analysis-cfg-name'),
            controller: _name,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Text('TYP', style: criteriaLabelStyle(p)),
          const SizedBox(height: 6),
          SegmentSwitch(
            labels: const ['Quadranten', 'Bänder', '2 Achsen'],
            index: _kind.index,
            expand: true,
            keyPrefix: 'analysis-cfg-kind',
            onTap: (i) => setState(() => _kind = _Kind.values[i]),
          ),
          const SizedBox(height: 16),
          axis('x', 'Waagerechte Achse', _v.x),
          axis('y', 'Senkrechte Achse', _v.y),
          Text('BEREICHE', style: criteriaLabelStyle(p)),
          const SizedBox(height: 6),
          for (var r = 0; r < n; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      key: Key('analysis-cfg-area$r'),
                      controller: _ctrls['area$r'],
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: regionNames[r],
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: CompactDropdown<String>(
                      key: Key('analysis-cfg-marker$r'),
                      value: kMarkerChoices.contains(_v.icons[r])
                          ? _v.icons[r]
                          : kNoMarker,
                      items: {
                        for (final f in kMarkerChoices) f: _markerLabel(f),
                      },
                      onChanged: (f) => setState(() => _v.icons[r] = f),
                    ),
                  ),
                  const SizedBox(width: 8),
                  analysisMarkerIcon(_v.icons[r], size: 18),
                ],
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('analysis-cfg-done'),
          onPressed: _save,
          child: const Text('Fertig'),
        ),
      ],
    );
  }
}

String _markerLabel(String file) => switch (AnalysisMarker.parse(file)) {
  IconMarker(:final urn) => StockIcons.info(urn)?.label ?? 'Symbol',
  PriorityMarker(:final priority) => 'Priorität $priority',
  ProgressMarker(:final percent) => 'Fortschritt $percent %',
  null => 'Keine Markierung',
};
