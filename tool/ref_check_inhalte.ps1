<#
.SYNOPSIS
  Referenz-Abnahme der Inhalte am Zweig (Notiz, Links, Anhang, Bild,
  Tags, Eigenschaften, Zeichenformat) – unsichtbar per COM.

.DESCRIPTION
  1. Erzeugt per `flutter test test/content/ref_check_inhalte_test.dart` eine
     Prüf-Map (Temp-Ordner) mit allen Inhalten.
  2. Öffnet sie unsichtbar in Referenz 17 und liest über das Objektmodell
     Notiztext, Links (auch Link auf Zweig), Anhänge, Bild, Tags,
     Eigenschaften zurück; zusätzlich wird geprüft, dass das eigene
     `Document.Xml` der Referenz die Daten enthält.
  Läuft das Referenzprogramm bereits (der Nutzer arbeitet damit), bricht das Skript ab.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\ref_check_inhalte.ps1
#>
param(
  [string]$OutDir,
  [string]$Flutter = 'P:\programs\flutter\bin\flutter.bat'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
$repo = Split-Path -Parent $PSScriptRoot
if (Get-RefProcess) {
  Write-Host 'Referenzprogramm läuft – Abnahme übersprungen (Instanz des Nutzers wird nie benutzt).'
  exit 2
}
if (-not $OutDir) {
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_ref_inhalte_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$env:AREOLE_REF_CHECK_DIR = $OutDir
Push-Location $repo
try {
  & $Flutter test test/content/ref_check_inhalte_test.dart | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
} finally {
  Pop-Location
  Remove-Item Env:\AREOLE_REF_CHECK_DIR -ErrorAction SilentlyContinue
}

$path = [string](Join-Path $OutDir 'inhalte_check.mmap')
$ids = Get-Content (Join-Path $OutDir 'inhalte_ids.txt')
$fail = New-Object System.Collections.Generic.List[string]
function Check([bool]$ok, [string]$what) {
  if ($ok) { Write-Host "  ok  $what" } else { $fail.Add($what); Write-Host "  FEHLER: $what" -ForegroundColor Red }
}

$app = New-Object -ComObject $RefProgId
$refPids = @(Get-RefProcess | ForEach-Object Id)
try {
  $app.Visible = $false
  Write-Host "Referenz $($app.Version): öffne $path"
  $doc = $app.AllDocuments.Open($path, '', $false)
  $byGuid = @{}
  foreach ($t in $doc.Range(2, $true)) { $byGuid[$t.Guid] = $t }
  $a = $byGuid[$ids[0]]; $b = $byGuid[$ids[1]]; $leaf = $byGuid[$ids[2]]
  Check ($null -ne $a -and $null -ne $b -and $null -ne $leaf) 'Zweige per OId gefunden'

  $notes = $a.Notes.Text
  Check ($notes -match 'Fett' -and $notes -match 'Zelt' -and $notes -match 'Eins') "Notiztext: $($notes -replace '\s+', ' ')"
  Check ($a.Hyperlinks.Count -ge 1) "Link auf Zweig vorhanden ($($a.Hyperlinks.Count))"
  Check ($b.Hyperlinks.Count -ge 1 -and $b.Hyperlinks.Item(1).Address -eq 'https://intsode.com') 'Web-Link'
  $labels = @(); foreach ($l in $b.TextLabels) { $labels += $l.Name }
  Check ($labels -contains 'Göran') "Tag: $($labels -join ', ')"
  Check ($leaf.Attachments.Count -eq 1 -and $leaf.Attachments.Item(1).FileName -eq 'liste.txt') 'Anhang liste.txt'
  Check ($null -ne $leaf.Image) 'Bild am Zweig'

  $xml = $doc.Xml
  Check ($xml -match "xpointer\(/descendant-or-self::ap:Topic\[@OId='") 'Link auf Zweig im Referenz-XML'
  Check ($xml -match '<table>') 'Unbekannte Tabelle in der Notiz erhalten'
  Check ($xml -match ('TopicTextAndImagePosition="' + $RefUrn + 'TextBottomImageTop"')) 'Bildlage oben'
  Check ($xml -match 'CustomPropertyName="Gewicht"') 'Eigenschaft Gewicht'
  Check ($xml -match '<ap:FontRange[^>]*Bold="true"') 'Zeichenformat (FontRange)'
  try { $doc.Close() } catch { }
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($doc)
} finally {
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
  [GC]::Collect(); [GC]::WaitForPendingFinalizers()
  for ($w = 0; $w -lt 20 -and @(Get-Process -Id $refPids -ErrorAction SilentlyContinue).Count -gt 0; $w++) { Start-Sleep -Milliseconds 500 }
  Get-Process -Id $refPids -ErrorAction SilentlyContinue | Stop-Process -Force
}

if ($fail.Count -gt 0) { Write-Host "$($fail.Count) Fehler." -ForegroundColor Red; exit 1 }
Write-Host 'Referenz-Abnahme Inhalte: alles ok.' -ForegroundColor Green
