# Areole

Areole ist eine kostenlose, offene Mindmap-App: Ideen in Sekunden als Map festhalten,
Pack- und Checklisten abhaken, Aufgaben mit Gantt und Kanban planen und alles in viele
Formate exportieren – ohne Konto, ohne Tracker.

> Areole = beim Kaktus das Polster, aus dem Stacheln, Triebe und Blüten wachsen.
> In Areole ist jedes Thema so ein Polster: ein Punkt, aus dem Gedanken austreiben.

**Website und Downloads:** https://areole.intsode.com

## Plattformen

Windows (Installer, ZIP), macOS (DMG, Apple Silicon + Intel), Linux (.deb, tar.gz, Snap),
Android (APK) und im Browser (https://areole.intsode.com/app/) – überall dieselbe App mit
denselben Dateien.

## Dateiformate

Öffnen und speichern: das eigene, offene Format `.areole` (Spezifikation unter
https://areole.intsode.com/format/), `.mmap`/`.mmat`, XMind, FreeMind/Freeplane, SimpleMind,
JSON Canvas (Obsidian), Mermaid, PlantUML, OPML, Markdown und Text. Export zusätzlich nach
PNG, SVG, PDF, Word, PowerPoint, Excel, HTML, CSV und Microsoft-Project-XML/MPX.

## Selbst bauen

Areole ist eine Flutter-App (Dart, ein Code für alle Plattformen).

```bash
flutter pub get
flutter test
flutter run -d macos   # bzw. windows, linux, chrome, ein Android-Gerät
```

Release-Pakete: `tool/build_installer.ps1` (Windows), `tool/linux/package.sh` (Linux),
`tool/macos/package.sh` (macOS), `flutter build apk --release` (Android). Architektur,
Konventionen und Abläufe stehen in [`CLAUDE.md`](CLAUDE.md), Änderungen in
[`CHANGELOG.md`](CHANGELOG.md).

## KI-Zugriff (MCP)

Areole bringt einen MCP-Server mit (eingebaut in der App und als Konsolenprogramm
`areole-mcp`), über den KI-Assistenten Maps lesen und bearbeiten können – siehe
[`docs/mcp.md`](docs/mcp.md).

## Lizenz

[MIT](LICENSE) © 2026 INTSODE, Göran Hegenberg. Gebündelte Schriften und Symbole stehen unter
ihren eigenen Lizenzen (`assets/fonts/OFL-*.txt`, `assets/licenses/`).
