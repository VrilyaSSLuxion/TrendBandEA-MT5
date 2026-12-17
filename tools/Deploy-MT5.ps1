<#
.SYNOPSIS
  Kopiert den Trend-Band EA in den MetaTrader-5-Datenordner und kompiliert ihn.

.DESCRIPTION
  Baustein für Installation und Kompilierprüfung.
  1. Sucht den MT5-Datenordner (der mit Include\Trade\Trade.mqh), wenn keiner angegeben ist.
  2. Kopiert alles aus <Projekt>\mql5\ nach <Datenordner>\MQL5\ (nur Ordner "TrendBandEA").
     Die Dateien werden dabei als UTF-8 MIT BOM geschrieben, damit MetaEditor Umlaute
     und Sonderzeichen sicher erkennt.
  3. Kompiliert jede .mq5-Datei mit MetaEditor und gibt Fehler und Warnungen aus.

.PARAMETER DataDir
  Datenordner des Terminals (z. B. %APPDATA%\MetaQuotes\Terminal\<Kennung>). Optional.

.PARAMETER NoCompile
  Nur kopieren, nicht kompilieren.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\Deploy-MT5.ps1
#>
param(
    [string]$DataDir = '',
    [switch]$NoCompile
)

$ErrorActionPreference = 'Stop'
$projectMql = Join-Path (Split-Path -Parent $PSScriptRoot) 'mql5'

# --- 1) Datenordner finden ---------------------------------------------------
if (-not $DataDir) {
    $root = Join-Path $env:APPDATA 'MetaQuotes\Terminal'
    $DataDir = Get-ChildItem -LiteralPath $root -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'MQL5\Include\Trade\Trade.mqh') } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
    if (-not $DataDir) { throw 'Kein MetaTrader-5-Datenordner gefunden.' }
}
$mql5 = Join-Path $DataDir 'MQL5'
$origin = Join-Path $DataDir 'origin.txt'
$install = if (Test-Path -LiteralPath $origin) { (Get-Content -LiteralPath $origin -Raw -Encoding Unicode).Trim() } else { '' }
$editor = @('metaeditor64.exe', 'MetaEditor64.exe') | ForEach-Object { Join-Path $install $_ } |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
Write-Host "Datenordner : $DataDir"
Write-Host "MetaEditor  : $editor"

# --- 2) Kopieren (UTF-8 mit BOM) ---------------------------------------------
$utf8Bom = New-Object System.Text.UTF8Encoding $true
$files = Get-ChildItem -LiteralPath $projectMql -Recurse -File -Include *.mq5, *.mqh
foreach ($f in $files) {
    $rel = $f.FullName.Substring($projectMql.Length).TrimStart('\')
    if ($rel -notmatch '(^|\\)TrendBandEA(\\|$)') { continue }   # nur unsere Ordner anfassen
    $target = Join-Path $mql5 $rel
    $dir = Split-Path -Parent $target
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $text = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText($target, $text, $utf8Bom)
}
Write-Host ("Kopiert     : {0} Dateien" -f $files.Count)
if ($NoCompile) { return }
if (-not $editor) { throw 'MetaEditor nicht gefunden - nur kopiert.' }

# --- 3) Kompilieren -----------------------------------------------------------
$sources = Get-ChildItem -LiteralPath $mql5 -Recurse -File -Filter *.mq5 |
    Where-Object { $_.FullName -match '\\(Experts|Indicators|Scripts)\\TrendBandEA\\' }
$allOk = $true
foreach ($src in $sources) {
    $log = [System.IO.Path]::ChangeExtension($src.FullName, '.log')
    if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log -Force }
    $p = Start-Process -FilePath $editor -ArgumentList @("/compile:`"$($src.FullName)`"", "/inc:`"$mql5`"", "/log:`"$log`"") -Wait -PassThru -WindowStyle Hidden
    $lines = if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Encoding Unicode } else { @('kein Protokoll') }
    $result = $lines | Where-Object { $_ -match 'Result:|result:' } | Select-Object -Last 1
    $problems = $lines | Where-Object { $_ -match ' : (error|warning) ' }
    Write-Host ''
    Write-Host ("== {0}" -f $src.Name)
    $problems | ForEach-Object { Write-Host ("   " + ($_ -replace [regex]::Escape($mql5 + '\'), '')) }
    Write-Host ("   " + $result)
    $ex5 = [System.IO.Path]::ChangeExtension($src.FullName, '.ex5')
    if (-not ($result -match '0 errors') -or -not (Test-Path -LiteralPath $ex5)) { $allOk = $false }
}
if ($allOk) { Write-Host "`nAlles kompiliert." } else { Write-Host "`nEs gibt Fehler."; exit 1 }
