<#
.SYNOPSIS
  Baut Areole fuer Linux auf dem Build-Server (nur Docker) und holt die Pakete.

.DESCRIPTION
  Ohne Linux-PC: der Quellstand (Arbeitskopie inkl. neuer, nicht ignorierter
  Dateien) geht per "git archive | ssh tar -x" nach <RemoteDir>/src, gebaut
  wird im Container areole-linux-build:<Flutter> (tool/linux/Dockerfile):
    1. flutter build linux --release, .deb + .tar.gz (tool/linux/package.sh)
    2. optional flutter test unter Linux                       (-Test)
    3. Starttest auf frischem ubuntu:24.04 mit Screenshots     (-Smoke)
    4. optional Snap (snapcraft --destructive-mode, snapd im Container) (-Snap)
  Ergebnis lokal unter build\linux\packages (Pakete) und build\linux\smoke
  (Screenshots, Protokolle). Auf dem Server-Host wird nichts installiert.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\linux\build_linux.ps1 -Test -Smoke -Snap
  powershell -ExecutionPolicy Bypass -File tool\linux\build_linux.ps1 -Clean   # Caches/Container weg
#>
[CmdletBinding()]
param(
  [switch]$Test,
  [switch]$Smoke,
  [switch]$Snap,
  [switch]$SkipBuild,
  [switch]$Clean,
  # Build-Server fuer ssh (user@host); Standard aus $env:AREOLE_SERVER (steht nicht im Repo).
  [string]$Server = $env:AREOLE_SERVER,
  [string]$RemoteDir = '/home/projects/areole-build',
  [string]$Flutter = '3.47.2'
)
$ErrorActionPreference = 'Stop'
if (-not $Server) {
  throw 'Server fehlt: -Server user@host angeben oder $env:AREOLE_SERVER setzen (siehe CLAUDE.local.md).'
}
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$image = "areole-linux-build:$Flutter"
$local = Join-Path $repo 'build\linux'

function Step([string]$text) { Write-Host "==> $text" -ForegroundColor Cyan }
function Remote([string]$what, [string]$script) {
  # Skript als base64 uebergeben (keine Quoting-Fallen zwischen PowerShell und ssh).
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($script -replace "`r", '')))
  ssh $Server "echo $b64 | base64 -d | bash"
  if ($LASTEXITCODE -ne 0) { throw "$what ist auf dem Server fehlgeschlagen (Exit $LASTEXITCODE). Protokoll unter ${Server}:$RemoteDir pruefen." }
}

if ($Clean) {
  Step 'Aufraeumen: Quellstand, Snap-Container, Pub-Cache, Build-Image bleiben'
  Remote 'Aufraeumen' @"
set -e
docker rm -f areole-snap areole-smoke areole-linux-build areole-linux-test 2>/dev/null || true
docker volume rm areole-pub-cache areole-snapd 2>/dev/null || true
rm -rf $RemoteDir/src $RemoteDir/snapsrc $RemoteDir/smoke $RemoteDir/storeshots $RemoteDir/*.log
docker builder prune -f --filter label=areole >/dev/null 2>&1 || true
df -h / | tail -1
"@
  return
}

Step "Platz auf dem Server"
Remote 'df' "df -h / | tail -1; avail=`$(df --output=avail -BG / | tail -1 | tr -dc 0-9); [ `$avail -ge 20 ] || { echo 'Weniger als 20 GB frei - abgebrochen.'; exit 1; }"

Step "Quellstand hochladen (git archive)"
$tmpIndex = Join-Path $env:TEMP "areole_linux_index_$PID"
$gitDir = (git -C $repo rev-parse --absolute-git-dir).Trim()
Copy-Item (Join-Path $gitDir 'index') $tmpIndex -Force
try {
  $env:GIT_INDEX_FILE = $tmpIndex
  git -C $repo -c core.safecrlf=false add -A | Out-Null
  $tree = (git -C $repo write-tree).Trim()
} finally { Remove-Item Env:GIT_INDEX_FILE; Remove-Item $tmpIndex -Force -ErrorAction SilentlyContinue }
$tar = Join-Path $env:TEMP "areole_linux_src_$PID.tar"
git -C $repo -c core.autocrlf=false archive --format=tar -o $tar $tree
if ($LASTEXITCODE -ne 0) { throw 'git archive fehlgeschlagen.' }
scp -q $tar "${Server}:/tmp/areole_linux_src.tar"
Remove-Item $tar -Force
Remote 'Entpacken' @"
set -e
mkdir -p $RemoteDir
keep=$RemoteDir/src/build
rm -rf $RemoteDir/src.new && mkdir -p $RemoteDir/src.new
tar -xf /tmp/areole_linux_src.tar -C $RemoteDir/src.new && rm -f /tmp/areole_linux_src.tar
# Build-Ordner behalten (inkrementell), Rest ersetzen.
if [ -d `$keep ]; then mv `$keep $RemoteDir/src.new/build; fi
rm -rf $RemoteDir/src && mv $RemoteDir/src.new $RemoteDir/src
docker image inspect $image >/dev/null 2>&1 || docker build -t $image --build-arg FLUTTER_VERSION=$Flutter $RemoteDir/src/tool/linux
"@

$run = "docker run --rm -v $RemoteDir/src:/src -v areole-pub-cache:/root/.pub-cache -w /src $image"
if (-not $SkipBuild) {
  Step 'Linux-Release bauen und packen (.deb, .tar.gz)'
  Remote 'Build' "set -o pipefail; $run bash tool/linux/package.sh all /src/build/linux/packages 2>&1 | tee $RemoteDir/build.log | grep -E '^(deb|tar.gz):|FEHLER|error|[EW]: '"
}
if ($Test) {
  Step 'flutter test unter Linux'
  # git-Index im Container: der Waechtertest liest die Dateiliste per git ls-files.
  Remote 'flutter test' "$run bash -c 'git init -q . && git add -A && flutter test --concurrency=4 -r expanded > /src/build/test_linux.log 2>&1; echo EXIT `$? >> /src/build/test_linux.log'; tail -2 $RemoteDir/src/build/test_linux.log"
}
if ($Smoke) {
  Step 'Starttest auf frischem Ubuntu 24.04 (Xvfb, Screenshots)'
  Remote 'Starttest' @"
rm -rf $RemoteDir/smoke && mkdir -p $RemoteDir/smoke
deb=`$(ls -t $RemoteDir/src/build/linux/packages/areole_*_amd64.deb | head -1)
timeout 900 docker run --rm --name areole-smoke -v $RemoteDir/src/build/linux/packages:/pkg:ro -v $RemoteDir/smoke:/out -v $RemoteDir/src:/src:ro ubuntu:24.04 bash /src/tool/linux/smoke_test.sh /pkg/`$(basename `$deb) >/dev/null 2>&1
grep '^==' $RemoteDir/smoke/smoke.log
"@
}
if ($Snap) {
  Step 'Snap bauen (snapd im Container, snapcraft --destructive-mode)'
  Remote 'Snap' "bash $RemoteDir/src/tool/linux/snap_build.sh $RemoteDir $image"
}

Step 'Pakete holen'
New-Item -ItemType Directory -Force -Path (Join-Path $local 'packages'), (Join-Path $local 'smoke') | Out-Null
# Alte Staende lokal entfernen (der Server haelt nur die aktuelle Version).
Get-ChildItem (Join-Path $local 'packages') -File | Remove-Item -Force
if ($Smoke) { Get-ChildItem (Join-Path $local 'smoke') -File | Remove-Item -Force }
scp -q "${Server}:$RemoteDir/src/build/linux/packages/*" (Join-Path $local 'packages')
if ($Smoke) { scp -q "${Server}:$RemoteDir/smoke/*" (Join-Path $local 'smoke') }
if ($Test) { scp -q "${Server}:$RemoteDir/src/build/test_linux.log" $local }
Get-ChildItem (Join-Path $local 'packages') | ForEach-Object { '{0,-40} {1,8:N1} MB' -f $_.Name, ($_.Length / 1MB) }
