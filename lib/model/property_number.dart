// Zahlwert eines Eigenschaftstexts (reines Dart), gemeinsam für Formeln
// und Smart Fill.

final _notNumeric = RegExp(r'[^0-9,.\-]');

/// Zahl aus [raw]: Leerzeichen und Zeichen außer Ziffern, `,`, `.`, `-`
/// (Währung, Einheit) entfallen; „1.234,5" (deutsch) und „1234.5" (Datei)
/// werden verstanden. null = leer bzw. keine Zahl.
double? parsePropertyNumber(String raw) {
  final trimmed = raw.trim().replaceAll(' ', '');
  if (trimmed.isEmpty) return null;
  var s = trimmed.replaceAll(_notNumeric, '');
  if (s.contains(',') && s.contains('.')) {
    s = s.lastIndexOf(',') > s.lastIndexOf('.')
        ? s.replaceAll('.', '').replaceAll(',', '.')
        : s.replaceAll(',', '');
  } else {
    s = s.replaceAll(',', '.');
  }
  return double.tryParse(s);
}
