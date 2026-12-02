// Rohdaten eines Dateiformats an einem Modellobjekt. Reines Dart.
//
// Jedes Modellobjekt mit `source` (MindMap, Topic, Relationship, Boundary,
// TopicImage, Attachment …) darf die Original-Daten der Datei tragen, aus der
// es gelesen wurde. Der Writer desselben Formats kopiert sie und überschreibt
// nur die Felder, die Areole kennt – Unbekanntes (Erweiterungen, fremde
// Stile, Daten anderer Programme) bleibt beim Zurückspeichern erhalten.
//
// - .mmap legt dort aus historischen Gründen direkt das `XmlElement` ab.
// - Alle anderen Formate (auch .areole) verpacken ihre Daten in
//   [ForeignSource] mit ihrer Format-ID: XMind ein JSON-Objekt, Freeplane ein
//   `XmlElement` usw. Ein Writer liest nur Quellen seines eigenen Formats
//   ([sourceOf]); fremde Quellen behandelt er wie „neues Objekt".

/// Rohdaten [raw] des Formats [formatId] (z. B. `'xmind'`).
class ForeignSource {
  const ForeignSource(this.formatId, this.raw);

  /// ID des Formats (`MapFormat.id`), aus dem [raw] stammt.
  final String formatId;

  /// Format-eigene Daten (JSON-Map, XML-Element …). Writer kopieren sie vor
  /// dem Ändern – die Quelle wird auch von Undo-Kopien geteilt.
  final Object raw;

  @override
  String toString() => 'ForeignSource($formatId)';
}

/// Rohdaten von [source], wenn sie aus dem Format [formatId] stammen.
Object? sourceOf(Object? source, String formatId) =>
    source is ForeignSource && source.formatId == formatId ? source.raw : null;
