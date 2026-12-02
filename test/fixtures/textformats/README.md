# Fixtures der Text-Formate (Mermaid, PlantUML)

Alle Dateien enthalten erfundene Inhalte, keine persönlichen Daten.

| Datei | Herkunft | Lizenz |
|---|---|---|
| `mermaid/doku_beispiel.mmd` | Beispiel „mindmap" aus der Mermaid-Dokumentation (`docs/syntax/mindmap.md`, github.com/mermaid-js/mermaid), unverändert | MIT, © Knut Sveidqvist und Mermaid-Beitragende |
| `mermaid/garten_alle_formen.mmd` | selbst geschrieben (Areole), alle Formen, Symbole, Klassen, Markdown-Text, Entities, YAML-Kopf | wie das Repo |
| `plantuml/garten_orgmode.puml` | selbst geschrieben: OrgMode-`*`, Farben, ohne Kasten, mehrzeilig, Creole, Symbole, Link, `left side`, Stil-Block, zweite Wurzel | wie das Repo |
| `plantuml/garten_arithmetik.puml` | selbst geschrieben: `+`/`-`-Schreibweise | wie das Repo |
| `plantuml/garten_markdown.puml` | selbst geschrieben: eingerückte `*` mit Tabs | wie das Repo |
| `markdown/markmap_beispiel.md` | gekürztes Standardbeispiel der Markmap-REPL (github.com/markmap/markmap) | MIT, © Gerald Liu |
| `markdown/obsidian_mindmap.md`, `markdown/obsidian_gliederung.md` | selbst geschrieben im Stil von Obsidian (Plugin „Enhancing Mindmap“ bzw. Gliederung mit YAML-Kopf) | wie das Repo |
| `markdown/logseq_seite.md` | selbst geschrieben im Stil einer Logseq-Seite (Tabs, `key:: value`, TODO/DONE, SCHEDULED) | wie das Repo |
| `opml/workflowy.opml`, `opml/dynalist.opml`, `opml/omnioutliner.opml` | selbst geschrieben mit den Attributen der jeweiligen Outliner (`_note`/`_complete`, `note`/`complete`/`checkbox`/`colorLabel`, `_status`/`category`) | wie das Repo |

Abnahme: Jede Mermaid- und PlantUML-Datei rendert fehlerfrei mit Mermaid 12.3.0 (`@mermaid-js/mermaid-cli`
12.2.0) bzw. PlantUML 1.2026.9 (siehe `docs/formats/textformats.md`).
