<#
.SYNOPSIS
  Gegenprobe der Aufgaben-Hervorhebung (grün erledigt, rosa überfällig) mit
  Referenz 17 - unsichtbar per COM (Muster: tool/ref_planning_check.ps1).

.DESCRIPTION
  1. Erzeugt per `flutter test test/planning/task_highlight_test.dart` in
     einem Temp-Ordner (nie Originale) vier von Areole geschriebene Maps:
       areole_neu.mmap          - neue Map, ein erledigter Zweig ohne Füllfarbe
       areole_umgeschaltet.mmap - Packliste: Hut auf 100 %, Socken (mit von der
                                  Referenz gespeichertem Grün) zurück auf 0 %
       areole_farben.mmap       - eigene Farbe für erledigt, überfällig aus
       areole_aus.mmap          - nur aufgerollte Zweige, alte Farben entfernt
  2. Öffnet sie unsichtbar in der Referenz und vergleicht die Füllfarben, die
     die Referenz daraus berechnet, mit dem, was Areole zeichnet.
  3. Speichert jede Map unter `ref_<name>` (Runde Areole → Referenz → Areole).
  Läuft das Referenzprogramm bereits, wird 2/3 übersprungen; beendet wird nur
  die selbst gestartete Instanz. Schritt 1 braucht den Heavy-Lock
  (P:\tmp\areole-heavy.lock), deshalb lässt er sich mit -SkipGenerate trennen.
#>
param(
  [string]$OutDir,
  [switch]$SkipGenerate,
  [string]$Flutter = 'P:\programs\flutter\bin\flutter.bat'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
$repo = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) {
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_highlight_check_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
$failures = New-Object System.Collections.Generic.List[string]

if (-not $SkipGenerate) {
  Write-Host "1) Erzeuge Prüfdateien in $OutDir"
  $env:AREOLE_HIGHLIGHT_CHECK_DIR = $OutDir
  Push-Location $repo
  try {
    & $Flutter test test/planning/task_highlight_test.dart --plain-name 'COM-Gegenprobe' | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
  } finally {
    Pop-Location
    Remove-Item Env:\AREOLE_HIGHLIGHT_CHECK_DIR -ErrorAction SilentlyContinue
  }
}

# Erwartete Füllung je Zweig (auto = automatische Füllung der Ebene).
$expected = [ordered]@{
  'areole_neu.mmap'          = @{ 'Erledigt' = 'ffabe595' }
  'areole_umgeschaltet.mmap' = @{ 'Hut' = 'ffabe595'; 'Socken' = 'auto'; 'Duschgel' = 'auto'; 'Ausweis' = 'ffff9999'; 'Visum' = 'ffffcccc'; 'Hülle' = 'ffabe595' }
  'areole_farben.mmap'       = @{ 'Socken' = 'ff99ccff'; 'Visum' = 'auto'; 'Duschgel' = 'ffabe595' }
  'areole_aus.mmap'          = @{ 'Socken' = 'auto'; 'Visum' = 'auto'; 'Hut' = 'auto' }
}

Write-Host '2) Referenz 17 (COM, unsichtbar)'
if (@(Get-RefProcess).Count -gt 0) {
  Write-Warning 'Das Referenzprogramm ist geöffnet - COM-Prüfung übersprungen (Instanz des Nutzers nicht anfassen).'
  exit 2
}
$app = New-Object -ComObject $RefProgId
$refPids = @(Get-RefProcess | ForEach-Object Id)
function Hex($c) { if ($c.IsAutomatic) { 'auto' } else { '{0:x8}' -f $c.Value } }
try {
  $app.Visible = $false
  Write-Host "  Referenz $($app.Version)"
  foreach ($file in $expected.Keys) {
    $doc = $null
    try {
      $doc = $app.AllDocuments.Open([string](Join-Path $OutDir $file), '', $false)
      $got = @{}
      foreach ($t in $doc.Range(2, $true)) { $got[$t.Text] = Hex $t.FillColor }
      $bad = @(foreach ($e in $expected[$file].GetEnumerator()) {
        if ($got[$e.Key] -ne $e.Value) { "$($e.Key)=$($got[$e.Key]) statt $($e.Value)" }
      })
      $ptm = [regex]::Match($doc.Xml, '<ap:OneTopic><ap:Topic[^>]*>(?:<[^>]*>)*?(<cor:Custom[^>]*PTMAddin"[^>]*/>)').Groups[1].Value
      if ($bad.Count -gt 0) { $failures.Add("${file}: $($bad -join ', ')"); Write-Host "  FEHLER $file`: $($bad -join ', ')" -ForegroundColor Red }
      else { Write-Host "  ok  $file ($(@($expected[$file].Keys) -join ', '))" }
      Write-Host "      $ptm"
      $doc.SaveAs([string](Join-Path $OutDir ('ref_' + $file)))
    } catch {
      $failures.Add("${file}: $($_.Exception.Message)")
      Write-Host "  FEHLER $file`: $($_.Exception.Message)" -ForegroundColor Red
    } finally {
      if ($null -ne $doc) {
        try { $doc.Close() } catch { }
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($doc)
      }
    }
  }
} finally {
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
  [GC]::Collect(); [GC]::WaitForPendingFinalizers()
  for ($w = 0; $w -lt 20 -and @(Get-Process -Id $refPids -ErrorAction SilentlyContinue).Count -gt 0; $w++) { Start-Sleep -Milliseconds 500 }
  Get-Process -Id $refPids -ErrorAction SilentlyContinue | Stop-Process -Force
}

Write-Host ''
if ($failures.Count -eq 0) {
  Write-Host "Prüfung bestanden: $($expected.Count) Dateien in $OutDir" -ForegroundColor Green
  exit 0
}
Write-Host "Prüfung mit $($failures.Count) Fehler(n) - Dateien in $OutDir" -ForegroundColor Red
exit 1
