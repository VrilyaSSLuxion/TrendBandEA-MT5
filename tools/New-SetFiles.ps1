<#
.SYNOPSIS
  Erzeugt die Set-Dateien (Voreinstellungen) für den Trend-Band EA und legt sie
  in den Projektordner und in den Presets-Ordner von MetaTrader 5.

.DESCRIPTION
  Baustein, damit Set-Dateien nicht von Hand gepflegt werden müssen.
  Jede Set-Datei = gemeinsame Grundwerte + wenige abweichende Werte (Profil).
  Aufzählungen stehen als Zahl in der Datei (so liest MetaTrader sie):
    InpEntryMode    0 = FLIP und Folgesignale, 1 = nur Folgesignale, 2 = nur FLIP
    InpFilterPreset 0 = Chart+M15+H1, 1 = nur Chart, 2 = Chart bis H4, 3 = kein Filter, 4 = eigene Liste
    InpWarnMode     0 = streng, 1 = nur Grundstatus, 2 = früh
    InpSlMode       0 = Band, 1 = Prozent, 2 = Hoch/Tief, 3 = Punkte
    InpSlCombine    0 = aus, 1 = engerer, 2 = weiterer
    InpLotMode      0 = feste Lots, 1 = Risiko in %
    InpLogLevel     0 = Fehler, 1 = Warnungen, 2 = normal, 3 = alles
    Methoden        0 = SMA, 1 = EMA, 2 = SMMA, 3 = LWMA
  Kodierung UTF-16 LE wie die Set-Dateien, die MetaTrader selbst speichert.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\New-SetFiles.ps1
#>
param([string]$DataDir = '')

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$outDir = Join-Path $project 'Set-Dateien'
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

# --- Grundwerte (entsprechen den Vorgaben im EA, Stand Version 1.01) ---------
$base = [ordered]@{
    InpMagic = 20261113; InpComment = 'TrendBandEA'; InpLogLevel = 2; InpJournal = 'true'; InpReport = 'true'; InpShowPanel = 'true'
    InpEntryMode = 0; InpAllowLong = 'true'; InpAllowShort = 'true'; InpCloseOnOpposite = 'true'
    InpFastLen = 20; InpFastMethod = 1; InpSlowLen = 50; InpSlowMethod = 1; InpFlipConfirm = 1
    InpBandHold = 'true'; InpBreakResets = 'true'; InpMinBarsAfterFlip = 10; InpCooldown = 10
    InpFilterPreset = 2; InpFilterCustom = 'M5,M15,H1'; InpWarnMode = 1
    InpStFastLen = 50; InpStFastMethod = 0; InpStSlowLen = 100; InpStSlowMethod = 0; InpStLeadLen = 20; InpStLeadMethod = 0
    InpWarnConfirm = 2; InpWarnNeedsBand = 'true'; InpWarnNeedsConverge = 'true'; InpConvergeLookback = 3
    InpSlMode = 0; InpSlPercent = 0.3; InpSlPoints = 500; InpSlBufferPct = 0.02; InpSwingBars = 10
    InpSlCombine = 0; InpSlCombinePct = 0.5; InpRewardRisk = 3.0
    InpLotMode = 1; InpFixedLots = 0.01; InpRiskPercent = 2.0; InpUseEquity = 'false'
    InpMartingale = 'false'; InpMartFactor = 2.0; InpMartMaxSteps = 3; InpMaxLots = 0.0
    InpMaxSpreadRiskPct = 20.0; InpSlippage = 30; InpUseHours = 'false'; InpHourFrom = 7; InpHourTo = 21; InpWarmupBars = 1500
    InpCritMinTrades = 30; InpCritMaxDdPct = 10.0
}

# --- Profile: nur die Abweichungen von den Grundwerten -------------------------
$profiles = @(
    @{ Name = 'TrendBandEA_XAUUSD_M5_Standard_2Prozent'; Note = 'Standard: 2 % Risiko je Trade. Test 11/2024-11/2026: +169 % und +215 % pro Jahr, Drawdown 20-24 %.'
       Values = @{ InpMagic = 20261113; InpRiskPercent = 2.0 } },
    @{ Name = 'TrendBandEA_XAUUSD_M5_Vorsichtig_1Prozent'; Note = 'Vorsichtig: 1 % Risiko je Trade. Test 11/2024-11/2026: +66 % und +81 % pro Jahr, Drawdown etwa 10-12 %.'
       Values = @{ InpMagic = 20261114; InpRiskPercent = 1.0 } }
)

$unicode = New-Object System.Text.UnicodeEncoding $false, $true   # UTF-16 LE mit BOM
foreach ($p in $profiles) {
    $vals = [ordered]@{}
    foreach ($k in $base.Keys) { $vals[$k] = $base[$k] }
    foreach ($k in $p.Values.Keys) { $vals[$k] = $p.Values[$k] }
    $lines = @("; Trend-Band EA 1.01 - $($p.Note)", "; Symbol XAUUSD, Zeitrahmen M5. Erzeugt von tools\New-SetFiles.ps1 am $(Get-Date -Format 'dd.MM.yyyy').")
    foreach ($k in $vals.Keys) {
        $v = $vals[$k]
        if ($v -is [double]) { $v = $v.ToString([System.Globalization.CultureInfo]::InvariantCulture) }
        $lines += "$k=$v"
    }
    $file = Join-Path $outDir ($p.Name + '.set')
    [System.IO.File]::WriteAllText($file, ($lines -join "`r`n") + "`r`n", $unicode)
    Write-Host "geschrieben: $file"
}

# --- in den Presets-Ordner von MetaTrader 5 kopieren ----------------------------
if (-not $DataDir) {
    $root = Join-Path $env:APPDATA 'MetaQuotes\Terminal'
    $DataDir = Get-ChildItem -LiteralPath $root -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'MQL5\Include\Trade\Trade.mqh') } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if ($DataDir) {
    # MQL5\Presets        = Ordner, den das Eigenschaften-Fenster des EA im Chart beim "Laden" öffnet
    # MQL5\Profiles\Tester = Ordner, den der Strategietester beim "Laden" öffnet
    foreach ($sub in 'MQL5\Presets', 'MQL5\Profiles\Tester') {
        $target = Join-Path $DataDir $sub
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        Get-ChildItem -LiteralPath $outDir -Filter 'TrendBandEA_*.set' | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $target $_.Name) -Force
            Write-Host "kopiert nach: $(Join-Path $target $_.Name)"
        }
    }
}
