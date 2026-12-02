<#
.SYNOPSIS
  Baut den Windows-Installer build\installer\Areole-Setup-<version>.exe (Inno Setup).

.DESCRIPTION
  1. flutter build windows --release (unter der Build-Sperre P:\tmp\areole-heavy.lock),
     mit -SkipBuild wird der vorhandene Release-Build genommen
  2. VC++-Laufzeit (msvcp140, vcruntime140, vcruntime140_1) aus der Visual-Studio-
     Installation suchen (tool\installer\vc_runtime.ps1) und die Abhaengigkeiten
     aller DLLs per dumpbin pruefen
  3. ISCC.exe tool\installer\areole.iss (Version aus pubspec.yaml)

  Inno Setup laeuft portabel aus P:\programs\innosetup (einmalig:
  innosetup-6.7.x.exe /PORTABLE=1 /CURRENTUSER /DIR=P:\programs\innosetup, siehe CLAUDE.md Abschnitt 6).
  Mit -TestRoot entsteht eine Testfassung (eigene AppId, eigener Mutex,
  Registry unter HKCU\Software\AreoleInstallerTestInno), die nichts an der
  echten Installation aendert.

  Gibt den Pfad der fertigen Setup-Datei aus.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1
  powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1 -SkipBuild
  powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1 -SkipBuild -TestRoot $env:TEMP\areole_test -OutputDir $env:TEMP\areole_test\out
#>
[CmdletBinding()]
param(
  # Vorhandenen Release-Build nehmen (kein flutter build).
  [switch]$SkipBuild,
  # Release-Ordner (Standard build\windows\x64\runner\Release).
  [string]$ReleaseDir = '',
  # Ausgabeordner (Standard build\installer).
  [string]$OutputDir = '',
  # Testfassung mit umgelenkten Zielen unter diesem Ordner.
  [string]$TestRoot = '',
  # Inno-Setup-Compiler.
  [string]$Iscc = 'P:\programs\innosetup\ISCC.exe',
  [string]$Flutter = 'P:\programs\flutter\bin\flutter.bat',
  [string]$HeavyLock = 'P:\tmp\areole-heavy.lock'
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'installer\vc_runtime.ps1')
if (-not $ReleaseDir) { $ReleaseDir = Join-Path $repo 'build\windows\x64\runner\Release' }
if (-not $OutputDir) { $OutputDir = Join-Path $repo 'build\installer' }

function Step([string]$text) { Write-Host "==> $text" -ForegroundColor Cyan }

if (-not (Test-Path $Iscc)) {
  throw "Inno Setup nicht gefunden: $Iscc. Einmalig portabel bereitstellen: innosetup-6.7.x.exe von jrsoftware.org laden und mit /PORTABLE=1 /CURRENTUSER /DIR=P:\programs\innosetup ausfuehren (CLAUDE.md Abschnitt 6), oder -Iscc <pfad> angeben."
}

# Version aus pubspec.yaml (version: 1.2.3+4 -> 1.2.3)
$line = Get-Content (Join-Path $repo 'pubspec.yaml') | Where-Object { $_ -match '^version:\s*([0-9.]+)' } | Select-Object -First 1
if (-not ($line -match '^version:\s*([0-9.]+)')) { throw 'Keine Version in pubspec.yaml gefunden (Zeile "version: 1.2.3+4").' }
$version = $Matches[1]

# ------------------------------------------------------------ 1. Release-Build
if (-not $SkipBuild) {
  Step 'Release bauen (flutter build windows --release)'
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
    Set-Content -Path (Join-Path $HeavyLock 'owner') -Value "build_installer $(Get-Date -Format s)"
    Push-Location $repo
    & $Flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw "flutter build windows ist fehlgeschlagen (Exit $LASTEXITCODE). Ausgabe oben pruefen, dann erneut starten." }
  } finally {
    Pop-Location
    Remove-Item -LiteralPath $HeavyLock -Recurse -Force -ErrorAction SilentlyContinue
  }
}
if (-not (Test-Path (Join-Path $ReleaseDir 'areole.exe'))) {
  throw "Kein Release-Build unter $ReleaseDir. Ohne -SkipBuild starten oder 'flutter build windows --release' ausfuehren."
}

# ------------------------------------------------------------ 2. VC++-Laufzeit
$vcDir = Find-VcRuntimeDir
Step "VC++-Laufzeit aus $vcDir"
foreach ($dll in $VcRuntimeDlls) {
  Write-Host ("    {0,-20} {1}" -f $dll, (Get-Item (Join-Path $vcDir $dll)).VersionInfo.FileVersion)
}
$missing = Test-AreoleDependencies $ReleaseDir @($vcDir)
if ($missing) { throw "Fehlende Abhaengigkeiten (weder neben areole.exe noch Teil von Windows):`n  $($missing -join "`n  ")" }

# ------------------------------------------------------------ 3. Inno Setup
Step "Installer kompilieren (Areole $version$(if ($TestRoot) { ', Testfassung' }))"
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$isccArgs = @('/Qp', "/DAppVersion=$version", "/DVcDir=$vcDir", "/DReleaseDir=$ReleaseDir", "/DOutputDir=$OutputDir")
if ($TestRoot) { $isccArgs += "/DTestRoot=$TestRoot" }
$isccArgs += (Join-Path $PSScriptRoot 'installer\areole.iss')
& $Iscc @isccArgs
if ($LASTEXITCODE -ne 0) { throw "ISCC ist fehlgeschlagen (Exit $LASTEXITCODE). Fehlermeldung oben (Zeile in areole.iss) pruefen." }
$name = if ($TestRoot) { "Areole-Setup-$version-test.exe" } else { "Areole-Setup-$version.exe" }
$setup = Join-Path $OutputDir $name
if (-not (Test-Path $setup)) { throw "ISCC meldet Erfolg, aber $setup fehlt." }
$sig = (Get-AuthenticodeSignature $setup).Status
Write-Host ("    {0}  {1:N1} MB  Signatur: {2}" -f $setup, ((Get-Item $setup).Length / 1MB), $sig)
Write-Output $setup
