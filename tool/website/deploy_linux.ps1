# Teil von deploy_website.ps1 -LinuxOnly (per Punkt-Aufruf geladen; nutzt
# $Server, $RemoteDir, $version, $linuxPkgs, $linuxFiles, $SkipUpload und die
# Funktionen Step/Invoke-Checked). Danach laeuft dort der Weg von -SiteOnly:
# die Seite wird neu gebaut, Web-App und Downloads bleiben auf dem Server.
#
# Laedt NUR die Linux-Pakete nach <RemoteDir>/downloads. Dort wird nichts
# geloescht; vorher/nachher wird geprueft, dass alle Downloads noch da sind.

if (-not $linuxFiles) {
  throw "Keine Linux-Pakete fuer Version $version unter $linuxPkgs. Erst: powershell -ExecutionPolicy Bypass -File tool\linux\build_linux.ps1"
}

function Get-RemoteDownloads {
  $list = ssh $Server "cd $RemoteDir/downloads && ls -1"
  if ($LASTEXITCODE -ne 0) { throw "Downloads auf dem Server nicht lesbar ($RemoteDir/downloads)." }
  return @($list | Where-Object { $_ })
}

Step 'Vorhandene Downloads auf dem Server'
$linuxBefore = Get-RemoteDownloads
$linuxBefore | ForEach-Object { Write-Host "    $_" }

if ($SkipUpload) {
  Write-Host "    -SkipUpload: Linux-Pakete nicht hochgeladen ($($linuxFiles -join ', '))"
} else {
  Step "Linux-Pakete hochladen: $($linuxFiles -join ', ')"
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $tmp = "/tmp/areole-linux-$stamp"
  Invoke-Checked 'ssh mkdir' { ssh $Server "mkdir -p $tmp" }
  foreach ($f in $linuxFiles) { Invoke-Checked "scp $f" { scp -q (Join-Path $linuxPkgs $f) "${Server}:$tmp/" } }
  # Nur hinzufuegen/ersetzen (erst unter Hilfsnamen, dann umbenennen).
  $remote = @"
set -e
cd $RemoteDir/downloads
for f in $($linuxFiles -join ' '); do install -m 644 $tmp/`$f .`$f.neu && mv .`$f.neu `$f; done
rm -rf $tmp
"@
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($remote -replace "`r", '')))
  Invoke-Checked 'ssh' { ssh $Server "echo $b64 | base64 -d | bash" }
  $after = Get-RemoteDownloads
  $missing = @($linuxBefore + $linuxFiles) | Where-Object { $_ -notin $after }
  if ($missing) { throw "Nach dem Upload fehlen Downloads: $($missing -join ', ')." }
}
