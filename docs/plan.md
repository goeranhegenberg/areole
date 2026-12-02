# Areole — Bauplan in Wellen

Regeln für alle Agenten: `P:\tmp\areole_wave_common.md`. Jeder Agent hat eigenen Worktree
`P:\workspace_apps\aktuelle_apps\areole_w_<name>` und Branch `feat/<name>`; die Hauptsitzung merged.

## Welle 0 — Fundament (parallel)
| Agent | Bereich | Inhalt |
|---|---|---|
| format | `lib/format/**` | .mmap verlustfrei lesen/schreiben, Lock, Backups, OPML/Markdown/Text, Referenz-Abnahme per COM |
| canvas | design, layout, canvas, document, shell | INTSODE-Theme, Icons, Layout-Engine, Canvas, Undo/Redo, Tastatur, Shell, Startbildschirm |

Danach Integration: Shell ↔ `MmapFile` (Öffnen/Speichern/Lock/Preview.png), echte Packlisten öffnen.

## Welle 1 — Kernfunktionen der Referenz (parallel)
1. **Themen-Inhalte**: Seitenleiste Notiz (Rich-Text), Hyperlink, Anhänge, Bilder, Tags, Eigenschaften/Custom Properties, Text-Formatierung pro Wort.
2. **Marker & Aufgaben**: Icon-Gruppen, Prioritäten, Fortschritt, Aufgabendaten (Start/Fällig/Dauer/Aufwand/Ressourcen), Marker-Legende, Abhak-Modus (Konzept §1.1), Fortschritts-Rollup.
3. **Struktur & Layout**: Relationships zeichnen/bearbeiten, Boundaries, Callouts, Floating Topics, Layout pro Ast umschalten, Formen/Farben/Linien formatieren, Map-Themes/Formatvorlagen, Nummerierung, Sortieren.
4. **Ansichten**: Outline-Ansicht, Filter (Marker/Tags/Text, Ein-/Ausblenden), Suche & Ersetzen, Fokus auf Thema/Drill-down, Präsentationsmodus.
5. **Export/Import**: PDF, PNG, SVG, Word (.docx), HTML, Preview.png-Erzeugung; Drucken; Vorlage „Neue Reise aus alter Reise" (Konzept §1.2).

## Welle 2 — Erweiterte Ansichten & Abnahme
- Gantt, Schedule/Kalender, Kanban-Ansicht (aus Aufgabendaten), Map-Vergleich (Konzept §1.4).
- Rechtschreibprüfung, Brainstorming-Modus, Formeln in Eigenschaften.
- Mobil-Feinschliff (Android-Build, Datei-Zugriff), adversariale Abnahme gegen Referenz 17 mit allen 50 Packlisten.
