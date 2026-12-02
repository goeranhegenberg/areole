# Play Console – Checkliste für Areole (Schritt für Schritt)

Für Göran und die Hauptsitzung (Play Console im Playwright-Profil). Alle Werte zum Kopieren stehen hier oder in den
genannten Dateien unter `docs/store/`. Menünamen nach der deutschen Play Console (Stand Nov. 2026); heißt ein Punkt
leicht anders, nach dem Sinn gehen. Hintergrund: `docs/recherche/play_store.md`.

**Upload-Datei:** `build/app/outputs/bundle/release/app-release.aab` (Version 1.1.0, versionCode 3, signiert mit dem
Upload-Schlüssel, SHA-256 des Zertifikats `2F:29:0A:F8:B7:53:2E:67:31:1F:56:DB:42:5A:4B:8A:85:5C:6F:8D:76:35:9B:DE:12:5F:15:55:F9:6A:E4:98`).
Eine Kopie liegt als `C:\Users\goeran\.playwright-mcp\areole-1.1.0-3.aab` (für `setInputFiles`). Nicht ins Repo.

---

## 0. Vorher entscheiden bzw. erledigen (Göran)

- [ ] **Datenschutzerklärung freigeben.** Entwurf lesen: https://areole.intsode.com/datenschutz/ (englisch /privacy/).
      Danach in `tool/website/site/datenschutz.html` und `privacy.html` den Hinweis `<p class="draft">…</p>` löschen,
      „Stand“ setzen und nur die Seite neu ausliefern:
      `powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -SiteOnly`
      Offene Prüfpunkte: Auftragsverarbeitungsvertrag mit Hetzner abgeschlossen? Aufsichtsbehörde (TLfDI, Thüringen) richtig?
- [ ] **Kontotyp** ansehen: Einstellungen → Entwicklerkonto → Über dich. Privates Konto, nach dem 13.11.2023 angelegt →
      vor der Produktion **geschlossener Test mit 12 Testern über 14 Tage** (Abschnitt 8).
- [ ] **App-Signatur:** Entscheidung steht – **von Google erzeugter App-Signaturschlüssel** (Play App Signing), der
      vorhandene Keystore bleibt Upload-Schlüssel. Folge: Wer das APK von der Website installiert hat, bekommt keine
      Play-Updates und muss einmal neu installieren (Maps bleiben erhalten).
- [ ] **Händlerstatus (DSA)** für das Konto: Empfehlung „Händler“ (INTSODE). Gilt einmal für alle Apps, Frist für
      bestehende Konten 01.02.2027. Braucht eine öffentliche Telefonnummer.
- [ ] **Länder:** alle oder EWR + Schweiz.
- [ ] Optional: Markenrecherche „Areole“ (DPMA/EUIPO, Klasse 9).

## 1. App anlegen

Alle Apps → **App erstellen**

| Feld | Eintrag |
|---|---|
| App-Name | `Areole – Mindmap & Checkliste` |
| Standardsprache | Deutsch – de-DE |
| App oder Spiel | App |
| Kostenlos oder kostenpflichtig | Kostenlos |
| Erklärungen | Programmrichtlinien für Entwickler ✓ · US-Exportbestimmungen ✓ |

## 2. App-Inhalte (Richtlinien → App-Inhalte)

Antworten im Detail: `docs/store/app_inhalte.md`.

| Punkt | Eintrag |
|---|---|
| Datenschutzerklärung | `https://areole.intsode.com/datenschutz/` |
| App-Zugriff | Alle Funktionen ohne besondere Zugriffsrechte verfügbar |
| Werbung | Nein, meine App enthält keine Werbung |
| Inhaltsbewertung | Fragebogen starten · E-Mail `info@intsode.com` · Kategorie „Alle anderen App-Typen“ · alle Fragen **Nein** (auch Nutzer-Interaktion, Standort teilen, digitale Käufe, uneingeschränkter Internetzugang) · speichern → Bewertung übernehmen (erwartet USK 0 / PEGI 3) |
| Zielgruppe | 13–15, 16–17, 18+ · spricht Kinder nicht an |
| Nachrichten-App | Nein |
| Datensicherheit | „Erhebt oder teilt deine App erforderliche Nutzerdatentypen?“ → **Nein** → Vorschau prüfen („Keine Daten erhoben“, „Keine Daten geteilt“) → senden |
| Behörden-App | Nein |
| Finanzfunktionen | Keine Finanzfunktionen |
| Gesundheit | Keine Gesundheitsfunktionen |
| Werbe-ID | Nein |

## 3. Store-Eintrag (Wachstum → Store-Präsenz → Haupt-Store-Eintrag)

**Deutsch (de-DE)** – Texte aus `docs/store/listing/de-DE/`:

| Feld | Quelle |
|---|---|
| App-Name | `title.txt` → `Areole – Mindmap & Checkliste` |
| Kurzbeschreibung | `short_description.txt` |
| Vollständige Beschreibung | `full_description.txt` (ganzen Inhalt kopieren) |
| App-Symbol | `docs/store/graphics/play_icon_512.png` |
| Feature-Grafik | `docs/store/graphics/feature_graphic_de_1024x500.png` |
| Screenshots Smartphone | `docs/store/screenshots/phone/01_checkliste.png` … `07_kanban_quer.png` in dieser Reihenfolge |
| Tablet-Screenshots, Video | leer lassen |

**Übersetzung hinzufügen → Englisch (USA) – en-US** – Texte aus `docs/store/listing/en-US/`, Feature-Grafik
`feature_graphic_en_1024x500.png`, dieselben Screenshots und dasselbe Symbol. Keine maschinelle Übersetzung von Google
verwenden.

## 4. Store-Einstellungen (Wachstum → Store-Präsenz → Store-Einstellungen)

| Feld | Eintrag |
|---|---|
| App-Kategorie | Produktivität |
| Tags | Mindmap, Notizen, Checkliste, Projektmanagement, Organisation (was die Liste davon anbietet) |
| E-Mail-Adresse | `info@intsode.com` |
| Website | `https://areole.intsode.com` |
| Telefonnummer | leer (außer der Händlerstatus verlangt sie) |
| Werbliche Kontaktaufnahme | aus |

## 5. Erster Upload: interner Test (Testen und veröffentlichen → Testen → Interner Test)

1. **Tester:** Liste anlegen oder vorhandene wählen (z. B. „Göran“), eigenes Google-Konto eintragen. Speichern.
2. **Neuen Release erstellen.**
3. **App-Signatur:** „Von Google generierten App-Signaturschlüssel verwenden“ / „Play App Signing nutzen“ bestätigen.
   *Nicht* „Anderen Schlüssel verwenden“. Die Wahl lässt sich nach dem ersten Upload nicht mehr ändern.
4. **App-Bundle hochladen:** `C:\Users\goeran\.playwright-mcp\areole-1.1.0-3.aab`.
   Erwartet: Paketname `com.intsode.areole`, Version `3 (1.1.0)`, Ziel-API 36, min. API 24, keine Berechtigungen.
5. **Release-Name:** `1.1.0 (3)`
6. **Versionshinweise** (Release-Notes) – im Feld die Sprach-Tags lassen:
   ```
   <de-DE>
   (Inhalt von docs/store/listing/de-DE/release_notes.txt)
   </de-DE>
   <en-US>
   (Inhalt von docs/store/listing/en-US/release_notes.txt)
   </en-US>
   ```
7. **Weiter → Überprüfen.** Warnungen, die nichts blockieren:
   - „Verwendet eingestellte APIs für randlose Darstellung“ – kommt aus der Flutter-Engine, ignorieren.
   - „Keine Deobfuscation-Datei“ bzw. „nativer Code ohne Debugsymbole“ – optional. Wer will, lädt
     `build/app/outputs/mapping/release/mapping.txt` im App-Bundle-Explorer nach.
8. **Speichern und veröffentlichen.** Der interne Test ist meist nach Minuten verfügbar.
9. Opt-in-Link aus „Tester“ kopieren, auf einem **Testgerät** (nicht Görans Telefon, falls dort das Website-APK
   installiert ist: erst deinstallieren) annehmen und Areole aus Play installieren. Kurz prüfen: Start, Datei öffnen,
   „Über Areole“ zeigt 1.1.0 (Build 3).

## 6. Nach dem ersten Upload

- [ ] **App-Integrität → App-Signatur:** Fingerabdrücke notieren (App-Signaturschlüssel von Google, Upload-Schlüssel
      muss `2F:29:…:E4:98` zeigen). Für CLAUDE.md §7.
- [ ] **Android developer verification → Paketnamen → com.intsode.areole → Schlüssel hinzufügen:** den
      Upload-Schlüssel-Fingerabdruck (oben) eintragen, damit das APK auf areole.intsode.com ab 2027 auf zertifizierten
      Geräten installierbar bleibt.
- [ ] **Pre-Launch-Bericht** (Testen → Pre-Launch-Bericht) und **Android Vitals** ansehen.
- [ ] **App-Bundle-Explorer:** „16 KB-Speicherseiten unterstützt“ prüfen.

## 7. Händlerstatus (einmal pro Konto)

Einstellungen → Entwicklerkonto → Über dich → **Händlerstatus**: „Ich bin Händler“ → Name INTSODE / Göran Hegenberg,
Anschrift und Telefon wie im Impressum (https://intsode.com/ueber-uns/), E-Mail info@intsode.com, Selbstverpflichtung bestätigen.
Für den AGB-Link je App: vorerst `https://areole.intsode.com/` (eine eigene Seite „Nutzungsbedingungen / Lizenz“ fehlt noch).

## 8. Geschlossener Test (nur wenn das Konto Testpflicht hat)

1. Testen → **Geschlossener Test** → Track anlegen (z. B. „Areole Beta“).
2. Tester: E-Mail-Liste mit **mindestens 12** Google-Konten (z. B. Liste „Kaktingo“ wiederverwenden).
3. Länder wie in Abschnitt 0.
4. Release aus dem internen Test übernehmen („Release von einem anderen Track übernehmen“) → zur Prüfung senden.
   Prüfung: Stunden bis ca. 7 Tage.
5. Opt-in-Link an die Tester schicken. Alle müssen beitreten und **14 Tage ohne Unterbrechung** dabeibleiben.
6. Nach 14 Tagen: Dashboard → **Produktionszugang beantragen** → Fragebogen (Testablauf, Rückmeldungen, Zielgruppe).
   Antwort meist innerhalb von 7 Tagen.

## 9. Produktion

1. Testen und veröffentlichen → **Produktion** → Länder/Regionen wählen.
2. Neuen Release erstellen → gleiches App-Bundle aus der Bibliothek (oder neuer versionCode) → Versionshinweise wie in 5.6.
3. Optional gestaffelter Rollout (z. B. 20 %). → **Zur Prüfung senden.** Prüfung: Stunden bis ca. 7 Tage.

## 10. Nach der Freigabe

- [ ] Play-Abzeichen auf der Website einschalten:
      `powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -SiteOnly -PlayUrl 'https://play.google.com/store/apps/details?id=com.intsode.areole'`
- [ ] Website-APK durch das von Play signierte universelle APK ersetzen (App-Bundle-Explorer → Download → „Signiertes
      universelles APK“), dann voller Deploy oder nur `downloads/` tauschen.
- [ ] `noindex` der Website aufheben, wenn Göran die Veröffentlichung freigibt.
- [ ] CLAUDE.md §7 (Fingerabdruck des App-Signaturschlüssels, Store-Link) nachziehen.
