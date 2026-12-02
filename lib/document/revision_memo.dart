// Merker für Werte, die aus einem Dokument abgeleitet sind (Zählungen,
// Listen, Layouts): gilt, bis sich das Dokument ändert. Schlüssel sind die
// Revision und das Map-Objekt (Undo/Redo tauscht die Map aus) sowie ein
// optionaler Zusatzschlüssel (Kalender, Projektion …), verglichen mit `==`.

import '../model/mind_map.dart';
import 'map_document.dart';

class RevisionMemo<T> {
  bool _valid = false;
  int _revision = -1;
  MindMap? _map;
  Object? _key;
  late T _value;

  /// Gemerkter Wert für [doc] (und [key]); sonst [compute] und merken.
  T of(MapDocument doc, T Function() compute, {Object? key}) {
    if (_valid &&
        _revision == doc.revision &&
        identical(_map, doc.map) &&
        _key == key) {
      return _value;
    }
    _value = compute();
    _revision = doc.revision;
    _map = doc.map;
    _key = key;
    _valid = true;
    return _value;
  }

  /// Vergisst den Wert (nächster Abruf rechnet neu).
  void invalidate() => _valid = false;
}
