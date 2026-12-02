// Eigenschaften-Tabelle unter dem Zweigtext (Referenz 17 zeigt die
// Zweigeigenschaften als zweispaltige Tabelle am Zweig; berechnete Werte
// fett mit Formel-Symbol).
//
// Reine Berechnung der Zeilen und Zahlenformate; Layout (Messung), Painter
// und Vektor-Export benutzen dieselben Zeilen.

import '../model/mind_map.dart';

class PropertyCardLine {
  const PropertyCardLine(this.name, this.value, {this.computed = false});
  final String name;

  /// Angezeigter Wert (deutsch formatiert), `–` wenn leer.
  final String value;

  /// Ergebnis einer Formel (Referenz: berechnete Eigenschaft).
  final bool computed;
}

// Maße der Tabelle (Layout und Painter).
const propertyCardFontSize = 11.0;
const propertyCardLineH = propertyCardFontSize * 1.45;
const propertyCardPadH = 7.0;
const propertyCardPadV = 3.0;

/// Abstand zwischen Namens- und Wertspalte.
const propertyCardColGap = 10.0;

/// Breite des Formel-Zeichens vor berechneten Werten.
const propertyCardFxW = 11.0;

/// Zeilen der Tabelle für [t] (leer = keine Tabelle).
List<PropertyCardLine> propertyCardLines(Topic t) {
  if (t.properties.isEmpty) return const [];
  final targets = <String>{
    for (final f in t.formulas)
      if (RegExp(r'^\s*\[([^\]]+)\]\s*=').firstMatch(f) case final m?)
        m.group(1)!.trim(),
  };
  return [
    for (final p in t.properties)
      PropertyCardLine(
        p.name,
        formatPropertyValue(p),
        computed: targets.contains(p.name),
      ),
  ];
}

/// Wert einer Eigenschaft für die Anzeige (deutsche Zahlen, Datum, Ja/Nein).
String formatPropertyValue(CustomProperty p) {
  final v = p.value.trim();
  if (v.isEmpty) return '–';
  switch (p.type) {
    case 'number':
    case 'currency':
      final n = double.tryParse(v.replaceAll(',', '.'));
      if (n == null) return v;
      return p.type == 'currency'
          ? '${formatGermanNumber(n, decimals: 2, fixed: true)} €'
          : formatGermanNumber(n);
    case 'date':
      final d = DateTime.tryParse(v);
      if (d == null) return v;
      String two(int x) => x.toString().padLeft(2, '0');
      return '${two(d.day)}.${two(d.month)}.${d.year}';
    case 'boolean':
      return v == 'true' ? 'Ja' : 'Nein';
    default:
      return v;
  }
}

/// `1234.5` → `1.234,5`; [decimals] höchstens (bzw. genau bei [fixed]).
String formatGermanNumber(double n, {int decimals = 3, bool fixed = false}) {
  if (n.isNaN || n.isInfinite) return '–';
  var s = n.abs().toStringAsFixed(decimals);
  if (!fixed && s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  final parts = s.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buf.write('.');
    buf.write(intPart[i]);
  }
  final neg = n < 0 && s.replaceAll(RegExp(r'[0.]'), '').isNotEmpty;
  return '${neg ? '−' : ''}$buf${parts.length > 1 ? ',${parts[1]}' : ''}';
}
