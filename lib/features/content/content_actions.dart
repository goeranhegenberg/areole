// Befehle für Inhalte am Zweig (Notiz, Link, Anhänge, Bild, Tags,
// Eigenschaften). Jede Änderung ist ein Undo-Schritt über
// `MapDocument.mutate` und wirkt – wo die Referenz es auch tut – auf alle
// ausgewählten Zweige.

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../shell/commands.dart';
import 'content_store.dart';
import 'link_target.dart';
import 'pick_image.dart';

abstract final class ContentActions {
  // ------------------------------------------------------------ Notiz

  /// Notiz setzen (null/leer = entfernen).
  static void setNote(MapDocument doc, String topicId, String? xhtml) {
    final t = doc.findById(topicId);
    if (t == null || t.notesXhtml == xhtml) return;
    doc.mutate(xhtml == null ? 'Notiz entfernen' : 'Notiz bearbeiten', () {
      doc.findById(topicId)?.notesXhtml = xhtml;
    });
  }

  static void removeNotes(MapDocument doc) {
    final ids = [
      for (final t in doc.selectedTopics)
        if (t.notesXhtml != null) t.id,
    ];
    if (ids.isEmpty) return;
    doc.mutate('Notizen entfernen', () {
      for (final id in ids) {
        doc.findById(id)?.notesXhtml = null;
      }
    });
  }

  // ------------------------------------------------------------ Link

  /// Link an allen ausgewählten Zweigen setzen bzw. (null) entfernen.
  static void setLink(MapDocument doc, Hyperlink? link) {
    final sel = doc.selectedTopics;
    if (sel.isEmpty) return;
    final ids = sel.map((t) => t.id).toList();
    doc.mutate(link == null ? 'Link entfernen' : 'Link setzen', () {
      for (final id in ids) {
        doc.findById(id)?.hyperlink = link == null
            ? null
            : Hyperlink(url: link.url, absolute: link.absolute);
      }
    });
  }

  /// Öffnet den Link von [t]: Zweig in dieser Map auswählen, sonst Browser,
  /// Mail-Programm bzw. Explorer/Standard-App.
  static Future<void> openLink(CommandContext ctx, Topic t) async {
    final link = t.hyperlink;
    if (link == null) return;
    final opener = mapLinkOpener;
    if (opener != null && await opener(ctx, link.url, t.id)) return;
    await openUrl(ctx, link.url);
  }

  /// Öffnet Links auf andere Maps in Areole statt extern (gesetzt vom
  /// Bereich „Verknüpfte Maps"); liefert true, wenn der Link behandelt wurde.
  static Future<bool> Function(CommandContext ctx, String url, String fromId)?
  mapLinkOpener;

  /// Öffnet ein Link-Ziel (auch Links in Notizen).
  static Future<void> openUrl(CommandContext ctx, String url) async {
    final doc = ctx.doc;
    if (doc == null || url.trim().isEmpty) return;
    final link = Hyperlink(url: url);
    final target = LinkTarget.topicIdOf(link.url);
    if (target != null) {
      if (doc.findById(target) == null) {
        ctx.toast(
          'Der verlinkte Zweig ist nicht mehr in dieser Map. '
          '${keysText('Link bearbeiten (Strg+K)')} und neu wählen.',
        );
        return;
      }
      doc.select(target);
      ctx.canvas?.centerOnTopic(target);
      return;
    }
    final Uri uri;
    switch (LinkTarget.kindOf(link.url)) {
      case LinkKind.web:
        uri = Uri.parse(LinkTarget.normalizeWeb(link.url));
      case LinkKind.email:
        uri = Uri.parse(link.url);
      case LinkKind.file:
      case LinkKind.folder:
      case LinkKind.topic:
        final path = LinkTarget.resolvePath(link.url, mapPath: doc.path);
        if (!kIsWeb &&
            !File(path).existsSync() &&
            !Directory(path).existsSync()) {
          ctx.toast(
            'Fehlerhafter Link: „$path" gibt es nicht (verschoben oder '
            'umbenannt?). Link bearbeiten (${keysText('Strg+K')}) und neu wählen.',
          );
          return;
        }
        uri = Uri.file(path);
    }
    await _launch(ctx, uri);
  }

  static Future<void> _launch(CommandContext ctx, Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) {
        ctx.toast(
          '„$uri" ließ sich nicht öffnen: Keine App für diesen Typ gefunden.',
        );
      }
    } catch (e) {
      ctx.toast('„$uri" ließ sich nicht öffnen: $e');
    }
  }

  // ------------------------------------------------------------ Anhänge

  /// Datei(en) wählen und am Fokus-Zweig einbetten (Strg+Umschalt+H).
  static Future<void> pickAttachments(CommandContext ctx) async {
    final doc = ctx.doc;
    final t = doc?.primary;
    if (doc == null || t == null) return;
    final files = <(String, Uint8List)>[];
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'Dateien anhängen',
      );
      for (final f in picked) {
        files.add((f.name, await f.readAsBytes()));
      }
    } catch (e) {
      ctx.toast('Dateiauswahl nicht möglich: $e');
      return;
    }
    if (files.isEmpty) return;
    addAttachments(doc, t.id, files);
    ctx.toast(
      files.length == 1
          ? '„${files.single.$1}" angehängt (in der Map gespeichert).'
          : '${files.length} Dateien angehängt (in der Map gespeichert).',
    );
  }

  /// Bettet Dateien als `bin/`-Einträge ein und hängt sie an [topicId].
  static void addAttachments(
    MapDocument doc,
    String topicId,
    List<(String, Uint8List)> files,
  ) {
    if (files.isEmpty) return;
    doc.mutate('Dateien anhängen', () {
      final t = doc.findById(topicId);
      if (t == null) return;
      for (final (name, bytes) in files) {
        final id = ContentStore.addBin(doc.map, bytes);
        t.attachments = [...t.attachments, Attachment(name: name, binId: id)];
      }
    });
  }

  static void removeAttachment(MapDocument doc, String topicId, int index) {
    doc.mutate('Anhang entfernen', () {
      final t = doc.findById(topicId);
      if (t == null || index < 0 || index >= t.attachments.length) return;
      t.attachments = [...t.attachments]..removeAt(index);
    });
  }

  static void renameAttachment(
    MapDocument doc,
    String topicId,
    int index,
    String name,
  ) {
    final n = name.trim();
    if (n.isEmpty) return;
    doc.mutate('Anhang umbenennen', () {
      final t = doc.findById(topicId);
      if (t == null || index < 0 || index >= t.attachments.length) return;
      final a = t.attachments[index];
      t.attachments = [...t.attachments]
        ..[index] = Attachment(name: n, binId: a.binId, source: a.source);
    });
  }

  /// Anhang temporär entpacken und mit der Standard-App öffnen.
  static Future<void> openAttachment(CommandContext ctx, Attachment a) async {
    final doc = ctx.doc;
    if (doc == null) return;
    // Web: kein Temp-Ordner und keine Standard-App – herunterladen.
    if (kIsWeb) return saveAttachmentAs(ctx, a);
    try {
      final path = await ContentStore.extractAttachment(doc.map, a);
      await _launch(ctx, Uri.file(path));
    } catch (e) {
      ctx.toast(e is StateError ? e.message : 'Öffnen fehlgeschlagen: $e');
    }
  }

  /// Anhang an einem frei gewählten Ort speichern.
  static Future<void> saveAttachmentAs(CommandContext ctx, Attachment a) async {
    final doc = ctx.doc;
    if (doc == null) return;
    final bytes = ContentStore.binBytes(doc.map, a.binId);
    if (bytes == null) {
      ctx.toast('Der Anhang „${a.name}" fehlt in der Datei.');
      return;
    }
    try {
      final target = await FilePicker.saveFile(
        dialogTitle: 'Anhang speichern unter',
        fileName: ContentStore.safeFileName(a.name),
        bytes: bytes,
      );
      if (target == null) return;
      final path = target.scheme == 'file' ? target.toFilePath() : null;
      if (!kIsWeb && path != null && !File(path).existsSync()) {
        await File(path).writeAsBytes(bytes, flush: true);
      }
      ctx.toast('Gespeichert: ${path == null ? target : p.basename(path)}');
    } catch (e) {
      ctx.toast('Speichern fehlgeschlagen: $e');
    }
  }

  // ------------------------------------------------------------ Bild

  /// Bild aus Datei am Fokus-Zweig einfügen (ersetzt ein vorhandenes).
  static Future<void> pickImage(CommandContext ctx) async {
    final doc = ctx.doc;
    final t = doc?.primary;
    if (doc == null || t == null) return;
    final f = await pickImageFile(
      title: 'Bild einfügen',
      onError: ctx.toast,
      extensions: const [...kImageFileExtensions, 'webp'],
    );
    if (f == null) return;
    final ok = await setImage(doc, t.id, f.bytes);
    if (!ok) {
      ctx.toast('„${f.name}" ist kein lesbares Bild (PNG, JPG, GIF, BMP).');
    }
  }

  /// Bild aus der Zwischenablage einfügen.
  static Future<void> pasteImage(CommandContext ctx) async {
    final doc = ctx.doc;
    final t = doc?.primary;
    if (doc == null || t == null) return;
    Uint8List? bytes;
    try {
      bytes = await Pasteboard.image;
    } catch (_) {
      bytes = null;
    }
    if (bytes == null || bytes.isEmpty) {
      ctx.toast(
        'In der Zwischenablage ist kein Bild. Bild kopieren (z. B. '
        'Bildschirmausschnitt) und erneut versuchen.',
      );
      return;
    }
    final ok = await setImage(doc, t.id, bytes);
    if (!ok) ctx.toast('Das Bild in der Zwischenablage ist nicht lesbar.');
  }

  /// Legt [bytes] als Bild an [topicId] ab (Größe aus den Pixeln, max. 50 mm).
  static Future<bool> setImage(
    MapDocument doc,
    String topicId,
    Uint8List bytes,
  ) async {
    final px = await ContentStore.imageSize(bytes);
    if (px == null) return false;
    final mm = ContentStore.imageSizeMm(px);
    doc.mutate('Bild einfügen', () {
      final t = doc.findById(topicId);
      if (t == null) return;
      final id = ContentStore.addBin(doc.map, bytes);
      t.image = TopicImage(binId: id, width: mm.width, height: mm.height);
    });
    return true;
  }

  static void removeImage(MapDocument doc) {
    final ids = [
      for (final t in doc.selectedTopics)
        if (t.image != null) t.id,
    ];
    if (ids.isEmpty) return;
    doc.mutate('Bild entfernen', () {
      for (final id in ids) {
        doc.findById(id)?.image = null;
      }
    });
  }

  static void setImagePosition(MapDocument doc, ImagePosition? position) {
    final ids = [
      for (final t in doc.selectedTopics)
        if (t.image != null) t.id,
    ];
    if (ids.isEmpty) return;
    doc.mutate('Bildposition', () {
      for (final id in ids) {
        doc.findById(id)?.imagePosition = position;
      }
    });
  }

  /// Bildgröße in mm setzen (Seitenverhältnis bleibt).
  static void setImageWidth(MapDocument doc, String topicId, double widthMm) {
    final t = doc.findById(topicId);
    final img = t?.image;
    if (img == null) return;
    final aspect = (img.width ?? 1) <= 0
        ? 0.75
        : (img.height ?? (img.width! * 0.75)) / (img.width ?? 1);
    double r(double v) => (v * 100).roundToDouble() / 100;
    doc.mutate('Bildgröße ändern', () {
      final i = doc.findById(topicId)?.image;
      if (i == null) return;
      i
        ..width = r(widthMm)
        ..height = r(widthMm * aspect);
    });
  }

  /// Originalgröße (Pixel bei 96 dpi, max. 50 mm).
  static Future<void> resetImageSize(MapDocument doc, String topicId) async {
    final img = doc.findById(topicId)?.image;
    if (img == null) return;
    final bytes = ContentStore.binBytes(doc.map, img.binId);
    final px = bytes == null ? null : await ContentStore.imageSize(bytes);
    if (px == null) return;
    final mm = ContentStore.imageSizeMm(px);
    doc.mutate('Bildgröße zurücksetzen', () {
      final i = doc.findById(topicId)?.image;
      if (i == null) return;
      i
        ..width = mm.width
        ..height = mm.height;
    });
  }

  // ------------------------------------------------------------ Tags

  /// Alle Tags der Map (für Vorschläge), nach Häufigkeit.
  static List<String> allTags(MindMap map) {
    final count = <String, int>{};
    for (final t in map.allTopics) {
      for (final g in t.tags) {
        count[g] = (count[g] ?? 0) + 1;
      }
    }
    return count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!));
  }

  /// Tag an allen ausgewählten Zweigen ergänzen.
  static void addTag(MapDocument doc, String tag) {
    // „#Tag" wie beim Tippen am Zweig in Referenz 24.
    final g = tag.trim().replaceFirst(RegExp(r'^#+'), '').trim();
    if (g.isEmpty) return;
    final ids = [
      for (final t in doc.selectedTopics)
        if (!t.tags.contains(g)) t.id,
    ];
    if (ids.isEmpty) return;
    doc.mutate('Tag setzen', () {
      for (final id in ids) {
        final t = doc.findById(id);
        if (t != null) t.tags = [...t.tags, g];
      }
    });
  }

  static void removeTag(MapDocument doc, String tag) {
    final ids = [
      for (final t in doc.selectedTopics)
        if (t.tags.contains(tag)) t.id,
    ];
    if (ids.isEmpty) return;
    doc.mutate('Tag entfernen', () {
      for (final id in ids) {
        final t = doc.findById(id);
        if (t != null) t.tags = [...t.tags]..remove(tag);
      }
    });
  }

  // ------------------------------------------------------------ Eigenschaften

  /// Namen und Typen aller Eigenschaften der Map (für Vorschläge).
  static Map<String, String> allProperties(MindMap map) => {
    for (final t in map.allTopics)
      for (final pr in t.properties) pr.name: pr.type,
  };

  /// Eigenschaft setzen bzw. hinzufügen (an allen ausgewählten Zweigen).
  static void setProperty(
    MapDocument doc,
    String name,
    String value, {
    String type = 'text',
  }) {
    final n = name.trim();
    if (n.isEmpty || doc.selectedTopics.isEmpty) return;
    final ids = doc.selectedTopics.map((t) => t.id).toList();
    doc.mutate('Eigenschaft setzen', () {
      for (final id in ids) {
        final t = doc.findById(id);
        if (t == null) continue;
        final i = t.properties.indexWhere((x) => x.name == n);
        final list = [...t.properties];
        final pr = CustomProperty(name: n, value: value, type: type);
        if (i < 0) {
          list.add(pr);
        } else {
          list[i] = pr;
        }
        t.properties = list;
      }
    });
  }

  static void renameProperty(
    MapDocument doc,
    String topicId,
    String oldName,
    String newName,
  ) {
    final n = newName.trim();
    if (n.isEmpty || n == oldName) return;
    doc.mutate('Eigenschaft umbenennen', () {
      final t = doc.findById(topicId);
      if (t == null) return;
      t.properties = [
        for (final pr in t.properties)
          if (pr.name == oldName)
            CustomProperty(name: n, value: pr.value, type: pr.type)
          else if (pr.name != n)
            pr,
      ];
    });
  }

  static void removeProperty(MapDocument doc, String topicId, String name) {
    doc.mutate('Eigenschaft entfernen', () {
      final t = doc.findById(topicId);
      if (t == null) return;
      t.properties = [...t.properties]..removeWhere((x) => x.name == name);
    });
  }
}
