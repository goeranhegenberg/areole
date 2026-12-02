// Dialog „Link hinzufügen" (Strg+K) wie in der Referenz: Link zu Webadresse,
// Datei, Ordner, Zweig in dieser Map oder E-Mail; Dateipfade wahlweise
// relativ zur Map („Diesen Link-Pfad speichern als: Relativ / Absolut").

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../inspector/inspector_kit.dart' show segmentedStyle;
import 'link_target.dart';

/// Ergebnis: neuer Link oder [remove].
class LinkDialogResult {
  const LinkDialogResult.set(Hyperlink this.link) : remove = false;
  const LinkDialogResult.remove() : link = null, remove = true;
  final Hyperlink? link;
  final bool remove;
}

Future<LinkDialogResult?> showLinkDialog(
  BuildContext context, {
  required MapDocument doc,
  String? topicId,
}) {
  final mobile = MediaQuery.sizeOf(context).width < 600;
  return showDialog<LinkDialogResult>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: mobile
          ? const EdgeInsets.all(10)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: LinkDialog(doc: doc, topicId: topicId, mobile: mobile),
    ),
  );
}

class LinkDialog extends StatefulWidget {
  const LinkDialog({
    super.key,
    required this.doc,
    this.topicId,
    this.mobile = false,
  });

  final MapDocument doc;
  final String? topicId;
  final bool mobile;

  @override
  State<LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<LinkDialog> {
  late LinkKind _kind;
  final _web = TextEditingController();
  final _file = TextEditingController();
  final _folder = TextEditingController();
  final _mail = TextEditingController();
  final _subject = TextEditingController();
  final _search = TextEditingController();
  bool _relative = true;
  String? _topic;
  Hyperlink? _existing;

  MindMap get map => widget.doc.map;
  String? get mapPath => widget.doc.path;

  @override
  void initState() {
    super.initState();
    final t = widget.topicId == null
        ? null
        : widget.doc.findById(widget.topicId!);
    _existing = t?.hyperlink;
    _kind = LinkKind.web;
    final link = _existing;
    if (link != null) {
      _kind = LinkTarget.kindOf(link.url);
      switch (_kind) {
        case LinkKind.web:
          _web.text = link.url;
        case LinkKind.file:
          _file.text = LinkTarget.resolvePath(link.url, mapPath: mapPath);
          _relative = !link.absolute;
        case LinkKind.folder:
          _folder.text = LinkTarget.resolvePath(link.url, mapPath: mapPath);
          _relative = !link.absolute;
        case LinkKind.topic:
          _topic = LinkTarget.topicIdOf(link.url);
        case LinkKind.email:
          final (a, s) = LinkTarget.parseMailto(link.url);
          _mail.text = a;
          _subject.text = s;
      }
    }
    for (final c in [_web, _file, _folder, _mail, _search]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_web, _file, _folder, _mail, _subject, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  Hyperlink? get _result {
    switch (_kind) {
      case LinkKind.web:
        final u = LinkTarget.normalizeWeb(_web.text);
        return u.isEmpty ? null : Hyperlink(url: u, absolute: true);
      case LinkKind.file:
      case LinkKind.folder:
        final raw = (_kind == LinkKind.file ? _file : _folder).text.trim();
        if (raw.isEmpty) return null;
        final (path, absolute) = LinkTarget.storePath(
          raw,
          mapPath: mapPath,
          relative: _relative,
        );
        return Hyperlink(url: path, absolute: absolute);
      case LinkKind.topic:
        if (_topic == null || map.findById(_topic!) == null) return null;
        return Hyperlink(url: LinkTarget.topicUrl(_topic!), absolute: false);
      case LinkKind.email:
        final a = _mail.text.trim();
        if (!a.contains('@')) return null;
        return Hyperlink(
          url: LinkTarget.mailto(a, subject: _subject.text),
          absolute: false,
        );
    }
  }

  void _ok() {
    final r = _result;
    if (r != null) Navigator.pop(context, LinkDialogResult.set(r));
  }

  static const _kinds = [
    (LinkKind.web, Icons.public_rounded),
    (LinkKind.file, Icons.description_outlined),
    (LinkKind.folder, Icons.folder_outlined),
    (LinkKind.topic, Icons.account_tree_outlined),
    (LinkKind.email, Icons.alternate_email_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final nav = widget.mobile
        ? SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                for (final (k, icon) in _kinds)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _NavChip(
                      kind: k,
                      icon: icon,
                      selected: _kind == k,
                      onTap: () => setState(() => _kind = k),
                    ),
                  ),
              ],
            ),
          )
        : Container(
            width: 224,
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: p.chromeLine)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Text(
                    'LINK ZU',
                    style: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 10.5,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                      color: p.textMuted,
                    ),
                  ),
                ),
                for (final (k, icon) in _kinds)
                  _NavItem(
                    kind: k,
                    icon: icon,
                    selected: _kind == k,
                    onTap: () => setState(() => _kind = k),
                  ),
              ],
            ),
          );
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: _body(context),
    );
    final valid = _result != null;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: widget.mobile ? 520 : 680,
        maxHeight: widget.mobile ? 640 : 520,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(AreoleRadius.m),
                  ),
                  child: Icon(Icons.link_rounded, size: 18, color: p.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _existing == null ? 'Link hinzufügen' : 'Link bearbeiten',
                    style: t.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Schließen',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: p.textMuted),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: p.chromeLine),
          if (widget.mobile) ...[
            const SizedBox(height: 10),
            nav,
            Flexible(child: SingleChildScrollView(child: body)),
          ] else
            SizedBox(
              height: 360,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  nav,
                  Expanded(child: SingleChildScrollView(child: body)),
                ],
              ),
            ),
          Divider(height: 1, color: p.chromeLine),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 16, 12),
            child: Row(
              children: [
                if (_existing != null)
                  TextButton.icon(
                    key: const Key('link-remove'),
                    onPressed: () =>
                        Navigator.pop(context, const LinkDialogResult.remove()),
                    icon: Icon(
                      Icons.link_off_rounded,
                      size: 17,
                      color: p.textMuted,
                    ),
                    label: Text(
                      'Link entfernen',
                      style: TextStyle(color: p.textBody),
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Abbrechen'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('link-ok'),
                  onPressed: valid ? _ok : null,
                  child: const Text('OK'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    switch (_kind) {
      case LinkKind.web:
        return _Field(
          label: 'Webadresse',
          help: 'Öffnet im Browser. „https://" wird ergänzt, wenn es fehlt.',
          child: TextField(
            key: const Key('link-web'),
            controller: _web,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              hintText: 'https://intsode.com',
              prefixIcon: Icon(Icons.public_rounded, size: 18),
            ),
            onSubmitted: (_) => _ok(),
          ),
        );
      case LinkKind.file:
      case LinkKind.folder:
        final file = _kind == LinkKind.file;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Field(
              label: file ? 'Datei' : 'Ordner',
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: Key(file ? 'link-file' : 'link-folder'),
                      controller: file ? _file : _folder,
                      decoration: InputDecoration(
                        hintText: file
                            ? r'C:\Dokumente\Packliste.pdf'
                            : r'C:\Dokumente\Reisen',
                        prefixIcon: Icon(
                          file
                              ? Icons.description_outlined
                              : Icons.folder_outlined,
                          size: 18,
                        ),
                      ),
                      onSubmitted: (_) => _ok(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => _browse(file),
                    child: const Text('Durchsuchen …'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _PathMode(
              relative: _relative,
              enabled: mapPath != null,
              onChanged: (v) => setState(() => _relative = v),
            ),
          ],
        );
      case LinkKind.topic:
        return _TopicPicker(
          map: map,
          exclude: widget.topicId,
          selected: _topic,
          search: _search,
          onSelect: (id) => setState(() => _topic = id),
          onConfirm: (id) {
            setState(() => _topic = id);
            _ok();
          },
        );
      case LinkKind.email:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Field(
              label: 'E-Mail-Adresse',
              child: TextField(
                key: const Key('link-mail'),
                controller: _mail,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  hintText: 'name@beispiel.de',
                  prefixIcon: Icon(Icons.alternate_email_rounded, size: 18),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _Field(
              label: 'Betreff',
              child: TextField(
                controller: _subject,
                decoration: const InputDecoration(hintText: 'optional'),
                onSubmitted: (_) => _ok(),
              ),
            ),
          ],
        );
    }
  }

  Future<void> _browse(bool file) async {
    try {
      if (file) {
        final f = await FilePicker.pickFile(dialogTitle: 'Datei für den Link');
        final path = f?.path;
        if (path != null) setState(() => _file.text = path);
      } else {
        final d = await FilePicker.getDirectoryPath(
          dialogTitle: 'Ordner für den Link',
        );
        if (d != null) setState(() => _folder.text = d);
      }
    } catch (_) {
      // Ohne Dateiauswahl (z. B. Web) bleibt die Eingabe von Hand.
    }
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child, this.help});
  final String label;
  final Widget child;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Text(label, style: t.labelLarge),
        const SizedBox(height: 6),
        child,
        if (help != null) ...[
          const SizedBox(height: 6),
          Text(help!, style: t.bodySmall),
        ],
      ],
    );
  }
}

class _PathMode extends StatelessWidget {
  const _PathMode({
    required this.relative,
    required this.enabled,
    required this.onChanged,
  });
  final bool relative;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        border: Border.all(color: p.chromeLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Diesen Link-Pfad speichern als', style: t.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: segmentedStyle(p),
            segments: const [
              ButtonSegment(value: true, label: Text('Relativ')),
              ButtonSegment(value: false, label: Text('Absolut')),
            ],
            selected: {enabled ? relative : false},
            onSelectionChanged: enabled ? (s) => onChanged(s.first) : null,
          ),
          const SizedBox(height: 8),
          Text(
            enabled
                ? 'Relativ zum Ordner der Map – der Link bleibt gültig, wenn '
                      'Map und Datei gemeinsam verschoben werden.'
                : 'Die Map ist noch nicht gespeichert: Der Pfad wird absolut '
                      'abgelegt.',
            style: t.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.kind,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final LinkKind kind;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: InkWell(
        key: Key('link-kind-${kind.name}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : null,
            borderRadius: BorderRadius.circular(AreoleRadius.m),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: selected ? p.accent : p.textBody),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  LinkTarget.kindLabel(kind),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? p.accent : p.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavChip extends StatelessWidget {
  const _NavChip({
    required this.kind,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final LinkKind kind;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      key: Key('link-kind-${kind.name}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(AreoleRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : null,
          borderRadius: BorderRadius.circular(AreoleRadius.pill),
          border: Border.all(color: selected ? p.accent : p.chromeLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: selected ? p.accent : p.textBody),
            const SizedBox(width: 6),
            Text(
              LinkTarget.kindLabel(kind).replaceAll(' in dieser Map', ''),
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: selected ? p.accent : p.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Zweig wählen: Suche + eingerückte Liste aller Zweige (Referenz:
/// „Zu verknüpfenden Zweig auswählen").
class _TopicPicker extends StatefulWidget {
  const _TopicPicker({
    required this.map,
    required this.exclude,
    required this.selected,
    required this.search,
    required this.onSelect,
    required this.onConfirm,
  });
  final MindMap map;
  final String? exclude;
  final String? selected;
  final TextEditingController search;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onConfirm;

  @override
  State<_TopicPicker> createState() => _TopicPickerState();
}

class _TopicPickerState extends State<_TopicPicker> {
  static const _rowH = 32.0;
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    final exclude = widget.exclude;
    final selected = widget.selected;
    final search = widget.search;
    final onSelect = widget.onSelect;
    final onConfirm = widget.onConfirm;
    final p = context.palette;
    final q = search.text.trim().toLowerCase();
    final rows = <(Topic, int)>[];
    void walk(Topic t, int depth) {
      if (t.id != exclude && (q.isEmpty || t.text.toLowerCase().contains(q))) {
        rows.add((t, q.isEmpty ? depth : 0));
      }
      for (final c in t.children) {
        walk(c, depth + 1);
      }
    }

    walk(map.root, 0);
    for (final f in map.floatingTopics) {
      walk(f, 0);
    }
    // Beim ersten Aufbau zum bisherigen Ziel scrollen.
    if (_scroll == null) {
      final i = rows.indexWhere((r) => r.$1.id == selected);
      _scroll = ScrollController(
        initialScrollOffset: i < 0 ? 0 : (i * _rowH - 3 * _rowH).clamp(0, 1e9),
      );
    }
    final target = selected == null ? null : map.findById(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        TextField(
          key: const Key('link-topic-search'),
          controller: search,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Zweig suchen …',
            prefixIcon: Icon(Icons.search_rounded, size: 18),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 260,
          decoration: BoxDecoration(
            border: Border.all(color: p.chromeLine),
            borderRadius: BorderRadius.circular(AreoleRadius.m),
          ),
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    'Kein Zweig gefunden',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  itemExtent: _rowH,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final (t, depth) = rows[i];
                    final sel = t.id == selected;
                    return InkWell(
                      key: Key('link-topic-${t.id}'),
                      onTap: () => onSelect(t.id),
                      onDoubleTap: () => onConfirm(t.id),
                      child: Container(
                        height: 32,
                        color: sel ? p.accentSoft : null,
                        padding: EdgeInsets.only(
                          left: 10 + depth.clamp(0, 8) * 16.0,
                          right: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              depth == 0
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.subdirectory_arrow_right_rounded,
                              size: 14,
                              color: sel ? p.accent : p.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                t.text.isEmpty
                                    ? '(ohne Text)'
                                    : t.text.replaceAll('\n', ' '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: kAreoleFont,
                                  fontSize: 13,
                                  fontWeight: sel
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: sel ? p.accent : p.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        Text(
          target == null
              ? 'Zweig anklicken (Doppelklick übernimmt sofort).'
              : 'Ziel: „${target.text.replaceAll('\n', ' ')}"',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
