<#
.SYNOPSIS
  Ende-zu-Ende-Test des MCP-Servers mit Claude Code (claude -p).

.DESCRIPTION
  Legt einen Temp-Ordner mit einer KOPIE einer erzeugten Beispiel-Map an und
  registriert den Server nur über eine eigene --mcp-config-Datei mit
  --strict-mcp-config und --no-session-persistence. Die globale Claude-
  Konfiguration (~/.claude.json, ~/.claude/) wird nicht verändert.

  1. stdio:  areole-mcp.exe (Konsolen-Modus) – Map öffnen, Zweige anlegen,
             abhaken, speichern; danach prüft der Test die Datei selbst.
  2. HTTP:   areole-mcp.exe --http auf einem freien Port mit Token (wie der
             eingebaute Server der App) – Map lesen, Zweig suchen.

.PARAMETER Exe
  Pfad zu areole-mcp.exe (Standard: Release-Build des Repos).
#>
param(
  [string]$Exe = '',
  [string]$Model = ''
)
$ErrorActionPreference = 'Stop'
# Meldungen der Programme auf stderr sind keine Fehler.
$PSNativeCommandUseErrorActionPreference = $false
$repo = Split-Path -Parent $PSScriptRoot
if (-not $Exe) { $Exe = Join-Path $repo 'build\windows\x64\runner\Release\areole-mcp.exe' }
if (-not (Test-Path $Exe)) { throw "areole-mcp.exe fehlt: $Exe (erst flutter build windows)." }

$work = Join-Path ([IO.Path]::GetTempPath()) ("areole_mcp_e2e_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force $work | Out-Null
$map = Join-Path $work 'radtour_ostsee.mmap'
Copy-Item (Join-Path $repo 'test\fixtures\beispiele\radtour_ostsee.mmap') $map
$data = Join-Path $work 'data'
Write-Host "Arbeitsordner: $work"

function Invoke-Claude([string]$config, [string]$prompt) {
  $cargs = @('-p', '--mcp-config', $config, '--strict-mcp-config',
    '--no-session-persistence', '--allowedTools', 'mcp__areole__*',
    '--output-format', 'json')
  if ($Model) { $cargs += @('--model', $Model) }
  Push-Location $work
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  # Prompt über stdin (UTF-8): Anführungszeichen in Argumenten verstümmelt PowerShell 5.1.
  try { $out = $prompt | & claude @cargs 2>$null | Out-String } finally { Pop-Location; $ErrorActionPreference = $old }
  try { return ($out | ConvertFrom-Json) } catch { throw "Keine JSON-Antwort von claude: $out" }
}

function Write-Utf8([string]$path, [string]$text) {
  [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($false)))
}

$OutputEncoding = New-Object Text.UTF8Encoding($false)
$results = @()

# ------------------------------------------------------------ 1. stdio
$cfgStdio = Join-Path $work 'mcp_stdio.json'
Write-Utf8 $cfgStdio (@{ mcpServers = @{ areole = @{ command = $Exe; args = @('--data-dir', $data) } } } | ConvertTo-Json -Depth 5)
$prompt1 = @"
Nutze ausschließlich die Werkzeuge des MCP-Servers areole.
1. Öffne die Mindmap $map mit open_map.
2. Lies sie mit get_map.
3. Füge unter dem Hauptthema einen Hauptzweig „KI-Test“ mit den Unterzweigen „Ventiladapter“ und „Kettenschloss“ hinzu, beide als offene Haken (done=false).
4. Hake „Kettenschloss“ ab (set_task done=true) und gib „Ventiladapter“ das Symbol „Flagge rot“.
5. Speichere die Map mit save_map.
Antworte am Ende nur mit der Anzahl der Hauptzweige nach der Änderung und dem Wort FERTIG.
"@
$r1 = Invoke-Claude $cfgStdio $prompt1
Write-Host "stdio: $($r1.result)"
$results += [pscustomobject]@{ Test = 'stdio'; Antwort = $r1.result; Fehler = $r1.is_error; Turns = $r1.num_turns }

# Datei selbst prüfen (über das Konsolenprogramm, ohne KI).
$check = @(
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}',
  ('{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"open_map","arguments":{"path":' + ($map | ConvertTo-Json) + '}}}'),
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_map","arguments":{"format":"json"}}}'
) -join "`n"
$ErrorActionPreference = 'Continue'
$lines = $check | & $Exe --data-dir $data 2>$null
$ErrorActionPreference = 'Stop'
$json = ($lines | Select-Object -Last 1 | ConvertFrom-Json).result.content[0].text | ConvertFrom-Json
$kiTest = $json.root.children | Where-Object { $_.text -eq 'KI-Test' }
$pump = $kiTest.children | Where-Object { $_.text -eq 'Ventiladapter' }
$flick = $kiTest.children | Where-Object { $_.text -eq 'Kettenschloss' }
$okFile = ($null -ne $kiTest) -and ($pump.done -eq $false) -and ($flick.done -eq $true) -and ($pump.icons -contains 'Flagge rot')
Write-Host "Datei geprüft: KI-Test=$($null -ne $kiTest) Ventiladapter offen=$($pump.done -eq $false) Kettenschloss erledigt=$($flick.done) Flagge=$($pump.icons -join ',') → $okFile"
$results += [pscustomobject]@{ Test = 'stdio-Datei'; Antwort = "$okFile"; Fehler = -not $okFile; Turns = '' }
$backups = @(Get-ChildItem (Join-Path $data 'backups') -ErrorAction SilentlyContinue).Count
Write-Host "Sicherungen: $backups"

# ------------------------------------------------------------ 2. HTTP
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
$listener.Start(); $port = $listener.LocalEndpoint.Port; $listener.Stop()
$token = [Convert]::ToBase64String((1..32 | ForEach-Object { Get-Random -Maximum 256 } | ForEach-Object { [byte]$_ })).TrimEnd('=').Replace('+', '-').Replace('/', '_')
$proc = Start-Process -FilePath $Exe -ArgumentList @('--http', '--port', "$port", '--token', $token, '--data-dir', $data, '--open', $map) -PassThru -WindowStyle Hidden
try {
  Start-Sleep -Milliseconds 1500
  $cfgHttp = Join-Path $work 'mcp_http.json'
  Write-Utf8 $cfgHttp (@{ mcpServers = @{ areole = @{ type = 'http'; url = "http://127.0.0.1:$port/mcp"; headers = @{ Authorization = "Bearer $token" } } } } | ConvertTo-Json -Depth 5)
  $prompt2 = @"
Nutze ausschließlich die Werkzeuge des MCP-Servers areole. Rufe list_maps auf und suche dann mit find_topics nach „Kettenschloss“.
Antworte nur mit dem Pfad des Treffers (Weg vom Hauptthema) und seinem Status.
"@
  $r2 = Invoke-Claude $cfgHttp $prompt2
  Write-Host "HTTP: $($r2.result)"
  $results += [pscustomobject]@{ Test = 'http'; Antwort = $r2.result; Fehler = $r2.is_error; Turns = $r2.num_turns }
} finally {
  if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force }
}

$results | Format-Table -AutoSize -Wrap
Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
if ($results | Where-Object { $_.Fehler -eq $true }) { exit 1 }
