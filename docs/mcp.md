# KI-Zugriff: Markdown für KI und MCP-Server

Areole lässt sich auf zwei Wegen mit KI-Assistenten verbinden:

1. **Markdown für KI** – eine Map vollständig als Text, zum Einfügen in jeden Chat
   (ChatGPT, Claude, Gemini …) und zum Zurück-Importieren.
2. **MCP-Server** – KI-Programme auf diesem PC (Claude Desktop, Claude Code, Cursor,
   VS Code …) lesen und bearbeiten Maps direkt über das
   [Model Context Protocol](https://modelcontextprotocol.io).

Es gibt keine Telemetrie und keine Verbindung ins Internet: Der Server lauscht nur
auf `127.0.0.1`, das KI-Programm auf demselben PC verbindet sich.

## 1. Markdown für KI

- **Befehl „Als Markdown kopieren (für KI)"** (Menü Export, Befehlspalette
  Strg+Umschalt+P) kopiert die ganze Map in die Zwischenablage, **„Zweig als
  Markdown kopieren (für KI)"** (Kontextmenü, auf dem Handy Langdruck) den
  gewählten Zweig samt Unterzweigen. Auf allen Plattformen, auch Android und Web.
- **Export-Dialog → Markdown → „Für KI (vollständig)"**: dazu Gliederung (Liste ·
  Hauptzweige als Überschriften · Überschriften bis Ebene 6) und optional
  **Zweig-IDs** als `<!-- id:… -->`.
- **Import** (Datei → Importieren) liest das Format zurück, auch von einer KI
  bearbeitet (IDs bleiben, unbekannte Zeilen werden Notiz).

Beispiel (Auszug):

```markdown
---
title: "Winter Schweden"
author: "Göran Hegenberg"
date: 2026-11-04
topics: 42
format: areole-markdown/1
---

# Winter Schweden

## [ ] (50 %) Kleidung
Priorität: 1
Fällig: 2026-12-03
Symbole: 🚩 Flagge rot
> Alles in Schichten packen.

- [x] Mütze
- [ ] Handschuhe
  Tags: Winter, Hände
  Anmerkung: die dicken nehmen

## Beziehungen <!-- areole:relations -->

- Kleidung → Ausrüstung — vorher prüfen

## Abhängigkeiten <!-- areole:dependencies -->

- Packen → Abfahrt — Ende-Anfang
```

Regeln des Formats (`lib/format/markdown/ai_markdown.dart`):

| Element | Schreibweise |
|---|---|
| Hierarchie | `#` Hauptthema, dann Überschriften bzw. verschachtelte Liste (`- `, 2 Leerzeichen je Ebene) |
| Haken/Fortschritt | `[x]` erledigt, `[ ]` offen, `[ ] (50 %)` |
| Eigenschaftszeilen | direkt unter dem Zweig: `Priorität: 1–9`, `Start:`/`Fällig: JJJJ-MM-TT [hh:mm]`, `Dauer:`/`Aufwand: 2 Tage · 3 h · 90 min` (Tag = 8 h), `Meilenstein: ja`, `Ressourcen: a, b`, `Symbole: 🚩 Flagge rot, ❓ Frage`, `Tags: a, b`, `Link: url`, `Anhang: name` (nur Name), `Bild: ja`, `Eigenschaft Name (Zahl, berechnet): Wert`, `Formel: [Ziel]=SUM(Children[Wert])`, `Umrandung: ja`, `Anmerkung: Text` |
| Notizen | Zitat `> …` unter dem Zweig (freie Absätze werden beim Import auch Notiz) |
| Freie Zweige | Abschnitt `## Freie Zweige <!-- areole:floating -->` |
| Beziehungen, Abhängigkeiten | Abschnitte am Ende: `- Von → Nach — Beschriftung` bzw. `— Ende-Anfang` |
| Zeilenumbruch im Zweigtext | `<br>`; Steuerzeichen werden mit `\` maskiert |
| Zweig-IDs | `<!-- id:… -->` am Zeilenende (optional) |

Nicht verlustfrei: Formatierung (Farben, Formen, Schrift), Bild- und Anhangsdaten,
Lage frei positionierter Zweige. Dafür ist `.mmap` da.

## 2. MCP-Server

### Zwei Betriebsarten

| | Eingebauter Server (App) | Konsolen-Modus (ohne Fenster) |
|---|---|---|
| Start | Areole läuft, **Datei → KI-Zugriff (MCP)** eingeschaltet | KI-Programm startet `areole-mcp.exe` (bzw. `areole.exe --mcp`) |
| Transport | Streamable HTTP `http://127.0.0.1:47600/mcp` (Port wählbar) | stdio |
| Arbeitet auf | den **geöffneten Maps**: Änderungen sofort sichtbar, jede KI-Aktion ein Undo-Schritt (Strg+Z), ungespeichert bis Speichern bzw. `save_map` | **Dateien** (Pfad als Parameter); speichert erst bei `save_map` |
| Schutz | Bearer-Token, nur 127.0.0.1, Host/Origin-Prüfung, „nur lesen" | Sperrdatei: in Areole offene Dateien sind nur lesbar |

**Entscheidung Konsolen-Modus:** kein Proxy auf den laufenden Server. Das
Hilfsprogramm arbeitet nur auf Dateien und respektiert die Sperrdatei
`~$<datei>.~$lock` (die App schreibt sie beim Öffnen). Ist eine Datei in Areole
offen, bekommt die KI eine Fehlermeldung mit dem Hinweis, den eingebauten Server zu
nutzen. Das ist robuster als ein Proxy (kein Token-Austausch über Dateien, kein
Zustand, der beim Beenden der App verschwindet, keine zwei Schreiber auf einer
Datei). Eigene Sperre nur, solange die KI ungespeicherte Änderungen hat; vor dem
Speichern Prüfung „außerhalb geändert", Sicherung in
`%APPDATA%\INTSODE\Areole Mindmap\backups`, Schreiben atomar.

**Warum eine eigene Konsolen-EXE:** `areole.exe` ist eine Windows-GUI-Anwendung
(Subsystem WINDOWS) mit Flutter-Engine – sie hat keine Konsole, und die Engine würde
für stdio unnötig ein Fenster und Logausgaben mitbringen. `areole-mcp.exe` ist ein
reines Dart-Programm (`bin/areole_mcp.dart`, ~9 MB, nur `lib/format`, `lib/model`,
`lib/mcp`), gebaut mit `dart build cli` im normalen Windows-/Linux-Build
(`windows/mcp_cli.cmake`, `linux/mcp_cli.cmake`) und neben `areole.exe` installiert
(Installer, ZIP und Skript-Installation nehmen den ganzen Release-Ordner).
`areole.exe --mcp` startet es mit denselben Pipes (`windows/runner/mcp_helper.cpp`:
`CreateProcess` mit geerbten Std-Handles, `CREATE_NO_WINDOW`, Job-Objekt beendet es
mit), unter Linux per `execv` (`linux/runner/main.cc`). `AttachConsole` reicht nicht:
die Pipes des KI-Programms kämen zwar an, aber die Flutter-Engine startet trotzdem.

Optionen: `areole-mcp --read-only`, `--open <datei>`, `--data-dir <ordner>`,
`--http [--port N] [--token T]` (HTTP ohne App, zum Testen), `--help`.

### Verbinden

Am einfachsten: **Datei → KI verbinden …** – der Dialog zeigt die fertigen
Schnipsel mit dem aktuellen Token und Pfad zum Kopieren. Von Hand:

**Claude Code** (geöffnete Maps, Areole muss laufen):

```sh
claude mcp add --transport http areole http://127.0.0.1:47600/mcp --header "Authorization: Bearer <Token>"
```

**Claude Code** (Dateien, ohne laufende App):

```sh
claude mcp add areole -- "C:\Users\<Name>\AppData\Local\Programs\Areole\areole-mcp.exe"
```

**Claude Desktop** – `%APPDATA%\Claude\claude_desktop_config.json`
(Einstellungen → Entwickler → Konfiguration bearbeiten), danach neu starten:

```json
{
  "mcpServers": {
    "areole": {
      "command": "C:\\Users\\<Name>\\AppData\\Local\\Programs\\Areole\\areole-mcp.exe",
      "args": []
    }
  }
}
```

Für die geöffneten Maps über den eingebauten Server (braucht Node.js):
`"command": "npx", "args": ["-y", "mcp-remote", "http://127.0.0.1:47600/mcp", "--header", "Authorization:Bearer <Token>"]`.

**Cursor** – `~/.cursor/mcp.json`:

```json
{ "mcpServers": { "areole": { "url": "http://127.0.0.1:47600/mcp",
  "headers": { "Authorization": "Bearer <Token>" } } } }
```

**VS Code** – `.vscode/mcp.json`: `{"servers": {"areole": {"type": "http", "url": …, "headers": {…}}}}`.

### Werkzeuge

| Werkzeug | Zweck |
|---|---|
| `list_maps` | offene Maps (ID `m1` …, Titel, Pfad, ungespeichert) + zuletzt verwendete Dateien |
| `open_map(path, reload?, ignore_lock?)` | .mmap öffnen (.md/.opml/.txt als neue Map) |
| `new_map(title, path?)` | neue leere Map |
| `get_map(map?, format: markdown\|json, topic?, include_ids?, hierarchy?, depth?)` | Map/Zweig lesen (Markdown für KI mit IDs oder JSON) |
| `find_topics(query?, status: any\|open\|done, limit?)` | Zweige suchen (Text, Notiz, Tags), mit Pfad |
| `add_topic(parent?, text \| topics, children?, kind: subtopic\|callout\|floating, index?, notes, done, progress, priority, icons, tags, link)` | Zweige einfügen, beliebig tief, ein Schritt |
| `update_topic(id, text?, notes?, append_notes?, link?, collapsed?, properties?)` | Zweig ändern |
| `move_topic(id \| ids, parent, index?)` | verschieben |
| `delete_topic(id \| ids, keep_children?)` | löschen (Hauptthema nie) |
| `set_task(id \| ids, done, progress, priority, start, due, duration_days, resources, milestone)` | Aufgabe/Haken; Start, Fällig und Dauer bleiben stimmig |
| `set_markers(id \| ids, icons/add_icons/remove_icons, tags/add_tags/remove_tags)` | Symbole (Name, Emoji oder Kennung) und Tags |
| `add_relationship(from, to, label?, dependency?)` | Verbindung bzw. Aufgaben-Abhängigkeit |
| `save_map(map?, path?)` | speichern (.mmap, Sicherung, atomar) |
| `export_map(map?, format, path, overwrite?)` | Export (App: md, markdown, pdf, png, svg, docx, html, opml, txt, csv; Konsole: md, markdown, opml, txt, mmap) |

Zweige werden per ID (aus `get_map`/`find_topics`), `"root"` oder eindeutigem Text
angesprochen. Fehler kommen als Werkzeug-Ergebnis mit `isError: true` und nennen
Ursache und nächsten Schritt. Jede Änderung wird erst auf einer Kopie geprüft – eine
fehlgeschlagene Aktion hinterlässt nichts. Im Modus **„nur lesen"** fehlen die
schreibenden Werkzeuge in `tools/list`, Aufrufe werden abgelehnt.

**Ressourcen:** jede offene Map als `areole://map/<id>` (Markdown für KI mit IDs),
Vorlage `areole://map/{id}`, Symbolnamen `areole://icons`.
**Prompts:** `packliste_aus_reise(reise, vorlage?)`, `map_zusammenfassen(map?)`.

### Protokoll

Eigene kleine JSON-RPC-Umsetzung in `lib/mcp/` (reines Dart), **dual-era**:

- **2026-07-28** (aktuell): zustandslos, Version/Client-Info in `params._meta`,
  `server/discover`, `resultType`, `ttlMs`/`cacheScope`, `serverInfo` im `_meta`
  jedes Ergebnisses, `UnsupportedProtocolVersionError` (-32022). HTTP: Kopfzeilen
  `MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name` (auch `=?base64?…?=`) müssen zum
  Inhalt passen, sonst 400 `HeaderMismatch` (-32020); unbekannte Methode → 404.
- **2025-11-25, 2025-06-18, 2025-03-26, 2024-11-05**: `initialize`-Handshake
  (Version wird ausgehandelt), `ping`, Stapel (2025-03-26).
- Streamable HTTP: nur POST auf `/mcp`, Antwort `application/json`, Notifications
  → 202, GET/DELETE → 405 (keine Sitzungen, kein SSE-Kanal), keine `Mcp-Session-Id`.
- Sicherheit: Bindung nur an `127.0.0.1` (nie 0.0.0.0), Gegenstelle muss Loopback
  sein, `Host` muss `127.0.0.1:<port>`/`localhost:<port>` sein und ein vorhandener
  `Origin` ebenso (DNS-Rebinding → 403), `Authorization: Bearer <Token>` mit
  Vergleich in konstanter Zeit (→ 401), Größe ≤ 8 MB, Anfragen nacheinander.
  Token: 32 Zufallsbytes, in den App-Einstellungen gespeichert, im Dialog neu
  erzeugbar. Standardmäßig ist der Server **aus**.

**Bewertung `mcp_dart`** (pub.dev, Stand 2026-11): Version 2.4.3, MIT, Publisher
leehack.com, unterstützt 2026-07-28 und ältere Fassungen, stdio und Streamable HTTP,
ohne Flutter. Gut gepflegt und nutzbar – trotzdem eigene Umsetzung, weil Areole nur
einen kleinen Teil braucht (Werkzeuge/Ressourcen/Prompts ohne Rückfragen an den
Client), die Sicherheitsprüfungen (Host, Origin, Token, nur lesen) und die
Undo-Anbindung genau kontrolliert sein sollen und so keine weiteren Abhängigkeiten
(`http`, `crypto` …) in App und Konsolenprogramm kommen.

### Tests

- `test/format/ai_markdown_test.dart` – Golden (`test/format/goldens/ai_markdown_full.md`),
  Roundtrip (Export → Import → Export gleich, alle Gliederungen, mit/ohne IDs),
  Sonderzeichen, von einer KI bearbeiteter Text.
- `test/mcp/mcp_server_test.dart` – initialize, discover, tools/list/call, Fehler,
  nur lesen, Ressourcen, Prompts, stdio, Datei-Backend (Sperre, Sicherung,
  außerhalb geändert).
- `test/mcp/mcp_http_test.dart` – laufender HTTP-Server: Token, Origin/Host,
  Methoden, 202, moderne Kopfzeilen, nur 127.0.0.1.
- `test/features/ai_feature_test.dart` – App: Kopieren, Export-Option, Server auf
  offenen Maps (Undo-Schritt, ungespeichert, Status), Dialog „KI verbinden".
- Ende-zu-Ende mit Claude Code: `tool/mcp_e2e_claude.ps1` (eigene
  `--mcp-config`, `--strict-mcp-config`, Temp-Ordner – die globale Claude-
  Konfiguration bleibt unberührt).
