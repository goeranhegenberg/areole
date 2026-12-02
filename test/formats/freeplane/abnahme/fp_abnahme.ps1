# Startet Freeplane (portabel, JDK 22, eigener Nutzerordner) unsichtbar auf
# einem eigenen Desktop und lässt fp_roundtrip.groovy für jede .mm im Ordner
# laufen (Ergebnis: <name>_fp.mm/.json/.png/.log). Göran sieht nichts davon.
#   .\fp_abnahme.ps1 -Dir P:\tmp\fp\abnahme
param(
  [Parameter(Mandatory)] [string]$Dir,
  [string]$Freeplane = 'P:\programs\freeplane',
  [string]$UserDir = 'P:\programs\freeplane_user',
  [string]$Java = 'C:\Program Files\Java\jdk-22.0.2\bin\java.exe',
  [int]$Timeout = 300
)
$desk = Join-Path $PSScriptRoot 'hidden_desktop.ps1'
$files = Get-ChildItem $Dir -Filter *.mm | Where-Object { $_.Name -notlike '*_fp.mm' } |
  ForEach-Object { $_.FullName.Replace([char]92, [char]47) }
$env:FP_LIST = $files -join ';'
$script = Join-Path $PSScriptRoot 'fp_roundtrip.groovy'
$cmd = "`"$Java`" --add-exports=java.desktop/sun.awt.shell=ALL-UNNAMED -XX:+IgnoreUnrecognizedVMOptions " +
  "-Djava.security.manager=allow -Dorg.freeplane.userfpdir=$UserDir -jar freeplanelauncher.jar -R$script"
$fppid = & $desk -Start $cmd -Dir $Freeplane
$t0 = Get-Date
while (((Get-Date) - $t0).TotalSeconds -lt $Timeout) {
  Start-Sleep 2
  if (-not (Get-Process -Id $fppid -ErrorAction SilentlyContinue)) {
    "Freeplane fertig nach $([int]((Get-Date) - $t0).TotalSeconds) s"
    break
  }
  # Hinweise wie „mit FreeMind erzeugt" mit Enter bestätigen.
  $windows = (& $desk -List $fppid) -split "`n"
  if (@($windows | Where-Object { $_.Trim().EndsWith('| Freeplane') }).Count -gt 0) {
    & $desk -Key $fppid -Title '=Freeplane' | Out-Null
  }
}
if (Get-Process -Id $fppid -ErrorAction SilentlyContinue) {
  'TIMEOUT'
  & $desk -List $fppid
  & $desk -Shot $fppid -Out (Join-Path $Dir 'timeout.png') | Out-Null
  Stop-Process -Id $fppid -Force
}
Get-ChildItem $Dir -Filter *_fp.log | ForEach-Object { "$($_.Name): $(Get-Content $_.FullName -Raw)" }
