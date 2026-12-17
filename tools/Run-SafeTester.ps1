<#
.SYNOPSIS
  Startet einen Einzeltest oder eine Optimierung im MT5-Strategietester, ohne die EAs auf den normalen Charts zu starten.

.DESCRIPTION
  Das Terminal startet mit einem eigenen, leeren Chart-Profil (TrendBandTest) und ausgeschaltetem
  Algo-Handel. Nach dem Test wird config\common.ini wiederhergestellt, damit beim normalen Start
  alles wie vorher ist. Ergebnisse: Common\Files\TrendBandEA\Export\<Tag>\ (eine CSV je Durchgang).

.EXAMPLE
  .\Run-SafeTester.ps1 -SetFile 4010.set -Tag RT_4010 -Model 4
#>
param(
    [Parameter(Mandatory)] [string] $SetFile,
    [Parameter(Mandatory)] [string] $Tag,
    [string] $Symbol = "XAUUSD",
    [string] $Period = "M5",
    [string] $From   = "2024.11.01",
    [string] $To     = "2026.11.01",
    [int]    $Model  = 1,          # 1 = 1-Minute-OHLC, 4 = echte Ticks
    [switch] $Optimize,
    [int]    $TimeoutMinutes = 180,
    [int]$Deposit = 10000
)
$ErrorActionPreference = "Stop"
$terminal = "C:\Program Files\RoboForex MT5 Terminal\terminal64.exe"
$data     = Join-Path $env:APPDATA "MetaQuotes\Terminal\5FFA568149E88FCD5B44D926DCFEAA79"
if (Get-Process terminal64 -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $terminal }) { throw "MT5 (RoboForex) läuft noch." }

# leeres Profil: ein Chart ohne EA aus dem mitgelieferten Profil "Euro"
$charts = Join-Path $data "MQL5\Profiles\Charts"
$prof   = Join-Path $charts "TrendBandTest"
if (-not (Test-Path $prof)) {
    New-Item -ItemType Directory $prof | Out-Null
    Copy-Item (Join-Path $charts "Euro\chart01.chr"), (Join-Path $charts "Euro\order.wnd") $prof
}
if (Get-ChildItem $prof -Filter *.chr | Where-Object { (Get-Content $_.FullName -Raw -Encoding Unicode) -match '<expert>' }) { throw "Testprofil enthält einen EA." }

$setDir = Join-Path $data "MQL5\Profiles\Tester\TrendBandEA_Auto"
New-Item -ItemType Directory -Force $setDir | Out-Null
$setName = "$Tag.set"
Get-Content $SetFile -Encoding Unicode | ForEach-Object { if ($_ -like "InpExportTag=*") { "InpExportTag=$Tag" } else { $_ } } |
    Set-Content (Join-Path $setDir $setName) -Encoding Unicode

$opt = if ($Optimize) { 1 } else { 0 }
$ini = Join-Path $data "TrendBandEA_Safe.ini"
@"
[Charts]
ProfileLast=TrendBandTest
[Experts]
AllowLiveTrading=0
Enabled=0
[Tester]
Expert=TrendBandEA\TrendBandEA.ex5
ExpertParameters=TrendBandEA_Auto\$setName
Symbol=$Symbol
Period=$Period
Model=$Model
ExecutionMode=0
Optimization=$opt
OptimizationCriterion=0
FromDate=$From
ToDate=$To
ForwardMode=0
Deposit=$Deposit
Currency=EUR
Leverage=1:100
Visual=0
Report=$Tag
ReplaceReport=1
ShutdownTerminal=1
"@ | Set-Content $ini -Encoding Unicode

$common = Join-Path $data "config\common.ini"
$saved  = [IO.File]::ReadAllBytes($common)
$t0 = Get-Date
try {
    $p = Start-Process $terminal -ArgumentList "/profile:TrendBandTest", "/config:`"$ini`"" -WindowStyle Minimized -PassThru
    # Alle 10 s prüfen: Startet der Tester massenhaft Hilfsprozesse (MT5-Fehler), nur die eigenen beenden.
    while (-not $p.WaitForExit(10000)) {
        $kids = @(Get-CimInstance Win32_Process -Filter "Name='metatester64.exe' and ParentProcessId=$($p.Id)")
        $late = ((Get-Date) - $t0).TotalMinutes -gt $TimeoutMinutes
        if ($kids.Count -le 40 -and -not $late) { continue }
        Write-Output ("{0}: abgebrochen, {1}" -f $Tag, $(if ($late) { "Zeitlimit" } else { "$($kids.Count) Hilfsprozesse" }))
        Stop-Process -Id $p.Id -Force -Confirm:$false
        $null = $p.WaitForExit(30000)
        foreach ($i in 1..5) {
            $kids = @(Get-CimInstance Win32_Process -Filter "Name='metatester64.exe' and ParentProcessId=$($p.Id)")
            if (-not $kids.Count) { break }
            $kids | ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force -Confirm:$false -ErrorAction Stop } catch {} }
            Start-Sleep 2
        }
        break
    }
} finally {
    if ($p.HasExited) { [IO.File]::WriteAllBytes($common, $saved) } else { Write-Output "ACHTUNG: Terminal läuft noch, common.ini nicht zurückgesetzt." }
}
$exp = Join-Path $env:APPDATA "MetaQuotes\Terminal\Common\Files\TrendBandEA\Export\$Tag"
$n = @(Get-ChildItem $exp -Filter *.csv -ErrorAction SilentlyContinue | Where-Object LastWriteTime -gt $t0).Count
Write-Output ("{0}: {1} Ergebnisdateien nach {2:hh\:mm\:ss}, C: frei {3:n1} GB" -f $Tag, $n, ((Get-Date) - $t0), ((Get-PSDrive C).Free / 1GB))
