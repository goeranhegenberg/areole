<#
  Gegenprobe der Office-Exporte mit installiertem Office (nur zum Prüfen,
  Areole selbst braucht kein Office):
  - .pptx: unsichtbar in PowerPoint öffnen, Folien zählen, jede Folie als PNG
  - .xlsx: unsichtbar in Excel öffnen, Zellwerte/-typen der ersten Zeilen
    ausgeben, als PDF speichern (zum Ansehen)
  - .emf : mit System.Drawing als PNG rendern
  Gearbeitet wird nur mit Temp-Kopien. Läuft PowerPoint/Excel schon (der
  Nutzer arbeitet damit), wird die Prüfung übersprungen.

  Aufruf:  powershell -File tool\office_check.ps1 [-In build\office_test] [-Out build\office_check]
#>
param(
  [string]$In = 'build\office_test',
  [string]$Out = 'build\office_check'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$inDir = Join-Path $root $In
$outDir = Join-Path $root $Out
New-Item -ItemType Directory -Force $outDir | Out-Null
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('areole_office_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $tmp | Out-Null

function Busy([string]$name) { @(Get-Process $name -ErrorAction SilentlyContinue).Count -gt 0 }

# ---------------------------------------------------------------- PowerPoint
$pptx = @(Get-ChildItem $inDir -Filter *.pptx -ErrorAction SilentlyContinue)
if ($pptx.Count -gt 0) {
  if (Busy 'POWERPNT') { Write-Output 'PowerPoint läuft schon - übersprungen.' }
  else {
    $app = New-Object -ComObject PowerPoint.Application
    try {
      foreach ($f in $pptx) {
        $copy = Join-Path $tmp $f.Name
        Copy-Item $f.FullName $copy
        # ReadOnly, Untitled, WithWindow = msoFalse (kein Fenster)
        $pres = $app.Presentations.Open([string]$copy, -1, 0, 0)
        $n = $pres.Slides.Count
        $base = [IO.Path]::GetFileNameWithoutExtension($f.Name)
        for ($i = 1; $i -le $n; $i++) {
          $png = Join-Path $outDir ('{0}_folie{1:D2}.png' -f $base, $i)
          $pres.Slides.Item($i).Export([string]$png, 'PNG', 1600, 900)
        }
        $notes = 0
        foreach ($s in $pres.Slides) {
          if (-not $s.HasNotesPage) { continue }
          foreach ($sh in $s.NotesPage.Shapes) {
            # ppPlaceholderBody = 2: der Notiztext
            if ($sh.Type -eq 14 -and $sh.PlaceholderFormat.Type -eq 2 -and $sh.TextFrame.TextRange.Text.Trim().Length -gt 0) { $notes++ }
          }
        }
        Write-Output ("PPTX {0}: {1} Folien, {2} mit Sprechernotizen" -f $f.Name, $n, $notes)
        $pres.Close()
      }
    } finally {
      $app.Quit()
      [Runtime.InteropServices.Marshal]::ReleaseComObject($app) | Out-Null
    }
  }
}

# ---------------------------------------------------------------- Excel
$xlsx = @(Get-ChildItem $inDir -Filter *.xlsx -ErrorAction SilentlyContinue)
if ($xlsx.Count -gt 0) {
  if (Busy 'EXCEL') { Write-Output 'Excel läuft schon - übersprungen.' }
  else {
    $xl = New-Object -ComObject Excel.Application
    $xl.Visible = $false
    $xl.DisplayAlerts = $false
    try {
      foreach ($f in $xlsx) {
        $copy = Join-Path $tmp $f.Name
        Copy-Item $f.FullName $copy
        $wb = $xl.Workbooks.Open([string]$copy, 0, $true)
        $ws = $wb.Worksheets.Item(1)
        $used = $ws.UsedRange
        Write-Output ("XLSX {0}: Blatt '{1}', {2} Zeilen x {3} Spalten" -f $f.Name, $ws.Name, $used.Rows.Count, $used.Columns.Count)
        $cols = [Math]::Min($used.Columns.Count, 14)
        for ($r = 1; $r -le [Math]::Min(6, $used.Rows.Count); $r++) {
          $cells = @()
          for ($c = 1; $c -le $cols; $c++) {
            $cell = $ws.Cells.Item($r, $c)
            $v = $cell.Value2
            if ($null -eq $v) { continue }
            $cells += ('{0}={1}[{2}|{3}]' -f $cell.Address(0, 0), $cell.Text, $v.GetType().Name, $cell.NumberFormat)
          }
          Write-Output ('  ' + ($cells -join '  '))
        }
        $pdf = Join-Path $outDir ([IO.Path]::GetFileNameWithoutExtension($f.Name) + '_excel.pdf')
        $ws.PageSetup.Zoom = $false
        $ws.PageSetup.FitToPagesWide = 1
        $ws.PageSetup.FitToPagesTall = $false
        $wb.ExportAsFixedFormat(0, [string]$pdf)
        $wb.Close($false)
      }
    } finally {
      $xl.Quit()
      [Runtime.InteropServices.Marshal]::ReleaseComObject($xl) | Out-Null
    }
  }
}

# ---------------------------------------------------------------- EMF
Add-Type -AssemblyName System.Drawing
foreach ($f in @(Get-ChildItem $inDir -Filter *.emf -ErrorAction SilentlyContinue)) {
  $mf = New-Object Drawing.Imaging.Metafile($f.FullName)
  $h = $mf.GetMetafileHeader()
  $w = [int]$mf.Width; $hgt = [int]$mf.Height
  $bmp = New-Object Drawing.Bitmap($w, $hgt)
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.Clear([Drawing.Color]::White)
  $g.DrawImage($mf, 0, 0, $w, $hgt)
  $png = Join-Path $outDir ([IO.Path]::GetFileNameWithoutExtension($f.Name) + '_emf.png')
  $bmp.Save($png, [Drawing.Imaging.ImageFormat]::Png)
  Write-Output ("EMF {0}: {1} x {2} px, EMF+={3}" -f $f.Name, $w, $hgt, $h.IsEmfPlus())
  $g.Dispose(); $bmp.Dispose(); $mf.Dispose()
}

Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
