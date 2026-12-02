// HTML-Export „Interaktive Map" (wie der HTML5-Export der Referenz): eine
// einzige Datei ohne Abhängigkeiten, die die Map selbst zeigt – Zweige auf-
// und zuklappen (die Nachbarn rücken zusammen), ziehen, zoomen (Mausrad,
// Zwei-Finger), Zweig antippen zeigt Notiz, Aufgabeninfo und Link.
//
// Die Map wird wie im SVG-Export über die Vektorszene gezeichnet, aber je
// Zweig, Linie, Verbindung und Umrandung in eine eigene SVG-Gruppe gelegt
// (`SceneBuilder.onItems`). Das Skript verschiebt beim Einklappen nur diese
// Gruppen: Geschwister rücken entlang ihrer Stapelrichtung zusammen, Linien
// zwischen zwei verschobenen Zweigen werden passend geschert. Gezeichnet wird
// nie neu – die Optik bleibt die der Map-Fläche.

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import '../../design/areole_theme.dart';
import '../../format/notes_xhtml.dart';
import '../../format/office/ooxml.dart' show ooxmlEscape;
import '../../layout/map_layout.dart';
import '../../model/mind_map.dart';
import '../../render/vector/scene_builder.dart';
import '../../render/vector/svg_writer.dart';
import 'outline_model.dart';

class HtmlInteractiveExport {
  HtmlInteractiveExport._();

  /// [imageBytes] liefert Bilder am Zweig (wie der SVG-Export).
  static String export(
    MindMap map, {
    String? title,
    bool includeNotes = true,
    AreolePalette palette = AreolePalette.light,
    TopicImageBytes? imageBytes,
  }) {
    // Alles aufgeklappt layouten; der eingeklappte Zustand der Datei wird
    // im Browser hergestellt (so lässt sich alles aufklappen).
    final open = map.deepCopy();
    final collapsed = <String>{};
    for (final t in open.allTopics) {
      if (t.collapsed) collapsed.add(t.id);
      t.collapsed = false;
      for (final c in t.callouts) {
        c.collapsed = false;
      }
    }
    final layout = layoutMap(open);
    final marks = <(String, String, int, int)>[];
    final scene = SceneBuilder(
      palette: palette,
      background: SceneBackground.map,
      imageBytes: imageBytes,
      onItems: (kind, id, s, e) => marks.add((kind, id, s, e)),
    ).build(layout, open, title: title ?? map.root.text);

    // Zweige durchnummerieren (kurze IDs im Dokument).
    final boxes = layout.paintOrder;
    final index = {for (var i = 0; i < boxes.length; i++) boxes[i].id: i};
    final ownerOfCallout = {for (final c in layout.callouts) c.calloutId: c.ownerId};
    final timelineParents = {for (final a in layout.axes) a.topicId};
    final connectors = {for (final c in layout.connectors) c.childId: c};

    String n(double v) => v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    List<String> rect(Rect r) => [n(r.left), n(r.top), n(r.width), n(r.height)];

    final topics = <Map<String, Object?>>[];
    for (var i = 0; i < boxes.length; i++) {
      final b = boxes[i];
      final t = b.topic;
      final attached = b.kind == TopicKind.callout && ownerOfCallout[b.id] != null;
      final parentId = attached ? ownerOfCallout[b.id] : b.parentId;
      final parent = parentId == null ? null : index[parentId];
      final c = connectors[b.id];
      final notes = includeNotes && t.notesXhtml != null ? notesToPlainText(t.notesXhtml!).trim() : '';
      final info = describeMarkers(t);
      final hasKids = b.topic.children.isNotEmpty;
      topics.add({
        'p': parent ?? -1,
        if (attached) 'att': 1,
        's': b.side.name,
        'ax': b.siblingsHorizontal ? 'x' : 'y',
        'r': rect(b.rect),
        if (b.topic.offsetPinned || (parentId != null && timelineParents.contains(parentId))) 'fx': 1,
        if (c != null) 'cf': [n(c.from.dx), n(c.from.dy)],
        if (c != null) 'ct': [n(c.to.dx), n(c.to.dy)],
        if (hasKids && b.kind != TopicKind.central)
          'tg': [n(b.toggleCenter.dx), n(b.toggleCenter.dy)],
        if (collapsed.contains(t.id)) 'c': 1,
        't': t.text.trim().isEmpty ? '(ohne Text)' : t.text,
        if (notes.isNotEmpty) 'n': notes,
        if (info.isNotEmpty) 'i': info.join(' · '),
        if (t.hyperlink != null && t.hyperlink!.url.trim().isNotEmpty &&
            !t.hyperlink!.url.startsWith('#'))
          'l': t.hyperlink!.url.trim(),
        if (b.kind == TopicKind.central) 'root': 1,
      });
    }
    final rels = <Map<String, Object?>>[];
    for (final r in layout.relationships) {
      final a = index[r.relationship.fromId], z = index[r.relationship.toId];
      if (a == null || z == null) continue;
      rels.add({
        'id': r.relationship.id,
        'a': a,
        'b': z,
        'pa': [n(r.fromCenter.dx), n(r.fromCenter.dy)],
        'pb': [n(r.toCenter.dx), n(r.toCenter.dy)],
      });
    }
    final relIndex = {for (var i = 0; i < rels.length; i++) rels[i]['id']: i};

    // SVG-Gruppen in Zeichenreihenfolge.
    final svg = StringBuffer();
    var clip = 0;
    for (final (kind, id, s, e) in marks) {
      if (e <= s) continue;
      final items = scene.items.sublist(s, e);
      final String? gid;
      switch (kind) {
        case 'topic':
          gid = index[id] == null ? null : 't${index[id]}';
        case 'connector':
          gid = index[id] == null ? null : 'k${index[id]}';
        case 'pointer':
          gid = index[id] == null ? null : 'q${index[id]}';
        case 'boundary':
          gid = index[id] == null ? null : 'b${index[id]}';
        case 'axis':
          gid = index[id] == null ? null : 'a${index[id]}';
        case 'rel':
          gid = relIndex[id] == null ? null : 'r${relIndex[id]}';
        default:
          gid = null;
      }
      svg.write('<g${gid == null ? '' : ' id="$gid"'}${kind == 'topic' ? ' class="topic"' : ''}>');
      svg.write(SvgWriter.elements(items, clipPrefix: 'c${clip++}_'));
      svg.write('</g>');
    }
    final b = scene.bounds;
    final bg = scene.background;
    final bgCss = bg == null ? '#ffffff' : '#${(bg.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final data = jsonEncode({
      'v': [n(b.left), n(b.top), n(b.width), n(b.height)],
      't': topics,
      'r': rels,
    });
    final name = ooxmlEscape(title ?? map.root.text);
    return '<!DOCTYPE html>\n'
        '<html lang="de"><head><meta charset="utf-8">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        '<meta name="generator" content="Areole Mindmap">\n'
        '<title>$name</title>\n'
        '<style>$_css\n#stage{background:$bgCss}</style></head><body>\n'
        '<header><h1>$name</h1><div class="tools">'
        '<button type="button" id="b-open" title="Alle Zweige aufklappen">Alle auf</button>'
        '<button type="button" id="b-close" title="Bis auf die Hauptzweige zuklappen">Alle zu</button>'
        '<button type="button" id="b-fit" title="Ganze Map anzeigen">Einpassen</button>'
        '<button type="button" id="b-in" aria-label="Vergrößern">+</button>'
        '<button type="button" id="b-out" aria-label="Verkleinern">−</button>'
        '</div></header>\n'
        '<main><svg id="stage" xmlns="http://www.w3.org/2000/svg" '
        'xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="${n(b.left)} ${n(b.top)} ${n(b.width)} ${n(b.height)}">'
        '<style>text{font-family:Inter,"Segoe UI",Roboto,Arial,sans-serif;white-space:pre}</style>'
        '<g id="map">$svg</g><g id="toggles"></g></svg>\n'
        '<aside id="info" hidden><button type="button" id="info-x" aria-label="Schließen">×</button>'
        '<h2 id="info-t"></h2><p id="info-i" class="meta"></p><p id="info-l"></p><div id="info-n"></div></aside></main>\n'
        '<footer>Erstellt mit Areole Mindmap · Zweig antippen für Details · ziehen zum Verschieben · Mausrad/zwei Finger zum Zoomen</footer>\n'
        '<script id="data" type="application/json">${data.replaceAll('</', '<\\/')}</script>\n'
        '<script>$_js</script>\n'
        '</body></html>\n';
  }

  /// Kurzform für den Export-Dienst.
  static Uint8List bytes(MindMap map, {String? title, bool includeNotes = true, TopicImageBytes? imageBytes}) =>
      Uint8List.fromList(utf8.encode(
          export(map, title: title, includeNotes: includeNotes, imageBytes: imageBytes)));

  static const _css = '''
:root{--ink:#101820;--body:#2E3338;--muted:#6B7378;--line:#E3E7EA;--surface:#F1F4F6;--signal:#009FE3;--pale:#E2F4FD;--bg:#FBFCFD;--panel:#FFFFFF}
@media (prefers-color-scheme:dark){:root{--ink:#F1F4F6;--body:#C9D1D6;--muted:#8D979D;--line:#26333C;--surface:#16212A;--pale:#0E3446;--bg:#0B141B;--panel:#111C24}}
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;display:flex;flex-direction:column;background:var(--bg);color:var(--body);font:15px/1.5 Inter,"Segoe UI",Roboto,Arial,sans-serif}
header{display:flex;flex-wrap:wrap;gap:10px;align-items:center;justify-content:space-between;padding:12px 20px;border-bottom:1px solid var(--line)}
h1{margin:0;color:var(--ink);font-size:20px;font-weight:700}
.tools{display:flex;flex-wrap:wrap;gap:6px}
.tools button{font:inherit;font-size:13px;color:var(--signal);background:transparent;border:1px solid var(--line);border-radius:8px;padding:5px 12px;cursor:pointer;min-width:34px}
.tools button:hover{background:var(--pale)}
main{position:relative;flex:1;min-height:0}
#stage{width:100%;height:100%;display:block;touch-action:none;cursor:grab;user-select:none;-webkit-user-select:none}
#stage.drag{cursor:grabbing}
#stage .topic{cursor:pointer}
#stage .topic.sel{filter:drop-shadow(0 0 3px #009FE3)}
.tg{cursor:pointer}
aside{position:absolute;right:16px;top:16px;width:min(360px,calc(100% - 32px));max-height:calc(100% - 32px);overflow:auto;background:var(--panel);border:1px solid var(--line);border-radius:12px;box-shadow:0 8px 28px rgba(16,24,32,.14);padding:14px 16px}
aside h2{margin:0 28px 4px 0;color:var(--ink);font-size:16px}
aside .meta{margin:0 0 6px;color:var(--muted);font-size:13px}
aside #info-n p{margin:0 0 6px;font-size:14px}
aside a{color:var(--signal);word-break:break-all}
#info-x{position:absolute;right:8px;top:6px;border:0;background:transparent;font-size:22px;color:var(--muted);cursor:pointer}
footer{padding:8px 20px;color:var(--muted);font-size:12px;border-top:1px solid var(--line)}
@media (max-width:600px){header,footer{padding-left:16px;padding-right:16px}aside{left:16px;right:16px;width:auto;top:auto;bottom:16px;max-height:45%}}
''';

  static const _js = r'''
(function(){
"use strict";
var D=JSON.parse(document.getElementById("data").textContent);
var T=D.t,R=D.r,NS="http://www.w3.org/2000/svg";
var svg=document.getElementById("stage"),tgl=document.getElementById("toggles");
function num(a){return a.map(Number);}
T.forEach(function(t,i){t.ix=i;t.r=num(t.r);if(t.cf){t.cf=num(t.cf);t.ct=num(t.ct);}if(t.tg)t.tg=num(t.tg);
  t.kids=[];t.att=!!t.att;t.col=!!t.c;t.g=document.getElementById("t"+i);t.k=document.getElementById("k"+i);
  t.q=document.getElementById("q"+i);t.b=document.getElementById("b"+i);t.a=document.getElementById("a"+i);});
T.forEach(function(t){if(t.p<0)return;var p=T[t.p];if(t.att){(p.atts=p.atts||[]).push(t);}else p.kids.push(t);});
R.forEach(function(r,i){r.pa=num(r.pa);r.pb=num(r.pb);r.g=document.getElementById("r"+i);});
// Ausdehnung entlang einer Achse
function lo(t,ax){return ax==="y"?t.r[1]:t.r[0];}
function hi(t,ax){return ax==="y"?t.r[1]+t.r[3]:t.r[0]+t.r[2];}
function vis(t){return t.col?[]:t.kids;}
// Band eines Teilbaums (Rahmen des Knotens), shift[] = Verschiebung der Kinder
function band(t,ax,full){
  var l=lo(t,ax),h=hi(t,ax);
  (t.atts||[]).forEach(function(a){var b=band(a,ax,full);l=Math.min(l,b[0]);h=Math.max(h,b[1]);});
  (full?t.kids:vis(t)).forEach(function(c){var b=band(c,ax,full);var s=(!full&&c.ax===ax)?(c.sh||0):0;l=Math.min(l,b[0]+s);h=Math.max(h,b[1]+s);});
  return [l,h];
}
T.forEach(function(t){t.ob={x:band(t,"x",true),y:band(t,"y",true)};});
function groups(t){var g={};t.kids.forEach(function(c){var k=c.s+"|"+c.ax;(g[k]=g[k]||[]).push(c);});return Object.keys(g).map(function(k){return g[k];});}
function place(t){
  vis(t).forEach(place);(t.atts||[]).forEach(place);
  t.kids.forEach(function(c){c.sh=0;});
  if(t.col)return;
  groups(t).forEach(function(G){
    var ax=G[0].ax;
    if(G.some(function(c){return c.fx;}))return;
    G.sort(function(a,b){return a.ob[ax][0]-b.ob[ax][0];});
    var nb=G.map(function(c){return band(c,ax,false);});
    var cur=0,pos=[];
    for(var k=0;k<G.length;k++){pos.push(cur);cur+=nb[k][1]-nb[k][0];if(k<G.length-1)cur+=Math.max(0,G[k+1].ob[ax][0]-G[k].ob[ax][1]);}
    var oc=(G[0].ob[ax][0]+G[G.length-1].ob[ax][1])/2,off=oc-cur/2;
    for(k=0;k<G.length;k++)G[k].sh=off+pos[k]-nb[k][0];
  });
}
function isHidden(t){var c=t;while(c.p>=0){var p=T[c.p];if(p.col&&!c.att)return true;if(c.att&&isHidden(p))return true;c=p;}return false;}
function deltas(){
  T.forEach(function(t){t.d=null;});
  function d(t){if(t.d)return t.d;if(t.p<0){t.d=[0,0];return t.d;}var p=d(T[t.p]),s=t.att?0:(t.sh||0);t.d=t.ax==="y"&&!t.att?[p[0],p[1]+s]:(t.att?[p[0],p[1]]:[p[0]+s,p[1]]);return t.d;}
  T.forEach(d);
}
function show(el,on){if(el)el.style.display=on?"":"none";}
function tf(el,m){if(el)el.setAttribute("transform",m);}
function shear(a,b,da,db){ // affine Abbildung: a→a+da, b→b+db
  var dx=b[0]-a[0],dy=b[1]-a[1];
  if(Math.abs(dx)>=Math.abs(dy)&&Math.abs(dx)>0.01){var kx=(db[0]-da[0])/dx,ky=(db[1]-da[1])/dx;return "matrix("+(1+kx)+","+ky+",0,1,"+(da[0]-kx*a[0])+","+(da[1]-ky*a[0])+")";}
  if(Math.abs(dy)>0.01){var kx2=(db[0]-da[0])/dy,ky2=(db[1]-da[1])/dy;return "matrix(1,0,"+kx2+","+(1+ky2)+","+(da[0]-kx2*a[1])+","+(da[1]-ky2*a[1])+")";}
  return "translate("+db[0]+","+db[1]+")";
}
// Linie zum Elternzweig neu biegen: jeder Punkt wandert zwischen der
// Verschiebung des Eltern- und des Unterzweigs, gewichtet nach seiner Lage
// zwischen beiden Ankern (Ecken und Kurven bleiben so in Form).
function bend(t,dp,dc){
  if(!t.kp){t.kp=[].slice.call(t.k.querySelectorAll("path")).map(function(e){return [e,e.getAttribute("d")];});}
  var a=t.cf,b=t.ct,ay=Math.abs(b[1]-a[1])>1,ax=Math.abs(b[0]-a[0])>1;
  var same=dp[0]===dc[0]&&dp[1]===dc[1];
  t.kp.forEach(function(pe){
    if(same){pe[0].setAttribute("d",pe[1]);pe[0].setAttribute("transform","translate("+dc[0]+","+dc[1]+")");return;}
    pe[0].removeAttribute("transform");
    var i=0;
    pe[0].setAttribute("d",pe[1].replace(/(-?[\d.]+)\s+(-?[\d.]+)/g,function(m,xs,ys){
      var x=+xs,y=+ys,w;
      if(t.ax==="y"&&ay)w=(y-a[1])/(b[1]-a[1]);else if(t.ax==="x"&&ax)w=(x-a[0])/(b[0]-a[0]);
      else if(ax)w=(x-a[0])/(b[0]-a[0]);else w=ay?(y-a[1])/(b[1]-a[1]):1;
      w=Math.max(0,Math.min(1,w));
      return (x+dp[0]+(dc[0]-dp[0])*w).toFixed(1)+" "+(y+dp[1]+(dc[1]-dp[1])*w).toFixed(1);
    }));
  });
}
function render(){
  T.filter(function(t){return t.p<0;}).forEach(place);
  deltas();
  T.forEach(function(t){
    var h=isHidden(t),m="translate("+t.d[0]+","+t.d[1]+")";
    t.h=h;show(t.g,!h);tf(t.g,m);show(t.q,!h);tf(t.q,m);show(t.a,!h&&!t.col);tf(t.a,m);
    if(t.k){var p=T[t.p];show(t.k,!h);if(!h)bend(t,p.d,t.d);}
    if(t.b){var nb=[band(t,"x",false),band(t,"y",false)],same=Math.abs(nb[0][0]-t.ob.x[0])+Math.abs(nb[0][1]-t.ob.x[1])+Math.abs(nb[1][0]-t.ob.y[0])+Math.abs(nb[1][1]-t.ob.y[1])<0.5;
      show(t.b,!h&&same);tf(t.b,m);}
  });
  R.forEach(function(r){var a=T[r.a],b=T[r.b];show(r.g,!a.h&&!b.h);tf(r.g,shear(r.pa,r.pb,a.d,b.d));});
  drawToggles();
}
function drawToggles(){
  while(tgl.firstChild)tgl.removeChild(tgl.firstChild);
  T.forEach(function(t){
    if(!t.tg||t.h)return;
    var g=document.createElementNS(NS,"g");g.setAttribute("class","tg");g.setAttribute("transform","translate("+(t.tg[0]+t.d[0])+","+(t.tg[1]+t.d[1])+")");
    var c=document.createElementNS(NS,"circle");c.setAttribute("r","6");c.setAttribute("fill","#fff");c.setAttribute("stroke","#7A8A99");c.setAttribute("stroke-width","1");g.appendChild(c);
    var p=document.createElementNS(NS,"path");p.setAttribute("d",t.col?"M-3.2 0H3.2M0 -3.2V3.2":"M-3.2 0H3.2");p.setAttribute("stroke","#3D4A57");p.setAttribute("stroke-width","1.3");g.appendChild(p);
    if(t.col){var tx=document.createElementNS(NS,"text");tx.setAttribute("x","9");tx.setAttribute("y","3.5");tx.setAttribute("font-size","10");tx.setAttribute("fill","#6B7378");tx.textContent=String(t.kids.length);g.appendChild(tx);}
    var hit=document.createElementNS(NS,"circle");hit.setAttribute("r","11");hit.setAttribute("fill","transparent");g.appendChild(hit);
    g.addEventListener("click",function(e){e.stopPropagation();t.col=!t.col;render();});
    tgl.appendChild(g);
  });
}
// Info-Karte
var info=document.getElementById("info"),sel=null;
function esc(s){return s.replace(/[&<>"]/g,function(c){return {"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c];});}
function select(t){
  if(sel&&sel.g)sel.g.classList.remove("sel");sel=t;
  if(!t){info.hidden=true;return;}
  if(t.g)t.g.classList.add("sel");
  document.getElementById("info-t").textContent=t.t;
  document.getElementById("info-i").textContent=t.i||"";
  var l=document.getElementById("info-l");l.innerHTML=t.l?'<a href="'+esc(t.l)+'" target="_blank" rel="noopener">'+esc(t.l)+"</a>":"";
  document.getElementById("info-n").innerHTML=t.n?t.n.split("\n").map(function(x){return "<p>"+esc(x)+"</p>";}).join(""):"";
  info.hidden=false;
}
T.forEach(function(t){if(!t.g)return;t.g.addEventListener("click",function(e){if(moved)return;e.stopPropagation();select(t);});
  t.g.addEventListener("dblclick",function(e){e.stopPropagation();if(t.kids.length&&!t.root){t.col=!t.col;render();}});});
document.getElementById("info-x").onclick=function(){select(null);};
// Ansicht: ziehen, zoomen
var vb=num(D.v),full=vb.slice();
function setVB(){svg.setAttribute("viewBox",vb.join(" "));}
function zoom(f,cx,cy){var r=svg.getBoundingClientRect();if(cx===undefined){cx=r.width/2;cy=r.height/2;}
  var s=Math.max(vb[2]/r.width,vb[3]/r.height),px=vb[0]+(cx-(r.width-vb[2]/s)/2)*s,py=vb[1]+(cy-(r.height-vb[3]/s)/2)*s;
  var w=vb[2]/f,h=vb[3]/f;if(w>full[2]*8||w<20)return;vb=[px-(px-vb[0])/f,py-(py-vb[1])/f,w,h];setVB();}
svg.addEventListener("wheel",function(e){e.preventDefault();var r=svg.getBoundingClientRect();zoom(e.deltaY<0?1.15:1/1.15,e.clientX-r.left,e.clientY-r.top);},{passive:false});
var pts={},moved=false,start=null;
svg.addEventListener("pointerdown",function(e){pts[e.pointerId]=[e.clientX,e.clientY];moved=false;start=vb.slice();svg.classList.add("drag");});
svg.addEventListener("pointermove",function(e){if(!pts[e.pointerId])return;var ids=Object.keys(pts),r=svg.getBoundingClientRect(),s=Math.max(vb[2]/r.width,vb[3]/r.height);
  if(ids.length===1){var p=pts[e.pointerId],dx=e.clientX-p[0],dy=e.clientY-p[1];if(Math.abs(dx)+Math.abs(dy)>3)moved=true;vb[0]-=dx*s;vb[1]-=dy*s;pts[e.pointerId]=[e.clientX,e.clientY];setVB();}
  else if(ids.length===2){var o=pts[ids[0]===String(e.pointerId)?ids[1]:ids[0]],q=pts[e.pointerId];var d0=Math.hypot(q[0]-o[0],q[1]-o[1]),d1=Math.hypot(e.clientX-o[0],e.clientY-o[1]);
    pts[e.pointerId]=[e.clientX,e.clientY];moved=true;if(d0>0)zoom(d1/d0,(o[0]+e.clientX)/2-r.left,(o[1]+e.clientY)/2-r.top);}});
function up(e){delete pts[e.pointerId];if(!Object.keys(pts).length)svg.classList.remove("drag");}
svg.addEventListener("pointerup",up);svg.addEventListener("pointercancel",up);
svg.addEventListener("click",function(){if(!moved)select(null);});
document.getElementById("b-in").onclick=function(){zoom(1.25);};
document.getElementById("b-out").onclick=function(){zoom(1/1.25);};
document.getElementById("b-fit").onclick=function(){vb=full.slice();setVB();};
document.getElementById("b-open").onclick=function(){T.forEach(function(t){t.col=false;});render();};
document.getElementById("b-close").onclick=function(){T.forEach(function(t){t.col=t.kids.length>0&&!t.root;});render();};
render();
window.areoleMap={topics:T,render:render,toggle:function(i){T[i].col=!T[i].col;render();}};
})();
''';
}
