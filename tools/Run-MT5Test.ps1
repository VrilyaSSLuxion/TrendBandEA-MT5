<#
.SYNOPSIS
  Startet einen einzelnen Backtest im MT5-Strategietester ohne Klicken.

.DESCRIPTION
  Baut aus einer Set-Datei eine Tester-Konfiguration (INI), startet das
  Terminal mit /config und wartet, bis es sich nach dem Test selbst beendet.
  Die Set-Datei wird mit gesetztem Export-Namen (InpExportTag) nach
  MQL5\Profiles\Tester\TrendBandEA_Auto kopiert, damit der EA die Trades nach
  Common\Files\TrendBandEA\Export\<ExportTag>\ schreibt.

  Voraussetzungen:
    - MT5 ist geschlossen (eine zweite Instanz im selben Datenordner geht nicht)
    - das Konto ist im Terminal mit gespeichertem Passwort angemeldet

  Tester-Grundeinstellungen wie in den bisherigen Läufen:
  XAUUSD M5, 1-Minute-OHLC, 10 000 EUR, Hebel 1:100, 01.11.2024 bis 01.11.2026.

.EXAMPLE
  .\Run-MT5Test.ps1 -SetFile ..\Backtests\...\K1_....set -ExportTag Kamikaze -Report TB_K1
#>
param(
    [Parameter(Mandatory)] [string] $SetFile,
    [Parameter(Mandatory)] [string] $ExportTag,
    [string] $Report    = "TrendBandEA_Auto",
    [string] $From      = "2024.11.01",
    [string] $To        = "2026.11.01",
    [int]    $Model     = 1,            # 0 jeder Tick, 1 1-Minute-OHLC, 2 nur Eröffnungskurse, 4 echte Ticks
    [string] $Symbol    = "XAUUSD",
    [string] $Period    = "M5",
    [int]    $Deposit   = 10000,
    [string] $Currency  = "EUR",
    [string] $Leverage  = "1:100",
    [int]    $TimeoutMinutes = 60
)
$ErrorActionPreference = "Stop"

$terminal = "C:\Program Files\RoboForex MT5 Terminal\terminal64.exe"
$data     = Join-Path $env:APPDATA "MetaQuotes\Terminal\5FFA568149E88FCD5B44D926DCFEAA79"
$profDir  = Join-Path $data "MQL5\Profiles\Tester\TrendBandEA_Auto"

if (Get-Process terminal64 -ErrorAction SilentlyContinue) {
    throw "MT5 läuft noch. Bitte erst schließen."
}

# Set-Datei mit Export-Namen ablegen
New-Item -ItemType Directory -Force $profDir | Out-Null
$setName = [IO.Path]::GetFileName($SetFile)
$lines = Get-Content $SetFile -Encoding Unicode | ForEach-Object {
    if ($_ -like "InpExportTag=*") { "InpExportTag=$ExportTag" } else { $_ }
}
$lines | Set-Content (Join-Path $profDir $setName) -Encoding Unicode

# Tester-Konfiguration schreiben
$ini = Join-Path $data "TrendBandEA_AutoTest.ini"
@"
[Tester]
Expert=TrendBandEA\TrendBandEA.ex5
ExpertParameters=TrendBandEA_Auto\$setName
Symbol=$Symbol
Period=$Period
Model=$Model
ExecutionMode=0
Optimization=0
FromDate=$From
ToDate=$To
ForwardMode=0
Deposit=$Deposit
Currency=$Currency
Leverage=$Leverage
Visual=0
Report=$Report
ReplaceReport=1
ShutdownTerminal=1
"@ | Set-Content $ini -Encoding Unicode

$t0 = Get-Date
Write-Output "Start $($t0.ToString('HH:mm:ss')): $setName (Export: $ExportTag)"
$p = Start-Process -FilePath $terminal -ArgumentList "/config:`"$ini`"" -PassThru
if (-not $p.WaitForExit($TimeoutMinutes * 60 * 1000)) {
    Write-Output "Zeitlimit erreicht, Terminal läuft noch."
    exit 1
}
$dur = (Get-Date) - $t0
Write-Output ("Fertig nach {0:mm\:ss} Minuten." -f $dur)
$exp = Join-Path $env:APPDATA "MetaQuotes\Terminal\Common\Files\TrendBandEA\Export\$ExportTag"
Get-ChildItem $exp -Filter *.csv -ErrorAction SilentlyContinue | Where-Object LastWriteTime -gt $t0 |
    ForEach-Object { Write-Output "Export: $($_.FullName)" }
