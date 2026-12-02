// Rohdaten einer gelesenen Canvas-Datei an den Modellobjekten
// (`ForeignSource('canvas', …)`) und gemeinsame Hilfen für Reader und Writer.
// Die Maps sind die Original-JSON-Objekte; der Writer kopiert sie, bevor er
// etwas überschreibt (die Quellen teilen sich auch Undo-Kopien).

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import 'canvas_layout.dart';

/// Format-ID von JSON Canvas (auch in `ForeignSource.formatId`).
const canvasFormatId = 'canvas';

/// Schlüssel der Areole-Zusatzdaten (an Knoten, Kanten und der Datei).
const canvasExtraKey = 'areole';

/// Version der Zusatzdaten.
const canvasExtraVersion = '1.0';

typedef Json = Map<String, Object?>;

/// Die ganze Datei: übrige Schlüssel, Knoten und Kanten, die kein Zweig,
/// keine Umrandung und keine Verbindung wurden (mit ihrer Stelle in der
/// Datei), und ob die Datei Areole-Zusatzdaten hatte.
class CanvasDocSource {
  CanvasDocSource({
    required this.top,
    required this.otherNodes,
    required this.otherEdges,
    required this.marked,
  });

  final Json top;
  final List<(int, Json)> otherNodes;
  final List<(int, Json)> otherEdges;

  /// Die Datei trug `"areole": {…}` (dann gilt die Kanten-Reihenfolge).
  final bool marked;
}

/// Ein Zweig: sein Knoten, die Kante zum Elternzweig bzw. Besitzer und
/// Prüfwerte dessen, was beim Lesen aus dem sichtbaren Inhalt kam.
class CanvasTopicSource {
  CanvasTopicSource({
    required this.node,
    required this.index,
    required this.contentKey,
    required this.colorKey,
    this.edge,
    this.edgeIndex,
  });

  final Json node;
  final int index;

  /// [topicContentKey] beim Lesen: unverändert → Knoteninhalt bleibt roh.
  final String contentKey;

  /// [topicColorKey] beim Lesen: unverändert → Knotenfarbe bleibt roh.
  final String colorKey;
  Json? edge;
  int? edgeIndex;
}

/// Eine Verbindung (Kante) oder Umrandung (Gruppe) samt Prüfwert.
class CanvasItemSource {
  CanvasItemSource(this.json, this.index, this.key);
  final Json json;
  final int index;
  final String key;
}

// ---------------------------------------------------------------- Prüfwerte

String _hash(List<int>? bytes) {
  if (bytes == null) return '-';
  var h = 0x811c9dc5;
  for (final b in bytes) {
    h ^= b;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return '${bytes.length}:${h.toRadixString(16)}';
}

/// Inhalt eines Zweigs, wie er im Knoten sichtbar ist.
String topicContentKey(Topic t, MapMedia? media) => jsonEncode([
      t.text,
      t.notesXhtml,
      t.hyperlink?.url,
      t.hyperlink?.absolute,
      t.image == null ? null : _hash(media?.read(t.image!.binId)),
      t.image?.width,
      t.attachments.map((a) => '${a.name}=${_hash(media?.read(a.binId))}').join(';'),
      t.icons.join(','),
    ]);

String topicColorKey(Topic t) => '${t.fillColor}|${t.lineColor}';

String relationshipKey(Relationship r) => jsonEncode([
      r.fromId,
      r.toId,
      r.label,
      r.color,
      r.startArrow?.name,
      r.endArrow?.name,
    ]);

String boundaryKey(Boundary b) => '${b.topicId}|${b.fillColor}|${b.lineColor}';

// ---------------------------------------------------------------- Geometrie

/// Rechteck eines Knotens (fehlende Werte = 0).
CanvasRect nodeRect(Json n) => CanvasRect(
      _num(n['x']),
      _num(n['y']),
      _num(n['width']),
      _num(n['height']),
    );

double _num(Object? v) => v is num ? v.toDouble() : 0;

/// Hat Areole diesen Knoten zuletzt selbst angeordnet (und steht er noch da)?
bool nodeIsManaged(Json n) {
  final ex = n[canvasExtraKey];
  if (ex is! Map) return false;
  final at = ex['at'];
  if (at is! List || at.length != 4) return false;
  final r = nodeRect(n);
  return [r.x, r.y, r.width, r.height]
      .asMap()
      .entries
      .every((e) => at[e.key] is num && (at[e.key] as num).toDouble() == e.value);
}

/// Offset in mm von der Mitte von [ref] zur Mitte von [r] (zwei Stellen).
(double, double) offsetBetween(CanvasRect ref, CanvasRect r) {
  double mm(double px) => (px / canvasOffsetPx * 100).roundToDouble() / 100;
  return (mm(r.cx - ref.cx), mm(r.cy - ref.cy));
}

// ---------------------------------------------------------------- Dateien

/// Liefert die Bytes einer Datei im Vault (Pfad wie im `file`-Knoten,
/// relativ zum Vault), null = nicht erreichbar.
typedef CanvasFileResolver = Uint8List? Function(String vaultPath);

final _filesKey = Object();

/// Führt [body] (z. B. `format.read(bytes)`) so aus, dass `file`-Knoten über
/// [files] aufgelöst werden: Bilder werden Bilder, andere Dateien Anhänge.
/// Ohne Auflöser werden sie Links. Die App kennt den Vault (Ordner mit
/// `.obsidian` über der Datei), das Format selbst liest keine Dateien.
T withCanvasFiles<T>(CanvasFileResolver files, T Function() body) =>
    runZoned(body, zoneValues: {_filesKey: files});

/// Der aktuelle Auflöser (aus [withCanvasFiles]) oder null.
CanvasFileResolver? get currentCanvasFiles =>
    Zone.current[_filesKey] as CanvasFileResolver?;
