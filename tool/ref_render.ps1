<#
.SYNOPSIS
  Rendert .mmap/.mmat-Dateien mit Referenz 17 als PNG (Referenzbilder für
  den Optik-Vergleich) - unsichtbar per COM.

.DESCRIPTION
  Kopiert jede Datei in einen Temp-Ordner (Originale werden nie geöffnet),
  öffnet die Kopie unsichtbar im Referenzprogramm (`AllDocuments.Open`) und
  exportiert die ganze Map mit `Document.GraphicExport.ExportZoomed` als PNG.
  Läuft das Referenzprogramm schon (der Nutzer arbeitet damit), bricht das Skript ab -
  eine fremde Instanz wird nie benutzt. Am Ende wird nur die selbst gestartete
  Instanz beendet.

.PARAMETER Files
  Pfade der Maps (werden vorher kopiert).
.PARAMETER OutDir
  Zielordner der PNGs (Name = Dateiname ohne Endung + `.png`).
.PARAMETER Zoom
  Zoomfaktor des Exports (1 = 100 %).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\ref_render.ps1 -OutDir build\ref_render -Zoom 2 -Files test\fixtures\packlisten\2023_Winterzelten.mmap
#>
param(
  [Parameter(Mandatory = $true)][string[]]$Files,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [double]$Zoom = 2.0
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
if (@(Get-RefProcess).Count -gt 0) {
  Write-Warning 'Referenzprogramm läuft bereits - Rendern übersprungen (fremde Instanz wird nie benutzt).'
  exit 2
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
$work = Join-Path ([IO.Path]::GetTempPath()) ('areole_ref_render_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Force -Path $work | Out-Null

$app = New-Object -ComObject $RefProgId
$refPids = @(Get-RefProcess | ForEach-Object Id)
try {
  $app.Visible = $false
  foreach ($f in $Files) {
    $src = (Resolve-Path $f).Path
    $name = [IO.Path]::GetFileNameWithoutExtension($src)
    $copy = Join-Path $work ([IO.Path]::GetFileName($src))
    Copy-Item -LiteralPath $src -Destination $copy
    $png = Join-Path $OutDir ($name + '.png')
    $doc = $null
    try {
      # [string]: sonst geht ein PSObject als IDispatch an das Referenzprogramm (hängt).
      $doc = $app.AllDocuments.Open([string]$copy, '', $false)
      # 3 = mmGraphicTypePng
      $doc.GraphicExport.ExportZoomed([string]$png, 3, [single]$Zoom, $true, 20000, 20000)
      Write-Host ("  ok  {0}" -f $png)
    } catch {
      Write-Host ("  FEHLER {0}: {1}" -f $name, $_.Exception.Message) -ForegroundColor Red
    } finally {
      if ($null -ne $doc) {
        try { if ($doc.IsModified) { $doc.Save() } } catch { }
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
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
