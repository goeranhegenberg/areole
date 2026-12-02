// Hilfen für die Tests der Text-Formate.

import 'dart:convert';
import 'dart:typed_data';

/// Text → Bytes (UTF-8).
Uint8List utf8Bytes(String s) => Uint8List.fromList(utf8.encode(s));

/// Text-Datei kanonisch: Zeilen ohne Rand-Leerraum, Leerzeilen weg.
String canonicalLines(Uint8List bytes) => utf8
    .decode(bytes)
    .replaceAll('\r\n', '\n')
    .split('\n')
    .map((l) => l.trim())
    .where((l) => l.isNotEmpty)
    .join('\n');

/// Notiz-XHTML mit einem Absatz.
String noteXhtml(String s) =>
    '<html xmlns="http://www.w3.org/1999/xhtml"><p>$s</p></html>';
