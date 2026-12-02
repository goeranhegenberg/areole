<#
.SYNOPSIS
  Baut die Website areole.intsode.com (Projektseite, Web-App, Downloads) und
  laedt sie auf den Hetzner-Server.

.DESCRIPTION
  1. Screenshots der Seite (test/shots/website_shots_test.dart, erfundene Maps)
  2. Web-App: flutter build web --base-href /app/ (ohne CDN)       -> build/website/app
  3. Windows: flutter build windows --release, dann
     Installer (tool/build_installer.ps1)                          -> downloads/Areole-Setup-<v>.exe
     ZIP "portabel" mit Installations-Skript                       -> downloads/Areole-<v>-windows-x64.zip
     beide mit der VC++-Laufzeit neben areole.exe (tool/installer/vc_runtime.ps1)
  4. Android: flutter build apk --release (Upload-Schluessel)       -> downloads/areole-<v>.apk
  5. Seite: python tool/website/build_site.py                       -> build/website/index.html, assets/
  6. Hochladen per tar + scp, auf dem Server atomar austauschen (/var/www/areole)

  Schwere Laeufe (flutter build) laufen unter der Sperre P:\tmp\areole-heavy.lock.
  Mit -SkipWindows/-SkipAndroid werden die zuletzt gebauten Dateien aus
  build\website\downloads wiederverwendet (sonst Abbruch).
  Mit -KeepLiveApp werden nur Seite und Downloads ersetzt: die Web-App unter
  /app/ wird weder gebaut noch hochgeladen, der Server uebernimmt die laufende.

  Einmalig auf dem Server (schon erledigt, siehe CLAUDE.md "Website"):
  Vhost tool/website/nginx/areole.intsode.com.conf nach /etc/nginx/sites-available,
  Symlink, nginx -t, certbot --nginx -d areole.intsode.com --redirect.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1
  powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -SkipWindows -SkipAndroid
  powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -SkipUpload
  # Nur Seite + Downloads, Web-App auf dem Server bleibt
  powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -KeepLiveApp -SkipAndroid
  # Wie frueher nur das ZIP als Windows-Download
  powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -WindowsFile 'Areole-{version}-windows-x64.zip'
  # Google-Play-Abzeichen einblenden
  powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -PlayUrl 'https://play.google.com/store/apps/details?id=com.intsode.areole'
  # Nur die statische Seite (Startseite, Datenschutz, assets); /app/ und
  # /downloads/ bleiben auf dem Server, Version/Dateien kommen von dort.
  powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -SiteOnly
  # Nur Linux: .deb/.tar.gz aus build\linux\packages (tool\linux\build_linux.ps1)
  # hochladen (nichts wird geloescht), dann die Seite wie mit -SiteOnly neu bauen
  powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -LinuxOnly
#>
[CmdletBinding()]
param(
  [switch]$SkipShots,
  [switch]$SkipWeb,
  [switch]$SkipWindows,
  [switch]$SkipAndroid,
  [switch]$SkipUpload,
  # Web-App /app/ nicht bauen/hochladen, die auf dem Server laufende behalten.
  [switch]$KeepLiveApp,
  # Ziel fuer ssh/scp (user@host); Standard aus $env:AREOLE_SERVER (steht nicht im Repo).
  [string]$Server = $env:AREOLE_SERVER,
  [string]$RemoteDir = '/var/www/areole',
  [string]$Flutter = 'flutter',
  [string]$Python = 'python',
  [string]$HeavyLock = 'P:\tmp\areole-heavy.lock',
  # Haupt-Download der Windows-Karte ({version} wird ersetzt). Standard = der
  # Installer aus tool\build_installer.ps1, das ZIP steht daneben als "portabel".
  # Mit dem ZIP-Namen gibt es wie frueher nur das ZIP. Andere Namen muessen schon
  # in build\website\downloads liegen.
  [string]$WindowsFile = 'Areole-Setup-{version}.exe',
  # Google-Play-Link fuer das Abzeichen auf der Seite (leer = ausgeblendet).
  [string]$PlayUrl = '',
  # Nur die Projektseite austauschen, Web-App und Downloads auf dem Server lassen.
  [switch]$SiteOnly,
  # Nur Linux-Pakete + Linux-Karte (tool\website\deploy_linux.ps1).
  [switch]$LinuxOnly,
  # Snap-Store-Link fuer das Abzeichen der Linux-Karte (leer = ausgeblendet).
  [string]$SnapUrl = ''
)

$ErrorActionPreference = 'Stop'
if (-not $Server -and -not $SkipUpload) {
  throw 'Server fehlt: -Server user@host angeben oder $env:AREOLE_SERVER setzen (siehe CLAUDE.local.md).'
}
$repo = Split-Path -Parent $PSScriptRoot
$out = Join-Path $repo 'build\website'
$downloads = Join-Path $out 'downloads'
# Herstellernamen fremder Mindmap-Programme duerfen in keinem Text der
# Downloads/Seite stehen; zusammengesetzt, damit sie hier nicht woertlich stehen.
$vendorB = 'Mind' + 'jet'
$vendorPattern = "(?i)mind ?man" + "ager|$vendorB"

function Step([string]$text) { Write-Host "==> $text" -ForegroundColor Cyan }

function Invoke-Checked([string]$what, [scriptblock]$block) {
  & $block
  if ($LASTEXITCODE -ne 0) { throw "$what ist fehlgeschlagen (Exit $LASTEXITCODE). Ausgabe oben pruefen und erneut starten." }
}

# Schwerer Lauf unter der gemeinsamen Build-Sperre (andere Agenten/Builds).
function Invoke-Heavy([string]$what, [scriptblock]$block) {
  $waited = 0
  while ($true) {
    try { New-Item -ItemType Directory -Path $HeavyLock -ErrorAction Stop | Out-Null; break }
    catch {
      if ($waited -eq 0) { Write-Host "    warte auf Build-Sperre $HeavyLock ..." }
      Start-Sleep -Seconds 15; $waited += 15
      if ($waited -ge 3600) { throw "Build-Sperre $HeavyLock seit 60 min belegt. Laeuft noch ein Build? Sonst Ordner loeschen und erneut starten." }
    }
  }
  try {
    Set-Content -Path (Join-Path $HeavyLock 'owner') -Value "deploy_website $(Get-Date -Format s): $what"
    Push-Location $repo
    Invoke-Checked $what $block
  } finally {
    Pop-Location
    Remove-Item -LiteralPath $HeavyLock -Recurse -Force -ErrorAction SilentlyContinue
  }
}

function Assert-NoVendor([string]$dir) {
  # Nur Textdateien, die Menschen lesen (Binaerdateien tragen die technischen
  # Kennungen des .mmap-Formats).
  $textTypes = '.html', '.txt', '.cmd', '.ps1', '.json', '.svg', '.css', '.webmanifest', '.iss', '.isl', '.md'
  $hits = Get-ChildItem -LiteralPath $dir -Recurse -File | Where-Object { $_.Extension -in $textTypes } |
    Where-Object { (Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8) -match $vendorPattern }
  if ($hits) { throw "Herstellername in: $($hits.FullName -join ', '). Bitte neutral formulieren ('verbreitetes .mmap-Format')." }
}

# Version aus pubspec.yaml (version: 1.2.3+4 -> 1.2.3)
$line = Get-Content (Join-Path $repo 'pubspec.yaml') | Where-Object { $_ -match '^version:\s*([0-9.]+)' } | Select-Object -First 1
if (-not ($line -match '^version:\s*([0-9.]+)')) { throw 'Keine Version in pubspec.yaml gefunden (Zeile "version: 1.2.3+4").' }
$version = $Matches[1]
$zipName = "Areole-$version-windows-x64.zip"
$setupName = "Areole-Setup-$version.exe"
$winName = if ($WindowsFile) { $WindowsFile -replace '\{version\}', $version } else { $setupName }
# Zweiter Link "portabel" nur, wenn der Haupt-Download nicht schon das ZIP ist.
$portable = if ($winName -ne $zipName) { $zipName } else { '' }
$apkName = "areole-$version.apk"
New-Item -ItemType Directory -Force -Path $downloads | Out-Null
# Linux-Pakete aus tool\linux\build_linux.ps1 (Docker auf dem Build-Server).
$linuxPkgs = Join-Path $repo 'build\linux\packages'
$linuxFiles = @("areole_${version}_amd64.deb", "areole-$version-linux-x64.tar.gz") | Where-Object { Test-Path (Join-Path $linuxPkgs $_) }
# macOS-DMG entsteht auf einem Mac (tool/macos/package.sh, hochgeladen mit tool/website/deploy_mac.sh).
# Liegt sie hier nicht, uebernimmt der volle Deploy die DMG, die schon auf dem Server liegt.
$macPkgs = Join-Path $repo 'build\macos\packages'
$macFiles = @(@("Areole-$version-macos.dmg") | Where-Object { Test-Path (Join-Path $macPkgs $_) })
$inv = [Globalization.CultureInfo]::InvariantCulture
$size = { param([long]$b) $mb = $b / 1MB; ($(if ($mb -ge 10) { $mb.ToString('0', $inv) } else { $mb.ToString('0.0', $inv) }) -replace '\.', ',') + ' MB' }
# -LinuxOnly: Pakete hochladen (tool\website\deploy_linux.ps1), dann wie -SiteOnly.
if ($LinuxOnly) { . (Join-Path $PSScriptRoot 'website\deploy_linux.ps1'); $SiteOnly = $true }

# ------------------------------------------------------------ 1. Screenshots
if (-not $SkipShots) {
  Step 'Screenshots der Seite (erfundene Beispiel-Maps)'
  Push-Location $repo
  try { Invoke-Checked 'Screenshot-Test' { & $Flutter test test/shots/website_shots_test.dart --dart-define=SHOTS=true } }
  finally { Pop-Location }
}

# ------------------------------------------------------------ Nur die Seite (-SiteOnly)
# Baut Startseite, Datenschutz und assets nach build\website_site und tauscht
# sie auf dem Server; /app/ und /downloads/ werden per Hardlink uebernommen.
if ($SiteOnly) {
  Step "Nur Projektseite: Downloads auf ${Server}:$RemoteDir/downloads lesen"
  $listing = ssh $Server "cd $RemoteDir/downloads && stat -c '%s %n' *"
  if ($LASTEXITCODE -ne 0) { throw "Downloads auf dem Server nicht lesbar (ssh $LASTEXITCODE). Verbindung pruefen oder ohne -SiteOnly komplett deployen." }
  $live = @{}
  foreach ($l in $listing) { if ($l -match '^(\d+) (.+)$') { $live[$Matches[2]] = [long]$Matches[1] } }
  $liveApk = $live.Keys | Where-Object { $_ -match '^areole-.+\.apk$' } | Sort-Object | Select-Object -Last 1
  if (-not $liveApk) { throw "Auf dem Server fehlt die APK ($($live.Keys -join ', ')). Erst einmal ohne -SiteOnly deployen." }
  $liveVersion = $liveApk -replace '^areole-(.+)\.apk$', '$1'
  # Haupt-Download wie beim vollen Deploy: -WindowsFile (Standard Installer),
  # fehlt der auf dem Server, das ZIP. Das ZIP steht daneben als "portabel".
  $liveZip = "Areole-$liveVersion-windows-x64.zip"
  $wantWin = $WindowsFile -replace '\{version\}', $liveVersion
  $liveWin = if ($live.ContainsKey($wantWin)) { $wantWin } elseif ($live.ContainsKey($liveZip)) { $liveZip } else { $null }
  if (-not $liveWin) { throw "Auf dem Server fehlt der Windows-Download $wantWin bzw. $liveZip ($($live.Keys -join ', ')). Erst einmal ohne -SiteOnly deployen." }
  if ($liveWin -ne $wantWin) { Write-Warning "$wantWin fehlt auf dem Server - Windows-Karte verlinkt $liveWin." }
  $livePortable = if ($liveWin -ne $liveZip -and $live.ContainsKey($liveZip)) { $liveZip } else { '' }
  Write-Host "    Windows: $liveWin$(if ($livePortable) { " + $livePortable (portabel)" }), Android: $liveApk"
  $liveDeb = $live.Keys | Where-Object { $_ -match '^areole_.+_amd64\.deb$' } | Sort-Object -Descending | Select-Object -First 1
  $liveTgz = $live.Keys | Where-Object { $_ -match '^areole-.+-linux-x64\.tar\.gz$' } | Sort-Object -Descending | Select-Object -First 1
  $liveDmg = $live.Keys | Where-Object { $_ -match '^Areole-.+-macos\.dmg$' } | Sort-Object -Descending | Select-Object -First 1
  $site = Join-Path $repo 'build\website_site'
  if (Test-Path $site) { Remove-Item -LiteralPath $site -Recurse -Force }
  Invoke-Checked 'build_site.py' { & $Python (Join-Path $PSScriptRoot 'website\build_site.py') --version $liveVersion --win $liveWin "--zip=$livePortable" --apk $liveApk "--play=$PlayUrl" --out $site "--win-size=$(& $size $live[$liveWin])" "--zip-size=$(if ($livePortable) { & $size $live[$livePortable] })" "--apk-size=$(& $size $live[$liveApk])" "--snap=$SnapUrl" $(if ($liveDeb) { "--deb=$liveDeb"; "--deb-size=$(& $size $live[$liveDeb])" }) $(if ($liveTgz) { "--tgz=$liveTgz"; "--tgz-size=$(& $size $live[$liveTgz])" }) $(if ($liveDmg) { "--dmg=$liveDmg"; "--dmg-size=$(& $size $live[$liveDmg])" }) }
  Assert-NoVendor $site
  if ($SkipUpload) { Step "Fertig (nur lokal): $site"; return }
  $tgz = Join-Path $repo 'build\website_site.tgz'
  if (Test-Path $tgz) { Remove-Item -LiteralPath $tgz -Force }
  Invoke-Checked 'tar' { tar -czf $tgz -C $site . }
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  Invoke-Checked 'scp' { scp -q $tgz "${Server}:/tmp/areole-site-$stamp.tgz" }
  $remote = @"
set -e
new=$RemoteDir.new-$stamp
mkdir -p `$new
tar -xzf /tmp/areole-site-$stamp.tgz -C `$new
rm -f /tmp/areole-site-$stamp.tgz
find `$new -type d -exec chmod 755 {} +
find `$new -type f -exec chmod 644 {} +
test -f `$new/index.html && test -f `$new/datenschutz/index.html && test -f `$new/format/index.html
test -f $RemoteDir/app/index.html && test -d $RemoteDir/downloads
cp -al $RemoteDir/app `$new/app
cp -al $RemoteDir/downloads `$new/downloads
mv $RemoteDir $RemoteDir.old-$stamp
mv `$new $RemoteDir
rm -rf $RemoteDir.old-$stamp
echo "live: `$(ls $RemoteDir | tr '\n' ' ')"
"@
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($remote -replace "`r", '')))
  Invoke-Checked 'ssh' { ssh $Server "echo $b64 | base64 -d | bash" }
  Remove-Item -LiteralPath $tgz -Force
  Step "Fertig: Projektseite (Downloads $liveVersion unveraendert)"
  Write-Host "    Seite:       https://areole.intsode.com/"
  Write-Host "    Datenschutz: https://areole.intsode.com/datenschutz/ und /privacy/"
  Write-Host "    Format:      https://areole.intsode.com/format/"
  foreach ($f in @($liveDeb, $liveTgz) | Where-Object { $_ }) { Write-Host "    Linux:       https://areole.intsode.com/downloads/$f" }
  if ($liveDmg) { Write-Host "    macOS:       https://areole.intsode.com/downloads/$liveDmg" }
  return
}

# ------------------------------------------------------------ 2. Web-App
$app = Join-Path $out 'app'
if ($KeepLiveApp) {
  # Web-App bleibt auf dem Server; lokal nichts davon hochladen.
  if (Test-Path $app) { Remove-Item -LiteralPath $app -Recurse -Force }
} else {
  if (-not $SkipWeb) {
    Step 'Web-App bauen (flutter build web --base-href /app/)'
    Invoke-Heavy 'flutter build web' { & $Flutter build web --release --base-href /app/ --no-web-resources-cdn --no-wasm-dry-run }
  }
  $web = Join-Path $repo 'build\web'
  if (-not (Test-Path (Join-Path $web 'main.dart.js'))) { throw "Kein Web-Build unter $web. Ohne -SkipWeb starten (oder -KeepLiveApp)." }
  if (Test-Path $app) { Remove-Item -LiteralPath $app -Recurse -Force }
  # Symbol-Dateien (nur zum Debuggen) nicht veroeffentlichen.
  & robocopy $web $app /E /NFL /NDL /NJH /NJS /NP /XF *.symbols | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "Kopieren der Web-App fehlgeschlagen (robocopy $LASTEXITCODE)." }
  $global:LASTEXITCODE = 0
}

# ------------------------------------------------------------ 3. Windows: Installer + ZIP
$winFile = Join-Path $downloads $winName
$winZip = Join-Path $downloads $zipName
if (-not $SkipWindows) {
  Step 'Windows-Release bauen'
  Invoke-Heavy 'flutter build windows' { & $Flutter build windows --release }
  $release = Join-Path $repo 'build\windows\x64\runner\Release'
  . (Join-Path $PSScriptRoot 'installer\vc_runtime.ps1')
  $vcDir = Find-VcRuntimeDir

  Step 'Installer bauen (Inno Setup)'
  Assert-NoVendor (Join-Path $PSScriptRoot 'installer')
  $built = & (Join-Path $PSScriptRoot 'build_installer.ps1') -SkipBuild -ReleaseDir $release -OutputDir (Join-Path $repo 'build\installer') | Select-Object -Last 1
  if (-not $built -or -not (Test-Path $built)) { throw 'build_installer.ps1 hat keine Setup-Datei geliefert. Ausgabe oben pruefen.' }
  Copy-Item -LiteralPath $built -Destination (Join-Path $downloads $setupName) -Force

  Step 'ZIP (portabel) packen'
  $stage = Join-Path $repo "build\website_pkg\Areole-$version-windows-x64"
  if (Test-Path (Split-Path $stage)) { Remove-Item -LiteralPath (Split-Path $stage) -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $stage | Out-Null
  & robocopy $release $stage /E /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "Kopieren des Release-Ordners fehlgeschlagen (robocopy $LASTEXITCODE)." }
  $global:LASTEXITCODE = 0
  # VC++-Laufzeit neben areole.exe (sonst startet Areole ohne VC-Redistributable nicht).
  Copy-VcRuntime $vcDir $stage
  # Installations-Skripte (Texte ohne Herstellernamen, prueft Assert-NoVendor).
  foreach ($script in 'install_windows.ps1', 'uninstall_windows.ps1') {
    $text = Get-Content (Join-Path $PSScriptRoot $script) -Raw -Encoding UTF8
    [IO.File]::WriteAllText((Join-Path $stage $script), $text, (New-Object Text.UTF8Encoding $true))
  }
  $cmd = @(
    '@echo off',
    'rem Installiert Areole Mindmap fuer den aktuellen Benutzer (ohne Administratorrechte).',
    'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install_windows.ps1"',
    'echo.',
    'pause'
  ) -join "`r`n"
  [IO.File]::WriteAllText((Join-Path $stage 'Areole installieren.cmd'), "$cmd`r`n", [Text.Encoding]::ASCII)
  $readme = @"
Areole Mindmap $version fuer Windows (64 Bit)
=============================================

Einfacher geht es mit dem Installer Areole-Setup-$version.exe von
https://areole.intsode.com - dieses ZIP ist die portable Variante.

Installieren (ohne Administratorrechte):
  "Areole installieren.cmd" doppelklicken.
  Areole landet in %LOCALAPPDATA%\Programs\Areole, im Startmenue als
  "Areole Mindmap" und unter "Apps & Features". .mmap-Dateien bekommen
  "Oeffnen mit -> Areole"; die Standard-App fuer .mmap bleibt unveraendert.

Ohne Installation:
  areole.exe in diesem Ordner starten.

Aktualisieren: neues ZIP entpacken und wieder "Areole installieren.cmd".
Entfernen: "Apps & Features" -> Areole Mindmap -> Deinstallieren.

Windows meldet beim ersten Start evtl. "Der Computer wurde durch Windows
geschuetzt": "Weitere Informationen" -> "Trotzdem ausfuehren".

https://areole.intsode.com - ein Projekt von INTSODE
"@
  [IO.File]::WriteAllText((Join-Path $stage 'LIESMICH.txt'), ($readme -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding $true))
  Assert-NoVendor $stage
  if (Test-Path $winZip) { Remove-Item -LiteralPath $winZip -Force }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  [IO.Compression.ZipFile]::CreateFromDirectory($stage, $winZip, [IO.Compression.CompressionLevel]::Optimal, $true)
}
foreach ($file in @($winFile, $winZip) | Select-Object -Unique) {
  if (-not (Test-Path $file)) { throw "$file fehlt. Ohne -SkipWindows starten bzw. die Datei nach $downloads legen." }
}

# ------------------------------------------------------------ 4. Android-APK
$apk = Join-Path $downloads $apkName
if (-not $SkipAndroid) {
  Step 'Android-APK bauen (Release, Upload-Schluessel)'
  if (-not (Test-Path (Join-Path $repo 'android\key.properties'))) {
    throw 'android\key.properties fehlt - ohne sie signiert Gradle mit dem Debug-Schluessel. Anlegen wie in CLAUDE.md Abschnitt 7 beschrieben.'
  }
  Invoke-Heavy 'flutter build apk' { & $Flutter build apk --release }
  $built = Join-Path $repo 'build\app\outputs\flutter-apk\app-release.apk'
  # Signatur pruefen: kein Debug-Zertifikat.
  $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
  $signer = Get-ChildItem (Join-Path $sdk 'build-tools') -Directory -ErrorAction SilentlyContinue |
    Sort-Object { [version]($_.Name -replace '[^0-9.].*$', '') } -Descending |
    ForEach-Object { Join-Path $_.FullName 'apksigner.bat' } | Where-Object { Test-Path $_ } | Select-Object -First 1
  if ($signer) {
    $certs = & $signer verify --print-certs $built 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "apksigner verify fehlgeschlagen:`n$certs" }
    if ($certs -match 'Android Debug') { throw 'APK ist mit dem Debug-Schluessel signiert. android\key.properties pruefen.' }
    Write-Host ($certs -split "`n" | Where-Object { $_ -match 'SHA-256' } | Select-Object -First 1)
  } else {
    Write-Warning 'apksigner nicht gefunden - Signatur nicht geprueft.'
  }
  Get-ChildItem $downloads -Filter 'areole-*.apk' | Where-Object Name -ne $apkName | Remove-Item -Force
  Copy-Item $built $apk -Force
}
if (-not (Test-Path $apk)) { throw "$apk fehlt. Ohne -SkipAndroid starten." }
foreach ($f in $linuxFiles) { Copy-Item (Join-Path $linuxPkgs $f) $downloads -Force }
foreach ($f in $macFiles) { Copy-Item (Join-Path $macPkgs $f) $downloads -Force }
# Nur die aktuellen Downloads veroeffentlichen.
Get-ChildItem $downloads -File | Where-Object { $_.Name -notin (@($winName, $zipName, $apkName) + $linuxFiles + $macFiles) } | Remove-Item -Force
# Keine lokale DMG: die DMG vom Server behalten (beim Tausch per Hardlink uebernommen).
$keepDmg = ''
$dmgArgs = @()
if ($macFiles) {
  $dmgArgs = @("--dmg=$($macFiles[0])")
} elseif (-not $SkipUpload) {
  $dmgLine = ssh $Server "cd $RemoteDir/downloads 2>/dev/null && stat -c '%s %n' Areole-*-macos.dmg 2>/dev/null | sort -k2 | tail -1"
  if ($dmgLine -match '^(\d+) (.+)$') {
    $keepDmg = $Matches[2]
    $dmgArgs = @("--dmg=$keepDmg", "--dmg-size=$(& $size ([long]$Matches[1]))")
    Write-Host "    macOS: $keepDmg bleibt vom Server"
  }
}

# ------------------------------------------------------------ 5. Seite
Step 'Projektseite bauen'
Invoke-Checked 'build_site.py' { & $Python (Join-Path $PSScriptRoot 'website\build_site.py') --version $version --win $winName "--zip=$portable" --apk $apkName "--play=$PlayUrl" "--snap=$SnapUrl" @dmgArgs }
Assert-NoVendor $out

# ------------------------------------------------------------ 6. Hochladen
if (-not $SkipUpload) {
  Step "Hochladen nach ${Server}:$RemoteDir"
  $tgz = Join-Path $repo 'build\website.tgz'
  if (Test-Path $tgz) { Remove-Item -LiteralPath $tgz -Force }
  Invoke-Checked 'tar' { tar -czf $tgz -C $out . }
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  Invoke-Checked 'scp' { scp -q $tgz "${Server}:/tmp/areole-website-$stamp.tgz" }
  # Neu entpacken, dann atomar austauschen; alter Stand bleibt bis zum Erfolg.
  # -KeepLiveApp: die laufende Web-App in den neuen Stand uebernehmen.
  $keepApp = if ($KeepLiveApp) { "test -f $RemoteDir/app/index.html`ncp -a $RemoteDir/app `$new/app" } else { '' }
  $keepMac = if ($keepDmg) { "cp -al $RemoteDir/downloads/$keepDmg `$new/downloads/$keepDmg" } else { '' }
  $remote = @"
set -e
df -h / | tail -1
new=$RemoteDir.new-$stamp
mkdir -p `$new
tar -xzf /tmp/areole-website-$stamp.tgz -C `$new
$keepApp
$keepMac
rm -f /tmp/areole-website-$stamp.tgz
find `$new -type d -exec chmod 755 {} +
find `$new -type f -exec chmod 644 {} +
test -f `$new/index.html && test -f `$new/app/index.html
if [ -d $RemoteDir ]; then mv $RemoteDir $RemoteDir.old-$stamp; fi
mv `$new $RemoteDir
rm -rf $RemoteDir.old-$stamp
echo "live: `$(du -sh $RemoteDir | cut -f1)"
"@
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($remote -replace "`r", '')))
  Invoke-Checked 'ssh' { ssh $Server "echo $b64 | base64 -d | bash" }
  Remove-Item -LiteralPath $tgz -Force
}

Step "Fertig: Areole $version"
Write-Host "    Seite:     https://areole.intsode.com/"
Write-Host "    Web-App:   https://areole.intsode.com/app/"
Write-Host "    Downloads: https://areole.intsode.com/downloads/$winName"
if ($portable) { Write-Host "               https://areole.intsode.com/downloads/$portable" }
Write-Host "               https://areole.intsode.com/downloads/$apkName"
foreach ($f in $linuxFiles) { Write-Host "               https://areole.intsode.com/downloads/$f" }
foreach ($f in @($macFiles) + @($keepDmg) | Where-Object { $_ }) { Write-Host "               https://areole.intsode.com/downloads/$f" }
