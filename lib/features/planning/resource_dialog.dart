// Dialog „Ressourcen verwalten" (Referenz 17: Register Aufgabe →
// Ressourcen ▾ → „Ressourcen verwalten …" und Aufgabenbereich „Ressourcen"
// mit Auslastung). Links die Ressourcen der Map mit Verfügbarkeit, Zahl der
// Aufgaben und Spitzen-Auslastung, rechts die gewählte Ressource: Name,
// Verfügbarkeit (Stunden je Woche), Wochen-Auslastung und ihre Aufgaben.
// Jede Änderung wirkt sofort und ist ein Undo-Schritt.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../export/dialog_frame.dart';
import '../markers/panel_kit.dart' show showTextPrompt;
import 'plan_dates.dart';
import 'plan_model.dart';
import 'resource_actions.dart';
import 'resource_model.dart';

Future<void> showResourceDialog(BuildContext context, MapDocument doc) =>
    showDialog<void>(
      context: context,
      useSafeArea: !isCompact(context),
      builder: (_) => ResourceDialog(doc: doc),
    );

class ResourceDialog extends StatefulWidget {
  const ResourceDialog({super.key, required this.doc, this.today});
  final MapDocument doc;

  /// Für Tests/Screenshots: festes „heute".
  final DateTime? today;

  @override
  State<ResourceDialog> createState() => _ResourceDialogState();
}

class _ResourceDialogState extends State<ResourceDialog> {
  String? _focus;
  final Set<String> _checked = {};
  final _nameCtrl = TextEditingController();

  MapDocument get doc => widget.doc;
  DateTime get _today => widget.today ?? PlanningClock.today();

  @override
  void initState() {
    super.initState();
    doc.addListener(_changed);
    final names = mapResources(doc.map);
    _focus = names.isEmpty ? null : names.first;
    _nameCtrl.text = _focus ?? '';
  }

  @override
  void dispose() {
    doc.removeListener(_changed);
    _nameCtrl.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      final names = mapResources(doc.map);
      if (_focus != null && !names.contains(_focus)) {
        _focus = names.isEmpty ? null : names.first;
        _nameCtrl.text = _focus ?? '';
      }
      _checked.removeWhere((n) => !names.contains(n));
    });
  }

  void _select(String name) => setState(() {
    _focus = name;
    _nameCtrl.text = name;
  });

  Future<void> _new() async {
    final n = await showTextPrompt(
      context,
      title: 'Neue Ressource',
      hint: 'z. B. Anna oder Team Technik',
      confirm: 'OK',
    );
    if (n == null) return;
    if (!createResource(doc, n)) return;
    _select(n);
  }

  void _rename(String from) {
    final to = _nameCtrl.text.trim();
    if (to.isEmpty || to == from) return;
    renameResource(doc, from, to);
    _select(to);
  }

  Future<void> _merge() async {
    final names = _checked.toList()..sort();
    final target = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Zusammenführen in …'),
        children: [
          for (final n in names)
            SimpleDialogOption(
              key: Key('merge-into-$n'),
              onPressed: () => Navigator.pop(context, n),
              child: Text(n),
            ),
        ],
      ),
    );
    if (target == null) return;
    mergeResources(doc, names, target);
    _checked.clear();
    _select(target);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final usage = resourceUsage(doc.map);
    final focus = usage.where((u) => u.name == _focus).firstOrNull;
    final list = _list(context, usage);
    final detail = focus == null
        ? Center(
            child: Text(
              'Noch keine Ressourcen. Lege eine an oder trage sie im Register '
              '„Aufgabe" ein.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.textMuted),
            ),
          )
        : _detail(context, focus);
    return AreoleDialogFrame(
      title: 'Ressourcen verwalten',
      subtitle: '${usage.length} ${usage.length == 1 ? 'Ressource' : 'Ressourcen'} · '
          'Auslastung = Arbeitsbedarf / Verfügbarkeit',
      icon: Icons.groups_2_outlined,
      maxWidth: 1000,
      maxHeight: 680,
      body: SplitDialogBody(
        start: list,
        end: detail,
        startWidth: 360,
        compactStartHeight: 220,
      ),
      leadingFooter: Wrap(
        spacing: AreoleSpace.s,
        children: [
          OutlinedButton.icon(
            key: const Key('resource-new'),
            onPressed: _new,
            icon: const Icon(Icons.person_add_alt_rounded, size: 18),
            label: const Text('Neue Ressource'),
          ),
          if (_checked.length >= 2)
            OutlinedButton.icon(
              key: const Key('resource-merge'),
              onPressed: _merge,
              icon: const Icon(Icons.merge_rounded, size: 18),
              label: Text('${_checked.length} zusammenführen …'),
            ),
          if (_checked.isNotEmpty)
            TextButton.icon(
              key: const Key('resource-delete-checked'),
              onPressed: () => deleteResources(doc, _checked.toList()),
              icon: Icon(Icons.delete_outline_rounded, size: 18, color: p.warning),
              label: Text(
                '${_checked.length} entfernen',
                style: TextStyle(color: p.warning),
              ),
            ),
        ],
      ),
      actions: [
        FilledButton(
          key: const Key('resource-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Schließen'),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ Liste

  Widget _list(BuildContext context, List<ResourceUsage> usage) {
    final p = context.palette;
    return ListView(
      key: const Key('resource-list'),
      padding: const EdgeInsets.symmetric(vertical: AreoleSpace.s),
      children: [
        for (final u in usage)
          InkWell(
            key: Key('resource-row-${u.name}'),
            onTap: () => _select(u.name),
            child: Container(
              height: 48,
              padding: const EdgeInsets.only(left: 4, right: AreoleSpace.l),
              decoration: BoxDecoration(
                color: u.name == _focus ? p.accentSoft : null,
                border: Border(
                  left: BorderSide(
                    color: u.name == _focus ? p.accent : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Checkbox(
                    key: Key('resource-check-${u.name}'),
                    value: _checked.contains(u.name),
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => setState(() {
                      if (v ?? false) {
                        _checked.add(u.name);
                      } else {
                        _checked.remove(u.name);
                      }
                    }),
                  ),
                  _Avatar(u.name),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                        Text(
                          '${u.availability} h/Woche · ${u.tasks.length} '
                          '${u.tasks.length == 1 ? 'Aufgabe' : 'Aufgaben'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: p.textMuted,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _PercentBadge(u.peakPercent),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------ Details

  Widget _detail(BuildContext context, ResourceUsage u) {
    final p = context.palette;
    final entry = doc.map.markerList?.resources
        .where((r) => r.name == u.name)
        .firstOrNull;
    // Wochen: alle mit Bedarf, sonst die nächsten 8 ab heute (höchstens 16).
    final weeks = u.weekHours.keys.toList()..sort();
    final from = weeks.isEmpty ? startOfWeek(_today) : weeks.first;
    final to = weeks.isEmpty ? shiftDays(from, 7 * 7) : weeks.last;
    final count = math.min(16, daysBetween(from, to) ~/ 7 + 1);
    final shown = [for (var i = 0; i < count; i++) shiftDays(from, i * 7)];
    final cal = doc.map.workCalendar;
    final hasSelection = doc.selectedTopics.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(AreoleSpace.xl),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: LabeledField(
                label: 'Name',
                controller: _nameCtrl,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: AreoleSpace.s),
            FilledButton.tonal(
              key: const Key('resource-rename'),
              onPressed: _nameCtrl.text.trim().isEmpty ||
                      _nameCtrl.text.trim() == u.name
                  ? null
                  : () => _rename(u.name),
              child: Text(
                mapResources(doc.map).contains(_nameCtrl.text.trim()) &&
                        _nameCtrl.text.trim() != u.name
                    ? 'Zusammenführen'
                    : 'Umbenennen',
              ),
            ),
          ],
        ),
        const SizedBox(height: AreoleSpace.m),
        StepperRow(
          key: const Key('resource-availability'),
          label: 'Verfügbarkeit (Stunden je Woche)',
          value: entry?.availability ?? defaultAvailability,
          min: 0,
          max: 168,
          suffix: ' h',
          onChanged: (v) => setAvailability(doc, u.name, v),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final h in const [8, 16, 20, 24, 30, 40])
              ChoiceChip(
                key: Key('resource-hours-$h'),
                label: Text('$h h'),
                visualDensity: VisualDensity.compact,
                selected: (entry?.availability ?? defaultAvailability) == h,
                onSelected: (_) => setAvailability(doc, u.name, h),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Ein Werktag hat ${cal.workHours} h (Map-Kalender) – volle Woche: '
          '${cal.workHours * cal.workdaysPerWeek} h.',
          style: TextStyle(fontSize: 11.5, color: p.textMuted),
        ),
        const SizedBox(height: AreoleSpace.m),
        Wrap(
          spacing: AreoleSpace.s,
          runSpacing: AreoleSpace.s,
          children: [
            OutlinedButton.icon(
              key: const Key('resource-assign'),
              onPressed: hasSelection
                  ? () => assignResourceToSelection(doc, u.name)
                  : null,
              icon: const Icon(Icons.person_pin_outlined, size: 18),
              label: const Text('Der Auswahl zuweisen'),
            ),
            OutlinedButton.icon(
              key: const Key('resource-duplicate'),
              onPressed: () => _select(duplicateResource(doc, u.name)),
              icon: const Icon(Icons.copy_all_rounded, size: 18),
              label: const Text('Duplizieren'),
            ),
            OutlinedButton.icon(
              key: const Key('resource-delete'),
              onPressed: () => deleteResources(doc, [u.name]),
              icon: Icon(Icons.delete_outline_rounded, size: 18, color: p.warning),
              label: Text('Entfernen', style: TextStyle(color: p.warning)),
            ),
          ],
        ),
        const SizedBox(height: AreoleSpace.xl),
        OptionSection(
          title: 'Auslastung je Woche',
          hint: 'Arbeitsbedarf (Dauer × Belastung) im Verhältnis zur '
              'Verfügbarkeit. Über 100 % = überausgelastet.',
          children: [
            SizedBox(
              height: 132,
              child: _WeekChart(usage: u, weeks: shown, today: _today),
            ),
          ],
        ),
        OptionSection(
          title: 'Aufgaben',
          children: [
            if (u.tasks.isEmpty)
              Text(
                'Keine Aufgaben mit dieser Ressource.',
                style: TextStyle(fontSize: 12.5, color: p.textMuted),
              ),
            for (final t in u.tasks) _taskRow(context, t, u.name),
          ],
        ),
      ],
    );
  }

  Widget _taskRow(BuildContext context, Topic t, String resource) {
    final p = context.palette;
    final span = taskSpan(t.task, doc.map.workCalendar);
    final load = t.task.loadOf(resource);
    return Container(
      height: 34,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.chromeLine)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              t.text.replaceAll('\n', ' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: p.text),
            ),
          ),
          SizedBox(
            width: 120,
            child: Text(
              span == null
                  ? 'ohne Termin'
                  : '${formatDay(span.start)} – ${formatDay(span.end)}',
              style: TextStyle(
                fontSize: 12,
                color: p.textMuted,
                fontFeatures: kTabularFigures,
              ),
            ),
          ),
          PopupMenuButton<int>(
            key: Key('resource-load-${t.id}'),
            tooltip: 'Belastung (Anteil der Dauer, den die Ressource arbeitet)',
            initialValue: load,
            onSelected: (v) => setResourceLoad(doc, t.id, resource, v),
            itemBuilder: (_) => [
              for (final v in const [25, 50, 75, 100, 150, 200])
                PopupMenuItem(value: v, height: 32, child: Text('$v %')),
            ],
            child: Container(
              width: 56,
              alignment: Alignment.centerRight,
              child: Text(
                '$load %',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: load == 100 ? p.textBody : p.accent,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initials = name
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();
    return CircleAvatar(
      radius: 14,
      backgroundColor: p.accent,
      child: Text(
        initials,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: p.isDark ? AreoleColors.ink : Colors.white,
        ),
      ),
    );
  }
}

class _PercentBadge extends StatelessWidget {
  const _PercentBadge(this.percent);
  final double percent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final over = percent > 100.5;
    final color = over ? p.warning : (percent > 0 ? p.done : p.textMuted);
    return Tooltip(
      message: 'Höchste Wochenauslastung',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(AreoleRadius.pill),
        ),
        child: Text(
          '${percent.round()} %',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
            fontFeatures: kTabularFigures,
          ),
        ),
      ),
    );
  }
}

/// Wochenbalken mit 100-%-Linie (über 100 % Hinweis-Orange).
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.usage, required this.weeks, required this.today});
  final ResourceUsage usage;
  final List<DateTime> weeks;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxPct = math.max(
      120.0,
      weeks.fold(0.0, (m, w) => math.max(m, usage.weekPercent(w))),
    );
    return LayoutBuilder(
      builder: (context, c) {
        final chartH = c.maxHeight - 24;
        final line = chartH * (1 - 100 / maxPct);
        return Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: line,
              child: Container(height: 1, color: p.textMuted.withValues(alpha: 0.5)),
            ),
            Positioned(
              right: 0,
              top: line - 14,
              child: Text('100 %', style: TextStyle(fontSize: 10, color: p.textMuted)),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final w in weeks)
                  Expanded(
                    child: Tooltip(
                      message: 'KW ${isoWeek(w)}: '
                          '${usage.hoursIn(w).toStringAsFixed(1).replaceAll('.', ',')} h '
                          'von ${usage.availability} h '
                          '(${usage.weekPercent(w).round()} %)',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height: math.max(
                                2,
                                chartH * usage.weekPercent(w) / maxPct,
                              ),
                              decoration: BoxDecoration(
                                color: usage.weekPercent(w) > 100.5
                                    ? p.warning
                                    : usage.weekPercent(w) == 0
                                    ? p.chromeLine
                                    : p.accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${isoWeek(w)}',
                              style: TextStyle(
                                fontSize: 10,
                                color: sameDay(startOfWeek(today), w)
                                    ? p.accent
                                    : p.textMuted,
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
