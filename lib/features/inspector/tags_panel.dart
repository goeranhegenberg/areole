// Seitenleisten-Register „Tags": Textmarker (Referenz: `TextLabels`) und
// Zweigeigenschaften (Custom Properties: Text, Zahl, Datum, Währung, Ja/Nein).

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../content/content_actions.dart';
import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import 'inspector_kit.dart';

/// ID des Registers (neben den Standard-IDs der Shell).
const kTagsPanelId = 'tags';

SidebarPanel tagsPanel() => SidebarPanel(
  id: kTagsPanelId,
  label: 'Tags',
  title: 'Tags · Eigenschaften',
  icon: Icons.sell_outlined,
  order: 45,
  builder: (context, ctx) => TagsPanel(ctx: ctx),
);

class TagsPanel extends StatelessWidget {
  const TagsPanel({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    return InspectorFrame(
      ctx: ctx,
      emptyIcon: Icons.sell_outlined,
      builder: (context, topic) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TagsSection(
            key: ValueKey('tags-${topic.id}'),
            ctx: ctx,
            topic: topic,
          ),
          _PropertiesSection(
            key: ValueKey('props-${topic.id}'),
            ctx: ctx,
            topic: topic,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ Tags

class _TagsSection extends StatefulWidget {
  const _TagsSection({super.key, required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  @override
  State<_TagsSection> createState() => _TagsSectionState();
}

class _TagsSectionState extends State<_TagsSection> {
  final _input = TextEditingController();
  final _focus = FocusNode(debugLabel: 'TagInput');

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add([String? value]) {
    final v = (value ?? _input.text).trim().replaceFirst(RegExp(r'^#'), '');
    if (v.isEmpty) return;
    ContentActions.addTag(widget.ctx.doc!, v);
    _input.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = widget.ctx.doc!;
    final tags = widget.topic.tags;
    final q = _input.text.trim().toLowerCase().replaceFirst('#', '');
    final suggestions = ContentActions.allTags(doc.map)
        .where((g) => !tags.contains(g))
        .where((g) => q.isEmpty || g.toLowerCase().contains(q))
        .take(8)
        .toList();
    return InspectorSection(
      title: 'Tags',
      icon: Icons.sell_outlined,
      count: tags.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tags.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final g in tags)
                  _TagChip(
                    key: Key('panel-tag-$g'),
                    label: g,
                    onRemove: () => ContentActions.removeTag(doc, g),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            key: const Key('panel-tag-input'),
            controller: _input,
            focusNode: _focus,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _add(),
            decoration: InputDecoration(
              hintText: 'Tag hinzufügen …',
              prefixIcon: Icon(Icons.tag_rounded, size: 18, color: p.textMuted),
              suffixIcon: _input.text.trim().isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hinzufügen',
                      icon: Icon(
                        Icons.keyboard_return_rounded,
                        size: 18,
                        color: p.accent,
                      ),
                      onPressed: _add,
                    ),
            ),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              q.isEmpty ? 'In dieser Map verwendet' : 'Vorschläge',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final g in suggestions)
                  ActionChip(
                    key: Key('panel-tag-suggest-$g'),
                    label: Text(g),
                    avatar: Icon(Icons.add_rounded, size: 14, color: p.accent),
                    labelStyle: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 12,
                      color: p.textBody,
                    ),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(color: p.chromeLine),
                    backgroundColor: p.chrome,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AreoleRadius.pill),
                    ),
                    onPressed: () => _add(g),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({super.key, required this.label, required this.onRemove});
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.only(left: 10, right: 2),
      height: 28,
      decoration: BoxDecoration(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
        border: Border.all(color: p.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: p.isDark ? p.text : AreoleColors.ink,
            ),
          ),
          InkWell(
            onTap: onRemove,
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 14, color: p.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ Eigenschaften

const _typeLabels = {
  'text': 'Text',
  'number': 'Zahl',
  'currency': 'Währung',
  'date': 'Datum',
  'boolean': 'Ja/Nein',
};

const _typeIcons = {
  'text': Icons.notes_rounded,
  'number': Icons.pin_outlined,
  'currency': Icons.euro_rounded,
  'date': Icons.event_outlined,
  'boolean': Icons.toggle_on_outlined,
};

/// Zahl wie gespeichert („1.25") ↔ Anzeige („1,25").
String _showNumber(String v) => v.replaceAll('.', ',');
String _storeNumber(String v) =>
    v.trim().replaceAll(' ', '').replaceAll(',', '.');

String _showDate(String v) {
  final d = DateTime.tryParse(v);
  if (d == null) return v.isEmpty ? 'Datum wählen' : v;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year}';
}

String _storeDate(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}T00:00:00';
}

class _PropertiesSection extends StatefulWidget {
  const _PropertiesSection({super.key, required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  @override
  State<_PropertiesSection> createState() => _PropertiesSectionState();
}

class _PropertiesSectionState extends State<_PropertiesSection> {
  bool _adding = false;
  final _name = TextEditingController();
  String _type = 'text';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    final initial = switch (_type) {
      'boolean' => 'false',
      'date' => _storeDate(DateTime.now()),
      _ => '',
    };
    ContentActions.setProperty(widget.ctx.doc!, n, initial, type: _type);
    setState(() {
      _adding = false;
      _name.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final props = widget.topic.properties;
    final known = ContentActions.allProperties(widget.ctx.doc!.map);
    // Namen aus anderen Zweigen der Map zur Wiederverwendung (die Referenz
    // führt Eigenschaften mapweit).
    final q = _name.text.trim().toLowerCase();
    final reuse = known.keys
        .where((k) => !props.any((x) => x.name == k))
        .where((k) => q.isEmpty || k.toLowerCase().contains(q))
        .take(6)
        .toList();
    return InspectorSection(
      title: 'Eigenschaften',
      icon: Icons.tune_rounded,
      count: props.length,
      trailing: MiniIconButton(
        key: const Key('panel-prop-add'),
        icon: Icons.add_rounded,
        tooltip: 'Eigenschaft hinzufügen',
        onPressed: () => setState(() => _adding = !_adding),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (props.isEmpty && !_adding)
            const EmptyHint(
              icon: Icons.tune_rounded,
              title: 'Keine Eigenschaften',
              text:
                  'Eigene Felder wie Gewicht, Preis oder Kaufdatum – '
                  'sie erscheinen als Tabelle am Zweig.',
              compact: true,
            ),
          for (final pr in props)
            _PropertyRow(
              key: ValueKey('prop-${widget.topic.id}-${pr.name}'),
              ctx: widget.ctx,
              topic: widget.topic,
              property: pr,
            ),
          if (_adding) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.chromeRaised,
                borderRadius: BorderRadius.circular(AreoleRadius.l),
                border: Border.all(color: p.chromeLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('panel-prop-name'),
                    controller: _name,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Name, z. B. Gewicht',
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _create(),
                  ),
                  if (reuse.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final k in reuse)
                          ActionChip(
                            label: Text(k),
                            visualDensity: VisualDensity.compact,
                            labelStyle: TextStyle(
                              fontFamily: kAreoleFont,
                              fontSize: 12,
                              color: p.textBody,
                            ),
                            onPressed: () => setState(() {
                              _name.text = k;
                              _type = known[k] ?? _type;
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final e in _typeLabels.entries)
                        ChoiceChip(
                          key: Key('panel-prop-type-${e.key}'),
                          label: Text(e.value),
                          avatar: Icon(_typeIcons[e.key], size: 14),
                          selected: _type == e.key,
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          labelStyle: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 12,
                            color: _type == e.key ? p.accent : p.textBody,
                          ),
                          onSelected: (_) => setState(() => _type = e.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => setState(() => _adding = false),
                        child: const Text('Abbrechen'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        key: const Key('panel-prop-create'),
                        onPressed: _create,
                        child: const Text('Hinzufügen'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PropertyRow extends StatefulWidget {
  const _PropertyRow({
    super.key,
    required this.ctx,
    required this.topic,
    required this.property,
  });
  final CommandContext ctx;
  final Topic topic;
  final CustomProperty property;

  @override
  State<_PropertyRow> createState() => _PropertyRowState();
}

class _PropertyRowState extends State<_PropertyRow> {
  late final TextEditingController _value;
  final _focus = FocusNode();

  CustomProperty get pr => widget.property;
  bool get _numeric => pr.type == 'number' || pr.type == 'currency';

  @override
  void initState() {
    super.initState();
    _value = TextEditingController(text: _display(pr.value));
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
    _doc = widget.ctx.doc;
    _doc?.addPendingEditor(_flush);
  }

  MapDocument? _doc;

  /// Speichern/Schließen übernimmt den getippten Wert.
  void _flush() {
    if (_focus.hasFocus) _commit();
  }

  String _display(String v) => _numeric ? _showNumber(v) : v;

  @override
  void didUpdateWidget(_PropertyRow old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _value.text != _display(pr.value)) {
      _value.text = _display(pr.value);
    }
  }

  @override
  void dispose() {
    _doc?.removePendingEditor(_flush);
    _value.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final v = _numeric ? _storeNumber(_value.text) : _value.text;
    if (v == pr.value) return;
    if (_numeric && v.isNotEmpty && double.tryParse(v) == null) {
      widget.ctx.toast(
        '„${_value.text}" ist keine Zahl – z. B. 1,25 eingeben.',
      );
      _value.text = _display(pr.value);
      return;
    }
    _set(v);
  }

  void _set(String v) =>
      ContentActions.setProperty(widget.ctx.doc!, pr.name, v, type: pr.type);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Widget editor = switch (pr.type) {
      'boolean' => Align(
        alignment: Alignment.centerLeft,
        child: Switch(
          key: Key('panel-prop-bool-${pr.name}'),
          value: pr.value == 'true',
          onChanged: (v) => _set(v.toString()),
        ),
      ),
      'date' => Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: Key('panel-prop-date-${pr.name}'),
          icon: const Icon(Icons.event_outlined, size: 16),
          label: Text(_showDate(pr.value)),
          onPressed: () async {
            final now = DateTime.tryParse(pr.value) ?? DateTime.now();
            final d = await showDatePicker(
              context: context,
              initialDate: now,
              firstDate: DateTime(1900),
              lastDate: DateTime(2200),
            );
            if (d != null) _set(_storeDate(d));
          },
        ),
      ),
      _ => TextField(
        key: Key('panel-prop-value-${pr.name}'),
        controller: _value,
        focusNode: _focus,
        keyboardType: _numeric
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : TextInputType.text,
        textAlign: _numeric ? TextAlign.end : TextAlign.start,
        decoration: InputDecoration(
          hintText: _numeric ? '0' : 'Wert',
          suffixText: pr.type == 'currency' ? '€' : null,
        ),
        onSubmitted: (_) => _commit(),
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 104,
            child: Row(
              children: [
                Icon(
                  _typeIcons[pr.type] ?? Icons.notes_rounded,
                  size: 15,
                  color: p.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Tooltip(
                    message: '${pr.name} (${_typeLabels[pr.type] ?? pr.type})',
                    child: Text(
                      pr.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: p.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: editor),
          MiniIconButton(
            key: Key('panel-prop-remove-${pr.name}'),
            icon: Icons.close_rounded,
            tooltip: 'Eigenschaft entfernen',
            danger: true,
            onPressed: () => ContentActions.removeProperty(
              widget.ctx.doc!,
              widget.topic.id,
              pr.name,
            ),
          ),
        ],
      ),
    );
  }
}
