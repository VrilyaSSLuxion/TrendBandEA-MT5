<#
.SYNOPSIS
  Startet eine Optimierung (langsamer vollständiger Algorithmus) im MT5-Strategietester ohne Klicken.

.DESCRIPTION
  Die Set-Datei muss schon in MQL5\Profiles\Tester\TrendBandEA_Auto liegen und die
  Optimierungsbereiche enthalten (siehe tools\make_opt_set.py). Der EA schreibt jeden
  Durchgang nach Common\Files\TrendBandEA\Export\<InpExportTag>\.
  Voraussetzung: MT5 (RoboForex) ist geschlossen, Konto mit gespeichertem Passwort.

.EXAMPLE
  .\Run-MT5Optimization.ps1 -SetName GOLD1_H1.set -Symbol XAUUSD -Period H1
#>
param(
    [Parameter(Mandatory)] [string] $SetName,
    [Parameter(Mandatory)] [string] $Symbol,
    [Parameter(Mandatory)] [string] $Period,
    [string] $From = "2024.11.01",
    [string] $To   = "2026.11.01",
    [int]    $Model = 1,
    [int]    $TimeoutMinutes = 120
)
$ErrorActionPreference = "Stop"
$terminal = "C:\Program Files\RoboForex MT5 Terminal\terminal64.exe"
$data     = Join-Path $env:APPDATA "MetaQuotes\Terminal\5FFA568149E88FCD5B44D926DCFEAA79"
if (Get-Process terminal64 -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $terminal }) {
    throw "MT5 (RoboForex) läuft noch. Bitte erst schließen."
}
$ini = Join-Path $data "TrendBandEA_AutoOpt.ini"
@"
[Tester]
Expert=TrendBandEA\TrendBandEA.ex5
ExpertParameters=TrendBandEA_Auto\$SetName
Symbol=$Symbol
Period=$Period
Model=$Model
ExecutionMode=0
Optimization=1
OptimizationCriterion=0
FromDate=$From
ToDate=$To
ForwardMode=0
Deposit=10000
Currency=EUR
Leverage=1:100
Visual=0
Report=TrendBandEA_AutoOpt
ReplaceReport=1
ShutdownTerminal=1
"@ | Set-Content $ini -Encoding Unicode
$t0 = Get-Date
$p = Start-Process -FilePath $terminal -ArgumentList "/config:`"$ini`"" -PassThru
if (-not $p.WaitForExit($TimeoutMinutes * 60 * 1000)) { Write-Output "Zeitlimit erreicht."; exit 1 }
Write-Output ("{0} {1} {2}: fertig nach {3:hh\:mm\:ss}" -f $SetName, $Symbol, $Period, ((Get-Date) - $t0))
