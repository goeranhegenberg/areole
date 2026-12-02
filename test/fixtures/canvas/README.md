# Fixtures JSON Canvas (.canvas)

Alle Dateien sind selbst erzeugt, mit erfundenen Inhalten, ohne persönliche Daten.

| Datei | Herkunft |
|---|---|
| `obsidian_mindmap.canvas` | Von Hand als Mindmap-Board angelegt (Hauptthema, vier Hauptzweige rings herum, Gruppe um einen Teilbaum, Link-Knoten, beschriftete Querkante, freie Notiz, Farben `"4"`, `"6"`, `#ff8800`), dann in **Obsidian 1.15.0** geöffnet, ein Knoten verschoben und zurück, gespeichert. Die Datei ist so, wie Obsidian sie schreibt. |
| `obsidian_board.canvas` | Freies Board ohne Baum: Gruppe mit zwei losen Notizen, Text mit Überschrift und Wikilink, Link- und Datei-Knoten (`Notizen/Plan.md`). Ebenso in Obsidian 1.15.0 gespeichert. |
| `aus_obsidian/sommerfest_in_obsidian_bearbeitet.canvas` | Von Areole aus `test/fixtures/beispiele/sommerfest_2027.mmap` geschrieben, dann in Obsidian 1.15.0 bearbeitet und gespeichert: „Werbung“ umbenannt und mit Notiz, „Budget“ rot gefärbt, „Programm“ verschoben, neuer Knoten mit Kante an „Helfer“, „Kasse“ gelöscht. Zeigt, dass Obsidian die `"areole"`-Zusatzfelder behält. Liegt in einem Unterordner, weil Areole die Datei beim ersten Speichern neu anordnet (der Bausatz verlangt für Fixtures eine unveränderte Rückgabe). |

Lizenz: wie das Repo. Die Spezifikation JSON Canvas 1.0 (jsoncanvas.org) steht unter MIT.
