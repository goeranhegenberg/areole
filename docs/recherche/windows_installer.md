# Areole Mindmap: .exe-Installer für Windows

Recherche vom 2026-11-04. Grundlage: Repo `P:\workspace_apps\aktuelle_apps\areole` (CLAUDE.md §6, `tool/install_windows.ps1`, `tool/uninstall_windows.ps1`, `windows/runner/*`) und Worktree `areole_w_website` (`tool/deploy_website.ps1`). Im Repo wurde nichts geändert und nichts installiert.

---

## 0. Kurzfassung

- **Empfehlung:** **Inno Setup 6.7** als per-User-Installer, ohne Admin-Rechte, mit derselben Logik wie `install_windows.ps1`. Inno Setup kann alle Areole-Besonderheiten von Haus aus abbilden: `PrivilegesRequired=lowest`, `{autopf}` = `%LOCALAPPDATA%\Programs`, `AppUserModelID` an der Verknüpfung, `OpenWithProgids`, `AppMutex` und eine deutsche Oberfläche.
- **Bauen ohne Installation:** Inno Setup im eigenen Portable-Modus (`/PORTABLE=1`) nach `P:\programs\innosetup` legen, genauso wie Flutter unter `P:\programs\flutter` liegt. Alternative: Das Docker-Image `amake/innosetup` über das **schon installierte Docker Desktop** auf dem PC. Der Weg über Hetzner oder CI lohnt sich nicht, weil `flutter build windows` ohnehin Windows mit MSVC braucht.
- **Wichtiger Befund nebenbei:** `areole.exe` und drei Plugin-DLLs importieren `msvcp140.dll`, `vcruntime140.dll` und `vcruntime140_1.dll`. Diese DLLs liegen weder im Release-Ordner noch im heutigen ZIP. Auf einem frischen Windows ohne VC++-Redistributable startet Areole deshalb nicht. Der Installer muss die drei DLLs app-lokal mitliefern, so wie es auch die Flutter-Doku vorgibt.
- **Signatur:** Ohne Zertifikat bleibt es bei „Der Computer wurde durch Windows geschützt“. Unter **Smart App Control** (Windows 11) werden unsignierte Programme sogar **ganz blockiert**.
  - Azure Artifact Signing (ca. 9,99 $/Monat) steht **Einzelpersonen nur in den USA und Kanada** offen.
  - Ob ein deutscher Einzelunternehmer als „Organisation“ zugelassen wird, ist unklar. Es gibt widersprüchliche Aussagen zu einer Pflicht von 3 Jahren nachweisbarer Steuerhistorie, und Göran hat als Kleinunternehmer keine USt-IdNr.
  - Der realistische Weg ist ein **OV-Zertifikat für Einzelpersonen**, z. B. Certum Standard in der Cloud (209 € brutto) oder SSL.com IV (129 $ + 15 $/Monat für eSigner). Seit März 2026 gelten Zertifikate höchstens 459/460 Tage.
  - **EV bringt seit 2024 keinen SmartScreen-Vorteil mehr.**
- **Store als kostenlose Ergänzung:** Ein Store-Konto für Einzelpersonen ist seit 2025 kostenlos. Ein MSIX im Store wird **von Microsoft signiert**, und der „Store Web Installer“ liefert ein **von Microsoft signiertes .exe** zum Download von der eigenen Website. Updates kommen automatisch. Dafür braucht es drei kleine Code-Anpassungen: AUMID nur außerhalb eines Pakets setzen, Sicherungen nicht im virtualisierten `%APPDATA%` ablegen und das Manifest pflegen.

---

## 1. Ausgangslage im Repo (Ist-Stand)

| Punkt | Ist | Bedeutung für den Installer |
|---|---|---|
| Zielordner | `%LOCALAPPDATA%\Programs\Areole` | Inno: `DefaultDirName={autopf}\Areole` (bei `lowest` = `{userpf}` = genau dieser Pfad) |
| Startmenü | `…\Start Menu\Programs\Areole Mindmap.lnk`, AUMID `INTSODE.AreoleMindmap` | Inno `[Icons]` mit Parameter `AppUserModelID` |
| AUMID im Prozess | `main.cpp`: `SetCurrentProcessExplicitAppUserModelID(L"INTSODE.AreoleMindmap")` | Passt zu Inno. Für MSIX müsste es bedingt werden (s. §4) |
| Single-Instance | Mutex `Local\IntsodeAreoleMindmap`, Fensterklasse `AREOLE_MINDMAP_WINDOW` | Inno `AppMutex=Local\IntsodeAreoleMindmap` plus höfliches `WM_CLOSE` an die Fensterklasse |
| Nie hart beenden | `CloseMainWindow()` und 20 s warten, sonst Abbruch mit Hinweis | Inno: `CloseApplications=no` (Default ist **yes**, s. unten), eigene Logik in `PrepareToInstall` |
| Beenden-Dialog | `files_feature.dart` → `AppLifecycleListener.onExitRequested` → „Speichern · Nicht speichern · Abbrechen“ | `WM_CLOSE` löst diesen Dialog aus. Für `WM_QUERYENDSESSION` gibt es im Runner keinen Handler (grep: kein Treffer) |
| Apps & Features | `HKCU\…\Uninstall\Areole`, Uninstall über `uninstall_windows.ps1` | Inno legt `HKCU\…\Uninstall\{AppId}_is1` an. Der alte Schlüssel muss bei der Migration gelöscht werden |
| Öffnen mit | `Classes\Areole.mmap`, `.mmap\OpenWithProgids`, `Applications\areole.exe` (SupportedTypes `.mmap .mmat .opml`), `(Standard)` von `.mmap` bleibt unberührt | 1:1 als `[Registry]` mit `Root: HKA` |
| Fensterposition | `HKCU\Software\INTSODE\Areole\WindowPlacement` | Beim Deinstallieren entfernen (`uninsdeletekey dontcreatekey`) |
| Nutzerdaten | `%APPDATA%\INTSODE\Areole Mindmap` (Einstellungen + Sicherungen), nur mit `-RemoveUserData` gelöscht | Beim Deinstallieren nachfragen, Standard „Nein“ |
| Release-Ordner | 41,9 MB: `areole.exe`, `flutter_windows.dll` (21 MB), `pdfium.dll` (4,7 MB), 4 Plugin-DLLs, `data\` | ZIP heute 19,0 MB. Inno mit LZMA2/ultra64 voraussichtlich ca. 15–18 MB (Schätzung, nicht gemessen) |
| Signaturen | **alle 7 PE-Dateien `NotSigned`** (geprüft mit `Get-AuthenticodeSignature`) | Beim Signieren alle mitsignieren (Inno-Flag `signonce`) |
| **VC++-Runtime** | `areole.exe`, `pasteboard_plugin`, `printing_plugin`, `url_launcher_windows_plugin` importieren `msvcp140`, `vcruntime140`, `vcruntime140_1`. `dartjni` importiert `vcruntime140`. **Nicht im Release-Ordner, nicht im ZIP** | App-lokal beilegen. Quelle auf dem PC: `C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Redist\MSVC\14.44.35112\x64\Microsoft.VC143.CRT\` (msvcp140 557 KB, vcruntime140 125 KB, vcruntime140_1 50 KB). Die UCRT (`api-ms-win-crt-*`) ist ab Windows 10 Teil des Systems |
| Website | `deploy_website.ps1` packt `Areole-<v>-windows-x64.zip` mit `Areole installieren.cmd` und `LIESMICH.txt`. `Assert-NoVendor` prüft Texte | Installer-.exe als neuen Haupt-Download, ZIP optional als „portabel“ behalten |
| Git-Remote | Areole hat **kein Remote**. Auf gitlab.intsode.com findet die Suche kein Projekt „areole“ | CI hieße zuerst: Repo hochladen |

Zur VC++-Runtime: Das offizielle `vc_redist.x64.exe` braucht Admin-Rechte und passt deshalb nicht zum Ziel „ohne Admin“. App-lokal (die DLLs neben die .exe) ist der von Flutter dokumentierte Weg und mit den VS-Redist-Lizenzbedingungen erlaubt. Der Nachteil: Diese Kopien bekommen keine Windows-Update-Patches. Mit jedem Areole-Release kommt deshalb die aktuelle DLL-Version mit.

---

## 2. Installer-Werkzeuge im Vergleich

Legende: ✅ von Haus aus · 🟡 mit Skript/Plugin/Umweg · ❌ nicht oder nur schlecht

| Kriterium | **Inno Setup 6.7** | **NSIS 3.11** | **WiX v6 (MSI/Burn)** | **MSIX** (msix-Paket) | **Velopack** | **Advanced Installer** |
|---|---|---|---|---|---|---|
| Lizenz | Frei. Seit 6.5 **bitten** die Entwickler kommerzielle Nutzer (Organisation oder Freelancer mit > 5.000 $ Jahresumsatz) um eine kommerzielle Lizenz: einmalig, 2 Jahre Updates, Preis erst im Checkout sichtbar | zlib/libpng, komplett frei | MS-RL. Seit v6 **Open Source Maintenance Fee** für Organisationen mit > 10.000 $ Umsatz | Format frei. `msix`-Pub-Paket MIT | MIT | kommerziell. Freeware-Edition stark eingeschränkt, Professional ca. 499 $ |
| Per-User ohne Admin | ✅ `PrivilegesRequired=lowest`, `{autopf}`→`%LOCALAPPDATA%\Programs`, Uninstall-Eintrag in HKCU | ✅ `RequestExecutionLevel user` + `$LOCALAPPDATA\Programs` | 🟡 `Scope="perUser"`, MSI-Eigenheiten, `.exe` nur über Burn-Bundle | ✅ Pakete sind immer per User (in `WindowsApps`) | ✅ `%LocalAppData%\{packId}` | ✅ |
| Auto-Update | ❌ (eigene Prüfung in der App plus stiller Neustart des Setups) | ❌ | ❌ | ✅ Store, oder `.appinstaller`-Datei | ✅ Kernfunktion, Delta-Updates | 🟡 Updater nur in Bezahlversion |
| Deinstallation | ✅ eigener Uninstaller, Apps & Features | ✅ (selbst geschrieben) | ✅ | ✅ rückstandsfrei | ✅ | ✅ |
| „Öffnen mit“ ohne Standard zu übernehmen | ✅ `[Registry]` → `OpenWithProgids`, `ChangesAssociations=yes` | ✅ `WriteRegStr` | ✅ | ✅ `uap:FileTypeAssociation` übernimmt den Standard nie selbst | 🟡 nur über Hooks im App-Code | ✅ |
| Laufende App erkennen, bitten statt killen | ✅ `AppMutex` (Meldung, Benutzer schließt selbst) + `[Code]` mit `FindWindowByClassName`/`PostMessage(WM_CLOSE)`. **Achtung:** `CloseApplications` (Restart Manager) steht standardmäßig auf `yes` und muss auf `no` | 🟡 `FindWindow` + `SendMessage WM_CLOSE`, Mutex über System-Plugin | 🟡 `util:CloseApplication` (`CloseMessage`), sonst Restart-Manager-Dialog | 🟡 Store/App Installer stagen das Update. Verhalten bei laufender App vor Einsatz testen | ❌ laut Doku „versucht Prozesse zu beenden, die den Ordner sperren“, **widerspricht der Regel „nie hart beenden“** | ✅ |
| Startmenü mit AUMID | ✅ `[Icons] … AppUserModelID: "INTSODE.AreoleMindmap"` | 🟡 nur mit Plugin (z. B. WinShell) | ✅ `MsiShortcutProperty` | ✅ AUMID kommt aus der Paketidentität (Code-Anpassung nötig) | 🟡 | ✅ |
| Deutsch | ✅ `German.isl` offiziell mitgeliefert | ✅ `German.nlf` mitgeliefert | ✅ WixUI `de-DE` | ✅ (Store-Listing pro Sprache) | ❌ Setup-UI kaum lokalisierbar | ✅ |
| Größe | Stub ca. 2–4 MB + LZMA2-Nutzlast | sehr klein (< 100 KB Stub) | MSI + Burn ca. 1 MB | wie Inhalt (Store komprimiert) | kleiner Stub + Nupkg | wie Inno |
| Bauen unter Linux/Docker | 🟡 über Wine (`amake/innosetup`) | ✅ **nativ** (`makensis` in Debian, 3.11) | ❌ Windows/.NET | ❌ MakeAppx/SignTool sind Windows-Werkzeuge | 🟡 `vpk` (.NET-Tool) | ❌ |
| Bauen ohne Installation unter Windows | ✅ `/PORTABLE=1` (s. §3) | ✅ offizielles ZIP | 🟡 `dotnet tool` braucht .NET SDK | 🟡 `msix` als `dev_dependency` | 🟡 .NET SDK | ❌ |
| Passt zu Flutter | ✅ Release-Ordner + 3 VC-DLLs per `[Files]`. `flutter_distributor` erzeugt genau so ein Inno-Skript | ✅ | 🟡 | ✅ `dart run msix:create` | 🟡 `velopack_flutter` (Rust-Bridge) | ✅ |

**Weitere Werkzeuge kurz bewertet:**
- **Squirrel.Windows:** Vorgänger von Velopack und praktisch abgelöst. Es hat dieselben Schwächen (eigener Ordner `%LocalAppData%\<id>`, Prozesse werden beendet, keine Dateizuordnung).
- **`flutter_distributor`:** Hüllt Inno Setup (`ISCC` muss vorhanden sein), `msix` und `zip` ein. Die mitgelieferte `.iss`-Vorlage kennt weder `AppMutex` noch `OpenWithProgids` noch AUMID, man müsste also ohnehin ein eigenes Template schreiben. Gegenüber einer eigenen `.iss` plus `ISCC`-Aufruf im Deploy-Skript bringt es keinen Mehrwert und dafür eine Abhängigkeit mehr.
- **MSIX außerhalb des Stores (Sideload):** Braucht ein Zertifikat einer vertrauenswürdigen CA, kostet also dasselbe wie OV. Das Protokoll `ms-appinstaller:` ist seit Dezember 2023 standardmäßig abgeschaltet (Malware-Missbrauch), Installation nur per Doppelklick auf die `.msix`. Ohne Store hat MSIX gegenüber Inno keinen Vorteil.
- **Qt Installer Framework, InstallForge, Wise usw.:** Kein Vorteil gegenüber Inno oder NSIS.

**Zum Restart Manager (wichtig für „nie killen“):**
- Inno (`CloseApplications=yes`, das ist der Default) und MSI arbeiten mit dem Windows Restart Manager. Er schickt an GUI-Programme `WM_QUERYENDSESSION` und danach `WM_ENDSESSION` mit `ENDSESSION_CLOSEAPP`. Laut Microsoft soll ein Programm bei `WM_ENDSESSION`(TRUE) **ohne Rückfrage speichern und beenden**.
- Areole behandelt diese Nachrichten im Runner nicht. Wie die Flutter-Engine darauf reagiert, habe ich nicht verifiziert.
- Deshalb `CloseApplications=no` setzen und stattdessen `WM_CLOSE` schicken. Dieser Weg führt nachweislich über `onExitRequested` und damit über den Speichern-Dialog.
- Später optional: Im Runner `WM_QUERYENDSESSION` abfangen und bei ungespeicherten Änderungen `FALSE` liefern. Das schützt auch beim Abmelden und Herunterfahren.

**Ergebnis:** Inno Setup ist der klare Favorit. NSIS ist der Plan B, falls Göran die Inno-Lizenzbitte nicht erfüllen möchte oder der Bau nativ unter Linux laufen soll. NSIS kostet dann mehr Skriptarbeit, vor allem für die AUMID per Plugin. WiX, Velopack und Advanced Installer passen nicht.

---

## 3. Bauen ohne lokale Installation

`flutter build windows` braucht in jedem Fall Windows mit Visual Studio Build Tools. Das ist auf Görans PC vorhanden und wird im Deploy-Skript schon genutzt. Es geht also nur um den **Paketier-Schritt** (`ISCC`).

| Weg | Was passiert | Aufwand | Zuverlässigkeit | Bewertung |
|---|---|---|---|---|
| **A. Inno portabel** in `P:\programs\innosetup` | Offizielles `innosetup-6.7.x.exe /PORTABLE=1 /DIR=P:\programs\innosetup`. Im Portable-Modus entstehen weder Uninstaller noch Apps-&-Features-Eintrag, es bleibt nur ein Ordner. Danach ruft `deploy_website.ps1` die Datei `P:\programs\innosetup\ISCC.exe` auf | sehr gering (einmalig 1 Befehl, dann ~10 Zeilen im Skript) | hoch (natives Windows, Signieren mit SignTool/jsign direkt möglich) | **empfohlen**. Gleiches Muster wie `P:\programs\flutter` |
| **B. Docker Desktop lokal** (ist auf dem PC installiert: `C:\Program Files\Docker\Docker\resources\bin\docker.exe`) | `docker run --rm -v "<repo>:/work" amake/innosetup:innosetup6 tool/windows_installer/areole.iss /DAppVersion=…` (Image ca. 160 MB, Stand Feb. 2026). Inno läuft unter Wine | gering | mittel. Wine-Pfade (alle Quellen müssen unter dem Mount liegen), Docker Desktop muss laufen. Signieren des Uninstallers innerhalb von Wine ist umständlich | gute Alternative ohne Ordner unter P:\programs, falls ohnehin nicht signiert wird |
| **C. Hetzner-Server mit Docker** | Release-Ordner per scp hochladen, dort `amake/innosetup` (oder nativ `makensis` bei NSIS), `.exe` zurückholen oder direkt nach `/var/www/areole/downloads` legen | mittel (zusätzlicher Upload von ca. 42 MB, Container-Lauf per ssh) | mittel. Zusätzliche Fehlerquelle, Signatur-Schlüssel müsste auf den Server | **nicht empfohlen**: kein Gewinn, weil der Flutter-Build sowieso auf dem PC läuft |
| **D. GitHub Actions** (`windows-latest`) | Flutter-Build + Inno (z. B. `choco install innosetup`) + optional `azure/artifact-signing-action`. Private Repos: 2.000 Freiminuten/Monat (Free), Windows 0,010 $/min ab 01.01.2026, kein Multiplikator mehr | mittel (Workflow-Datei, Repo nach GitHub spiegeln) | hoch, reproduzierbar | sinnvoll erst bei Artifact Signing oder mehreren Entwicklern. Quellcode läge bei GitHub |
| **E. GitLab-CI (gitlab.intsode.com)** | Für den Flutter-Build braucht es einen **Windows-Runner**, d. h. die Installation von `gitlab-runner` auf einem Windows-Rechner. Das widerspricht „nichts installieren“. Ein Linux-Runner mit Docker-Executor könnte nur das Paketieren übernehmen | hoch | mittel | **nicht empfohlen**. Areole liegt dort nicht, und ob es einen Docker-Runner gibt, ist unklar (laut Memory gibt es einen Service-Account `gitlab-runner`) |

**Signieren ohne Installation:**
- `jsign` (Apache-2.0, eine JAR-Datei, braucht Java ≥ 11) signiert `.exe/.dll/.msi/.msix` unter Windows und Linux. Es unterstützt Azure Artifact Signing (`TRUSTEDSIGNING`), SSL.com eSigner und Certum-Karten.
- Auf dem PC liegt nur Java 8 (`C:\Program Files\OpenLogic\jdk-8…`). Ein JDK 17 aus dem Android-/Gradle-Umfeld wäre zu prüfen.
- Für Certum SimplySign gibt es das Open-Source-CLI `ssign` (reines HTTPS, ohne SimplySign Desktop).
- `signtool.exe` gibt es portabel über das NuGet-Paket `Microsoft.Windows.SDK.BuildTools`. Ein Windows SDK ist nicht nötig.

---

## 4. Code-Signing und SmartScreen

### 4.1 Was passiert ohne Signatur?
- **SmartScreen:** Für heruntergeladene Dateien (mit Mark-of-the-Web) erscheint „Der Computer wurde durch Windows geschützt“. Weiter geht es nur über „Weitere Informationen“ → „Trotzdem ausführen“. Der Herausgeber heißt „Unbekannt“. Die Reputation hängt am Datei-Hash und **beginnt bei jeder Version wieder bei null**. Unternehmen können das Weiterklicken per Richtlinie verbieten.
- **Smart App Control (Windows 11):** Ist es aktiv, **blockiert es unsignierte Dateien ohne positive Reputation vollständig**, und zwar *alle* ausführbaren Dateien, nicht nur Downloads. Das betrifft also auch `areole.exe` und die DLLs. Seit dem Update vom April 2026 (KB5083769) lässt sich Smart App Control ohne Neuinstallation ein- und ausschalten.
- Heute erscheint die Warnung bereits beim ZIP (LIESMICH weist darauf hin). Ein unsignierter Installer verschlechtert also nichts, ändert aber auch nichts.

### 4.2 Optionen und Kosten (Stand Nov. 2026)

| Option | Kosten | Für Göran (Einzelunternehmer, Kleinunternehmer § 19, DE) | SmartScreen |
|---|---|---|---|
| **Azure Artifact Signing** (früher Trusted Signing) | Basic ca. 9,99 $/Monat (5.000 Signaturen), braucht ein bezahltes Azure-Abo | **Als Einzelperson: nein** (nur USA/Kanada). **Als Organisation (EU): unklar.** Für Einzelunternehmen in PL/FR/DK/ES gibt es offene oder gescheiterte Q&A-Fälle. Die früher kommunizierte Pflicht von „3 Jahren nachweisbarer Steuerhistorie“ steht nicht mehr in der Doku, Ablehnungen kommen aber ohne Begründung. Das Formular fragt nach einem „Business Identifier“; Göran hat keine USt-IdNr. Laufzeit der Prüfung 1–20 Werktage. Bezahlt wird ab Kontoanlage, ohne Anteilsberechnung | Reputation baut sich über die Zeit auf. Keine Hardware nötig, CI-tauglich |
| **OV/IV-Zertifikat für Einzelpersonen**: Certum Standard Code Signing | 209 € brutto (Cloud/SimplySign), 169 € (Karte + Leser), 139 € (Code für vorhandene Karte). Gültigkeit **max. 459 Tage** (seit 27.02.2026) | Möglich. Im Zertifikat steht der **persönliche Name** („Göran Hegenberg“), nicht „INTSODE“ | Herausgeber wird angezeigt, Reputation baut sich auf |
| **SSL.com IV Code Signing** | 129 $/Jahr + eSigner-Cloud 15 $/Monat (oder Token) | Möglich, persönlicher Name | wie oben |
| **Certum Open Source** | 49 € (Cloud) | **Nur für Open-Source-Projekte.** Wäre eine Option, falls Areole quelloffen wird | wie oben |
| **EV-Zertifikat** | ab ca. 330–380 €/Jahr | Lohnt nicht: **seit 2024 keine sofortige SmartScreen-Reputation mehr**, EV-OIDs sind aus dem Trusted Root Program entfernt | wie OV |
| **Selbstsigniert** | 0 € | nur für Tests | wie unsigniert |
| **Microsoft Store (MSIX)** | 0 € | ✅ Konto für Einzelpersonen kostenlos, weltweit, Ausweis + Selfie | **keine Warnung**, Microsoft signiert |

Allgemein gilt seit Juni 2023: Private Schlüssel für OV und EV müssen in einem HSM oder auf einem Token liegen. Gängig sind deshalb Cloud-Signaturdienste (SimplySign, eSigner) oder eine USB-Karte. Eine `.pfx`-Datei auf der Festplatte ist nicht mehr möglich.

### 4.3 Ablauf mit Zertifikat
1. Zertifikat bestellen und die Identität prüfen lassen (Ausweis, Adressnachweis; bei Certum zum Teil Video-Ident). Das dauert einige Tage.
2. Beim Build signieren, und zwar **alle eigenen PE-Dateien** (`areole.exe`, 6 DLLs), danach `Areole-<v>-setup-x64.exe` und den Inno-Uninstaller (`SignTool=` + `SignedUninstaller=yes`, Flag `signonce` in `[Files]`). Jedes Mal mit RFC-3161-Zeitstempel, damit die Signatur auch nach Ablauf des Zertifikats gültig bleibt.
3. `signtool verify /pa /v` oder `Get-AuthenticodeSignature` als Prüfschritt ins Deploy-Skript aufnehmen, analog zur `apksigner`-Prüfung.
4. Alle 459 Tage erneuern. Dabei möglichst dieselbe Identität (gleicher Name) behalten, weil Reputation an der Herausgeber-Identität hängt.

### 4.4 Reputation aufbauen
- Jedes Release mit derselben Identität signieren und nie nachträglich verändern. Keine Bündelung mit unerwünschter Software.
- Reputation entsteht nur durch Downloadvolumen: „mehrere Wochen und Hunderte saubere Installationen“. Ein manuelles Einreichen für Endkunden gibt es nicht. Das WDSI-Portal ist nur für Unternehmens-Admins gedacht.
- Bei einem Nischenprogramm mit wenigen Downloads kann die Warnung trotz Signatur lange bleiben. Der Unterschied liegt dann vor allem in „Herausgeber: Göran Hegenberg“ statt „Unbekannt“ und darin, dass Smart App Control nicht blockiert.

### 4.5 Empfehlung für den Solo-Betreiber
1. **Sofort:** Inno-Installer **unsigniert** veröffentlichen. Die Warnung ist dieselbe wie heute beim ZIP, Kosten 0.
2. **Signiert und kostenlos:** zusätzlich den **Microsoft Store** (§5). Er ist der einzige Weg ohne SmartScreen-Warnung, und über den Store Web Installer gibt es trotzdem eine `.exe` von der eigenen Website.
3. **Wenn auch der Direkt-Download signiert sein soll:** **Certum Standard Code Signing (Cloud)**, ca. 209 € alle ~15 Monate, signiert per `ssign` oder `jsign`. Artifact Signing nur dann versuchen, wenn Göran das Ablehnungsrisiko und die Kosten ab Kontoanlage in Kauf nimmt. Vorher mit dem Azure-Support klären, ob ein deutsches Einzelunternehmen ohne USt-IdNr angenommen wird.

---

## 5. Microsoft Store als Alternative oder Ergänzung

**Konto:** Für Einzelentwickler seit Sommer/Herbst 2025 kostenlos (früher 19 $), weltweit verfügbar. Die Identitätsprüfung läuft über Ausweis und Selfie, eine Kreditkarte ist nicht nötig. Registrierung unter storedeveloper.microsoft.com, danach geht es im Partner Center weiter.

**Zwei Wege in den Store:**
- **MSIX:** Microsoft signiert das Paket neu (kostenlos), hostet es im CDN und verteilt Updates automatisch.
- **EXE/MSI (Win32):** Der Installer muss **selbst signiert** sein (Zertifikat einer Trusted-Root-CA). Er braucht eine versionierte HTTPS-URL, eine **stille Installation** und darf nachträglich nicht geändert werden. Updates verteilt der Store dabei nicht. **Ohne Zertifikat geht also nur MSIX.**

**Store Web Installer:**
- Für kostenlose MSIX-Apps erzeugt Microsoft ein kleines, **von Microsoft signiertes `.exe`**. Es prüft die Voraussetzungen und installiert die App über die Store-API, auch ohne dass die Store-App geöffnet wird.
- Einbau auf areole.intsode.com über den Badge-Generator (apps.microsoft.com/badge, „Launch mode: Direct“).
- Unternehmen können `get.microsoft.com` oder Store-Installationen per AppLocker sperren.
- Damit wäre Görans Ziel „Download als .exe“ ohne Zertifikatskosten und ohne SmartScreen-Warnung erreicht, allerdings mit MSIX statt eines klassischen Installers.

**Aufwand und Anpassungen für Areole:**
1. `msix` als `dev_dependency` und `msix_config` in `pubspec.yaml`:
   - `display_name: Areole Mindmap`, `publisher_display_name: INTSODE`
   - `identity_name`/`publisher` aus dem Partner Center, `store: true`
   - `file_extension: .mmap, .mmat, .opml`, `logo_path` = App-Icon
   - `languages: de-de, en-us`, `capabilities: internetClient` (url_launcher)

   Bau mit `dart run msix:create`. Laut Paket sind MakeAppx/SignTool enthalten; das bitte vor dem Einsatz verifizieren.
2. **AUMID:** In einer paketierten App ist die AUMID `PackageFamilyName!App`. Der feste Aufruf `SetCurrentProcessExplicitAppUserModelID(L"INTSODE.AreoleMindmap")` in `main.cpp` würde die Gruppierung in der Taskleiste und das Anheften stören. Den Aufruf deshalb nur ausführen, wenn `GetCurrentPackageFullName()` `APPMODEL_ERROR_NO_PACKAGE` liefert.
3. **Sicherungen und Einstellungen:**
   - Packaged Desktop Apps sind virtualisiert. **Neue** Dateien und Ordner unter `%APPDATA%`/`%LOCALAPPDATA%` landen in einem privaten Paketordner und werden **beim Deinstallieren gelöscht**. Im Explorer sind sie unter dem realen Pfad nicht sichtbar.
   - Für `%APPDATA%\INTSODE\Areole Mindmap\Sicherungen` ist das kritisch. Lösung: die Sicherungen nach `Dokumente\Areole\Sicherungen` verlegen (bzw. neben die Map), oder `unvirtualizedResources` (restricted capability, braucht eine Begründung im Store) verwenden.
   - HKCU-Schreibzugriffe (`WindowPlacement`) werden ebenfalls virtualisiert. Das ist unkritisch.
4. **Dateizuordnung:** `uap:FileTypeAssociation` trägt Areole in „Öffnen mit“ ein. Die **Standard-App bleibt die des Referenzprogramms**, denn Windows erlaubt Apps nicht, sich selbst zum Standard zu machen. Desktop-Apps im Paket bekommen den Pfad als Kommandozeilen-Argument. Der vorhandene Single-Instance-Mechanismus (Mutex + `WM_COPYDATA`) funktioniert weiter.
5. **Store-Eintrag:** Screenshots (gibt es aus `website_shots_test.dart`), Beschreibung (ohne Herstellernamen, passend zu `Assert-NoVendor`), Altersfreigabe-Fragebogen, Datenschutz-URL (wahrscheinlich nötig, weil Netzwerkzugriff deklariert wird). Die Zertifizierung dauert erfahrungsgemäß einige Tage.

**Einschränkungen:**
- Installation in den schreibgeschützten Ordner `WindowsApps` (kein „portabel“ möglich).
- Zwei parallele Installationen (Inno und Store) hätten getrennte Einstellungen und Sicherungen, solange Punkt 3 nicht gelöst ist.
- Wie Updates bei laufender App angewendet werden (zurückgestellt bis zum Schließen?), muss vor dem Einsatz getestet werden.
- Store-Richtlinien zu geistigem Eigentum: Das Format darf genannt werden („.mmap“), der fremde Produktname nicht.
- Firmenrechner mit gesperrtem Store kann man so nicht erreichen.

**Bewertung:** Der Store ist die beste **Ergänzung**, um eine kostenlose, signierte Installation mit Auto-Update zu bekommen (Aufwand ca. 1 Agenten-Tag inkl. Code-Anpassungen, plus Görans Kontoanlage und Store-Eintrag). Als **einziger** Kanal eignet er sich nicht, weil der Direkt-Download für Nutzer ohne Store und die heutige „Öffnen mit“-Mechanik per Inno einfacher und vollständig unter eigener Kontrolle bleiben.

---

## 6. Empfehlung und Umsetzungsplan

### 6.1 Entscheidungen für Göran

| # | Frage | Optionen | Vorschlag |
|---|---|---|---|
| E1 | Werkzeug | Inno Setup (Lizenzbitte für kommerzielle Nutzer seit 6.5) / NSIS (frei, mehr Skriptarbeit) | **Inno**. Ob INTSODE eine Single-User-Lizenz kauft, entscheidet Göran (Preis steht erst im Checkout auf jrsoftware.org/isorder.php) |
| E2 | Wo wird gebaut? | Inno portabel in `P:\programs\innosetup` / Docker Desktop (`amake/innosetup`) / CI | **Inno portabel**. Fallback Docker Desktop |
| E3 | Signieren? | vorerst nicht / Certum Standard Cloud (~209 €/459 Tage) / SSL.com IV (129 $ + 15 $/Monat) / Artifact Signing als Organisation versuchen (~9,99 $/Monat, Zulassung unsicher) | **Vorerst nicht**. Bei Bedarf Certum |
| E4 | Microsoft Store zusätzlich? | ja (kostenlos signiert, Web-Installer-.exe, Auto-Update; Code-Anpassungen §5) / nein | **ja, als zweite Stufe** |
| E5 | ZIP behalten? | als „portabel (ohne Installation)“ / weg | **behalten** (klein, auch ohne Installer nutzbar), aber **mit VC-DLLs** |
| E6 | Desktop-Verknüpfung | Option im Setup (Standard aus) / keine | Option, Standard aus |
| E7 | Nutzerdaten beim Deinstallieren | fragen (Standard Nein) / nie löschen | fragen, Standard **Nein** |
| E8 | Auto-Update für den Inno-Weg | später: App prüft `downloads/latest.json`, lädt das Setup und startet es mit `/SILENT` nach eigenem Beenden / gar nicht | später, eigenes Ticket |

### 6.2 Schritt-für-Schritt-Plan (für einen Agenten)

Voraussetzung: E1–E7 sind entschieden. Ticket und Feature-Branch `feat/installer` im Areole-Repo. Schwere Läufe unter der Sperre `P:\tmp\areole-heavy.lock`. **Eine laufende Areole von Göran wird nie angefasst** (siehe Test-Hinweis in Schritt 7).

1. **Inno bereitstellen (E2):**
   - `innosetup-6.7.4.exe` von jrsoftware.org laden, SHA-256 prüfen, dann `/PORTABLE=1 /DIR="P:\programs\innosetup" /VERYSILENT /SUPPRESSMSGBOXES` ausführen.
   - Prüfen: `P:\programs\innosetup\ISCC.exe` und `Languages\German.isl` sind vorhanden, es gibt keinen Apps-&-Features-Eintrag.
   - `D:\structure_d.md` bzw. `structure_p.md` nachziehen (P:\-Index).
2. **Skript anlegen:** `tool/windows_installer/areole.iss` (Gerüst §6.3). Dazu `tool/windows_installer/vcredist/README.md` mit der Herkunft der DLLs; die DLLs selbst nicht ins Git, sondern zur Bauzeit kopieren.
3. **Build-Skript `tool/build_installer.ps1`** (Muster wie `install_windows.ps1`):
   - Version aus `pubspec.yaml` lesen.
   - Optional `flutter build windows --release` unter der Sperre ausführen (`-SkipBuild`).
   - VC-DLLs suchen: neuestes `…\VC\Redist\MSVC\*\x64\Microsoft.VC14*.CRT\{msvcp140,vcruntime140,vcruntime140_1}.dll`. Fehlen sie, Abbruch mit verständlicher Meldung inkl. Pfadhinweis.
   - `ISCC.exe /DAppVersion=$version /DVcDir=<pfad> tool\windows_installer\areole.iss` aufrufen. Ergebnis: `build\installer\Areole-<v>-setup-x64.exe`.
   - Fallback `-UseDocker`: VC-DLLs nach `build\installer_vc\` kopieren und `docker run --rm -v "${repo}:/work" amake/innosetup:innosetup6 …` aufrufen.
   - Optionaler Schalter `-Sign` mit Signier-Hook (E3), danach `Get-AuthenticodeSignature`-Prüfung.
4. **VC-DLLs auch ins ZIP:** In `deploy_website.ps1` (Schritt 3) dieselben drei DLLs in den Stage-Ordner kopieren. Das ist ein Fix für ein schon bestehendes Problem.
5. **Website:**
   - `deploy_website.ps1` erzeugt zusätzlich die Setup-.exe in `build\website\downloads\`.
   - Die Liste „nur aktuelle Downloads“ erweitern und `build_site.py` um `--setup <name>` ergänzen. Die Seite bietet die Setup-.exe als Haupt-Download an und das ZIP als „portabel“.
   - Den SmartScreen-Hinweis aus der LIESMICH auf die Seite übernehmen.
   - `Assert-NoVendor` auch über `.iss` und `.isl` laufen lassen (Textdateien).
6. **Migration von der Skript-Installation:** Das Setup löscht `HKCU\…\Uninstall\Areole` und `{app}\uninstall_windows.ps1` und schreibt alle Registry-Einträge neu (gleiche Namen, also idempotent). Die Startmenü-Verknüpfung behält denselben Namen und wird überschrieben. `install_windows.ps1` bleibt für Entwickler bestehen, sollte aber vorher eine vorhandene Inno-Installation erkennen (`HKCU\…\Uninstall\{AppId}_is1`) und dann abbrechen oder sie vorher deinstallieren lassen.
7. **Tests (echt, keine Mocks):**
   - a) `ISCC` baut ohne Warnungen.
   - b) Stille Installation `Areole-…-setup-x64.exe /VERYSILENT /SUPPRESSMSGBOXES /LOG=build\installer\install.log` ausführen und prüfen:
     - Dateien inkl. VC-DLLs sind da.
     - Die `.lnk` trägt die AUMID (über `IPropertyStore` auslesen, Code aus `install_windows.ps1` wiederverwenden).
     - Registry: `OpenWithProgids\Areole.mmap`, `Applications\areole.exe`; `HKCU\Software\Classes\.mmap` `(Standard)` und `HKCU\…\FileExts\.mmap\UserChoice` sind **unverändert**.
     - Apps-&-Features-Eintrag ist vorhanden.
   - c) **Laufende Areole:** nur mit einer **eigenen Test-Instanz** und erst, wenn Göran **keine** Areole offen hat (Mutex prüfen; sonst den Test überspringen und melden). Erwartet: Das Setup fragt, schickt `WM_CLOSE`, Areole zeigt bei ungespeicherter Map „Speichern?“, das Setup wartet und bricht ohne Kill mit Hinweis ab.
   - d) Deinstallation: Alles weg, Nutzerdaten bleiben (Antwort Nein).
   - e) Ausprobieren in einer frischen Windows-VM oder Windows Sandbox ohne VC-Redist (nur falls vorhanden; nicht ohne Görans Zustimmung aktivieren, braucht Admin).
   - f) `flutter analyze` und `flutter test` (inkl. `test/tool/installer_test.dart`).
8. **Doku:** CLAUDE.md §6 um „Installer (Inno)“ ergänzen (Bau, Migration, VC-DLLs, Signatur-Hook) und LIESMICH anpassen. Danach den Deploy-Lauf ausführen (Memory „Areole immer deployen“, laufende App nie beenden).
9. **Stufe 2 Store (E4), eigenes Ticket:**
   - AUMID bedingt setzen (`main.cpp`) und Sicherungen nach `Dokumente` verlegen (Migration alter Sicherungen).
   - `msix_config`, `dart run msix:create`, lokal mit Testzertifikat sideloaden und prüfen.
   - Göran legt das Store-Konto an und reserviert den Namen „Areole Mindmap“. Agent und Göran füllen gemeinsam den Store-Eintrag aus.
   - Badge (Launch mode Direct) auf die Website.

Geschätzte Laufzeit für einen Agenten: Stufe 1 (Schritte 1–8) ca. 2–4 Stunden inkl. Tests. Stufe 2 ca. 1 Tag plus die Wartezeit auf die Store-Zertifizierung.

### 6.3 Skizze `tool/windows_installer/areole.iss`

```iss
; Areole Mindmap - per-User-Installer (ohne Admin), Inno Setup 6.7
; Bau: ISCC.exe /DAppVersion=1.0.0 /DVcDir="<...\Microsoft.VC143.CRT>" tool\windows_installer\areole.iss
; Logik 1:1 wie tool\install_windows.ps1 / uninstall_windows.ps1.

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef VcDir
  #error VcDir fehlt: Ordner mit msvcp140.dll, vcruntime140.dll, vcruntime140_1.dll (/DVcDir=...)
#endif
#define AppName      "Areole Mindmap"
#define AppExe       "areole.exe"
#define AppUserModel "INTSODE.AreoleMindmap"
#define AppMutexName "Local\IntsodeAreoleMindmap"
#define WindowClass  "AREOLE_MINDMAP_WINDOW"
#define ProgId       "Areole.mmap"
#define ReleaseDir   "..\..\build\windows\x64\runner\Release"

[Setup]
; Feste GUID einmal erzeugen und NIE wieder ändern (Update-Erkennung).
AppId={{00000000-0000-0000-0000-000000000000}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=INTSODE
AppPublisherURL=https://areole.intsode.com
AppSupportURL=https://areole.intsode.com
AppCopyright=Copyright (C) 2026 INTSODE, Göran Hegenberg
VersionInfoVersion={#AppVersion}
VersionInfoDescription={#AppName} Setup
; --- per User, ohne Admin; {autopf} = %LOCALAPPDATA%\Programs
PrivilegesRequired=lowest
DefaultDirName={autopf}\Areole
DisableDirPage=yes
DisableProgramGroupPage=yes
UsePreviousAppDir=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
; --- laufende Areole: erkennen und bitten, NIE hart beenden
AppMutex={#AppMutexName}
CloseApplications=no
RestartApplications=no
; --- Explorer über "Öffnen mit" informieren (Standard-App bleibt unberührt)
ChangesAssociations=yes
; --- Aussehen / Ausgabe
WizardStyle=modern
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
OutputDir=..\..\build\installer
OutputBaseFilename=Areole-{#AppVersion}-setup-x64
Compression=lzma2/ultra64
SolidCompression=yes
LZMAUseSeparateProcess=yes
ShowLanguageDialog=no
LanguageDetectionMethod=uilanguage
; --- Signieren (E3), erst aktivieren, wenn ein Zertifikat da ist:
; SignTool=areole $f          (in ISCC: /Sareole="jsign.cmd ... $f" bzw. signtool sign /fd sha256 /tr ... $f)
; SignedUninstaller=yes

[Languages]
Name: "de"; MessagesFile: "compiler:Languages\German.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
de.AskCloseAreole=Areole Mindmap ist geöffnet.%n%nSoll das Setup Areole jetzt schließen? Bei ungespeicherten Änderungen fragt Areole nach.
en.AskCloseAreole=Areole Mindmap is running.%n%nClose Areole now? You will be asked about unsaved changes.
de.AreoleStillOpen=Areole ist noch geöffnet (evtl. wartet die Frage "Änderungen speichern?"). Bitte Areole schließen und das Setup erneut starten.
en.AreoleStillOpen=Areole is still running (it may be waiting for "Save changes?"). Please close Areole and run Setup again.
de.AskRemoveUserData=Auch Einstellungen und Sicherungen löschen?%n%n%1%n%nIhre Map-Dateien bleiben in jedem Fall erhalten.
en.AskRemoveUserData=Also delete settings and backups?%n%n%1%n%nYour map files are kept in any case.
de.FileTypeName=Mindmap (.mmap)
en.FileTypeName=Mind map (.mmap)

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; Reste der Skript-Installation und alte Flutter-Assets (Ersatz für robocopy /MIR)
Type: files;          Name: "{app}\uninstall_windows.ps1"
Type: filesandordirs; Name: "{app}\data"

[Files]
; bei Signatur zusätzlich Flag "signonce" (signiert areole.exe + DLLs vor dem Packen)
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; VC++-Runtime app-lokal (Flutter-Doku; vc_redist bräuchte Admin)
Source: "{#VcDir}\msvcp140.dll";      DestDir: "{app}"; Flags: ignoreversion
Source: "{#VcDir}\vcruntime140.dll";  DestDir: "{app}"; Flags: ignoreversion
Source: "{#VcDir}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; \
  Comment: "Areole Mindmap - Mindmaps im .mmap-Format"; AppUserModelID: "{#AppUserModel}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; \
  AppUserModelID: "{#AppUserModel}"; Tasks: desktopicon

[Registry]
; HKA = HKCU bei PrivilegesRequired=lowest
; --- Migration: alter Apps-&-Features-Eintrag der Skript-Installation
Root: HKA; Subkey: "Software\Microsoft\Windows\CurrentVersion\Uninstall\Areole"; Flags: deletekey dontcreatekey
; --- ProgID
Root: HKA; Subkey: "Software\Classes\{#ProgId}"; ValueType: string; ValueName: ""; ValueData: "Mindmap (Areole)"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\{#ProgId}"; ValueType: string; ValueName: "FriendlyTypeName"; ValueData: "{cm:FileTypeName}"
Root: HKA; Subkey: "Software\Classes\{#ProgId}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExe},0"
Root: HKA; Subkey: "Software\Classes\{#ProgId}\shell\open"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "{#AppName}"
Root: HKA; Subkey: "Software\Classes\{#ProgId}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""
; --- nur in die "Öffnen mit"-Liste; (Standard) von .mmap wird NICHT angefasst
Root: HKA; Subkey: "Software\Classes\.mmap\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
; --- Anwendung selbst (Name im Dialog, unterstützte Typen)
Root: HKA; Subkey: "Software\Classes\Applications\{#AppExe}"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "{#AppName}"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\Applications\{#AppExe}"; ValueType: string; ValueName: "ApplicationCompany"; ValueData: "INTSODE"
Root: HKA; Subkey: "Software\Classes\Applications\{#AppExe}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExe},0"
Root: HKA; Subkey: "Software\Classes\Applications\{#AppExe}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""
Root: HKA; Subkey: "Software\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".mmap"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".mmat"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".opml"; ValueData: ""
; --- gemerkte Fensterposition beim Deinstallieren entfernen
Root: HKA; Subkey: "Software\INTSODE\Areole"; Flags: uninsdeletekey dontcreatekey
Root: HKA; Subkey: "Software\INTSODE"; Flags: uninsdeletekeyifempty dontcreatekey

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  WM_CLOSE = $0010;

{ Läuft Areole? Dann höflich WM_CLOSE schicken (löst "Speichern?" aus) und warten.
  Nie TerminateProcess. Bleibt Areole offen, bricht das Setup mit Hinweis ab. }
function AskAndCloseAreole(): Boolean;
var
  Wnd: HWND;
  I: Integer;
begin
  Result := True;
  if not CheckForMutexes('{#AppMutexName}') then Exit;
  if SuppressibleMsgBox(CustomMessage('AskCloseAreole'), mbConfirmation, MB_YESNO, IDYES) = IDYES then
  begin
    Wnd := FindWindowByClassName('{#WindowClass}');
    if Wnd <> 0 then PostMessage(Wnd, WM_CLOSE, 0, 0);
    for I := 1 to 120 do      { bis 60 s; Areole wartet ggf. auf "Speichern?" }
    begin
      if not CheckForMutexes('{#AppMutexName}') then Break;
      Sleep(500);
    end;
  end;
  Result := not CheckForMutexes('{#AppMutexName}');
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if not AskAndCloseAreole() then
    Result := CustomMessage('AreoleStillOpen');
end;

function InitializeUninstall(): Boolean;
begin
  Result := AskAndCloseAreole();
  if not Result then
    SuppressibleMsgBox(CustomMessage('AreoleStillOpen'), mbError, MB_OK, IDOK);
end;

{ Nutzerdaten nur auf ausdrückliche Nachfrage löschen (Standard: Nein). }
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Dir: String;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    Dir := ExpandConstant('{userappdata}\INTSODE\Areole Mindmap');
    if DirExists(Dir) and
       (SuppressibleMsgBox(FmtMessage(CustomMessage('AskRemoveUserData'), [Dir]),
                           mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES) then
      DelTree(Dir, True, True, True);
  end;
end;
```

Hinweise zum Gerüst:
- `AppMutex` greift beim Start von Setup und Uninstall bereits mit der Standardmeldung. Die `[Code]`-Funktion kommt zusätzlich hinzu: Sie bietet das höfliche Schließen an und fängt den Fall ab, dass Areole erst während des Assistenten gestartet wurde.
- Bei einem stillen Update (`/VERYSILENT /SUPPRESSMSGBOXES`) gilt die Standardantwort „Ja“. Das Setup schickt `WM_CLOSE` und wartet. Hat Areole ungespeicherte Änderungen, wartet der Speichern-Dialog auf den Benutzer, und das Setup bricht nach 60 s ohne Kill ab (Exit-Code ≠ 0).
- `{autoprograms}` legt die Verknüpfung wie heute direkt in `Start Menu\Programs` ab, ohne Unterordner.
- Möglicherweise zeigt Windows beim ersten Doppelklick auf eine `.mmap` „Wie möchten Sie diese Datei öffnen?“, weil ein neuer Handler registriert wurde. Das passiert auch beim heutigen Skript. Der Standard ändert sich nur, wenn der Benutzer dort aktiv „Immer“ wählt.
- Alle Inno-Funktionen im Gerüst (`CheckForMutexes`, `FindWindowByClassName`, `PostMessage`, `SuppressibleMsgBox`, `DelTree`, `HKA`, `{autopf}`, `x64compatible`) sind dokumentiert. Kompiliert wurde das Gerüst aber noch nicht, denn es wurde nichts installiert. Schritt 7a muss das prüfen.

---

## 7. Quellen

**Inno Setup**
- Revisionshistorie (6.7.4 vom 28.10.2026, Lizenzänderung 6.5, Dark Mode 6.6, `x64compatible`): https://jrsoftware.org/files/is6-whatsnew.htm
- Kommerzielle Lizenz: https://jrsoftware.org/isorder.php
- PrivilegesRequired: https://jrsoftware.org/ishelp/topic_setup_privilegesrequired.htm
- CloseApplications (Default `yes`, Restart Manager): https://jrsoftware.org/ishelp/topic_setup_closeapplications.htm
- AppMutex: https://jrsoftware.org/ishelp/topic_setup_appmutex.htm
- [Icons] mit AppUserModelID: https://jrsoftware.org/ishelp/topic_iconssection.htm
- SignTool/SignedUninstaller: https://jrsoftware.org/ishelp/topic_setup_signtool.htm
- Portable-Modus `/PORTABLE=1`: https://jrsoftware.org/ishelp/topic_setup_uninstallable.htm · https://groups.google.com/g/innosetup/c/fSpcIG5xiDc
- Docker-Image: https://github.com/amake/innosetup-docker · https://hub.docker.com/r/amake/innosetup

**Weitere Werkzeuge**
- NSIS in Debian (3.11): https://packages.debian.org/unstable/nsis · https://tracker.debian.org/pkg/nsis
- WiX v6 / OSMF: https://docs.firegiant.com/wix/osmf/ · https://www.firegiant.com/blog/2025/4/7/wix-v600-available/
- Velopack Windows: https://docs.velopack.io/packaging/operating-systems/windows · https://pub.dev/packages/velopack_flutter
- flutter_distributor / Inno: https://pub.dev/packages/flutter_distributor · https://medium.com/@fluttergems/packaging-and-distributing-flutter-desktop-apps-the-missing-guide-part-2-windows-0b468d5e9e70
- msix (Pub): https://pub.dev/packages/msix
- Advanced Installer Preise: https://www.componentsource.com/product/advanced-installer-professional/prices · https://www.trustradius.com/products/advanced-installer/pricing
- Flutter Windows-Distribution (VC++-DLLs app-lokal): https://docs.flutter.dev/platform-integration/windows/building
- Restart Manager, Richtlinien für Anwendungen: https://learn.microsoft.com/en-us/windows/win32/rstmgr/guidelines-for-applications · https://learn.microsoft.com/en-us/windows/win32/shutdown/wm-endsession

**Signatur / SmartScreen**
- Code-Signing-Optionen (Vergleich, Preise, Länder): https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options
- SmartScreen-Reputation (EV ohne Vorteil, Smart App Control): https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation
- Artifact Signing Quickstart (Länder, Organisation vs. Einzelperson, 1–20 Werktage): https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart
- Artifact Signing FAQ (bezahltes Abo, keine EV-Zertifikate, keine Anteilsberechnung): https://learn.microsoft.com/en-us/azure/artifact-signing/faq
- Artifact Signing Preise: https://azure.microsoft.com/en-us/pricing/details/artifact-signing/
- Q&A zu EU-Einzelunternehmen / 3-Jahres-Regel: https://learn.microsoft.com/en-au/answers/questions/5979123/artifact-signing-organization-identity-validation · https://learn.microsoft.com/en-nz/answers/questions/5987308/artifact-signing-is-a-french-sole-proprietorship-e · https://learn.microsoft.com/en-us/answers/questions/5781004/identity-validation-failed-for-polish-sole-proprie · https://learn.microsoft.com/en-us/answers/questions/6049214/artifact-signing-public-trust-eligibility-for-dani
- Ende des EV-Vorteils: https://www.todesktop.com/blog/posts/windows-apps-psa-ev-certs-do-not-grant-immediate-reputation-anymore
- CA/B Forum 460 Tage (CSC-31): https://cabforum.org/working-groups/code-signing/requirements/ · https://sslinsights.com/code-signing-certificate-validity-reduced-460-days/
- Certum Preise: https://shop.certum.eu/code-signing.html · https://shop.certum.eu/open-source-code-signing-on-simplysign.html
- SSL.com IV: https://www.ssl.com/products/software-integrity/code-signing/iv/ · https://www.ssl.com/products/software-integrity/signing-service/
- jsign: https://ebourg.github.io/jsign/ · osslsigncode: https://github.com/mtrojnar/osslsigncode · ssign (Certum SimplySign CLI): https://github.com/Le-Syl21/ssign
- Smart App Control umschaltbar seit April 2026: https://admin365.blog/2026/10/11/smart-app-control-in-windows-11-now-reversible-after-the-april-2026-update/ · https://support.microsoft.com/en-us/windows/security/threat-malware-protection/smart-app-control-frequently-asked-questions

**Microsoft Store / MSIX**
- Kostenloses Konto für Einzelentwickler: https://learn.microsoft.com/en-us/windows/apps/publish/whats-new-individual-developer · https://blogs.windows.com/windowsdeveloper/2025/05/19/microsoft-store-expands-opportunities-for-windows-app-developers/ · https://storedeveloper.microsoft.com/
- Anforderungen für EXE/MSI im Store: https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msi/app-package-requirements
- Store Web Installer: https://learn.microsoft.com/en-us/windows/apps/distribute-through-store/how-to-use-store-web-installer-for-distribution
- Verhalten paketierter Desktop-Apps (AppData/HKCU-Virtualisierung, Deinstallation): https://learn.microsoft.com/en-us/windows/msix/desktop/desktop-to-uwp-behind-the-scenes
- ms-appinstaller abgeschaltet: https://www.microsoft.com/en-us/msrc/blog/2023/12/microsoft-addresses-app-installer-abuse · https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/distribution-feature-status

**CI**
- GitHub Actions Preise 2026: https://cicdcost.com/github-actions-pricing-changes-2026 · https://samexpert.com/github-actions-pricing-backlash-2026/
