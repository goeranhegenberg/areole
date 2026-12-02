// Zuordnung der Areole-Symbole zu den Symbolen eines Fremdformats.
//
// Areole-Symbole sind die Stock-Symbole des .mmap-Formats (`Topic.icons`
// enthält deren URN). Außerhalb von `lib/format/mmap` werden sie über ihren
// **Namen** angesprochen (`FlagRed`, `Check` …, Katalog [areoleIconNames]),
// damit Format-Pakete keine Format-Kennungen kennen müssen.
//
// Jedes Format-Paket legt seine Tabelle in seinem Ordner ab, z. B.
//   const xmindIcons = IconMapping('xmind', [
//     ('FlagRed', 'flag-red'),
//     ('Check', 'task-done'),
//   ]);
// Die erste Zeile je Richtung gewinnt (mehrere Fremd-Symbole dürfen auf ein
// Areole-Symbol zeigen und umgekehrt). Was sich nicht zuordnen lässt, bleibt
// beim Lesen in der `ForeignSource` und wird beim Schreiben als Verlust
// gemeldet ([unmappedCount]) – nie als ungültiges Symbol ins Modell schreiben.

import '../../model/mind_map.dart';
import '../mmap/format_ids.dart';
import '../stock_icons.dart';

/// Namen aller Areole-Symbole (ohne Präfix), z. B. `FlagRed`.
final List<String> areoleIconNames = [
  for (final urn in mmapStockIconEmoji.keys) areoleIconName(urn),
];

/// Name eines Areole-Symbols aus seiner URN (`FlagRed`); unbekannte Werte
/// bleiben unverändert.
String areoleIconName(String urn) =>
    urn.startsWith(kUrn) ? urn.substring(kUrn.length) : urn;

/// URN eines Areole-Symbols aus seinem Namen (für `Topic.icons`).
String areoleIconUrn(String name) =>
    name.contains(':') ? name : '$kUrn$name';

/// Ist [name] ein Symbol aus dem Areole-Katalog?
bool isAreoleIcon(String name) => isMmapStockIcon(areoleIconUrn(name));

/// Tabelle Areole-Symbol ↔ Format-Symbol.
class IconMapping {
  const IconMapping(this.formatId, this.pairs);

  /// Format, zu dem die Tabelle gehört.
  final String formatId;

  /// (Areole-Name, Format-Kennung).
  final List<(String, String)> pairs;

  /// Format-Kennung für ein Areole-Symbol (URN oder Name), null = keine.
  String? toForeign(String urnOrName) {
    final name = areoleIconName(urnOrName);
    for (final (a, f) in pairs) {
      if (a == name) return f;
    }
    return null;
  }

  /// URN für `Topic.icons` zu einer Format-Kennung, null = keine.
  String? toAreole(String foreign) {
    for (final (a, f) in pairs) {
      if (f == foreign) return areoleIconUrn(a);
    }
    return null;
  }

  /// Wie viele Symbole von [map] das Format nicht darstellen kann.
  int unmappedCount(MindMap map) {
    var n = 0;
    void walk(Topic t) {
      n += t.icons.where((i) => toForeign(i) == null).length;
      t.children.forEach(walk);
      t.callouts.forEach(walk);
    }

    walk(map.root);
    map.floatingTopics.forEach(walk);
    return n;
  }
}
