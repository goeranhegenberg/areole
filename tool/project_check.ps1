<#
  Gegenprobe der Projektdateien mit MPXJ (freie Java-Bibliothek, liest
  Project-XML und MPX wie Project): liest jede Datei aus build\project_test
  und gibt Vorgänge, Termine, Dauer, Vorgänger und Ressourcen aus.
  MPXJ wird nur zum Prüfen nach %TEMP%\areole_mpxj geladen (nicht im Repo).
  Erzeugt die Dateien vorher:  flutter test test/formats/project
  Aufruf:  powershell -File tool\project_check.ps1 [-Java <java.exe>]
#>
param([string]$Java = '', [string]$In = 'build\project_test')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Java) {
  $Java = @(Get-ChildItem 'C:\Program Files\Java' -Recurse -Filter java.exe -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -match 'jdk-(1[7-9]|2\d)' } | Select-Object -First 1).FullName
}
$javac = Join-Path (Split-Path $Java) 'javac.exe'
$lib = Join-Path $env:TEMP 'areole_mpxj'
New-Item -ItemType Directory -Force $lib | Out-Null
$m = 'https://repo1.maven.org/maven2'
$jars = @(
  'net/sf/mpxj/mpxj/16.11.0/mpxj-16.11.0.jar',
  'org/apache/poi/poi/5.5.1/poi-5.5.1.jar',
  'commons-io/commons-io/2.20.0/commons-io-2.20.0.jar',
  'org/apache/commons/commons-collections4/4.5.0/commons-collections4-4.5.0.jar',
  'org/apache/commons/commons-math3/3.6.1/commons-math3-3.6.1.jar',
  'commons-codec/commons-codec/1.19.0/commons-codec-1.19.0.jar',
  'org/apache/logging/log4j/log4j-api/2.25.2/log4j-api-2.25.2.jar',
  'com/zaxxer/SparseBitSet/1.3/SparseBitSet-1.3.jar',
  'jakarta/xml/bind/jakarta.xml.bind-api/3.0.1/jakarta.xml.bind-api-3.0.1.jar',
  'org/glassfish/jaxb/jaxb-runtime/3.0.2/jaxb-runtime-3.0.2.jar',
  'org/glassfish/jaxb/jaxb-core/3.0.2/jaxb-core-3.0.2.jar',
  'org/glassfish/jaxb/txw2/3.0.2/txw2-3.0.2.jar',
  'com/sun/istack/istack-commons-runtime/4.0.1/istack-commons-runtime-4.0.1.jar',
  'com/sun/activation/jakarta.activation/2.0.1/jakarta.activation-2.0.1.jar',
  'jakarta/activation/jakarta.activation-api/2.0.1/jakarta.activation-api-2.0.1.jar',
  'com/healthmarketscience/jackcess/jackcess/4.0.10/jackcess-4.0.10.jar',
  'org/apache/commons/commons-lang3/3.18.0/commons-lang3-3.18.0.jar',
  'com/fasterxml/jackson/core/jackson-core/2.20.0/jackson-core-2.20.0.jar',
  'com/fasterxml/jackson/core/jackson-databind/2.20.0/jackson-databind-2.20.0.jar',
  'com/fasterxml/jackson/core/jackson-annotations/2.20/jackson-annotations-2.20.jar',
  'org/jsoup/jsoup/1.21.2/jsoup-1.21.2.jar',
  'com/github/joniles/rtfparserkit/1.16.0/rtfparserkit-1.16.0.jar'
)
foreach ($j in $jars) {
  $f = Join-Path $lib (Split-Path $j -Leaf)
  if (-not (Test-Path $f)) { Invoke-WebRequest "$m/$j" -OutFile $f -UseBasicParsing }
}
$cp = ((Get-ChildItem $lib -Filter *.jar).FullName -join ';')
& $javac -encoding UTF-8 -cp $cp -d $lib (Join-Path $PSScriptRoot 'project_check\MpxjTool.java')
foreach ($f in Get-ChildItem (Join-Path $root $In) -Include *.xml, *.mpx -Recurse) {
  Write-Output "== $($f.Name)"
  & $Java '-Dstdout.encoding=UTF-8' -cp "$cp;$lib" MpxjTool dump $f.FullName
}
