# Areole: Fremde Mindmap-Formate öffnen und zurückspeichern

Recherche vom 04.11.2026. Grundlage sind Websuche, offizielle Dokus, Open-Source-Parser auf GitHub und echte Beispieldateien (nur im Scratchpad entpackt). Gelesen wurden außerdem das Areole-Repo (`CLAUDE.md`, `lib/model/mind_map.dart`, `lib/format/formats.dart`, `lib/document/map_file_hooks.dart`, `lib/features/files/map_file_service.dart`). Am Repo wurde nichts geändert, installiert wurde nichts.

Kennzeichnung: **[B]** = durch Quelle oder echte Datei belegt, **[V]** = Einschätzung oder Vermutung, **[S]** = nur aus Sekundärquellen (filext, fileinfo u. ä., öfter ungenau). Alle Aufwände sind **Agenten-Laufzeit** inklusive Tests, aber ohne Abnahme in den Originalprogrammen (dafür je 2–3 h zusätzlich).

---

## 1. Kurzfazit: Top 5

| # | Format | Richtung | Warum |
|---|---|---|---|
| 1 | **XMind** (.xmind; neu mit `content.json`, alt mit `content.xml`) | neu: lesen und schreiben, alt: nur lesen | Das am weitesten verbreitete Mindmap-Programm (Herstellerangabe: über 100 Mio. Downloads). Das Format ist über offizielle MIT-SDKs gut beschrieben und als ZIP mit JSON leicht zu handhaben. Die Freeversion von XMind speichert .xmind, Abnahmetests sind also kostenlos möglich. Inhaltlich trägt es fast alles, was Areole kennt: Beziehungen, Umrandungen, Zusammenfassungen, Callouts, Aufgaben und freie Themen. |
| 2 | **FreeMind/Freeplane** (.mm) | lesen und schreiben | Das De-facto-Austauschformat: MindMeister, Coggle, SimpleMind, iThoughts, Mindomo, EdrawMind, ConceptDraw, TheBrain und das Referenzprogramm importieren .mm. Freeplane ist Open Source, kostenlos und portabel. Das Format ist reines XML mit XSD und kennt Attribute (= Eigenschaften), Formeln und Rich-Text. |
| 3 | **Text-Dialekte**: OPML-Varianten, Markdown-Varianten (Markmap, Logseq, XMind-Markdown, Obsidian „Enhancing Mindmap“), Mermaid `mindmap`, PlantUML `@startmindmap` | lesen und schreiben (PlantUML zuerst nur schreiben) | Areole hat OPML und Markdown schon, deshalb ist der Ausbau billig (ca. 8–10 h für alles). Abgedeckt sind damit Workflowy, Dynalist, Logseq, OmniOutliner, Mindly, Scapple-Export, Whimsical (Zwischenablage), GitHub/Notion (Mermaid) und Wikis (PlantUML). |
| 4 | **SimpleMind** (.smmx) | lesen und schreiben | SimpleMind ist das einzige verbreitete native Mindmap-Programm auf **denselben Plattformen wie Areole** (Windows, Android, auch Mac und iOS). Das Format ist ein einfaches ZIP mit XML. Für Abnahmetests gibt es eine Free Edition bzw. Trial. |
| 5 | **JSON Canvas / Obsidian** (.canvas) | lesen und schreiben | Offene Spezifikation unter MIT, und Obsidian ist sehr verbreitet. Positionen, Gruppen (passen zu Umrandungen) und beschriftete Pfeile (passen zu Beziehungen) bleiben erhalten. Die Baum-Heuristik, die man dafür baut, nutzen draw.io und Excalidraw später mit. |

**Direkt dahinter:** draw.io (Lesen und Schreiben, verbreitet im Dev- und Confluence-Umfeld) und iThoughts (.itmz, inhaltlich reich, aber der Hersteller ist seit 02/2024 eingestellt). Danach kommen die billigen offenen JSON-Formate WiseMapping, MindMup und KityMinder.

**Wichtigste Erkenntnis zum Rückweg:** Viele kommerzielle Programme importieren **.mmap**, und EdrawMind, ConceptDraw und iThoughts **exportieren** es sogar (Matrix in Abschnitt 2.2). Areoles vorhandener verlustfreier .mmap-Writer ist deshalb schon der beste Rückweg zu EdrawMind, ConceptDraw, MindView, MindGenius, iThoughts und MindMeister. Für diese geschlossenen Formate lohnt sich höchstens ein **Reader**, ein Writer nicht.

**Nicht bauen:** einen Writer für EdrawMind (.emmx), iMindMap (.imx), ConceptDraw (.cdmz), MindGenius (.mgmx), MindMeister (.mind), Mindomo (.mom) oder MindNode Next. Auch Lucidchart, Miro, Canva, tldraw und .vsdx lohnen sich nicht.

---

## 2. Gesamtübersicht

### 2.1 Tabelle aller Formate

Spalten: **Struktur** · **Spezifikation** (offen / SDK / nur Reverse Engineering / keine) · **Inhalt** (H = Hierarchie, N = Notiz, L = Link, I = Icons/Marker, S = Farben/Stile, B = Bilder, R = Beziehungen, U = Umrandung, A = Aufgaben, T = Tags, F = freie Themen, P = Positionen) · **Schreiben** (realistisch, dass das Originalprogramm die Datei öffnet?) · **Test kostenlos** · **Aufwand** R = Reader, R+W = Reader und Writer · **Empfehlung**

| Format | Struktur | Spezifikation | Inhalt | Schreiben | Test kostenlos | Aufwand R / R+W | Empfehlung |
|---|---|---|---|---|---|---|---|
| **XMind neu** (.xmind, 2020 bis 26.x) | ZIP + JSON | inoffiziell, aber MIT-SDKs des Herstellers | H N L I S B R U A T F P, Callouts, Zusammenfassung | ja [B: SDK und simple-mind-map schreiben] | XMind Free (Windows/Android) | 3–4 / 7–9 h | **Top 1** |
| **XMind 8** (.xmind) | ZIP + XML | inoffiziell (SDK Python/Java, archiviert) | wie oben, Aufgaben nur Pro | möglich, aber unnötig (XMind neu öffnet alt) | – | 2–3 / +3 h | nur lesen |
| **FreeMind/Freeplane** (.mm) | XML (ASCII + Entities) | XSD (FreeMind) + Doku-Maps (Freeplane) | H N L I S B(extern) R U(cloud) F P, Attribute, Formeln | ja [B] | Freeplane (GPL, portabel) | 3–4 / 7–8 h | **Top 2** |
| **OPML** (Dialekte) | XML | offen (opml.org 2.0) | H N L T (category), Haken (`_complete`/`_status`) | ja | jeder Outliner | +2 h (Ausbau) | **Top 3** |
| **Markdown-Dialekte** (Markmap, Logseq, XMind-MD, Enhancing Mindmap) | Text | offen bzw. de facto | H N L, Haken, Einklappen | ja | markmap REPL, Obsidian, Logseq | +1–2 h | **Top 3** |
| **Mermaid mindmap** | Text | offen (MIT) | H, Form, Icon, einfacher Rich-Text | ja | mermaid.live | 2 / 3 h | **Top 3** |
| **PlantUML mindmap** | Text | offen | H, Seite links/rechts, Farbe, Icon, F | ja | plantuml.com online | 3 / 4 h | Top 3 (Export zuerst) |
| **SimpleMind** (.smmx) | ZIP + XML (flache Liste mit `parent`) | keine, gut lesbar | H N L B R S P, Checkbox | ja [V] | SimpleMind Free/Trial | 3–5 / 6–9 h | **Top 4** |
| **JSON Canvas** (.canvas) | JSON | offen (MIT) | Text (Markdown), L B R U(Gruppe) S P; keine H | ja | Obsidian | 3 / 5–6 h | **Top 5** |
| **draw.io** (.drawio) | XML, Seiten optional deflate+Base64 | offen dokumentiert (Apache-2.0) | H(über Kanten) L S B R U P, Rich-Text, eingeklappt | ja [B] | draw.io Desktop/Web | 5 / 8–10 h | Welle 3 |
| **iThoughts** (.itmz) | ZIP + XML (`mapdata.xml`) | keine; Referenz iThread (Apache-2.0) | H N L I S B R U F P A | ja [B: iThread schreibt] | kaum (Hersteller eingestellt) | 4–6 / 8–10 h | Welle 3 |
| **WiseMapping** (.wxml) | XML | XSD; WiseMapping Public License | H N L I S R P | ja | Web/Desktop/Docker frei | 3 / 5–6 h | Welle 3 |
| **MindMup** (.mup) | JSON | offen (Wiki, MIT, archiviert) | H N I S P(links/rechts), Links | ja | Web | 2–3 / 4–5 h | Welle 3 |
| **KityMinder / 百度脑图** (.km) | JSON | Quelltext BSD-3 | H N L Priorität/Fortschritt T B | ja | kityminder-editor, ProcessOn | 2–3 / 4–5 h | Welle 3 |
| **simple-mind-map** (.smm) | JSON | Quelltext MIT | H N L I T B R U, Rich-Text | ja | Web-Demo | 3 / 5–6 h | Welle 3 |
| **Mind Elixir / jsMind** | JSON | Quelltext MIT/BSD | H N L I T S R U | ja | Demo-Seiten | 2 / 3–4 h | optional |
| **Scapple** (.scap) | XML | keine; Referenz mcp-scapple (MIT) | Notizen mit P, Linien/Pfeile; keine H | ja [B: mcp-scapple schreibt] | Trial 30 Nutzungstage | 4–8 h R+W | Welle 3 |
| **Excalidraw** (.excalidraw) | JSON | offen (MIT) | Formen P S B R U(Gruppen); Mind-Map-Builder-Konvention | ja | excalidraw.com | 4 / 7 h | später |
| **TheBrain** (.brz) | ZIP + JSON-Lines | im Forum beschrieben | Graph, Links | ja [B: Moderator] | Free-Version [V] | 10–16 h R+W | später |
| **CSV/Tab-Baum** | Text | keine | H N L | ja | Excel | 2 h | optional |
| **Graphviz DOT / GraphML** | Text / XML | offen | Graph | ja | Online-Viewer, yEd | W 1,5–3 h | nur Export, später |
| **MindNode Classic** (.mindnode) | Paketordner, binäre plist | keine; mindnode-mcp (MIT) | H N T Aufgabe(Haken) B R F | ja [B] | **nein** (nur Apple) | 4–6 / 8–12 h | nur lesen, optional |
| **MindNode Next** | iCloud, undokumentiert | keine | – | nein | nein | – | nicht bauen |
| **EdrawMind** (.emmx) | ZIP mit XML + Binärteilen (`page.bin`, `mm.bkiwi`) [S] | keine | reich | riskant | Free (100 Themen, Wasserzeichen) | 10–18 h R | Reader nur bei Bedarf; Rückweg über .mmap |
| **MindMeister** (.mind) | ZIP + JSON [S] | keine, proprietär | H N L I S B P | unsicher | Basic: nur Import (Export seit 30.06.2026 gesperrt [B laut Recherche]) | 4–6 h R | Rückweg über .mm/.xmind/.mmap |
| **Mindomo** (.mom) | ZIP (JSON/XML) [S] | keine | reich | riskant | Desktop frei bis 40 Themen | 6–10 h R | Rückweg über .mm/.itmz/.mmap |
| **Coggle** | kein Dateiformat | – | Export/Import .mm | über .mm | Web frei | 0 h (über .mm) | durch .mm abgedeckt |
| **Ayoa/iMindMap** (.imx) | ZIP + XML, selten SQLite [S] | keine | reich | sinnlos (iMindMap seit 01/2023 tot) | – | 8–12 h R | nur Archiv-Reader, optional |
| **MindView** (.mvdx) | unbelegt [V: ZIP + XML]; offenes XML-Austauschschema | XML-Schema öffentlich | reich | über MindView-XML / .mmap / OPML | Trial 30 Tage | 10–16 h | später, Nische |
| **ConceptDraw** (.cdmz) | ZIP + XML [S] | keine | reich | Rückweg über .mmap/OPML | Trial [V] | 10–16 h R | nicht bauen |
| **MindGenius** (.mgmx) | XML (evtl. gezippt) | keine | reich | Rückweg über .mmap | Trial 14 Tage [S] | 8–14 h R | nicht bauen |
| **NovaMind** (.nm5) | wechselt je Version | keine | – | – | – | – | nicht bauen |
| **Mindly** (.mindly) | proprietär | keine | – | über OPML | Android gratis (begrenzt) | – | durch OPML abgedeckt |
| **Visio-Brainstorming** | XML-Export | keine öffentliche XSD | H | ja [V] | nein (Visio-Lizenz) | 4–8 h | nicht bauen |
| **Visio .vsdx** | OPC-ZIP + XML | offen [MS-VSDX], sehr komplex | Diagramm | aufwendig | nein | W ≥ 15–20 h | nicht bauen |
| **Lucidchart, Miro, Whimsical, Canva, FigJam** | proprietär / Cloud | – | – | – | – | – | nicht bauen; Whimsical über Text in der Zwischenablage, Miro höchstens per API (experimentell) |
| **ProcessOn (.pos), GitMind (.gmind), 知犀 (.zxm), KMind** | JSON bzw. proprietär | keine | – | Rückweg über .xmind/.km | teils frei | 4–6 h R | nur bei Bedarf |
| **tldraw** (.tldr) | JSON-Store-Snapshot | proprietäre SDK-Lizenz, Schema ändert sich oft | – | – | – | – | nicht bauen |

### 2.2 Wer importiert oder exportiert was?

Diese Matrix zeigt, welche Formate in der Praxis als Austauschformate dienen. Die Belege stehen in den Quellen am Ende.

| Programm | importiert | exportiert |
|---|---|---|
| Referenzprogramm (.mmap) | .mm, .xmind, Office [S] | .mmap, OPML, CSV, Office [S] |
| XMind | .emmx, .mmap, .mm, MindNode, Markdown, OPML, DOCX [B] | Markdown, OPML, Office, PNG/SVG/PDF; **kein** .mm/.mmap [B] |
| Freeplane | .mm, .mmap nur als Zweig-Import [B] | Markdown, OPML, LaTeX, XSLT-Filter [B] |
| EdrawMind | .mmap, .xmind, .mm, Markdown [B] | **.mmap**, Office, HTML, SVG [B] |
| SimpleMind | .itmz, .opml, .txt, .mm [B] | .smmx, .mm, .opml [B] |
| iThoughts | praktisch alles (.mm, .mmap, .xmind, .smmx, .scap, .mind, .imx …) [B] | .mm, .mmap, .xmind (8) [B] |
| MindMeister | .mind, .mmap, .xmind, .mm [S] | (Basic seit 06/2026 kein Export) |
| Mindomo | .mom, .mmap, .mm, .xmind, .itmz, .smmx, .mind, OPML, Markdown [B] | Free: nur .mom/.txt [B] |
| ConceptDraw | OPML, .mmap, .mm, .xmind [B] | OPML, **.mmap** [B] |
| MindView | .mmap, OPML, FreeMind-XML [B] | eigenes XML [B] |
| Coggle | .mm, .txt [B] | .mm, .txt [B] |
| Ayoa | .imx, OPML, Markdown [B] | OPML (ohne Notizen/Links) [B] |

**Folgerung:** **.mmap** (hat Areole schon), **.mm** und **.xmind** sind die Austauschformate. **OPML** und **Markdown** sind der kleinste gemeinsame Nenner.

---

## 3. Top-Formate im Detail

### 3.1 XMind (.xmind)

**Struktur neu, XMind 2020 bis 26.x [B]**
- ZIP mit diesen Einträgen:
  - `content.json`: Array von Sheets
  - `metadata.json`
  - `manifest.json`: `{"file-entries":{…}}`, alle Werte `{}`, keine Prüfsummen
  - `resources/<sha256>.<ext>`: Bilder, benannt nach ihrem Hash
  - `Thumbnails/thumbnail.png`
  - `content.xml`: konstanter Platzhalter (4309 Byte) mit einer Warn-Map für XMind 8
- Alle bekannten Writer schreiben den Platzhalter `content.xml` mit: das offizielle xmind-sdk-js, simple-mind-map und xmind-mcp. Ob XMind auch ohne ihn öffnet, ist unbelegt [V]. **Deshalb immer mitschreiben.**

**Sheet und Theme [B]**
- Sheet: `id`, `revisionId`, `class`, `title`, `rootTopic`, `relationships[]`, `theme`, `extensions` (Layout unter `org.xmind.ui.skeleton.structure.style`).
- Theme je Ebene: `centralTopic`, `mainTopic`, `subTopic`, `floatingTopic`, `calloutTopic`, `summaryTopic`, `boundary`, `relationship`.

**Topic [B]**
- Text und Struktur: `id`, `title`, `structureClass`, `branch:"folded"`
- Inhalt: `labels[]`, `markers[{markerId}]`, `href`, `image{src:"xap:resources/…",width,height}`, `notes{plain{content}, realHTML{content}}`
- Kinder: `children{attached[], detached[], callout[], summary[]}`, dazu `position{x,y}`
- Gruppen: `boundaries[{id,range:"(0,2)"|"master",title}]`, `summaries[{id,range,topicId}]`
- `numbering{numberFormat,prefix,suffix}`
- Stil: `style.properties` (`svg:fill`, `line-color`, `line-width`, `line-pattern`, `shape-class`, `border-line-color`, `fo:font-*`)
- Aufgaben: `extensions[{provider:"org.xmind.ui.task", content:{status|start,due,duration,progress 0..1,dependencies}}]`
- Relationship: `{end1Id,end2Id,title,controlPoints{"0":{x,y},"1":{x,y}}}`
- Layout-Klassen (`structureClass`): `org.xmind.ui.map.clockwise`, `map.unbalanced`, `logic.right`, `tree.right`, `org-chart.down`, `timeline.horizontal`, `fishbone.*`, `brace.right`, `spreadsheet.*`, `treetable.*`

**Formatbruch ab XMind 26.02 [B]**
- `metadata.json` hat `dataStructureVersion:"3"` und `layoutEngineVersion:"5"`, dazu die neuen Schlüssel `zones` und `arrangeableLayerOrder`.
- Ältere XMind-Versionen lehnen solche Dateien ab.
- XMind 26.05 zeigt bei `layoutEngineVersion` unter 5 einen Upgrade-Dialog.
- **Entscheidung nötig** (offene Frage 3): Beim Zurückspeichern die Version der Quelldatei beibehalten. Für neue Dateien bewusst eine Version wählen.

**Struktur alt, XMind 3 bis 8 [B]**
- ZIP mit `content.xml` (Namespace `urn:xmind:xmap:xmlns:content:2.0`), `styles.xml`, `meta.xml`, `META-INF/manifest.xml`, `attachments/`, `markers/`.
- Topic-Struktur: `topic[@id,@structure-class,@branch,@style-id,@xlink:href]`, darin `title` und `children/topics[@type=attached|detached|summary]`.
- Weitere Elemente: `marker-refs/marker-ref[@marker-id]`, `notes/plain|html`, `labels/label`, `xhtml:img[@xhtml:src="xap:attachments/…"]`, `summaries/summary[@range]`.
- Beziehungen: `relationships/relationship[@end1,@end2]/control-points` mit `angle`/`amount`, also in Polarkoordinaten.
- Das aktuelle XMind öffnet alte Dateien [B]. Es speichert sie aber nur im neuen Format [V].
- **Für Areole genügt hier ein Reader.**

**Offene Spezifikation**
- Eine formale Spezifikation gibt es nicht.
- Belastbare Referenzen sind die offiziellen SDKs (xmind-sdk-js, xmind-generator, xmind-cli, xmind-viewer; alle MIT) und gut gepflegte Fremd-Parser:
  - simple-mind-map `src/parse/xmind.js` (MIT, liest beide Formate, schreibt das neue)
  - xmind-mcp (Go, MIT, Round-Trip mit Erhalt unbekannter Schlüssel)
  - xmindparser (Python, MIT)
- Auf pub.dev gibt es **kein** Dart-Paket.

**Abbildung auf Areole**

| XMind | Areole (`mind_map.dart`) |
|---|---|
| `rootTopic`, `children.attached` | `MindMap.root`, `Topic.children` |
| `children.detached` (am Root) | `MindMap.floatingTopics` + `offsetX/Y` aus `position` |
| `children.callout` | `Topic.callouts` |
| `notes.realHTML` / `plain` | `notesXhtml` (HTML → XHTML normalisieren) bzw. `notesFromPlainText` |
| `href` | `hyperlink`; `xap:resources/…` als Anhang → `attachments` |
| `image` | `TopicImage` (Bytes in den Bin-Speicher, siehe Abschnitt 4.1) |
| `markers` `priority-1..9` | `task.priority` |
| `markers` `task-*` (Fortschritt), Erweiterung `org.xmind.ui.task.progress` | `task.percentage` |
| übrige Marker (`flag-*`, `star-*`, `smiley-*`, `symbol-*` …) | `icons` über eine Mapping-Tabelle auf die Stock-Icon-URNs des .mmap-Formats; was sich nicht zuordnen lässt, bleibt in der Quelle erhalten |
| `labels` | `tags` |
| Aufgaben-Erweiterung `start/due/duration` | `task.startDate/dueDate/durationMinutes` |
| `relationships` | `Relationship` (Label, Kontrollpunkte von XMind-px nach mm umrechnen) |
| `boundaries` | `Boundary`. Achtung: XMind kennt **Teilbereiche** („(0,2)“ = Geschwister 0–2), Areole fasst nur einen ganzen Zweig ein. „master“ passt 1:1, Bereiche nur näherungsweise. |
| `summaries` | Areole kennt die Zusammenfassung als Umrandung mit Klammer (`BoundaryShape.summary*`), aber ohne eigenes Zusammenfassungs-Thema → Verlust bzw. Quelle erhalten |
| `structureClass` | `TopicLayout` (map/right/tree/orgChart/timeline). Fishbone, Brace, Spreadsheet und Treetable gibt es in Areole nicht. |
| `branch:"folded"` | `collapsed` |
| `numbering` | `TopicNumbering` (teilweise) |
| `style.properties` | `fillColor`, `lineColor`, `shape`, `font` |
| Theme | `MapStyle` (central/main/sub/floating/callout) |

**Verlust XMind → Areole → XMind**
- Teilbereichs-Umrandungen
- Zusammenfassungs-Themen
- Fishbone-, Tabellen- und Klammer-Layouts
- LaTeX (`org.xmind.ui.mathJax`) und Audio-Notizen
- mehrere Sheets: Areole zeigt eine Map pro Datei. Vorschlag: Sheet 1 öffnen und die anderen in der Quelle erhalten, oder je Sheet ein Tab.

Mit dem Muster „Original-ZIP und unbekannte JSON-Schlüssel je Topic erhalten“ (wie xmind-mcp) bleiben diese Teile beim Zurückspeichern erhalten, solange der Nutzer den Zweig nicht löscht.

**Verlust Areole → XMind**
- Rich-Text-Formatläufe im Titel (`fontRanges`)
- mehr als ein Link oder Anhang (es gibt nur einen `href`)
- Aufwand, Ressourcen und Meilenstein
- benutzerdefinierte Eigenschaften und Formeln. Ausweg: eine eigene Erweiterung `areole.*` [V: ob XMind fremde Erweiterungen beim Speichern erhält, ist unbelegt].
- manuelle Offsets angehängter Themen
- Nummerierungs-Details
- Ausgeblendet/abgeblendet (Filter)
- Areole-Map-Design

**Rechtliches**
- Das Format ist frei nutzbar, die Referenz-SDKs stehen unter MIT. Es gibt keine geschützten Teile.
- Ausnahme ist der **Passwortschutz** („Encrypt with Password“, undokumentiert). Areole sollte ihn erkennen und mit einer klaren Meldung ablehnen.

**Aufwand**
- Neu: R 3–4 h, R+W 7–9 h
- Alt: R 2–3 h
- Marker-Tabelle und Umrechnungen: 1–2 h
- **Paket gesamt ca. 10–14 h**

**Testdateien [B]**
- `xmind_zen.xmind`, `xmind_pro.xmind` (XMind 8), `xmind_2026.xmind` aus tobyqin/xmindparser (MIT)
- `kitchen-sink.xmind` aus mab-go/xmind-mcp (MIT, Git LFS)
- **Es fehlt eine Datei im Format ab 26.02.** Diese selbst mit der XMind-Freeversion erzeugen.

### 3.2 FreeMind / Freeplane (.mm)

**Struktur [B]**
- Reines XML ohne Deklaration. Beide Programme schreiben ASCII mit Entities (`&#xfc;`, `&#xa;`). Beim Lesen muss die Kodierung tolerant gehandhabt werden.
- Kern, der auch in FreeMind 1.0.1 gilt:
  - Wurzel `map[@version]`
  - Knoten `node[@TEXT,@ID,@POSITION=left|right,@FOLDED,@COLOR,@BACKGROUND_COLOR,@STYLE,@LINK,@CREATED,@MODIFIED,@HGAP,@VGAP,@VSHIFT]`
  - `richcontent[@TYPE=NODE|NOTE]` mit HTML, `icon[@BUILTIN]`, `font`, `edge`, `cloud`
  - `arrowlink[@DESTINATION,@STARTARROW,@ENDARROW,@STARTINCLINATION,@ENDINCLINATION]`
  - `attribute[@NAME,@VALUE]`, `hook`
- Erweiterungen von Freeplane 1.12/1.13:
  - Inhalt: `richcontent TYPE=DETAILS`, `TAGS`, `LOCALIZED_TEXT`
  - Abstände und Layout: `*_QUANTITY`-Abstände in pt, `CHILD_NODES_LAYOUT`
  - Stile: `STYLE_REF`/`LOCALIZED_STYLE_REF`, `hook NAME="MapStyle"` mit `map_styles`, bedingte Stile
  - Sonderknoten: `hook NAME="FirstGroupNode"`/`"SummaryNode"` (Zusammenfassung), `hook NAME="FreeNode"`
  - Bild: `hook NAME="ExternalObject" URI SIZE`, das Bild liegt **extern** neben der Datei
  - Formeln: Text, der mit `=` beginnt (Groovy)
  - `arrowlink` mit `MIDDLE_LABEL`, `SOURCE_LABEL`, `TARGET_LABEL`, `SHAPE`, `DASH`, `WIDTH`
- Versionsstring [B]:
  - Freeplane 1.13 schreibt selbst `freeplane 1.12.15`. Diese Kennung sollte Areole auch schreiben.
  - `mapVersions.xml` kennt `freeplane 1.12.15`, `1.11.x`, `1.9.x` und `0.9.0` ohne Warnung.
  - Bei unbekannten Kennungen meldet Freeplane einen fremden Dialekt.

**Offene Spezifikation**
- FreeMind-XSD (GPL-2.0, github.com/filemon/freemind).
- Freeplane-XSD 1.3.x (igor-go/mm_xslt_exports) und die Doku-Maps im Freeplane-Repo.
- Das Format selbst ist frei nutzbar. GPL-Code dient nur als Lesestoff und wird nicht kopiert.

**Abbildung auf Areole**

| Freeplane | Areole |
|---|---|
| `node`-Baum | `children`, `POSITION` → Seite (Hauptzweige links/rechts) |
| `richcontent NODE` | `text` + `fontRanges` (HTML → Formatläufe) |
| `richcontent NOTE` | `notesXhtml` |
| `DETAILS` | ohne Gegenstück; in die Notiz übernehmen oder in der Quelle behalten [V] |
| `LINK` | `hyperlink` (relativ/absolut, `#ID` = Link auf Thema) |
| `icon BUILTIN` | `icons` (Tabelle). `full-1..9` → `task.priority`, `0%`/`25%`/…/`100%` → `task.percentage` |
| `attribute` | `properties` (Eigenschaften), passt genau |
| Text, der mit `=` beginnt | `formulas` (die Syntax unterscheidet sich: Groovy statt .mmap-Formeln, deshalb nur als Text übernehmen) |
| `FOLDED` | `collapsed` |
| `COLOR`/`BACKGROUND_COLOR`/`STYLE`/`font`/`edge` | `font`, `fillColor`, `lineColor`, `shape`, `branchLine` |
| `cloud` | `Boundary` (ganzer Teilbaum, passt 1:1) |
| `arrowlink` | `Relationship` (MIDDLE_LABEL → `label`, Pfeile, Inklinationen → Kontrollpunkte) |
| `FreeNode` | `floatingTopics` |
| `HGAP`/`VSHIFT` | `offsetX/Y` (Umrechnung pt → mm) |
| Zusammenfassungs-Knoten | Umrandung mit Klammer, das Thema geht verloren bzw. bleibt in der Quelle |
| `map_styles` | `MapStyle` (Ebenen-Stile, teilweise) |
| `CREATED`/`MODIFIED` | `MapMetadata` (nur Root) |

**Verlust Areole → .mm**
- Callouts. Ausweg [V]: als Kindthema mit Markierung.
- Aufgaben-Termine, Ressourcen und Aufwand, nur als Attribute `Start`/`Fällig` möglich, das ist sichtbar.
- Anhänge, nur als `LINK`.
- Eingebettete Bilder: Freeplane erwartet externe Dateien. **Auf Android und im Web lassen sich keine Nachbardateien schreiben** (offene Frage 8).
- Layout „timeline“
- Umrandungen über Teilbereiche
- FreeMind 1.0 kann noch weniger als Freeplane (keine Tags, Zusammenfassungen oder Stile).

**Verlust .mm → Areole**
- `DETAILS`, bedingte Stile, Groovy-Skripte, LaTeX und lokalisierte Stilnamen (bleiben in der Quelle).

**Aufwand**
- R 3–4 h, R+W 7–8 h
- HTML ↔ Rich-Text und Icon-Tabelle: +1–2 h

**Testdateien**
- Doku-Maps im Freeplane-Repo (`doc/*.mm`, `test_data/RichtextTests.mm`) und FreeMind `doc/*.mm`, beide **GPL**.
- Nur lokal zum Lesen nutzen und **nicht** ins Areole-Repo übernehmen. Eigene Fixtures mit Freeplane erzeugen (siehe Abschnitt 5).

**Abnahme:** Freeplane 1.13.x portabel (`.paf.exe`), kostenlos.

### 3.3 Text-Dialekte (OPML, Markdown, Mermaid, PlantUML)

**OPML**
- Spezifikation 2.0, offen [B].
- Beim Lesen sollte Areole tolerant sein:
  - Notizen: `_note` und `note`
  - Haken: `_complete="true"` (Workflowy/Dynalist), `_status="checked"` (Tinderbox), `checked`/`unchecked` (OmniOutliner-Spalten) sowie `[ ]`/`[x]` am Textanfang → `task.percentage` 0/100
  - `created`
  - `category` → `tags`
  - `isComment`
  - `type="link"` + `url` → `hyperlink`
  - `type="include"` (nicht nachladen, nur Link)
  - `head/expansionState` → `collapsed`
- Beim Schreiben `_note` und `_complete` setzen, UTF-8 mit Deklaration.
- Verlust: alles außer Baum, Notiz, Link und Haken.
- Aufwand +2 h.

**Markdown-Dialekte**
- Areoles Export ist fast Markmap-kompatibel [V].
- Ergänzen:
  - `<!-- markmap: fold -->` für `collapsed`
  - optional YAML-Frontmatter `markmap:` schreiben bzw. beim Lesen ignorieren
  - Frontmatter `mindmap-plugin: basic` (Obsidian Enhancing Mindmap) erkennen
  - Logseq: `- `-Blöcke mit `collapsed:: true`, `TODO`/`DONE` und Eigenschaften `key:: value` → `properties`
  - XMind-Markdown: `#` = Zentralthema, `##`/`###` dann Listen
- Aufwand +1–2 h.

**Mermaid `mindmap`** (Spezifikation mermaid.js.org, MIT)
- Die Hierarchie ergibt sich aus der Einrückung.
- Formen: `[eckig]` → `rectangle`, `(rund)` → `roundedRectangle`, `((Kreis))` → `ellipse`, `{{Hexagon}}` → `hexagon`, `))Bang((`/`)Wolke(` → `inherit`.
- `::icon(fa …)` → `icons` (Mapping) und `:::klasse`.
- Es gibt genau eine Wurzel. Freie Themen, Notizen, Links, Beziehungen und Farben gehen verloren.
- Vorschlag [V]: Notizen und IDs in `%%`-Kommentaren mitschreiben, damit Areole sie beim Wiederöffnen findet.
- Lesen 2 h, Lesen + Schreiben 3 h.

**PlantUML `@startmindmap`**
- Hierarchie in drei Schreibweisen: OrgMode `*`, `+`/`-` und Markdown.
- Weitere Elemente: `left side`, `[#Farbe]` → `fillColor`, mehrere Wurzeln → freie Themen, Creole-Fett/-Kursiv → `fontRanges`, `<&icon>`.
- Zuerst nur Export (OrgMode-Syntax, 1–2 h), Import später (3 h).

### 3.4 SimpleMind (.smmx)

**Struktur [B]**
- ZIP mit `document/mindmap.xml` und Bildern.
- Inhalt von `mindmap.xml`:
  - `mindmap/meta/guid`
  - `mindmap/topics/topic` als **flache Liste** mit `@id`, `@parent` (Elternverweis per ID), `@x`, `@y`, `@text`, `@guid`, `@checkbox-mode`, `@checked`
  - Kind-Elemente `note`, `link@urllink|diagramref`, `image`/`embedded-image@name` und `voice-memo`
  - `mindmap/relations/relation@source,target` mit Label
  - Paletten sowie Text- und Linienfarben (laut jSimpleMind)
- Eine Stildatei `.smmstyle` gibt es separat.

**Spezifikation:** Es gibt keine. Referenzen: jSimpleMind (Java, BSD-3) und mindmd.py (djsudduth/mindmap-markdown).

**Abbildung**

| SimpleMind | Areole |
|---|---|
| `parent` | Baum. Mehrere Topics ohne `parent` → `floatingTopics` |
| `x`/`y` | absolute Positionen. Areole speichert Offsets relativ zum Elternthema, deshalb ist eine Umrechnung nötig. Beim Schreiben braucht SimpleMind Positionen, sonst landet alles übereinander [V]. Areoles Layout-Engine muss sie also liefern. |
| `note` | `notesXhtml` |
| `link` | `hyperlink`. `diagramref` (Link auf eine andere Map) als Link auf eine Datei |
| `embedded-image` | `image` |
| `checkbox`/`checked` | `task.percentage` 0/100 |
| `relation` | `Relationship` |
| Farben | `fillColor`/`lineColor`/`font.color` |

**Verlust Areole → .smmx**
- Prozent außer 0/100, Priorität, Termine, Ressourcen
- Eigenschaften, Formeln, Tags [V]
- Umrandungen, Callouts, Nummerierung
- Rich-Text-Läufe [V]

**Verlust .smmx → Areole**
- Sprachnotizen (bleiben in der Quelle)
- SimpleMinds freie Layouts und Stilpaletten (teilweise)

**Rechtliches:** proprietär, aber nicht verschlüsselt. Es gibt keine Lizenzhürde für einen eigenen Parser.

**Aufwand:** R 3–5 h, R+W 6–9 h.

**Testdateien:** Es gibt nur wenige frei verfügbare (einzelne in GitHub-Repos von jSimpleMind und mindmap-markdown). Besser selbst mit der Free/Trial-Version erzeugen.

### 3.5 JSON Canvas / Obsidian (.canvas)

**Struktur [B]**
- `{nodes:[…], edges:[…]}`
- Knoten: `id`, `type` (text/file/link/group), `x`, `y`, `width`, `height`, `color` (Hex oder `"1"`–`"6"`)
  - `text` enthält Markdown, `file` enthält einen Pfad (+`subpath`), `link` hat `url`, `group` hat `label`/`background`
- Kanten: `fromNode`, `toNode`, `fromSide`/`toSide`, `fromEnd`/`toEnd` (none/arrow), `color`, `label`
- Spezifikation 1.0 (jsoncanvas.org), MIT.

**Abbildung**
- Text → `text`. Ist er mehrzeilig, wird die erste Zeile zum Thema und der Rest zur Notiz [V].
- `file`, wenn es ein Bild ist → `image` bzw. Link auf eine Datei.
- `link` → `hyperlink`.
- `group` → `Boundary`, wenn die Gruppe genau einen Teilbaum umschließt, sonst freie Gruppe (Quelle).
- Kanten → **Baum-Heuristik** [V]:
  - Wurzel ist ein Knoten ohne eingehende Kante, bevorzugt der größte bzw. zentrale.
  - Die erste eingehende Kante wird zur Eltern-Kind-Beziehung.
  - Weitere Kanten werden zu `Relationship`.
  - Unverbundene Knoten werden zu `floatingTopics`.
- Farb-Presets → Argb.

**Rückweg**
- Positionen aus dem Areole-Layout schreiben.
- Baumkanten ohne Label, Beziehungen mit `label`/Pfeilen.
- Areole-Kennungen als Zusatzfeld `"areole":{…}` mitschreiben. Die Spezifikation verbietet Zusatzfelder nicht ausdrücklich. Dass Obsidian sie beim Speichern erhält, ist unbelegt [V], also testen.

**Verlust:** Icons, Aufgaben (nur als `- [ ]` im Text), Eigenschaften, Formen, Einklappen, Callouts, Nummerierung.

**Aufwand:** R 3 h, R+W 5–6 h. Die Heuristik als gemeinsamer Baustein für draw.io und Excalidraw kostet +2–3 h.

**Abnahme:** Obsidian (kostenlos) oder jede App aus der JSON-Canvas-App-Liste.

---

## 4. Architektur-Empfehlung

### 4.1 Ausgangslage im Repo (was die Umsetzung bestimmt)

- `MindMap` ist bereits das reichste Modell. Es ist aber **.mmap-zentriert**:
  - `Topic.source`/`MindMap.source` halten das opake XML-Element.
  - `MindMap.package` ist ein `MmapPackage` (ZIP-Einträge, Bilder unter `bin/<id>.bin`).
  - `icons` sind Stock-Icon-URNs des .mmap-Formats. Die XSD lässt nur diese Werte zu, sonst wird die .mmap ungültig.
  - IDs kommen aus `newMmapId()`.
- `formats.dart` hat ein festes `enum MapFileFormat` mit `switch`. Die Funktionen `importBytes`/`exportBytes` arbeiten schon **byte-basiert**, das ist gut für Android und Web. `importFile`/`exportFile` hängen dagegen an `dart:io`.
- `MapFileHooks.nativeExtensions = ['mmap']`: Alles andere öffnet als ungespeicherte Map, und „Speichern“ fragt nach einem .mmap-Ziel. Für Görans Ziel („wieder in diesen Formaten speichern“) muss sich das ändern.
- Android läuft über SAF mit Pfaden `content://…#/<Name>`. „Speichern unter“ nutzt MIME `octet-stream`, damit die Endung bleibt. `kOpenExtensions` ist fest verdrahtet.
- Es gibt bereits `model_compare.dart` und `test/format/full_map_builder.dart`, beides lässt sich für Rundlauf-Tests wiederverwenden.

### 4.2 Zielbild

**1. Gemeinsames Zwischenmodell = das vorhandene `MindMap`.** Ein zweites Modell würde jedes Feld doppelt pflegen. Nötig sind drei kleine Verallgemeinerungen:
- **`source` je Format**: `Topic.source`/`Relationship.source`/`MindMap.source` dürfen auch eine `ForeignSource(formatId, raw)` tragen. `raw` ist das JSON-Objekt bzw. das XML-Element des Fremdformats. Der Writer des Formats klont die Quelle und patcht nur bekannte Felder. Das ist dasselbe Prinzip wie heute bei .mmap und wie bei xmind-mcp. **Damit bleiben unbekannte Daten beim Zurückspeichern erhalten**, etwa XMind-Sheets, LaTeX, Freeplane-`DETAILS` oder bedingte Stile.
- **Bin-Speicher statt `MmapPackage`**: eine Schnittstelle `MapBinaries { Uint8List? read(id); String add(bytes, mime); }`. `MmapPackage` implementiert sie. Der `BinImageCache` liest nur noch über diese Schnittstelle. So landen XMind-Ressourcen, SimpleMind-Bilder und Canvas-Bilder im selben `TopicImage.binId`.
- **Fremde Icons**: Areole behält die URNs des .mmap-Formats als kanonische Icons. Jedes Format bringt eine Mapping-Tabelle mit (`xmind_icons.dart`, `freemind_icons.dart` …). Was sich nicht zuordnen lässt, wird nicht in `icons` geschrieben, sonst würde die .mmap ungültig. Es bleibt in der `ForeignSource` und wird als Verlust gemeldet, falls nach .mmap gespeichert wird.

**2. Codec-Schnittstelle und Registry** (ersetzt das `enum`; `formats.dart` bleibt als Fassade für bestehende Aufrufer):

```dart
abstract class MapCodec {
  String get id;                       // 'xmind', 'freemind', 'smmx' …
  String get label;                    // „XMind (.xmind)“
  List<String> get extensions;         // ['.xmind']
  List<String> get mimeTypes;          // für SAF/Web
  FormatFeatures get canRead;          // Menge der tragbaren Inhalte (Notiz, Beziehung, Aufgabe …)
  FormatFeatures get canWrite;         // leer = nur Import
  bool get roundTripSafe;              // darf Strg+S direkt zurückschreiben
  Confidence sniff(Uint8List head, String? name, ZipIndex? zip);
  ImportResult read(Uint8List bytes, ImportContext ctx);   // map + warnings
  ExportResult write(MindMap map, ExportContext ctx);      // bytes + losses
}
```

- Alles ist **reines Dart ohne `dart:io`**. `archive` und `xml` laufen auch im Web. Große Dateien werden per `compute`/Isolate geparst.
- `CodecRegistry.all` steht in **einer** Datei. Paket 0 trägt dort alle geplanten Codecs vorab als Platzhalter ein, damit die parallelen Pakete diese Datei nicht anfassen müssen.

**3. Dateityp-Erkennung nach Inhalt** (`sniffer.dart`): Die Endung dient nur als Hinweis. Android-MIME und Web-Dateinamen sind oft falsch oder fehlen, und Messenger hängen Endungen ab.
- ZIP (`PK\x03\x04`):
  - `Document.xml` → .mmap
  - `content.json` → XMind neu
  - nur `content.xml` mit `xmap-content` → XMind 8
  - `document/mindmap.xml` → SimpleMind
  - `mapdata.xml` → iThoughts
  - `thoughts.json` → TheBrain
  - Verschlüsselungs-Hinweis im Manifest → klare Ablehnung
- XML (Wurzelelement):
  - `<map version=` → .mm (FreeMind oder Freeplane je nach Version)
  - `<opml` → OPML
  - `<mxfile`/`<mxGraphModel` → draw.io
  - `<ScappleDocument` → Scapple
  - `<map … xmlns` aus WiseMapping → .wxml
- JSON:
  - `nodes`+`edges` → Canvas
  - `formatVersion`+`ideas` → MindMup
  - `root.data` → KityMinder/simple-mind-map
  - `elements`+`type:"excalidraw"` → Excalidraw
- Text:
  - Zeile `mindmap` → Mermaid
  - `@startmindmap` → PlantUML
  - sonst Markdown bzw. eingerückter Text

**4. Verlust-Hinweise an den Nutzer**
- **Beim Öffnen:** Ein Banner (wie das heutige Lock-Banner) meldet z. B. „In Areole nicht darstellbar, bleibt beim Speichern erhalten: 2 weitere Blätter, 3 Formeln (LaTeX)“. Ist ein Teil nicht erhaltbar, sagt das Banner, was verloren gehen wird.
- **Beim Speichern in ein Fremdformat:** `FeatureUsage.of(map)` ermittelt, was die Map tatsächlich nutzt (Notizen, Beziehungen, Termine, Eigenschaften, Callouts …). Die Schnittmenge mit dem Komplement von `codec.canWrite` ergibt eine **konkrete Liste**, z. B. „3 Zweige mit Fälligkeitsdatum, 1 Callout, 12 Eigenschaften“. Die Liste soll nicht generisch sein.
- Dialog: „Trotzdem als XMind speichern · Als .mmap speichern … · Abbrechen“, dazu „Für diese Datei nicht mehr fragen“ (pro Dokument und Sitzung).
- Meldungen nach der Regel „Ursache und nächster Schritt“ (Görans Vorgabe).

**5. „Speichern“ und „Speichern unter“**
- **Speichern:** `nativeExtensions` kommt aus der Registry (alle Codecs mit `roundTripSafe`). Strg+S schreibt ins Ursprungsformat zurück, und zwar atomar mit Sicherung in `<appdata>/backups`, wie bei .mmap. Hat der Nutzer seit dem Öffnen etwas Verlustbehaftetes hinzugefügt, z. B. ein Callout in einer .mm-Datei, erscheint vorher der Verlust-Dialog.
- **Speichern unter:** ein Formatfeld (Dropdown) im eigenen Dialog. Unter Windows ist der native Dialog von `file_picker` mit Filterliste je Codec möglich. Die Endung passt sich beim Formatwechsel an.
- **Nur-Import-Formate** (.emmx, .mind, .mindnode …) öffnen wie heute als ungespeicherte Map. „Speichern“ bietet dann die nächstbesten Rückwege an, z. B. „EdrawMind liest .mmap und .xmind“. Diese Hinweise stehen als Daten im Codec.

**6. Android und Web ohne Dateipfade**
- Die API arbeitet nur mit `Uint8List` und Anzeigenamen (`MapSource{name, bytes, writeBack?}`). Pfade sind nur ein Detail des Desktops.
- **Android:**
  - `ACTION_OPEN_DOCUMENT` bleibt `*/*`, das Sniffing entscheidet.
  - Bei `ACTION_CREATE_DOCUMENT` den MIME-Typ passend zum Codec wählen. Manche Anbieter hängen sonst `.bin` an oder tauschen die Endung [V]; heute weicht Areole deshalb auf octet-stream aus. Das muss je Anbieter (lokal, Drive) getestet werden.
  - Intent-Filter für `.xmind`, `.mm`, `.smmx`, `.canvas`, `.opml` ergänzen.
- **Web:**
  - Öffnen per `file_picker` als Bytes.
  - Speichern per File System Access API (Chromium, `showSaveFilePicker`) mit echtem Zurückschreiben, sonst als Download.
- **Formate mit Nachbardateien** (Freeplane-Bilder, MindNode-Paketordner) gehen auf Android und im Web nicht verlustfrei. Dort entweder Bilder weglassen (mit Hinweis) oder in der Notiz einbetten (offene Frage 8).

**7. IDs**
- Jedes Format hat eigene IDs (XMind-UUID-artig, Freeplane `ID_123…`). Beim Lesen werden die Original-IDs behalten, damit Links auf Themen (`xmind:#id`, Freeplane `#ID_…`) beim Zurückspeichern stimmen.
- Beim Schreiben in ein **anderes** Format erzeugt ein ID-Mapper gültige Ziel-IDs, und alle Verweise (Beziehungen, Links) werden umgeschrieben.
- Für .mmap gilt weiter `newMmapId()`. Fremde IDs werden auf dem Weg nach .mmap ersetzt.

**8. Locks:** Nur .mmap bekommt Lock-Dateien. Für Fremdformate gibt es keine Lock-Konvention, also keine Locks. Die Prüfung „außerhalb geändert“ greift trotzdem.

### 4.3 Testen

**Automatisch, je Codec** (Harness aus Paket 0, `test/format/codec_harness.dart`):
1. **Fixture lesen:** feste Erwartungen an das Modell, z. B. „`kitchen-sink.xmind` hat 4 Beziehungen, 2 Umrandungen, Notiz an Zweig X“.
2. **Unverändert zurückschreiben:** Fremddatei → Modell → Fremddatei. Das Ergebnis wird **semantisch gleich** verglichen: JSON normalisiert, XML kanonisiert, ZIP-Einträge gleich. Unbekannte Schlüssel müssen erhalten bleiben.
3. **Rundlauf mit Änderung:** lesen, einen Zweig hinzufügen und einen umbenennen, schreiben, wieder lesen. Nur die Änderung darf sich unterscheiden (`model_compare.dart`).
4. **Areole → Fremd → Areole:** `full_map_builder` erzeugt eine Map mit allen Features. Verglichen wird nur die Schnittmenge `canWrite`. Was verloren geht, muss genau die gemeldete Verlustliste sein. Damit ist die Verlustliste selbst getestet.
5. **Kreuzmatrix:** Kopien der Packlisten (.mmap) → jedes schreibbare Format → zurück. Niemals mit den Originalen in `D:\Allgemein\Packlisten` arbeiten, nur mit Kopien in `build/`, wie die bestehende Test-Regel.
6. **Zufalls-Maps (Property-Tests):** Generator für Bäume mit Umlauten, Emojis, `&<>"`, sehr langen Texten, 0/1/1000 Kindern. Schreiben und Lesen müssen stabil bleiben.
7. **Sniffer-Tests:** jede Fixture ohne und mit falscher Endung.

**Fixtures, die man selbst erzeugen darf**
- **Am besten:** Testcode erzeugt die Fixtures selbst (synthetisch), oder Göran bzw. ein Agent speichert sie mit den Originalprogrammen. Die Inhalte sind dann eigene, und es gibt keine Lizenzfrage. Ablage unter `test/fixtures/<format>/` mit kurzer README zur Herkunft und Programmversion.
- **MIT-Fixtures** (xmindparser, xmind-mcp) dürfen mit Lizenzhinweis übernommen werden.
- **GPL-Doku-Maps** von Freeplane/FreeMind nur lokal zum Ausprobieren nutzen und nicht ins Repo legen [V: vorsichtige Auslegung].

**Abnahme mit den Originalprogrammen** (je Format eine Checkliste: öffnet ohne Fehlermeldung, Inhalte da, Speichern im Originalprogramm, Areole liest erneut)

| Programm | kostenlos? | wofür |
|---|---|---|
| **Freeplane 1.13.x** (portabel) | ja, GPL | .mm lesen und schreiben, Abnahme FreeMind-Dialekt |
| **XMind** (Freeversion, Windows/Android) | ja; Speichern frei, Exporte mit Wasserzeichen | .xmind neu (auch ≥ 26.02), Import alter Dateien |
| **SimpleMind** Free (Android) bzw. Trial (Windows) | ja bzw. Testzeitraum [V: genaue Aufteilung unklar] | .smmx |
| **Obsidian** | ja [V: privat sicher kostenlos] | .canvas, Markdown/Enhancing Mindmap |
| **draw.io Desktop** | ja, Apache-2.0 | .drawio |
| **Logseq** | ja, Open Source | Markdown-/OPML-Dialekt |
| **WiseMapping** | ja (Web, Desktop, Docker) | .wxml |
| **mermaid.live, markmap.js.org/repl, plantuml.com** | ja, im Browser, keine Installation | Mermaid, Markmap, PlantUML |
| **Coggle** (Web, Free) | ja | .mm-Austausch |
| **EdrawMind** Free (100 Themen) | ja, eingeschränkt | prüfen, ob EdrawMind Areoles .mmap/.xmind/.mm liest; Fixtures für einen späteren .emmx-Reader |
| **Mindomo** Desktop (bis 40 Themen) | ja | Import-Test von Areoles .mm/.mmap |
| **MindMeister** Basic | nur Import (Export gesperrt) | Import-Test |
| **Scapple** | Trial 30 Nutzungstage | .scap |
| **MindView** / **MindGenius** | Trial 30 / 14 Tage | nur Import-Test von Areoles .mmap |
| **MindNode, iThoughts** | nein (nur Apple bzw. eingestellt) | keine Abnahme möglich |

**Automatisierte Abnahme [V]:**
- Freeplane lässt sich wahrscheinlich per Kommandozeile mit Groovy-Skript fernsteuern (öffnen, prüfen, speichern). Das ist zu prüfen.
- XMind hat kein CLI zum Öffnen. Die Abnahme dort per Screenshot-Verifikation (Skill `screenshot-window`) oder per Hand.
- Ein Smoke-Test über `xmind-viewer` (MIT, Node) wäre möglich, falls Node bereitsteht.

---

## 5. Pakete und Reihenfolge

Jedes Paket besitzt einen eigenen Ordner `lib/format/<fmt>/`, `test/format/<fmt>/` und `test/fixtures/<fmt>/`. **Gemeinsame Dateien fasst nur Paket 0 bzw. Paket I an.** Dadurch können die Pakete in Welle 2 und 3 ohne Merge-Konflikte parallel laufen. Jedes Paket liefert seine CLAUDE.md-Notizen als Abschnitt in seiner PR-Beschreibung. Paket I führt sie zusammen.

### Welle 1, allein (Voraussetzung für alles)

**P0 Codec-Grundlage** (6–10 h)
- Neu:
  - `lib/format/codec/map_codec.dart`, `codec_registry.dart` (mit Platzhaltern für alle geplanten Codecs), `sniffer.dart`, `feature_usage.dart`, `loss_report.dart`, `foreign_source.dart`, `map_binaries.dart`, `id_mapper.dart`
  - `test/format/codec_harness.dart`
- Geändert:
  - `lib/format/formats.dart` (Fassade auf die Registry)
  - `lib/format/mmap/mmap_package.dart` (implementiert `MapBinaries`)
  - `lib/features/files/bin_images.dart`, `map_file_service.dart` (Öffnen/Speichern über die Registry, `nativeExtensions`/`kOpenExtensions` aus der Registry)
  - `lib/document/map_file_hooks.dart`
- UI neu: `lib/features/files/format_loss_dialog.dart`, `save_as_format.dart`, Banner für Import-Hinweise in `file_banners.dart`.
- Bestehende OPML/Markdown/Text-Codecs als erste Implementierungen umhängen (das Verhalten bleibt gleich).

### Welle 2, parallel (5 Agenten)

| Paket | Inhalt | Dateien (exklusiv) | Aufwand |
|---|---|---|---|
| **P1 XMind** | XMind neu lesen und schreiben (Original-ZIP und unbekannte Schlüssel erhalten, Stub `content.xml`, Versionswahl), XMind 8 lesen, Marker-Tabelle, Passwort-Erkennung | `lib/format/xmind/*`, `test/format/xmind/*`, `test/fixtures/xmind/*` | 10–14 h |
| **P2 FreeMind/Freeplane** | .mm lesen und schreiben, Entities/ASCII, HTML ↔ Rich-Text, Icon-Tabelle, Attribute ↔ Eigenschaften, Wolke ↔ Umrandung, FreeNode, Versionsstring `freeplane 1.12.15` | `lib/format/freemind/*`, Tests und Fixtures | 8–10 h |
| **P3 Text-Dialekte** | OPML-Dialekte, Markdown-Dialekte (Markmap fold/Frontmatter, Logseq, XMind-MD, Enhancing Mindmap), Mermaid lesen und schreiben, PlantUML schreiben | `lib/format/opml/*`, `lib/format/markdown/*`, `lib/format/text/*`, neu `lib/format/mermaid/*`, `lib/format/plantuml/*` | 8–10 h |
| **P4 SimpleMind** | .smmx lesen und schreiben, Umrechnung absolute Position ↔ Offset (Layout-Engine nur aufrufen, nicht ändern) | `lib/format/simplemind/*` | 6–9 h |
| **P5 Graph-Formate I** | gemeinsame Baum-Heuristik und JSON Canvas lesen und schreiben | `lib/format/graph/graph_tree.dart`, `lib/format/canvas/*` | 6–8 h |

Für P4 und P5 stellt sich eine Layout-Frage: Beide brauchen absolute Positionen aus dem Layout. Den Zugriff darauf (`layoutMap(map)` aus `scene_builder.dart`) nur **lesen**. Fehlt eine Funktion, wird sie in P0 nachgezogen, nicht in P4/P5.

### Welle 3, parallel (nach P0, P5 und Rückmeldung zu den offenen Fragen)

| Paket | Inhalt | Dateien | Aufwand |
|---|---|---|---|
| **P6 draw.io** | lesen (auch deflate+Base64) und schreiben, nutzt `graph_tree.dart` (nur lesen) | `lib/format/drawio/*` | 8–10 h |
| **P7 iThoughts** | .itmz lesen und schreiben (Referenz iThread) | `lib/format/ithoughts/*` | 8–10 h |
| **P8 Offene JSON/XML-Familie** | WiseMapping (.wxml), MindMup (.mup), KityMinder (.km), simple-mind-map (.smm) | `lib/format/wisemapping/*`, `mindmup/*`, `kityminder/*`, `simplemindmap/*` | 12–16 h (ein Agent nacheinander oder zwei Agenten) |
| **P9 Scapple** | .scap lesen und schreiben (Graph → Heuristik) | `lib/format/scapple/*` | 4–8 h |
| **P10 Nur-Lese-Formate** (nur mit Beispieldateien von Göran) | EdrawMind .emmx (Reverse Engineering), MindNode Classic (binäre plist), optional iMindMap .imx | `lib/format/edrawmind/*`, `mindnode/*`, `imindmap/*` | 10–25 h |

### Welle 4, allein

**PI Integration und Abnahme** (4–8 h)
- Android-Intent-Filter und MIME-Typen (`android/app/src/main/AndroidManifest.xml`, `MainActivity.kt`, `lib/features/mobile/android_file_service.dart`).
- Speichern im Web (File System Access).
- Kreuzmatrix-Test über alle Codecs.
- Abnahme-Checklisten mit den Originalprogrammen (Abschnitt 4.3).
- `CLAUDE.md` nachziehen (Abschnitt „Datei-Schicht“).
- Danach wie gewohnt installieren und deployen (laufende App nicht beenden).

**Summe:** Welle 1+2 dauert etwa 45–60 h Agenten-Laufzeit, auf fünf parallele Agenten verteilt also etwa 1–1,5 Tage Wandzeit. Alles bis Welle 4 ohne P10 dauert etwa 90–115 h.

---

## 6. Offene Fragen an Göran

1. **Wer nutzt was?** Welche Programme nutzen du und die Leute, mit denen du Maps tauschst? Gibt es konkrete Dateien (z. B. von Kunden aus EdrawMind, MindMeister oder Mindomo)? Das entscheidet über P10 und die Reihenfolge in Welle 3.
2. **Strg+S bei Fremdformaten:** direkt ins Ursprungsformat zurückschreiben, mit Verlust-Dialog nur, wenn etwas verloren ginge? Oder sollen Fremdformate wie heute immer „Speichern unter“ verlangen?
3. **XMind-Zielversion für neue Dateien:** `dataStructureVersion 2` (läuft in allen XMind-Versionen ab 2020, XMind 26.x zeigt aber einen Upgrade-Dialog) oder `3` (nur ab 26.02)? Beim Zurückspeichern würde ich die Version der Quelldatei beibehalten.
4. **Areole-Extras in Fremddateien:** Sollen Termine, Eigenschaften und Callouts als Erweiterung mitgeschrieben werden (XMind `extensions`, Freeplane-Attribute `areole.*`, Canvas-Zusatzfeld)? Das verhindert Verluste. In Freeplane sind solche Attribute aber für andere Nutzer **sichtbar**.
5. **Testprogramme installieren:** Darf ein Agent später Freeplane (portabel), die XMind-Freeversion, SimpleMind (Trial bzw. Android im Emulator), draw.io Desktop und Obsidian für die Abnahme installieren? Bisher ist nichts installiert.
6. **Mehrere Blätter in XMind:** jedes Blatt als eigenen Tab öffnen, oder nur Blatt 1 bearbeiten und die anderen unverändert erhalten?
7. **Verschlüsselte XMind-Dateien:** Reicht es, sie mit klarer Meldung abzulehnen?
8. **Bilder in .mm-Dateien:** Freeplane erwartet sie als Nachbardateien. Auf Android und im Web geht das nicht. Sollen die Bilder dort weggelassen werden (mit Hinweis), oder soll das Speichern von .mm mit Bildern dort verboten werden?
9. **Web:** Wie wichtig ist Speichern im Web? File System Access gibt es nur in Chromium, sonst bleibt nur ein Download.
10. **Lizenz und Vertrieb von Areole:** Bleibt Areole privat, oder wird es verteilt? MIT-Referenzen dürfen mit Hinweis portiert werden, GPL-Quellen (Freeplane) nur gelesen werden. Das ist für beide Fälle machbar, beeinflusst aber, welche Fixtures ins Repo dürfen.

---

## 7. Quellen

**XMind**
- SDK und Modell: https://github.com/xmindltd/xmind-sdk-js (insb. `src/common/model.ts`) · https://github.com/xmindltd/xmind-sdk-python/blob/master/xmind/core/const.py · https://github.com/xmindltd/xmind-cli
- Formatbruch 26.02: https://xmind.com/help/why-cant-open-files-created-v26-02-older-versions · https://github.com/ygttygtt/xmind-downgrader · https://github.com/xmindltd/xmind-cli/issues/11
- Parser und Testdateien: https://github.com/mab-go/xmind-mcp (Typen: `internal/xmind/types.go`, Testdaten: `testdata/`) · https://github.com/tobyqin/xmindparser/tree/master/tests · https://github.com/wanglin2/mind-map (`src/parse/xmind.js`)
- Doku, Passwort, Verbreitung, Preise: https://xmind.com/user-guide/import-new · https://xmind.com/user-guide/export-new · https://xmind.com/user-guide/working-with-files · https://xmind.com/user-guide/markdown-to-mind-map · https://xmind-help.github.io/en/security.html · https://en.wikipedia.org/wiki/XMind · https://www.getapp.com/collaboration-software/a/xmind/ · https://web-hobbies.com/en/xmind/xmind-pricing/

**FreeMind/Freeplane**
- Format und Schema: https://freemind.sourceforge.io/wiki/index.php/File_format · https://github.com/filemon/freemind/blob/master/freemind.xsd · https://docs.freeplane.org/attic/old-mediawiki-content/Document_Format.html · https://github.com/igor-go/mm_xslt_exports
- Freeplane-Quellen: https://github.com/freeplane/freeplane/blob/1.13.x/freeplane/src/editor/resources/xml/mapVersions.xml · https://github.com/freeplane/freeplane/blob/1.13.x/freeplane_plugin_script/src/main/java/org/freeplane/plugin/script/FormulaUtils.java
- Doku und Diskussion: https://docs.freeplane.org/user-documentation/working-w-mindmap-files.html · https://github.com/freeplane/freeplane/discussions/1334

**Text-Dialekte**
- OPML: https://2005.opml.org/spec2.html · https://loc.gov/preservation/digital/formats/fdd/fdd000554.shtml · https://talk.dynalist.io/t/opml-import-export-dynalist-workflowy/750 · https://www.acrobatfaq.com/atbref95/index/Import/OPML_Import.html · https://github.com/adxsoft/freeplaneOPMLExportWithNotes · https://github.com/logseq/mldoc/blob/master/lib/export/opml.ml
- Markmap: https://markmap.js.org/docs/json-options · https://markmap.js.org/docs/magic-comments
- Mermaid: https://mermaid.js.org/syntax/mindmap.html
- PlantUML: https://plantuml.com/mindmap-diagram · https://plantuml.com/faq
- Obsidian Enhancing Mindmap: https://github.com/MarkMindCkm/obsidian-enhancing-mindmap

**SimpleMind:** https://simplemind.eu/faq/what-files-can-simplemind-import/ · https://simplemind.eu/download/full-edition/ · https://github.com/hervegirod/jSimpleMind · https://github.com/djsudduth/mindmap-markdown/blob/main/mindmd.py

**JSON Canvas:** https://jsoncanvas.org/spec/1.0/ · https://github.com/obsidianmd/jsoncanvas · https://github.com/obsidianmd/jsoncanvas/blob/main/docs/apps.md

**draw.io:** https://github.com/jgraph/drawio/wiki/File-Format · https://github.com/jgraph/drawio/blob/dev/LICENSE · https://jgraph.github.io/drawio-tools/ · https://www.drawio.com/docs/manual/shapes/automated-layout-shapes/

**Excalidraw:** https://docs.excalidraw.com/docs/codebase/json-schema · https://github.com/zsviczian/obsidian-excalidraw-plugin/blob/master/docs/ea-script-docs/MindMapBuilderAPI.md

**iThoughts:** https://www.toketaware.com/ithoughts-faq-compatibility · https://www.toketaware.com/ithoughts-howto-relationships · https://github.com/KIDULTANK/iThread · https://gist.github.com/ttscoff/58a3f7d69fff63caa11766f23647f888

**MindNode:** https://www.mindnode.com/support/guides/import-and-export · https://www.mindnode.com/article/mindnode-next · https://github.com/masamitsu-konya/mindnode-mcp

**MindMeister:** https://developers.mindmeister.com/reference/maps-as-file · https://support.mindmeister.com/hc/en-us/articles/360017447280-Export-Your-Mind-Map · https://www.mindmeister.com/blog/mindmeister-plans-explained

**Mindomo:** https://help.mindomo.com/basics/import-mind-maps/ · https://help.mindomo.com/basics/export-mind-maps/ · https://www.mindomo.com/pricing/desktop/

**Coggle:** https://coggle.help/article/105-supported-export-formats

**Offene JSON-Formate**
- MindMup: https://github.com/mindmup/mapjs/wiki/Data-Format
- WiseMapping: https://github.com/wisemapping/wisemapping-desktop · https://github.com/mzimen/openshift-wisemapping-quickstart/blob/master/src/main/webapp/WEB-INF/mindmap.xsd
- KityMinder: https://github.com/fex-team/kityminder-core/wiki/Command
- Mind Elixir: https://docs.mind-elixir.com/docs/guides/data-export
- jsMind: https://github.com/hizzgdev/jsmind/blob/master/docs/en/1.usage.md
- Mindean: https://github.com/pury/mindean

**EdrawMind:** https://edrawmind.wondershare.com/guide/open-import-mind-map.html · https://edrawmind.wondershare.com/guide/export-mind-map.html · https://filext.com/file-extension/EMMX

**Ayoa/iMindMap:** https://support.ayoa.com/imindmap-end-of-life · https://support.ayoa.com/opening-imindmap-files-in-ayoa · https://support.ayoa.com/opml-export

**MindView:** https://www.matchware.com/help/mindview6/en/en/html/IDHELP_Importing_from_XML.htm · https://www.matchware.com/download/documents/MindView_9_Technical_Specification_EN.pdf

**ConceptDraw:** https://www.conceptdraw.com/examples/mindmap-import-export

**MindGenius:** https://www.mindgenius.com/getting-started/the-mindgenius-file-format/

**TheBrain:** https://forums.thebrain.com/post/importing-a-graph-in-thebrain-with-json-format-11345250 · https://forums.thebrain.com/post/mind-map-file-indexing-13369754

**Scapple:** https://github.com/binaryloader/mcp-scapple · https://forum.literatureandlatte.com/t/import-opml-and-other-mind-map-formats/28321

**Visio:** https://support.microsoft.com/en-us/visio/brainstorming-diagrams-in-visio · https://learn.microsoft.com/en-us/openspecs/sharepoint_protocols/ms-vsdx/50c23601-c943-4ff2-b4a1-02445f52daf0

**Lucid, Miro, Whimsical, FigJam**
- Lucid: https://community.lucid.co/ideas/import-mind-map-from-xmind-into-lucidchart-1686
- Miro: https://help.miro.com/hc/en-us/articles/360017572774 · https://developers.miro.com/reference/get-mindmap-nodes-experimental · https://community.miro.com/ideas/import-mind-maps-from-other-apps-111/index3.html
- Whimsical: https://help.whimsical.com/get-started/mind-maps
- FigJam: https://www.figma.com/community/plugin/1542146994098256095

**Gesamtvergleich (alt, ca. 2012):** https://mindmappingsoftwareblog.com/wp-content/99nc2r/MMS_Import_Export_Comparison.pdf
