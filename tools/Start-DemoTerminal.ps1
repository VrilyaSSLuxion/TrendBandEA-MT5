<#
.SYNOPSIS
  Startet das zweite (portable) MT5-Terminal neu und legt den Trend-Band EA
  mit einer Set-Datei auf einen XAUUSD-M5-Chart.

.DESCRIPTION
  Ablauf:
    1. Prüft, dass das portable Terminal läuft und im Fenstertitel "Demo"
       steht. Auf Echtgeldkonten bricht das Skript ab (Algo-Handel wird nur
       auf Demokonten eingeschaltet).
    2. Liest Kontonummer und Server aus dem Fenstertitel.
    3. Schließt das Terminal und startet es mit einer Start-Konfiguration:
       Login mit gespeichertem Passwort (das Passwort steht NICHT in der Datei),
       Algo-Handel an, EA + Set-Datei auf XAUUSD M5.
    4. Zeigt danach Fenstertitel und die letzten Protokollzeilen.

  Voraussetzung: Beim Einloggen wurde "Passwort speichern" angehakt.

.PARAMETER SetFile
  Pfad der Set-Datei relativ zu MQL5\Presets des portablen Terminals.

.EXAMPLE
  .\Start-DemoTerminal.ps1
  .\Start-DemoTerminal.ps1 -SetFile "TrendBandEA_Empfohlen_2026-11-14\3004_TrendBandEA_XAUUSD_M5_StopBand_CRV1zu7.set"
#>
param(
    [string] $SetFile = "TrendBandEA_Empfohlen_2026-11-14\4010_TrendBandEA_XAUUSD_M5_ATR_ADX.set",
    [string] $Symbol  = "XAUUSD",
    [string] $Period  = "M5",
    [string] $Dir     = "$env:USERPROFILE\MT5-TrendBandEA-Demo"
)
$ErrorActionPreference = "Stop"
$exe = Join-Path $Dir "terminal64.exe"

if (-not (Test-Path (Join-Path $Dir "MQL5\Presets\$SetFile"))) { throw "Set-Datei nicht gefunden: $SetFile" }

# 1) + 2) Laufendes Terminal prüfen
$p = Get-Process terminal64 -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Select-Object -First 1
if (-not $p) { throw "Das portable Terminal läuft nicht. Bitte über die Desktop-Verknüpfung 'MT5 TrendBandEA Demo' starten und einloggen." }
$title = $p.MainWindowTitle
Write-Output "Fenstertitel: $title"
if ($title -notmatch '^(\d+) - ([^:]+):\s*(.+?) - ') { throw "Kein eingeloggtes Konto erkannt. Bitte zuerst einloggen." }
$login = $Matches[1]; $server = $Matches[2].Trim(); $kind = $Matches[3]
if ($kind -notmatch 'Demo') { throw "Konto $login ist kein Demokonto ('$kind'). Abbruch: Algo-Handel schalte ich nur auf Demokonten ein." }
Write-Output "Konto $login, Server $server, $kind"

# 3) Neu starten mit Start-Konfiguration
$p.CloseMainWindow() | Out-Null
if (-not $p.WaitForExit(30000)) { throw "Terminal hat sich nicht beendet. Bitte von Hand schließen und das Skript erneut starten." }

$ini = Join-Path $Dir "TrendBandEA_Start.ini"
@"
[Common]
Login=$login
Server=$server
[Experts]
AllowLiveTrading=1
AllowDllImport=0
Enabled=1
Account=0
Profile=0
[StartUp]
Expert=TrendBandEA\TrendBandEA
ExpertParameters=$SetFile
Symbol=$Symbol
Period=$Period
"@ | Set-Content $ini -Encoding Unicode

Start-Process -FilePath $exe -ArgumentList "/portable", "/config:`"$ini`"" -WorkingDirectory $Dir | Out-Null
Start-Sleep -Seconds 25

# 4) Ergebnis zeigen
$p2 = Get-Process terminal64 -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Select-Object -First 1
Write-Output "Neuer Fenstertitel: $($p2.MainWindowTitle)"
$log = Get-ChildItem (Join-Path $Dir "MQL5\Logs") -Filter *.log -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
if ($log) { Write-Output "--- Experten-Protokoll ($($log.Name)) ---"; Get-Content $log.FullName -Encoding Unicode -Tail 15 }
$tlog = Get-ChildItem (Join-Path $Dir "logs") -Filter "2*.log" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
if ($tlog) { Write-Output "--- Terminal-Protokoll ($($tlog.Name)) ---"; Get-Content $tlog.FullName -Encoding Unicode -Tail 12 }
