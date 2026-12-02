// Bilder-Sammlung (Referenz: Aufgabenbereich „Bibliothek" → Bilder,
// Hintergründe). Die Clipart-Bibliothek der Referenz wird bewusst NICHT
// übernommen (Urheberrecht). Stattdessen:
//  * eine eigene, lizenzfreie Sammlung: Motive aus den gebündelten Material
//    Icons (Apache-2.0, Lizenz in „Über Areole") als farbige PNGs gerendert,
//  * selbst erzeugte, kachelbare Hintergründe (Papier, Raster, Verläufe),
//  * ein Ordner-Browser für eigene Bilder (Desktop/Android mit Dateipfad).
// Der Dialog liefert die PNG/JPEG-Bytes des gewählten Bilds.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../render/picture_png.dart';
import '../export/dialog_frame.dart';

/// Ein Motiv der eigenen Sammlung.
@immutable
class CollectionMotif {
  const CollectionMotif(this.name, this.icon, this.color);
  final String name;
  final IconData icon;
  final int color;
}

/// Kategorien der eigenen Sammlung (Namen wie Ordner einer Bibliothek).
const Map<String, List<CollectionMotif>> kCollection = {
  'Reise & Packen': [
    CollectionMotif('Koffer', Icons.luggage_rounded, 0xff3170af),
    CollectionMotif('Rucksack', Icons.backpack_rounded, 0xff2e7d4f),
    CollectionMotif('Flugzeug', Icons.flight_rounded, 0xff009fe3),
    CollectionMotif('Zug', Icons.train_rounded, 0xffc2577a),
    CollectionMotif('Fahrrad', Icons.directions_bike_rounded, 0xff2eb100),
    CollectionMotif('Auto', Icons.directions_car_rounded, 0xffe10000),
    CollectionMotif('Wandern', Icons.hiking_rounded, 0xff7e57c2),
    CollectionMotif('Karte', Icons.map_rounded, 0xffc4a224),
    CollectionMotif('Kompass', Icons.explore_rounded, 0xffff7600),
    CollectionMotif('Kamera', Icons.photo_camera_rounded, 0xff101820),
    CollectionMotif('Strand', Icons.beach_access_rounded, 0xff009fe3),
    CollectionMotif('Segeln', Icons.sailing_rounded, 0xff3170af),
    CollectionMotif('Kajak', Icons.kayaking_rounded, 0xff2e7d4f),
    CollectionMotif('Hütte', Icons.cabin_rounded, 0xff8d5a2b),
    CollectionMotif('Lagerfeuer', Icons.local_fire_department_rounded, 0xffff7600),
    CollectionMotif('Pass', Icons.badge_rounded, 0xff6b7378),
  ],
  'Natur & Wetter': [
    CollectionMotif('Berge', Icons.landscape_rounded, 0xff2e7d4f),
    CollectionMotif('Wald', Icons.forest_rounded, 0xff2eb100),
    CollectionMotif('Park', Icons.park_rounded, 0xff2e7d4f),
    CollectionMotif('Blatt', Icons.eco_rounded, 0xff2eb100),
    CollectionMotif('Blume', Icons.local_florist_rounded, 0xffc2577a),
    CollectionMotif('Sonne', Icons.wb_sunny_rounded, 0xffffb300),
    CollectionMotif('Wolke', Icons.cloud_rounded, 0xff6b7378),
    CollectionMotif('Regen', Icons.umbrella_rounded, 0xff009fe3),
    CollectionMotif('Schnee', Icons.ac_unit_rounded, 0xff009fe3),
    CollectionMotif('Wasser', Icons.water_drop_rounded, 0xff3170af),
    CollectionMotif('Mond', Icons.dark_mode_rounded, 0xff7e57c2),
    CollectionMotif('Tier', Icons.pets_rounded, 0xff8d5a2b),
  ],
  'Essen & Trinken': [
    CollectionMotif('Restaurant', Icons.restaurant_rounded, 0xff6b7378),
    CollectionMotif('Kaffee', Icons.local_cafe_rounded, 0xff8d5a2b),
    CollectionMotif('Pizza', Icons.local_pizza_rounded, 0xffff7600),
    CollectionMotif('Brot', Icons.bakery_dining_rounded, 0xffc4a224),
    CollectionMotif('Eis', Icons.icecream_rounded, 0xffc2577a),
    CollectionMotif('Getränk', Icons.local_bar_rounded, 0xff7e57c2),
    CollectionMotif('Einkauf', Icons.shopping_cart_rounded, 0xff3170af),
    CollectionMotif('Kochen', Icons.soup_kitchen_rounded, 0xffe10000),
  ],
  'Arbeit & Projekt': [
    CollectionMotif('Idee', Icons.lightbulb_rounded, 0xffffb300),
    CollectionMotif('Ziel', Icons.flag_rounded, 0xffe10000),
    CollectionMotif('Start', Icons.rocket_launch_rounded, 0xff009fe3),
    CollectionMotif('Team', Icons.groups_rounded, 0xff3170af),
    CollectionMotif('Termin', Icons.event_rounded, 0xffc2577a),
    CollectionMotif('Zeit', Icons.schedule_rounded, 0xff6b7378),
    CollectionMotif('Erledigt', Icons.check_circle_rounded, 0xff2eb100),
    CollectionMotif('Achtung', Icons.warning_rounded, 0xffff7600),
    CollectionMotif('Stern', Icons.star_rounded, 0xffffb300),
    CollectionMotif('Wachstum', Icons.trending_up_rounded, 0xff2e7d4f),
    CollectionMotif('Geld', Icons.savings_rounded, 0xffc2577a),
    CollectionMotif('Lernen', Icons.school_rounded, 0xff7e57c2),
    CollectionMotif('Werkzeug', Icons.build_rounded, 0xff6b7378),
    CollectionMotif('Computer', Icons.computer_rounded, 0xff101820),
    CollectionMotif('Dokument', Icons.description_rounded, 0xff3170af),
    CollectionMotif('Diagramm', Icons.insert_chart_rounded, 0xff009fe3),
  ],
  'Symbole': [
    CollectionMotif('Herz', Icons.favorite_rounded, 0xffe10000),
    CollectionMotif('Daumen hoch', Icons.thumb_up_rounded, 0xff2eb100),
    CollectionMotif('Daumen runter', Icons.thumb_down_rounded, 0xffe10000),
    CollectionMotif('Frage', Icons.help_rounded, 0xff7e57c2),
    CollectionMotif('Info', Icons.info_rounded, 0xff009fe3),
    CollectionMotif('Schloss', Icons.lock_rounded, 0xff6b7378),
    CollectionMotif('Schlüssel', Icons.key_rounded, 0xffc4a224),
    CollectionMotif('Haus', Icons.home_rounded, 0xff3170af),
    CollectionMotif('Ort', Icons.place_rounded, 0xffe10000),
    CollectionMotif('Telefon', Icons.phone_rounded, 0xff2e7d4f),
    CollectionMotif('Post', Icons.mail_rounded, 0xff009fe3),
    CollectionMotif('Person', Icons.person_rounded, 0xff6b7378),
  ],
};

/// Rendert ein Motiv als PNG ([size] px, durchsichtiger Hintergrund).
Future<Uint8List> renderMotif(CollectionMotif m, {int size = 256}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final tp = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(m.icon.codePoint),
      style: TextStyle(
        fontFamily: m.icon.fontFamily,
        package: m.icon.fontPackage,
        fontSize: size * 0.92,
        color: Color(m.color),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas,
      Offset((size - tp.width) / 2, (size - tp.height) / 2));
  tp.dispose();
  return recordingToPng(recorder, size, size);
}

/// Selbst erzeugte, kachelbare Hintergründe.
enum CollectionBackground {
  dots('Punktraster'),
  grid('Karopapier'),
  lines('Linienpapier'),
  blueprint('Blaupause'),
  sand('Sand'),
  sky('Himmel (Verlauf)');

  const CollectionBackground(this.label);
  final String label;
}

Future<Uint8List> renderBackground(CollectionBackground b, {int size = 256}) {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  final s = size.toDouble();
  final r = Rect.fromLTWH(0, 0, s, s);
  switch (b) {
    case CollectionBackground.dots:
      c.drawRect(r, Paint()..color = const Color(0xFFFFFFFF));
      final dot = Paint()..color = const Color(0xFFD5DCE1);
      for (var y = 8.0; y < s; y += 16) {
        for (var x = 8.0; x < s; x += 16) {
          c.drawCircle(Offset(x, y), 1.4, dot);
        }
      }
    case CollectionBackground.grid:
    case CollectionBackground.blueprint:
      final blue = b == CollectionBackground.blueprint;
      c.drawRect(r,
          Paint()..color = blue ? const Color(0xFF1F4E79) : const Color(0xFFFFFFFF));
      final thin = Paint()
        ..color = blue ? const Color(0x55FFFFFF) : const Color(0xFFE2F4FD)
        ..strokeWidth = 1;
      final thick = Paint()
        ..color = blue ? const Color(0x99FFFFFF) : const Color(0xFFB9DDF1)
        ..strokeWidth = 1.4;
      for (var i = 0; i < 16; i++) {
        final v = i * 16.0 + 0.5;
        final p = i % 4 == 0 ? thick : thin;
        c.drawLine(Offset(v, 0), Offset(v, s), p);
        c.drawLine(Offset(0, v), Offset(s, v), p);
      }
    case CollectionBackground.lines:
      c.drawRect(r, Paint()..color = const Color(0xFFFFFDF7));
      final line = Paint()
        ..color = const Color(0xFFDDE7EE)
        ..strokeWidth = 1;
      for (var y = 31.5; y < s; y += 32) {
        c.drawLine(Offset(0, y), Offset(s, y), line);
      }
    case CollectionBackground.sand:
      c.drawRect(r, Paint()..color = const Color(0xFFF6EEDC));
      final rnd = math.Random(7);
      final grain = Paint();
      for (var i = 0; i < 1400; i++) {
        grain.color = Color.fromARGB(18 + rnd.nextInt(30), 150, 120, 70);
        c.drawCircle(Offset(rnd.nextDouble() * s, rnd.nextDouble() * s),
            0.5 + rnd.nextDouble(), grain);
      }
    case CollectionBackground.sky:
      c.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, s),
              const [Color(0xFFE2F4FD), Color(0xFFFFFFFF)]),
      );
  }
  return recordingToPng(recorder, size, size);
}


/// Vorschaubilder der Hintergründe (einmal je Sitzung erzeugt).
final Map<CollectionBackground, Future<Uint8List>> _thumbs = {};

const _imageExtensions = ['.png', '.jpg', '.jpeg', '.gif', '.bmp'];
const _folderPref = 'gestaltung.imageFolder';

/// Öffnet die Sammlung; liefert die Bytes des gewählten Bilds oder null.
Future<Uint8List?> showImageCollection(
  BuildContext context, {
  String title = 'Bild aus der Sammlung',
  bool backgroundsFirst = false,
}) =>
    showDialog<Uint8List>(
      context: context,
      useSafeArea: !isCompact(context),
      builder: (_) => ImageCollectionDialog(
          title: title, backgroundsFirst: backgroundsFirst),
    );

class ImageCollectionDialog extends StatefulWidget {
  const ImageCollectionDialog({
    super.key,
    required this.title,
    this.backgroundsFirst = false,
  });

  final String title;
  final bool backgroundsFirst;

  @override
  State<ImageCollectionDialog> createState() => _ImageCollectionDialogState();
}

class _ImageCollectionDialogState extends State<ImageCollectionDialog> {
  late String _tab = widget.backgroundsFirst ? 'Hintergründe' : kCollection.keys.first;
  String? _folder;
  List<File> _files = const [];

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _loadFolder();
  }

  Future<void> _loadFolder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final f = prefs.getString(_folderPref);
      if (f != null && mounted) _setFolder(f, remember: false);
    } catch (_) {
      // Einstellungen nicht verfügbar (Tests) – ohne Ordner weiter.
    }
  }

  void _setFolder(String path, {bool remember = true}) {
    final dir = Directory(path);
    var files = <File>[];
    try {
      files = [
        for (final e in dir.listSync())
          if (e is File &&
              _imageExtensions.any((x) => e.path.toLowerCase().endsWith(x)))
            e,
      ]..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    } catch (_) {
      files = [];
    }
    setState(() {
      _folder = path;
      _files = files;
    });
    if (remember) {
      SharedPreferences.getInstance()
          .then((p) => p.setString(_folderPref, path))
          .catchError((_) => false);
    }
  }

  Future<void> _chooseFolder() async {
    final dir = await FilePicker.getDirectoryPath(
        dialogTitle: 'Ordner mit eigenen Bildern');
    if (dir != null) _setFolder(dir);
  }

  Future<void> _pick(Future<Uint8List> Function() make) async {
    final bytes = await make();
    if (mounted) Navigator.pop(context, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final tabs = [
      if (widget.backgroundsFirst) 'Hintergründe',
      ...kCollection.keys,
      if (!widget.backgroundsFirst) 'Hintergründe',
      if (!kIsWeb) 'Eigener Ordner',
    ];
    Widget tile({
      required Key key,
      required String label,
      required Widget child,
      required VoidCallback onTap,
    }) =>
        Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 500),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            onTap: onTap,
            child: Container(
              width: 92,
              padding: const EdgeInsets.all(AreoleSpace.s),
              decoration: BoxDecoration(
                color: p.chromeRaised,
                borderRadius: BorderRadius.circular(AreoleRadius.l),
                border: Border.all(color: p.chromeLine),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 64, height: 64, child: child),
                const SizedBox(height: 4),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(color: p.textMuted)),
              ]),
            ),
          ),
        );

    final List<Widget> items;
    if (_tab == 'Hintergründe') {
      items = [
        for (final b in CollectionBackground.values)
          tile(
            key: Key('collection-bg-${b.name}'),
            label: b.label,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AreoleRadius.m),
              child: FutureBuilder<Uint8List>(
                future: _thumbs[b] ??= renderBackground(b, size: 128),
                builder: (_, s) => s.data == null
                    ? const SizedBox()
                    : Image.memory(s.data!, fit: BoxFit.cover),
              ),
            ),
            onTap: () => _pick(() => renderBackground(b)),
          ),
      ];
    } else if (_tab == 'Eigener Ordner') {
      items = [
        for (final f in _files)
          tile(
            key: Key('collection-file-${f.uri.pathSegments.last}'),
            label: f.uri.pathSegments.last,
            child: Image.file(f, fit: BoxFit.contain, cacheWidth: 128),
            onTap: () => _pick(f.readAsBytes),
          ),
      ];
    } else {
      items = [
        for (final m in kCollection[_tab]!)
          tile(
            key: Key('collection-${m.name}'),
            label: m.name,
            child: Icon(m.icon, size: 56, color: Color(m.color)),
            onTap: () => _pick(() => renderMotif(m)),
          ),
      ];
    }

    return AreoleDialogFrame(
      title: widget.title,
      subtitle: 'Eigene, lizenzfreie Motive und Bilder aus einem Ordner',
      icon: Icons.collections_outlined,
      maxWidth: 720,
      maxHeight: 640,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
              AreoleSpace.l, AreoleSpace.m, AreoleSpace.l, 0),
          child: Row(children: [
            for (final name in tabs)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  key: Key('collection-tab-$name'),
                  label: Text(name),
                  selected: _tab == name,
                  onSelected: (_) => setState(() => _tab = name),
                ),
              ),
          ]),
        ),
        if (_tab == 'Eigener Ordner')
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AreoleSpace.l, AreoleSpace.m, AreoleSpace.l, 0),
            child: Row(children: [
              Expanded(
                child: Text(
                  _folder ?? 'Noch kein Ordner gewählt.',
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: p.textMuted),
                ),
              ),
              TextButton.icon(
                key: const Key('collection-folder'),
                onPressed: _chooseFolder,
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('Ordner wählen …'),
              ),
            ]),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AreoleSpace.l),
            child: items.isEmpty
                ? Text(
                    'Keine Bilder (PNG, JPG, GIF, BMP) in diesem Ordner.',
                    style: t.bodyMedium?.copyWith(color: p.textMuted),
                  )
                : Wrap(spacing: 8, runSpacing: 8, children: items),
          ),
        ),
      ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
      ],
    );
  }
}
