// Smart Fill wie die Referenz 17 (Erweitert → Smart Fill): bis zu drei
// Bedingungen über eine Zahl-Eigenschaft des Zweigs bestimmen seine
// Füllfarbe. Die Farbe überschreibt die manuelle Füllfarbe; ist keine
// Bedingung erfüllt, gilt die gewöhnliche Füllfarbe. Bei mehreren erfüllten
// Bedingungen gewinnt die letzte (Hinweis im Dialog der Referenz).
//
// Format (per COM mit Referenz 17 geprüft): am Thema
// `ap:ConditionalRules/ap:ConditionalRule FormulaText="[Gewicht]>1"
// FormulaVersion="2" TargetTopicFillColor="ffff0000"`. Die Referenz wertet nur
// Zahlen aus (`==`, `!=`, `>`, `>=`, `<`, `<=`, Punkt als Dezimaltrenner);
// Text- und Ja/Nein-Vergleiche färben dort nicht. Reines Dart.

import 'mind_map.dart';
import 'property_number.dart';

/// Vergleich einer Smart-Fill-Bedingung (Reihenfolge wie im Dialog der
/// Referenz).
enum SmartFillOp {
  equal('==', 'Gleich'),
  notEqual('!=', 'Nicht gleich'),
  greater('>', 'Größer als'),
  greaterOrEqual('>=', 'Größer als oder gleich'),
  less('<', 'Kleiner als'),
  lessOrEqual('<=', 'Kleiner als oder gleich');

  const SmartFillOp(this.symbol, this.label);
  final String symbol;
  final String label;

  bool test(double a, double b) => switch (this) {
        equal => a == b,
        notEqual => a != b,
        greater => a > b,
        greaterOrEqual => a >= b,
        less => a < b,
        lessOrEqual => a <= b,
      };
}

/// Eine Bedingung: Eigenschaft, Vergleich, Wert → Füllfarbe.
class SmartFillRule {
  SmartFillRule({
    required this.property,
    required this.op,
    required this.value,
    required this.color,
    this.sourceText,
  }) : understood = true;

  /// Regel aus dem Formeltext der Datei; null, wenn er nicht der Form
  /// `[Name] op Zahl` entspricht (der Text bleibt dann trotzdem erhalten, siehe
  /// [SmartFillRule.raw]).
  static SmartFillRule? parse(String formulaText, Argb color) {
    final m = _pattern.firstMatch(formulaText.trim());
    if (m == null) return null;
    final op = SmartFillOp.values
        .where((o) => o.symbol == m.group(2))
        .firstOrNull;
    final v = double.tryParse(m.group(3)!);
    if (op == null || v == null) return null;
    return SmartFillRule(
      property: m.group(1)!.trim(),
      op: op,
      value: v,
      color: color,
      sourceText: formulaText,
    );
  }

  /// Unverständlicher Formeltext aus der Datei – wird unverändert
  /// zurückgeschrieben, wertet in Areole aber nie aus.
  SmartFillRule.raw(String formulaText, this.color)
      : property = '',
        op = SmartFillOp.equal,
        value = 0,
        sourceText = formulaText,
        understood = false;

  static final _pattern =
      RegExp(r'^\[([^\]]+)\]\s*(==|!=|>=|<=|>|<)\s*(-?\d+(?:\.\d+)?)$');

  String property;
  SmartFillOp op;
  double value;
  Argb color;

  /// Areole kennt die Bedingung (sonst nur Durchreichen).
  final bool understood;

  /// Formeltext, wie er in der Datei stand (null = neu angelegt).
  final String? sourceText;

  /// Formeltext für die Datei (`[Gewicht]>1`, wie die Referenz ihn liest).
  String get formulaText {
    if (!understood) return sourceText ?? '';
    final own = '[$property]${op.symbol}${_number(value)}';
    // Unverändert gelesene Regel: Originaltext behalten (Leerzeichen …).
    final orig = sourceText;
    if (orig != null) {
      final back = parse(orig, color);
      if (back != null &&
          back.property == property &&
          back.op == op &&
          back.value == value) {
        return orig;
      }
    }
    return own;
  }

  static String _number(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  SmartFillRule copy() => understood
      ? SmartFillRule(
          property: property,
          op: op,
          value: value,
          color: color,
          sourceText: sourceText,
        )
      : SmartFillRule.raw(sourceText ?? '', color);

  bool sameAs(SmartFillRule o) =>
      o.formulaText == formulaText && o.color == color;

  /// Zahlwert der Eigenschaft [property] am Zweig, null = fehlt/keine Zahl.
  /// Zahl- und Währungseigenschaften verstehen Tausenderpunkte und
  /// Währungszeichen wie die Formeln; alle anderen (Text, Ja/Nein …) zählen
  /// nur als reine Zahl (die Referenz färbt nur bei Zahlen).
  double? valueOf(Topic t) {
    for (final p in t.properties) {
      if (p.name != property) continue;
      return switch (p.type) {
        'number' || 'currency' => parsePropertyNumber(p.value),
        _ => double.tryParse(p.value.trim().replaceAll(',', '.')),
      };
    }
    return null;
  }

  bool matches(Topic t) {
    if (!understood) return false;
    final v = valueOf(t);
    return v != null && op.test(v, value);
  }
}

/// Höchstens so viele Bedingungen erlaubt die Referenz.
const kMaxSmartFillRules = 3;

/// Füllfarbe aus Smart Fill, null = keine Bedingung erfüllt.
Argb? smartFillColor(Topic t) {
  Argb? hit;
  for (final r in t.smartFill) {
    if (r.matches(t)) hit = r.color;
  }
  return hit;
}

/// Wirksame Füllfarbe des Zweigs: Smart Fill vor der manuellen Farbe.
Argb? effectiveFill(Topic t) => smartFillColor(t) ?? t.fillColor;

bool smartFillEquals(List<SmartFillRule> a, List<SmartFillRule> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!a[i].sameAs(b[i])) return false;
  }
  return true;
}
