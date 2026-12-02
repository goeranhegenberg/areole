// Wörter eines Texts wie die Referenz: durch Leerraum (Leerzeichen,
// Tabulatoren, Zeilenumbrüche) getrennte Teile. Reines Dart.

final _whitespace = RegExp(r'\s+');

/// Wörter von [text] (leere Teile entfallen).
List<String> splitWords(String text) =>
    text.split(_whitespace).where((w) => w.isNotEmpty).toList();

/// Anzahl der Wörter von [text].
int wordCount(String text) =>
    text.split(_whitespace).where((w) => w.isNotEmpty).length;
