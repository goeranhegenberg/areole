// Bibliothek „Map-Teile" als schwebender Bereich rechts über der Map
// (Referenz: Aufgabenbereich „Bibliothek → Map Parts"): Suche, Kategorien,
// Kacheln mit Vorschau. Klick = als Unterzweig des gewählten Zweigs einfügen,
// Ziehen = an die Stelle auf der Map (davor/danach/Unterzweig/frei).
// Unten: gewählten Zweig als eigenen Map-Teil speichern.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../brainstorm/canvas_drop.dart';
import '../markers/panel_kit.dart' show showTextPrompt;
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'map_parts.dart';

/// Zustand der Bibliothek (einer pro Arbeitsbereich).
class LibraryState extends ChangeNotifier {
  LibraryState._();
  static final LibraryState instance = LibraryState._();

  /// Für Tests: eigener Ordner statt `<AppSupport>/Map-Teile`.
  static Directory? ownDirOverride;

  /// Für Tests: Referenz-Ordner (null = installierte Bibliothek suchen).
  static List<Directory>? installedOverride;

  bool open = false;
  bool loading = false;
  List<MapPartEntry> entries = const [];
  String category = '';
  String query = '';
  Directory? _own;

  Future<Directory> ownDir() async {
    if (ownDirOverride != null) return ownDirOverride!;
    return _own ??= Directory(
      p.join((await getApplicationSupportDirectory()).path, 'Map-Teile'),
    );
  }

  Future<void> reload() async {
    loading = true;
    notifyListeners();
    try {
      entries = MapPartLibrary.scan(
        own: await ownDir(),
        installed: installedOverride,
      );
    } catch (_) {
      entries = const [];
    }
    loading = false;
    notifyListeners();
  }

  void toggle() {
    open = !open;
    if (open && entries.isEmpty && !loading) reload();
    notifyListeners();
  }

  void setCategory(String c) {
    category = c;
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  List<String> get categories {
    final own = entries.where((e) => !e.installed).map((e) => e.category);
    final installed =
        entries.where((e) => e.installed).map((e) => e.category);
    return {...own, ...installed}.toList();
  }

  List<MapPartEntry> get visible {
    final q = query.trim().toLowerCase();
    return [
      for (final e in entries)
        if ((category.isEmpty || e.category == category) &&
            (q.isEmpty ||
                e.name.toLowerCase().contains(q) ||
                e.category.toLowerCase().contains(q)))
          e,
    ];
  }
}

/// Fügt [entry] unter dem gewählten Zweig (sonst dem Hauptthema) ein.
void insertPartAtSelection(CommandContext ctx, MapPartEntry entry) {
  final doc = ctx.doc;
  if (doc == null) return;
  try {
    final part = MapPartLibrary.read(entry.path);
    MapPartLibrary.insertUnder(doc, part, doc.primaryId ?? doc.map.root.id);
  } catch (e) {
    ctx.toast('Map-Teil „${entry.name}" ließ sich nicht lesen: $e');
  }
}

/// Speichert den gewählten Zweig als Map-Teil (fragt nach dem Namen).
Future<void> saveSelectionAsPart(CommandContext ctx) async {
  final doc = ctx.doc;
  final topic = doc?.primary;
  if (doc == null || topic == null) return;
  final name = await showTextPrompt(
    ctx.context,
    title: 'Als Map-Teil speichern',
    initial: topic.text,
    hint: 'Name des Map-Teils',
    confirm: 'Speichern',
  );
  if (name == null) return;
  final lib = LibraryState.instance;
  try {
    final file = await MapPartLibrary.save(
      doc.map,
      topic,
      dir: await lib.ownDir(),
      name: name,
    );
    await lib.reload();
    ctx.toast('Map-Teil „${p.basenameWithoutExtension(file.path)}" '
        'gespeichert (Meine Map-Teile).');
  } catch (e) {
    ctx.toast('Map-Teil nicht gespeichert: $e');
  }
}

Widget libraryOverlay(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  bool mobile,
) => Positioned.fill(
  child: ListenableBuilder(
    listenable: Listenable.merge([LibraryState.instance, tab.document]),
    builder: (context, _) {
      final lib = LibraryState.instance;
      if (!lib.open) return const SizedBox.shrink();
      final panel = LibraryPanel(ctx: ctx, mobile: mobile);
      return Stack(
        children: [
          Positioned.fill(child: CanvasDropTarget(tab: tab)),
          if (mobile)
            Positioned(left: 0, right: 0, bottom: 0, height: 360, child: panel)
          else
            Positioned(top: 12, right: 12, bottom: 76, width: 300, child: panel),
        ],
      );
    },
  ),
);

class LibraryPanel extends StatelessWidget {
  const LibraryPanel({super.key, required this.ctx, required this.mobile});
  final CommandContext ctx;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lib = LibraryState.instance;
    final items = lib.visible;
    final radius = mobile
        ? const BorderRadius.vertical(top: Radius.circular(AreoleRadius.xl))
        : BorderRadius.circular(AreoleRadius.xl);
    return Material(
      key: const Key('library-panel'),
      color: p.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: p.chromeLine),
      ),
      elevation: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: AreoleShadows.float(p.brightness),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
              child: Row(
                children: [
                  Icon(Icons.widgets_outlined, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Map-Teile',
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Neu einlesen',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.refresh_rounded, size: 18, color: p.textMuted),
                    onPressed: lib.reload,
                  ),
                  IconButton(
                    key: const Key('library-close'),
                    tooltip: 'Schließen',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, size: 18, color: p.textMuted),
                    onPressed: lib.toggle,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                key: const Key('library-search'),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                  hintText: 'Map-Teile suchen',
                ),
                onChanged: lib.setQuery,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 30,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final c in ['', ...lib.categories])
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: ChoiceChip(
                        key: Key('library-cat-$c'),
                        label: Text(c.isEmpty ? 'Alle' : c),
                        selected: lib.category == c,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        labelStyle: TextStyle(
                          fontFamily: kAreoleFont,
                          fontSize: 12,
                          color: lib.category == c ? p.accent : p.textBody,
                        ),
                        onSelected: (_) => lib.setCategory(c),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: lib.loading
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          lib.entries.isEmpty
                              ? 'Noch keine Map-Teile. Zweig wählen und unten '
                                    '„Als Map-Teil speichern".'
                              : 'Kein Map-Teil passt zur Suche.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 12.5,
                            color: p.textMuted,
                          ),
                        ),
                      ),
                    )
                  : GridView.builder(
                      key: const Key('library-grid'),
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                      gridDelegate:
                          SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: mobile ? 170 : 140,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 1.05,
                          ),
                      itemCount: items.length,
                      itemBuilder: (context, i) =>
                          _PartTile(ctx: ctx, entry: items[i]),
                    ),
            ),
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.chromeLine)),
              ),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: OutlinedButton.icon(
                key: const Key('library-save'),
                onPressed: ctx.doc?.primary == null
                    ? null
                    : () => saveSelectionAsPart(ctx),
                icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                label: const Text('Zweig als Map-Teil speichern'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PartTile extends StatelessWidget {
  const _PartTile({required this.ctx, required this.entry});
  final CommandContext ctx;
  final MapPartEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final preview = entry.preview;
    final tile = Container(
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        border: Border.all(color: p.chromeLine),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                // Vorschauen sind helle Referenz-Bilder: auf Weiß zeigen.
                color: AreoleColors.white,
                borderRadius: BorderRadius.circular(AreoleRadius.m),
              ),
              clipBehavior: Clip.antiAlias,
              child: preview == null
                  ? Icon(Icons.account_tree_outlined, color: p.textMuted)
                  : Image.memory(
                      preview,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.account_tree_outlined, color: p.textMuted),
                    ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            entry.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 11.5,
              height: 1.2,
              fontWeight: FontWeight.w500,
              color: p.text,
            ),
          ),
          Text(
            entry.installed ? 'Installiert · ${entry.category}' : entry.category,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 10,
              color: p.textMuted,
            ),
          ),
        ],
      ),
    );
    return Draggable<CanvasDrop>(
      key: ValueKey('part-${entry.path}'),
      data: CanvasDrop.insert((doc, target) {
        try {
          MapPartLibrary.insert(
            doc,
            MapPartLibrary.read(entry.path),
            target,
            mmPerPx: ctx.canvas?.mmPerPx ?? 25.4 / 96,
          );
        } catch (e) {
          ctx.toast('Map-Teil „${entry.name}" ließ sich nicht lesen: $e');
        }
      }),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Transform.translate(
        offset: const Offset(-55, -50),
        child: SizedBox(
          width: 110,
          height: 100,
          child: Opacity(opacity: 0.85, child: Material(child: tile)),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: tile),
      child: Tooltip(
        message: 'Klicken: unter dem gewählten Zweig einfügen · '
            'Ziehen: an eine Stelle der Map',
        waitDuration: const Duration(milliseconds: 700),
        child: InkWell(
          borderRadius: BorderRadius.circular(AreoleRadius.l),
          onTap: () => insertPartAtSelection(ctx, entry),
          child: tile,
        ),
      ),
    );
  }
}
