// „Neue Map" mit Vorlagen-Galerie (wie in der Referenz Datei → Neu): leere Map,
// Neue Reise aus alter Reise, Areole-Vorlagen, eigene Vorlagen und – falls
// installiert – die Referenz-Vorlagen (.mmat) mit ihrer Vorschau.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../format/mmap/format_ids.dart';
import '../../model/mind_map.dart';
import '../../render/vector/scene_painter.dart';
import '../../render/vector/vector_scene.dart';
import '../export/dialog_frame.dart';
import '../export/map_exporter.dart';
import 'builtin_templates.dart';
import 'template_logic.dart';

/// Was die Galerie zurückgibt.
sealed class GalleryResult {
  const GalleryResult();
}

class GalleryBlank extends GalleryResult {
  const GalleryBlank();
}

class GalleryNewTrip extends GalleryResult {
  const GalleryNewTrip();
}

class GalleryMap extends GalleryResult {
  const GalleryMap(this.map, this.title);
  final MindMap map;
  final String title;
}

/// Eine Kachel der Galerie.
class _Item {
  _Item({
    required this.title,
    required this.description,
    required this.section,
    this.builtin,
    this.file,
    this.icon,
    this.result,
  });

  final String title;
  final String description;
  final String section;
  final MapTemplateInfo? builtin;
  final File? file;
  final IconData? icon;
  final GalleryResult? result;

  Uint8List? _preview;
  bool _previewLoaded = false;
  final Map<Brightness, VectorScene> _scenes = {};

  /// Vorschaubild der Datei (`Preview.png`).
  Uint8List? get filePreview {
    if (!_previewLoaded && file != null) {
      _previewLoaded = true;
      try {
        _preview = previewOf(file!.readAsBytesSync());
      } catch (_) {}
    }
    return _preview;
  }

  /// Live-Vorschau der Areole-Vorlagen (Vektorszene im aktuellen Modus).
  VectorScene? scene(AreolePalette palette) {
    if (builtin == null) return null;
    return _scenes[palette.brightness] ??=
        MapExporter(builtin!.build(), palette: palette).scene();
  }

  Future<GalleryResult> create() async {
    if (result != null) return result!;
    if (builtin != null) return GalleryMap(builtin!.build(), builtin!.title);
    final map = await mapFromTemplateFile(file!.path);
    return GalleryMap(map, title);
  }
}

/// Ordner der installierten Vorlagen von Referenz 17 (deutsch), sonst null.
Directory? installedTemplateDir() {
  if (kIsWeb) return null;
  final local = Platform.environment['LOCALAPPDATA'];
  if (local == null) return null;
  final d =
      Directory(p.joinAll([local, ...refLibraryPath, 'GER', 'Templates']));
  return d.existsSync() ? d : null;
}

Future<GalleryResult?> showTemplateGallery(
  BuildContext context, {
  required UserTemplateStore? userTemplates,
  Directory? installedDir,
}) async {
  // Web: keine eigenen Vorlagen und keine „Neue Reise" (beides braucht Ordner).
  final user = userTemplates == null
      ? const <File>[]
      : await userTemplates.list();
  final installed = <File>[];
  final dir = installedDir ?? installedTemplateDir();
  if (dir != null) {
    try {
      installed.addAll(dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.mmat')));
      installed.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    } catch (_) {}
  }
  if (!context.mounted) return null;
  return showDialog<GalleryResult>(
    context: context,
    // Handy: Vollbild bis unter die Systemleisten (Rahmen hält sie frei).
    useSafeArea: !isCompact(context),
    builder: (_) => TemplateGallery(
      userFiles: user,
      installedFiles: installed,
      installedDir: dir,
      fileTemplates: userTemplates != null,
    ),
  );
}

class TemplateGallery extends StatefulWidget {
  const TemplateGallery({
    super.key,
    this.userFiles = const [],
    this.installedFiles = const [],
    this.installedDir,
    this.fileTemplates = true,
  });

  final List<File> userFiles;
  final List<File> installedFiles;
  final Directory? installedDir;

  /// Vorlagen aus Ordnern (eigene Vorlagen, „Neue Reise aus alter Reise").
  /// Im Browser gibt es keine Ordner – dann nur die Areole-Vorlagen.
  final bool fileTemplates;

  @override
  State<TemplateGallery> createState() => _TemplateGalleryState();
}

class _TemplateGalleryState extends State<TemplateGallery> {
  late final List<_Item> _items = [
    _Item(
      title: 'Leere Map',
      description: 'Nur das Hauptthema – du beginnst mit einem leeren Polster.',
      section: 'Beginnen',
      icon: Icons.add_rounded,
      result: const GalleryBlank(),
    ),
    if (widget.fileTemplates)
      _Item(
        title: 'Neue Reise aus alter Reise',
        description: 'Eine alte Packliste kopieren: alle Haken auf 0, neues '
            'Jahr im Dateinamen (JJJJ_Name.mmap) im selben Ordner.',
        section: 'Beginnen',
        icon: Icons.luggage_outlined,
        result: const GalleryNewTrip(),
      ),
    for (final t in BuiltinTemplates.all)
      _Item(
        title: t.title,
        description: t.description,
        section: 'Areole-Vorlagen',
        builtin: t,
      ),
    for (final f in widget.userFiles)
      _Item(
        title: p.basenameWithoutExtension(f.path),
        description: 'Eigene Vorlage',
        section: 'Meine Vorlagen',
        file: f,
      ),
    for (final f in widget.installedFiles)
      _Item(
        title: p.basenameWithoutExtension(f.path),
        description: 'Installierte Vorlage aus „${p.basename(p.dirname(f.path))}"',
        section: widget.installedDir == null
            ? 'Installierte Vorlagen'
            : 'Installiert · ${p.basename(p.dirname(f.path))}',
        file: f,
      ),
  ];
  late _Item _selected = _items.firstWhere((i) => i.builtin != null);
  bool _busy = false;

  Future<void> _create([_Item? item]) async {
    final it = item ?? _selected;
    setState(() => _busy = true);
    try {
      final r = await it.create();
      if (mounted) Navigator.of(context).pop(r);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(content: Text('Vorlage nicht lesbar: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p0 = context.palette;
    final compact = isCompact(context);
    final sections = <String, List<_Item>>{};
    for (final i in _items) {
      (sections[i.section] ??= []).add(i);
    }
    final gallery = CustomScrollView(slivers: [
      for (final s in sections.entries) ...[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AreoleSpace.l, AreoleSpace.l, AreoleSpace.l, AreoleSpace.s),
          sliver: SliverToBoxAdapter(
            child: Text(s.key.toUpperCase(),
                style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w600,
                    color: p0.textMuted)),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AreoleSpace.l),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: compact ? 180 : 190,
              mainAxisExtent: 158,
              crossAxisSpacing: AreoleSpace.m,
              mainAxisSpacing: AreoleSpace.m,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                final it = s.value[i];
                return _Card(
                  item: it,
                  selected: identical(it, _selected),
                  onTap: () {
                    if (compact || it.result != null) {
                      _create(it);
                    } else {
                      setState(() => _selected = it);
                    }
                  },
                  onDoubleTap: () => _create(it),
                );
              },
              childCount: s.value.length,
            ),
          ),
        ),
      ],
      if (widget.userFiles.isEmpty && widget.fileTemplates)
        SliverPadding(
          padding: const EdgeInsets.all(AreoleSpace.l),
          sliver: SliverToBoxAdapter(
            child: Text(
              'Eigene Vorlagen: Map öffnen → Datei → „Als Vorlage speichern …".',
              style: TextStyle(fontSize: 12, color: p0.textMuted),
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: AreoleSpace.l)),
    ]);
    final detail = _Detail(item: _selected, busy: _busy, onCreate: _create);
    return AreoleDialogFrame(
      title: 'Neue Map',
      subtitle: 'Leer, aus Vorlage oder aus einer alten Reise',
      icon: Icons.note_add_outlined,
      maxWidth: 1100,
      body: compact
          ? gallery
          : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: gallery),
              VerticalDivider(width: 1, color: p0.chromeLine),
              SizedBox(width: 360, child: detail),
            ]),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.item, this.large = false});
  final _Item item;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (item.icon != null) {
      return Container(
        color: p.accentSoft.withValues(alpha: 0.5),
        child: Center(
          child: Icon(item.icon, size: large ? 64 : 34, color: p.accent),
        ),
      );
    }
    final scene = item.scene(p);
    if (scene != null) {
      return Container(
        color: scene.background ?? p.canvas,
        padding: const EdgeInsets.all(4),
        child: CustomPaint(painter: VectorScenePainter(scene)),
      );
    }
    final png = item.filePreview;
    if (png != null) {
      return Container(
        color: const Color(0xFFFFFFFF),
        padding: const EdgeInsets.all(4),
        child: Image.memory(png, fit: BoxFit.contain, gaplessPlayback: true),
      );
    }
    return Center(child: Icon(Icons.account_tree_outlined, color: p.textMuted));
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.item, required this.selected, required this.onTap, required this.onDoubleTap});
  final _Item item;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        side: BorderSide(
            color: selected ? p.accent : p.chromeLine, width: selected ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('template.${item.title}'),
        onTap: onTap,
        onDoubleTap: onDoubleTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _Thumb(item: item)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.chromeLine))),
            child: Text(item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: p.text)),
          ),
        ]),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.item, required this.busy, required this.onCreate});
  final _Item item;
  final bool busy;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.all(AreoleSpace.l),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(item.title,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: p.text)),
        const SizedBox(height: 6),
        Text(item.description,
            style: TextStyle(fontSize: 13, height: 1.45, color: p.textBody)),
        const SizedBox(height: AreoleSpace.l),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AreoleRadius.l),
              border: Border.all(color: p.chromeLine),
            ),
            clipBehavior: Clip.antiAlias,
            child: _Thumb(item: item, large: true),
          ),
        ),
        const SizedBox(height: AreoleSpace.l),
        FilledButton.icon(
          key: const ValueKey('template.create'),
          onPressed: busy ? null : onCreate,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Map erstellen'),
        ),
      ]),
    );
  }
}
