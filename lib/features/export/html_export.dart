// HTML-Export: eine einzige Datei ohne externe Abhängigkeiten. Oben optional
// die Map als eingebettetes SVG, darunter die aufklappbare Gliederung
// (`<details>`), mit Markierungen und Notizen (Referenz-Webvorlage
// „Dynamische Gliederung", im INTSODE-Stil).

import '../../format/office/ooxml.dart' show ooxmlEscape;
import '../../model/mind_map.dart';
import 'outline_model.dart';

class HtmlOptions {
  const HtmlOptions({
    this.includeNotes = true,
    this.includeMarkers = true,
    this.expandLevels = 2,
    this.mapSvg,
  });

  final bool includeNotes;
  final bool includeMarkers;

  /// Bis zu dieser Ebene sind die Zweige anfangs aufgeklappt.
  final int expandLevels;

  /// Map als SVG (ohne XML-Deklaration eingebettet), null = ohne Bild.
  final String? mapSvg;
}

class HtmlExport {
  HtmlExport._();

  static String export(MindMap map, {HtmlOptions options = const HtmlOptions()}) {
    final title = ooxmlEscape(map.root.text);
    final sb = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln('<html lang="de"><head><meta charset="utf-8">')
      ..writeln('<meta name="viewport" content="width=device-width, initial-scale=1">')
      ..writeln('<meta name="generator" content="Areole Mindmap">')
      ..writeln('<title>$title</title>')
      ..writeln('<style>$_css</style></head><body>')
      ..writeln('<header><h1>$title</h1>'
          '<div class="tools"><button type="button" onclick="all(true)">Alle aufklappen</button>'
          '<button type="button" onclick="all(false)">Alle zuklappen</button></div></header>');
    if (options.mapSvg != null) {
      final svg = options.mapSvg!.replaceFirst(RegExp(r'^<\?xml[^>]*\?>\s*'), '');
      sb.writeln('<figure class="map">$svg</figure>');
    }
    sb.writeln('<main class="outline">');
    _children(sb, map.root.children, 1, options);
    if (map.floatingTopics.isNotEmpty) {
      sb.writeln('<h2 class="free">Freie Anmerkungen</h2>');
      _children(sb, map.floatingTopics, 1, options);
    }
    sb
      ..writeln('</main>')
      ..writeln('<footer>Erstellt mit Areole Mindmap</footer>')
      ..writeln('<script>function all(o){document.querySelectorAll("details")'
          '.forEach(function(d){d.open=o;});}</script>')
      ..writeln('</body></html>');
    return sb.toString();
  }

  static void _children(
      StringBuffer sb, List<Topic> topics, int level, HtmlOptions o) {
    if (topics.isEmpty) return;
    sb.writeln('<ul class="l$level">');
    for (final t in topics) {
      sb.write('<li>');
      final head = _head(t, o);
      final body = StringBuffer();
      final notes = o.includeNotes
          ? OutlineEntry(topic: t, level: level, path: const [], number: '').notes
          : null;
      if (notes != null) {
        body.write('<div class="notes">'
            '${notes.split('\n').map((l) => '<p>${ooxmlEscape(l)}</p>').join()}</div>');
      }
      if (t.children.isNotEmpty) {
        final inner = StringBuffer();
        _children(inner, t.children, level + 1, o);
        body.write(inner);
      }
      if (body.isEmpty) {
        sb.write('<div class="leaf">$head</div>');
      } else {
        final open = level <= o.expandLevels ? ' open' : '';
        sb.write('<details$open><summary>$head</summary>$body</details>');
      }
      sb.writeln('</li>');
    }
    sb.writeln('</ul>');
  }

  static String _head(Topic t, HtmlOptions o) {
    final pct = t.task.percentage;
    final done = pct == 100;
    final text = t.text.trim().isEmpty ? '(ohne Text)' : t.text;
    final b = StringBuffer();
    if (pct != null) {
      b.write('<span class="ring${done ? ' done' : ''}" style="--p:$pct" '
          'title="$pct %"></span>');
    }
    final url = t.hyperlink?.url;
    final label = ooxmlEscape(text).replaceAll('\n', '<br>');
    b.write(url != null && url.isNotEmpty
        ? '<a class="t" href="${ooxmlEscape(url)}">$label</a>'
        : '<span class="t${done ? ' done' : ''}">$label</span>');
    if (o.includeMarkers) {
      final m = describeMarkers(t).where((s) => !s.endsWith('%') && s != 'erledigt');
      for (final s in m) {
        b.write(' <span class="tag">${ooxmlEscape(s)}</span>');
      }
    }
    return b.toString();
  }

  static const _css = '''
:root{--ink:#101820;--body:#2E3338;--muted:#6B7378;--line:#E3E7EA;--surface:#F1F4F6;--signal:#009FE3;--pale:#E2F4FD;--done:#2E9E6A;--bg:#FBFCFD}
@media (prefers-color-scheme:dark){:root{--ink:#F1F4F6;--body:#C9D1D6;--muted:#8D979D;--line:#26333C;--surface:#16212A;--pale:#0E3446;--bg:#0B141B}}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--body);font:15px/1.5 Inter,"Segoe UI",Roboto,Arial,sans-serif}
header{display:flex;flex-wrap:wrap;gap:12px;align-items:center;justify-content:space-between;padding:20px 24px;border-bottom:1px solid var(--line)}
h1{margin:0;color:var(--ink);font-size:24px;font-weight:700}
h2.free{margin:28px 0 8px;color:var(--muted);font-size:13px;text-transform:uppercase;letter-spacing:.06em}
.tools button{font:inherit;font-size:13px;color:var(--signal);background:transparent;border:1px solid var(--line);border-radius:8px;padding:5px 12px;cursor:pointer;margin-left:6px}
.tools button:hover{background:var(--pale)}
figure.map{margin:0;padding:16px 24px;border-bottom:1px solid var(--line);overflow:auto}
figure.map svg{max-width:100%;height:auto}
main{padding:12px 24px 40px;max-width:980px}
ul{list-style:none;margin:0;padding-left:22px;border-left:1px solid var(--line)}
ul.l1{padding-left:0;border-left:0}
li{margin:2px 0}
summary{cursor:pointer;list-style:none;padding:3px 0}
summary::-webkit-details-marker{display:none}
summary::before{content:"";display:inline-block;width:7px;height:7px;margin:0 9px 2px -2px;border-right:2px solid var(--muted);border-bottom:2px solid var(--muted);transform:rotate(-45deg);transition:transform .15s}
details[open]>summary::before{transform:rotate(45deg)}
.leaf{padding:3px 0 3px 16px}
ul.l1>li>details>summary .t,ul.l1>li>.leaf .t{color:var(--ink);font-weight:600;font-size:16px}
.t.done{color:var(--muted);text-decoration:line-through}
a.t{color:var(--signal)}
.tag{display:inline-block;font-size:12px;color:var(--muted);background:var(--surface);border-radius:10px;padding:0 8px;margin-left:4px}
.notes{margin:2px 0 6px 16px;padding:6px 12px;border-left:3px solid var(--pale);color:var(--body);font-size:14px}
.notes p{margin:0 0 4px}
.ring{display:inline-block;width:12px;height:12px;border-radius:50%;margin-right:6px;vertical-align:-1px;background:conic-gradient(var(--signal) calc(var(--p)*1%),var(--line) 0);-webkit-mask:radial-gradient(circle,transparent 3px,#000 3.5px);mask:radial-gradient(circle,transparent 3px,#000 3.5px)}
.ring.done{background:var(--done);-webkit-mask:none;mask:none}
footer{padding:16px 24px;color:var(--muted);font-size:12px;border-top:1px solid var(--line)}
@media (max-width:600px){header,main,figure.map,footer{padding-left:16px;padding-right:16px}}
''';
}
