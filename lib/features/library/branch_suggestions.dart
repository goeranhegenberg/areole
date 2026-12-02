// Zweig-Vorschläge aus früheren Maps (eigene Areole-Funktion; lokal, ohne
// Cloud/KI – nicht zu verwechseln mit „Smart Fill" der Referenz, der bedingten
// Füllfarbe in `lib/features/smartfill/`): Für den gewählten Zweig sammelt Areole
// die Unterzweige gleichnamiger Zweige aus den anderen `.mmap` im selben
// Ordner. Packlisten-Fall: unter „Hygiene" erscheinen Zahnbürste, Deo …
// aus den früheren Reisen, häufigste zuerst.
//
// Die Dateien werden nur gelesen (nie geschrieben/gesperrt); der Index wird
// im Hintergrund-Isolate gebaut und je Ordner nach Änderungszeit gecacht.

import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../../format/mmap/mmap_reader.dart';
import '../../model/mind_map.dart';

/// Ein Vorschlag: Text (Schreibweise der neuesten Map) und in wie vielen
/// Maps er unter dem gleichnamigen Zweig vorkam.
class BranchSuggestion {
  const BranchSuggestion(this.text, this.count, this.lastSeen);
  final String text;
  final int count;

  /// Name der neuesten Map, in der er vorkam.
  final String lastSeen;
}

/// Vergleichsschlüssel: klein, Leerraum zusammengefasst.
String suggestionKey(String s) =>
    s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Index „Elternzweig → Unterzweige" über mehrere Maps (nur Text, damit er
/// zwischen Isolates kopiert werden kann).
class SuggestionIndex {
  SuggestionIndex(this.maps, this._children);

  /// Anzahl der gelesenen Maps.
  final int maps;

  /// Elternschlüssel → Kindschlüssel → (Anzahl, Text, neueste Map, Rang).
  final Map<String, Map<String, (int, String, String, int)>> _children;

  static final empty = SuggestionIndex(0, const {});

  /// Baut den Index aus [files] (sortiert alt → neu nach Dateiname, damit
  /// die Schreibweise der neuesten Map gewinnt).
  static SuggestionIndex build(List<String> files) {
    final sorted = [...files]..sort();
    final out = <String, Map<String, (int, String, String, int)>>{};
    var maps = 0;
    for (var rank = 0; rank < sorted.length; rank++) {
      final f = sorted[rank];
      MindMap map;
      try {
        map = MmapReader.read(File(f).readAsBytesSync());
      } catch (_) {
        continue;
      }
      maps++;
      final name = p.basenameWithoutExtension(f);
      // Je Map zählt ein Kind unter einem Elternnamen höchstens einmal.
      final seen = <String>{};
      for (final t in map.allTopics) {
        if (t.children.isEmpty || t.text.trim().isEmpty) continue;
        final parent = suggestionKey(t.text);
        final bucket = out.putIfAbsent(parent, () => {});
        for (final c in t.children) {
          final text = c.text.trim();
          if (text.isEmpty) continue;
          final k = suggestionKey(text);
          if (!seen.add('$parent\u0001$k')) continue;
          final old = bucket[k];
          bucket[k] = ((old?.$1 ?? 0) + 1, text, name, rank);
        }
      }
    }
    return SuggestionIndex(maps, out);
  }

  /// Vorschläge für [parent]: Unterzweige gleichnamiger Zweige, die [parent]
  /// noch nicht hat; häufigste und neueste zuerst.
  List<BranchSuggestion> suggestionsFor(Topic parent, {int max = 12}) {
    final bucket = _children[suggestionKey(parent.text)];
    if (bucket == null) return const [];
    final have = {for (final c in parent.children) suggestionKey(c.text)};
    final list = [
      for (final e in bucket.entries)
        if (!have.contains(e.key)) e.value,
    ]..sort((a, b) {
        final c = b.$1.compareTo(a.$1);
        return c != 0 ? c : b.$4.compareTo(a.$4);
      });
    return [
      for (final v in list.take(max)) BranchSuggestion(v.$2, v.$1, v.$3),
    ];
  }
}

/// Liefert und cacht den Index je Ordner (neu, wenn sich Dateien ändern).
class SuggestionStore {
  SuggestionStore._();
  static final instance = SuggestionStore._();

  /// Index im Hintergrund-Isolate bauen (Tests: false = direkt).
  static bool useIsolate = true;

  final Map<String, (String, SuggestionIndex)> _cache = {};
  final Map<String, Future<SuggestionIndex>> _pending = {};

  /// `.mmap`-Dateien im Ordner von [mapPath] ohne die Map selbst.
  /// Android-Dokument-URIs (`content://…`) haben keinen lesbaren Ordner.
  static List<String> siblingMaps(String mapPath) {
    if (mapPath.contains('://')) return const [];
    try {
      final dir = Directory(p.dirname(mapPath));
      if (!dir.existsSync()) return const [];
      final self = p.normalize(mapPath).toLowerCase();
      return [
        for (final f in dir.listSync().whereType<File>())
          if (p.extension(f.path).toLowerCase() == '.mmap' &&
              !p.basename(f.path).startsWith(r'~$') &&
              p.normalize(f.path).toLowerCase() != self)
            f.path,
      ];
    } on FileSystemException {
      return const [];
    }
  }

  static String _signature(List<String> files) {
    final parts = <String>[];
    for (final f in files) {
      try {
        parts.add('$f@${File(f).lastModifiedSync().millisecondsSinceEpoch}');
      } catch (_) {}
    }
    parts.sort();
    return parts.join('|');
  }

  /// Sofort verfügbarer Index (null = noch nicht gebaut; [load] starten).
  SuggestionIndex? peek(String mapPath) {
    final dir = p.dirname(mapPath);
    return _cache[dir]?.$2;
  }

  /// Baut den Index (im Hintergrund-Isolate) bzw. liefert ihn aus dem Cache.
  Future<SuggestionIndex> load(String mapPath) {
    final dir = p.dirname(mapPath);
    final files = siblingMaps(mapPath);
    final sig = _signature(files);
    final hit = _cache[dir];
    if (hit != null && hit.$1 == sig) return Future.value(hit.$2);
    if (!useIsolate) {
      final index = SuggestionIndex.build(files);
      _cache[dir] = (sig, index);
      return Future.value(index);
    }
    return _pending[dir] ??= _buildInIsolate(files)
        .then((index) {
          _cache[dir] = (sig, index);
          return index;
        })
        .whenComplete(() => _pending.remove(dir));
  }

  /// Nur für Tests: Cache leeren.
  void clear() {
    _cache.clear();
    _pending.clear();
  }
}

/// Eigene Funktion, damit der Isolate-Abschluss nur die Dateiliste mitnimmt.
Future<SuggestionIndex> _buildInIsolate(List<String> files) async {
  try {
    return await Isolate.run(() => SuggestionIndex.build(files));
  } catch (_) {
    // Ohne Isolate (z. B. Web/Einschränkungen) direkt bauen.
    return SuggestionIndex.build(files);
  }
}
