// Map-Berechnungen wie in Referenz 17 („Formeln", „AutoCalc").
//
// Die Referenz speichert eine Formel als Text am Zweig
// (`ap:TopicFormulas/ap:Formula FormulaText="[Ziel]=SUM(Descendants[Wert])"
// FormulaVersion="2"`); die linke Seite ist eine Zweigeigenschaft, die als
// `IsFormulaTarget`/`ReadOnly` markiert wird und den zuletzt berechneten Wert
// trägt. Areole liest und schreibt genau dieses Format (Funktions- und
// Bereichsnamen englisch wie in der Datei) und versteht beim Eintippen auch
// die deutschen Namen der Oberfläche (SUMME, Nachfolger …).
//
// Reines Dart, keine Flutter-Imports.

import 'dart:math' as math;

import '../../model/mind_map.dart';
import '../../model/property_number.dart';

/// Zweigbereich einer Formel (Referenz: „Bereich").
enum FormulaRange {
  self('Self', 'Selbst'),
  parent('Parent', 'Übergeordnet'),
  branch('Branch', 'Zweig'),
  children('Children', 'Untergeordnet'),
  descendants('Descendants', 'Nachfolger'),
  siblings('Siblings', 'Gleichgeordnet'),
  ancestors('Ancestors', 'Vorgänger'),
  centralTopic('CentralTopic', 'Hauptthema'),
  mapTopics('MapTopics', 'Mapzweige'),
  callouts('Callouts', 'Anmerkungen'),
  floating('Floating', 'Freistehend');

  const FormulaRange(this.keyword, this.label);

  /// Schlüsselwort in der Datei.
  final String keyword;

  /// Deutscher Name wie in Referenz 17.
  final String label;

  /// Mehrere Zweige (nur in Funktionen sinnvoll)?
  bool get isMulti => this != self && this != parent && this != centralTopic;
}

/// Eingebaute Funktionen (Datei: englisch, Oberfläche: deutsch).
enum FormulaFunction {
  sum('SUM', 'SUMME', 'Summe'),
  average('AVERAGE', 'MITTELWERT', 'Mittelwert'),
  count('COUNT', 'ANZAHL', 'Anzahl'),
  min('MIN', 'MIN', 'Minimum'),
  max('MAX', 'MAX', 'Maximum');

  const FormulaFunction(this.keyword, this.german, this.label);
  final String keyword;
  final String german;
  final String label;
}

/// Fehler beim Lesen oder Rechnen einer Formel (deutsche Meldung).
class FormulaException implements Exception {
  FormulaException(this.message);
  final String message;

  @override
  String toString() => message;
}

// ------------------------------------------------------------------ Ausdruck

sealed class FormulaExpr {
  const FormulaExpr();
}

class NumberExpr extends FormulaExpr {
  const NumberExpr(this.value);
  final double value;
}

/// `Bereich[Eigenschaft]`, ohne Bereich = [FormulaRange.self].
class PropertyExpr extends FormulaExpr {
  const PropertyExpr(this.range, this.name);
  final FormulaRange range;
  final String name;
}

class CallExpr extends FormulaExpr {
  const CallExpr(this.function, this.args);
  final FormulaFunction function;
  final List<FormulaExpr> args;
}

class UnaryExpr extends FormulaExpr {
  const UnaryExpr(this.operand);
  final FormulaExpr operand;
}

class BinaryExpr extends FormulaExpr {
  const BinaryExpr(this.op, this.left, this.right);

  /// `+ - * / ^`
  final String op;
  final FormulaExpr left;
  final FormulaExpr right;
}

/// Eine Formel: `[target] = expression`.
class Formula {
  Formula(this.target, this.expression);

  final String target;
  final FormulaExpr expression;

  /// Liest eine Formel. Mit [target] darf die linke Seite fehlen
  /// (Eingabe im Editor nur „=…" oder nur der Ausdruck).
  static Formula parse(String text, {String? target}) {
    final s = text.trim();
    final lhs = RegExp(r'^\[([^\]]+)\]\s*=(?!=)').firstMatch(s);
    String name;
    String rest;
    if (lhs != null) {
      name = lhs.group(1)!.trim();
      rest = s.substring(lhs.end);
    } else if (target != null) {
      name = target;
      rest = s.startsWith('=') ? s.substring(1) : s;
    } else {
      throw FormulaException(
        'Links fehlt die berechnete Eigenschaft, z. B. „[Gesamt] = …".',
      );
    }
    if (name.isEmpty) {
      throw FormulaException('Die berechnete Eigenschaft braucht einen Namen.');
    }
    final p = _Parser(rest);
    final expr = p.parse();
    return Formula(name, expr);
  }

  /// Linke Seite einer gespeicherten Formel (ohne zu parsen), sonst null.
  static String? targetOf(String text) =>
      RegExp(r'^\s*\[([^\]]+)\]\s*=').firstMatch(text)?.group(1)?.trim();

  /// Text im Dateiformat (englische Schlüsselwörter, Punkt als Dezimal-,
  /// Komma als Listentrenner).
  String toText() => '[$target]=${exprText(expression)}';

  /// Ausdruck als Text. [german] = Schreibweise der Oberfläche.
  static String exprText(FormulaExpr e, {bool german = false}) {
    String num(double v) {
      final s = formatFormulaNumber(v);
      return german ? s.replaceAll('.', ',') : s;
    }

    String go(FormulaExpr e, int parentPrec) {
      switch (e) {
        case NumberExpr(:final value):
          return num(value);
        case PropertyExpr(:final range, :final name):
          final r = range == FormulaRange.self
              ? ''
              : (german ? range.label : range.keyword);
          return '$r[$name]';
        case CallExpr(:final function, :final args):
          final f = german ? function.german : function.keyword;
          return '$f(${args.map((a) => go(a, 0)).join(german ? '; ' : ',')})';
        case UnaryExpr(:final operand):
          return '-${go(operand, 4)}';
        case BinaryExpr(:final op, :final left, :final right):
          final prec = _precedence[op]!;
          // `^` ist rechtsassoziativ, die anderen links.
          final l = go(left, op == '^' ? prec + 1 : prec);
          final r = go(right, op == '^' ? prec : prec + 1);
          final s = '$l$op$r';
          return prec < parentPrec ? '($s)' : s;
      }
    }

    return go(e, 0);
  }

  /// Alle in der Formel benutzten Eigenschaftsnamen.
  Set<String> get inputs {
    final out = <String>{};
    void walk(FormulaExpr e) {
      switch (e) {
        case PropertyExpr(:final name):
          out.add(name);
        case CallExpr(:final args):
          args.forEach(walk);
        case UnaryExpr(:final operand):
          walk(operand);
        case BinaryExpr(:final left, :final right):
          walk(left);
          walk(right);
        case NumberExpr():
          break;
      }
    }

    walk(expression);
    return out;
  }
}

const _precedence = {'+': 1, '-': 1, '*': 2, '/': 2, '^': 3};

/// Zahl ohne überflüssige Nachkommastellen und Rundungsrauschen
/// (`12.5`, `0.3` statt `0.30000000000000004`), Punkt als Dezimaltrenner.
String formatFormulaNumber(double v) {
  if (v.isNaN || v.isInfinite) return '0';
  final r = double.parse(v.toStringAsFixed(10));
  if (r == r.roundToDouble() && r.abs() < 1e15) return r.toInt().toString();
  var s = r.toStringAsFixed(10);
  s = s.replaceFirst(RegExp(r'0+$'), '');
  return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
}

class _Parser {
  _Parser(this.src);
  final String src;
  int pos = 0;

  FormulaExpr parse() {
    _skip();
    if (pos >= src.length) {
      throw FormulaException('Rechts vom „=" fehlt die Berechnung.');
    }
    final e = _sum(0);
    _skip();
    if (pos < src.length) {
      throw FormulaException('Unerwartetes Zeichen „${src[pos]}" an Stelle '
          '${pos + 1}.');
    }
    return e;
  }

  void _skip() {
    while (pos < src.length && src[pos].trim().isEmpty) {
      pos++;
    }
  }

  bool _eat(String ch) {
    _skip();
    if (pos < src.length && src[pos] == ch) {
      pos++;
      return true;
    }
    return false;
  }

  FormulaExpr _sum(int depth) {
    var left = _product(depth);
    while (true) {
      _skip();
      if (pos >= src.length) return left;
      final c = src[pos];
      if (c != '+' && c != '-') return left;
      pos++;
      left = BinaryExpr(c, left, _product(depth));
    }
  }

  FormulaExpr _product(int depth) {
    var left = _power(depth);
    while (true) {
      _skip();
      if (pos >= src.length) return left;
      final c = src[pos];
      if (c != '*' && c != '/') return left;
      pos++;
      left = BinaryExpr(c, left, _power(depth));
    }
  }

  FormulaExpr _power(int depth) {
    final base = _unary(depth);
    if (_eat('^')) return BinaryExpr('^', base, _power(depth));
    return base;
  }

  FormulaExpr _unary(int depth) {
    if (_eat('-')) return UnaryExpr(_unary(depth));
    if (_eat('+')) return _unary(depth);
    return _atom(depth);
  }

  FormulaExpr _atom(int depth) {
    _skip();
    if (pos >= src.length) {
      throw FormulaException('Die Formel endet zu früh.');
    }
    final c = src[pos];
    if (c == '(') {
      pos++;
      final e = _sum(depth);
      if (!_eat(')')) throw FormulaException('Eine „)" fehlt.');
      return e;
    }
    if (c == '[') return PropertyExpr(FormulaRange.self, _bracket());
    if (_isDigit(c) || c == '.' || c == ',') return _number(depth);
    final word = RegExp(r'[A-Za-zÄÖÜäöüß_]+').matchAsPrefix(src, pos);
    if (word == null) {
      throw FormulaException('Unerwartetes Zeichen „$c" an Stelle ${pos + 1}.');
    }
    final w = word.group(0)!;
    pos = word.end;
    final fn = _function(w);
    if (fn != null) {
      if (!_eat('(')) {
        throw FormulaException('Nach ${fn.german} gehört eine „(".');
      }
      final args = <FormulaExpr>[];
      if (!_eat(')')) {
        do {
          args.add(_sum(depth + 1));
        } while (_eat(';') || _eat(','));
        if (!_eat(')')) throw FormulaException('Eine „)" fehlt.');
      }
      if (args.isEmpty) {
        throw FormulaException('${fn.german}() braucht mindestens einen Wert.');
      }
      return CallExpr(fn, args);
    }
    final range = _range(w);
    if (range != null) {
      _skip();
      if (pos >= src.length || src[pos] != '[') {
        throw FormulaException('Nach „${range.label}" gehört eine '
            'Eigenschaft in [ ].');
      }
      return PropertyExpr(range, _bracket());
    }
    throw FormulaException('„$w" ist weder Funktion (SUMME, MITTELWERT, '
        'ANZAHL, MIN, MAX) noch Bereich (Nachfolger, Untergeordnet …).');
  }

  String _bracket() {
    _skip();
    final end = src.indexOf(']', pos);
    if (end < 0) throw FormulaException('Eine „]" fehlt.');
    final name = src.substring(pos + 1, end).trim();
    pos = end + 1;
    if (name.isEmpty) throw FormulaException('Leerer Eigenschaftsname „[ ]".');
    return name;
  }

  FormulaExpr _number(int depth) {
    final start = pos;
    while (pos < src.length && (_isDigit(src[pos]) || src[pos] == '.')) {
      pos++;
    }
    // Komma als Dezimaltrenner (deutsche Eingabe), außer als Listentrenner
    // innerhalb einer Funktion („SUMME(1,5)" bleibt zwei Werte).
    if (depth == 0 &&
        pos + 1 < src.length &&
        src[pos] == ',' &&
        _isDigit(src[pos + 1]) &&
        !src.substring(start, pos).contains('.')) {
      pos++;
      while (pos < src.length && _isDigit(src[pos])) {
        pos++;
      }
    }
    final raw = src.substring(start, pos).replaceAll(',', '.');
    final v = double.tryParse(raw);
    if (v == null) throw FormulaException('„$raw" ist keine Zahl.');
    return NumberExpr(v);
  }

  static bool _isDigit(String c) =>
      c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

  static FormulaFunction? _function(String w) {
    final u = w.toUpperCase();
    for (final f in FormulaFunction.values) {
      if (f.keyword == u || f.german == u) return f;
    }
    if (u == 'AVG' || u == 'DURCHSCHNITT') return FormulaFunction.average;
    return null;
  }

  static FormulaRange? _range(String w) {
    final l = w.toLowerCase();
    for (final r in FormulaRange.values) {
      if (r.keyword.toLowerCase() == l || r.label.toLowerCase() == l) return r;
    }
    return switch (l) {
      'unterzweige' => FormulaRange.children,
      'kinder' => FormulaRange.children,
      'eltern' => FormulaRange.parent,
      _ => null,
    };
  }
}

// ------------------------------------------------------------------ Rechnen

/// Ergebnis einer Neuberechnung.
class FormulaResult {
  /// Fehlermeldung je (Themen-ID, Ziel-Eigenschaft).
  final Map<(String, String), String> errors = {};

  /// Wurde mindestens ein Wert im Modell geändert?
  bool changed = false;
}

/// Wertet alle Formeln einer Map aus.
class FormulaEngine {
  FormulaEngine(this.map) {
    void walk(Topic t, Topic? parent) {
      _parents[t] = parent;
      for (final c in t.children) {
        walk(c, t);
      }
      for (final c in t.callouts) {
        _calloutOwner[c] = t;
        walk(c, null);
      }
    }

    walk(map.root, null);
    for (final f in map.floatingTopics) {
      walk(f, null);
    }
  }

  final MindMap map;
  final _parents = Map<Topic, Topic?>.identity();
  final _calloutOwner = Map<Topic, Topic>.identity();
  final _memo = <(Topic, String), double?>{};
  final _active = <(Topic, String)>{};
  final _parsed = <String, Object>{};

  /// Wurzel aller Rechnungen: alle Formeln neu berechnen und die Ergebnisse
  /// in die Ziel-Eigenschaften schreiben (Typ Zahl, falls neu).
  static FormulaResult recalculate(MindMap map) {
    final engine = FormulaEngine(map);
    final result = FormulaResult();
    for (final t in map.allTopics.toList()) {
      engine._recalcTopic(t, result);
      for (final c in t.callouts) {
        engine._recalcTopic(c, result);
      }
    }
    return result;
  }

  /// Hat die Map überhaupt Formeln? (schneller Vorabtest)
  static bool hasFormulas(MindMap map) {
    for (final t in map.allTopics) {
      if (t.formulas.isNotEmpty) return true;
      for (final c in t.callouts) {
        if (c.formulas.isNotEmpty) return true;
      }
    }
    return false;
  }

  void _recalcTopic(Topic t, FormulaResult result) {
    for (final text in t.formulas) {
      final target = Formula.targetOf(text);
      if (target == null) continue;
      String? value;
      try {
        final v = valueOf(t, target);
        value = v == null ? '' : formatFormulaNumber(v);
      } on FormulaException catch (e) {
        result.errors[(t.id, target)] = e.message;
        value = '';
      }
      final i = t.properties.indexWhere((p) => p.name == target);
      if (i < 0) {
        t.properties = [
          ...t.properties,
          CustomProperty(name: target, value: value, type: 'number'),
        ];
        result.changed = true;
      } else {
        final p = t.properties[i];
        final numeric = p.type == 'number' || p.type == 'currency';
        if (p.value != value || !numeric) {
          final list = [...t.properties];
          list[i] = CustomProperty(
            name: target,
            value: value,
            type: numeric ? p.type : 'number',
          );
          t.properties = list;
          result.changed = true;
        }
      }
    }
  }

  Formula? _formulaFor(Topic t, String name) {
    for (final text in t.formulas) {
      if (Formula.targetOf(text) != name) continue;
      final cached = _parsed[text];
      if (cached is Formula) return cached;
      if (cached is FormulaException) throw cached;
      try {
        final f = Formula.parse(text);
        _parsed[text] = f;
        return f;
      } on FormulaException catch (e) {
        _parsed[text] = e;
        rethrow;
      }
    }
    return null;
  }

  /// Zahlwert der Eigenschaft [name] an [t] (berechnet oder eingetragen),
  /// null = nicht vorhanden / keine Zahl.
  double? valueOf(Topic t, String name) {
    final key = (t, name);
    if (_memo.containsKey(key)) return _memo[key];
    final formula = _formulaFor(t, name);
    double? v;
    if (formula != null) {
      if (!_active.add(key)) {
        throw FormulaException('Zirkelbezug: „$name" hängt von sich selbst ab.');
      }
      try {
        v = _eval(formula.expression, t);
      } finally {
        _active.remove(key);
      }
    } else {
      v = numericValue(t, name);
    }
    _memo[key] = v;
    return v;
  }

  /// Eingetragener Zahlwert (Zahl, Währung, Ja/Nein = 1/0).
  static double? numericValue(Topic t, String name) {
    for (final p in t.properties) {
      if (p.name != name) continue;
      if (p.type == 'boolean') return p.value == 'true' ? 1 : 0;
      return parsePropertyNumber(p.value);
    }
    return null;
  }

  double? _eval(FormulaExpr e, Topic t) {
    switch (e) {
      case NumberExpr(:final value):
        return value;
      case PropertyExpr(:final range, :final name):
        final topics = rangeTopics(t, range);
        if (range.isMulti) {
          // Bereich ohne Funktion: wie die Referenz als Summe.
          return _aggregate(FormulaFunction.sum, [
            for (final x in topics) valueOf(x, name),
          ]);
        }
        return topics.isEmpty ? null : valueOf(topics.first, name);
      case CallExpr(:final function, :final args):
        final values = <double?>[];
        for (final a in args) {
          if (a is PropertyExpr) {
            for (final x in rangeTopics(t, a.range)) {
              values.add(valueOf(x, a.name));
            }
          } else {
            values.add(_eval(a, t));
          }
        }
        return _aggregate(function, values);
      case UnaryExpr(:final operand):
        final v = _eval(operand, t);
        return v == null ? null : -v;
      case BinaryExpr(:final op, :final left, :final right):
        // Fehlende Werte zählen beim Rechnen als 0 (die Referenz zeigt dann
        // ebenfalls ein Ergebnis statt eines Fehlers).
        final a = _eval(left, t) ?? 0;
        final b = _eval(right, t) ?? 0;
        switch (op) {
          case '+':
            return a + b;
          case '-':
            return a - b;
          case '*':
            return a * b;
          case '/':
            if (b == 0) throw FormulaException('Division durch 0.');
            return a / b;
          default:
            return math.pow(a, b).toDouble();
        }
    }
  }

  static double? _aggregate(FormulaFunction f, List<double?> raw) {
    final v = raw.whereType<double>().toList();
    switch (f) {
      case FormulaFunction.count:
        return v.length.toDouble();
      case FormulaFunction.sum:
        return v.fold<double>(0, (a, b) => a + b);
      case FormulaFunction.average:
        return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
      case FormulaFunction.min:
        return v.isEmpty ? null : v.reduce(math.min);
      case FormulaFunction.max:
        return v.isEmpty ? null : v.reduce(math.max);
    }
  }

  /// Zweige eines Bereichs relativ zu [t]. Durch Filter ausgeblendete Zweige
  /// zählen wie in der Referenz nicht mit.
  List<Topic> rangeTopics(Topic t, FormulaRange range) {
    Iterable<Topic> visible(Iterable<Topic> ts) => ts.where((x) => !x.hidden);
    Iterable<Topic> desc(Topic x) sync* {
      for (final c in x.children) {
        if (c.hidden) continue;
        yield c;
        yield* desc(c);
      }
    }

    switch (range) {
      case FormulaRange.self:
        return [t];
      case FormulaRange.parent:
        final p = _parents[t] ?? _calloutOwner[t];
        return p == null ? [] : [p];
      case FormulaRange.branch:
        return [t, ...desc(t)];
      case FormulaRange.children:
        return visible(t.children).toList();
      case FormulaRange.descendants:
        return desc(t).toList();
      case FormulaRange.siblings:
        final p = _parents[t];
        if (p == null) return [];
        return visible(p.children).where((x) => !identical(x, t)).toList();
      case FormulaRange.ancestors:
        final out = <Topic>[];
        var p = _parents[t] ?? _calloutOwner[t];
        while (p != null) {
          out.add(p);
          p = _parents[p] ?? _calloutOwner[p];
        }
        return out;
      case FormulaRange.centralTopic:
        return [map.root];
      case FormulaRange.mapTopics:
        final out = <Topic>[];
        void walk(Topic x) {
          if (x.hidden) return;
          out.add(x);
          x.callouts.forEach(walk);
          x.children.forEach(walk);
        }
        walk(map.root);
        map.floatingTopics.forEach(walk);
        return out;
      case FormulaRange.callouts:
        return visible(t.callouts).toList();
      case FormulaRange.floating:
        return visible(map.floatingTopics).toList();
    }
  }

  /// Ergebnis einer (noch nicht gespeicherten) Formel an [t] – für die
  /// Vorschau im Editor. Wirft [FormulaException].
  double? preview(Topic t, Formula f) {
    final key = (t, f.target);
    _active.add(key);
    try {
      return _eval(f.expression, t);
    } finally {
      _active.remove(key);
    }
  }
}
