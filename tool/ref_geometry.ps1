<#
.SYNOPSIS
  Gibt die Geometrie aller Zweige einer Map aus, wie Referenz 17 sie
  berechnet (COM `Topic.GetBoundingRect`, mm relativ zur Mitte des
  Hauptthemas: oben, links, Breite, Höhe) - Grundlage für die Maße im Layout.

.DESCRIPTION
  Kopiert die Datei in einen Temp-Ordner (das Original wird nie geöffnet),
  öffnet die Kopie unsichtbar und beendet am Ende nur die selbst gestartete
  Instanz. Läuft das Referenzprogramm schon, bricht das Skript ab.
  Freie Anmerkungen zusätzlich mit `GetOffset` und `Snapped` (angedockt).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\ref_geometry.ps1 -File test\fixtures\packlisten\2023_Winterzelten.mmap -Depth 3
#>
param(
  [Parameter(Mandatory = $true)][string]$File,
  [int]$Depth = 3,
  [int]$MinTextLength = 0
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
if (Get-RefProcess.Count -gt 0) {
  Write-Warning 'Referenzprogramm läuft bereits - abgebrochen (fremde Instanz wird nie benutzt).'
  exit 2
}
$work = Join-Path ([IO.Path]::GetTempPath()) ('areole_ref_geo_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Force -Path $work | Out-Null
$copy = Join-Path $work 'map.mmap'
Copy-Item -LiteralPath (Resolve-Path -LiteralPath $File).Path -Destination $copy
$app = New-Object -ComObject $RefProgId
$refPids = @(Get-RefProcess | ForEach-Object Id)

function Get-Box($t) {
  $top = [single]0; $left = [single]0; $w = [single]0; $h = [single]0
  $t.GetBoundingRect([ref]$top, [ref]$left, [ref]$w, [ref]$h)
  '{0,8:N2} {1,8:N2} {2,8:N2} {3,8:N2}' -f $top, $left, $w, $h
}
function Show-Topic($t, $level) {
  if ($t.Text.Length -ge $MinTextLength) {
    '{0}{1,-40} {2}' -f ('  ' * $level), $t.Text, (Get-Box $t)
  }
  foreach ($c in $t.UnfilteredCalloutTopics) {
    '{0}[Anmerkung] {1,-30} {2}' -f ('  ' * ($level + 1)), $c.Text, (Get-Box $c)
  }
  if ($level -lt $Depth) {
    foreach ($s in $t.UnfilteredSubTopics) { Show-Topic $s ($level + 1) }
  }
}

try {
  $app.Visible = $false
  # [string]: sonst geht ein PSObject als IDispatch an das Referenzprogramm (hängt).
  $doc = $app.AllDocuments.Open([string]$copy, '', $false)
  '{0,-42} {1,8} {2,8} {3,8} {4,8}' -f 'Zweig (mm ab Mitte Hauptthema)', 'oben', 'links', 'Breite', 'Höhe'
  Show-Topic $doc.CentralTopic 0
  foreach ($f in $doc.AllFloatingTopics) {
    $x = [single]0; $y = [single]0; $f.GetOffset([ref]$x, [ref]$y)
    '[frei] {0,-34} {1}  Offset=({2:N2}, {3:N2}) angedockt={4}' -f $f.Text, (Get-Box $f), $x, $y, $f.Snapped
  }
  $doc.Close()
} finally {
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
  [GC]::Collect(); [GC]::WaitForPendingFinalizers()
  for ($w = 0; $w -lt 20 -and @(Get-Process -Id $refPids -ErrorAction SilentlyContinue).Count -gt 0; $w++) { Start-Sleep -Milliseconds 500 }
  Get-Process -Id $refPids -ErrorAction SilentlyContinue | Stop-Process -Force
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
