# Offene Tests · Trend-Band EA (MT5)

Stand 27.11.2026. Diese Tests sind vorbereitet, konnten aber noch nicht laufen,
weil auf C: zu wenig Platz frei war (0,5 GB). Start, sobald genug Platz da ist,
am besten auf dem Minisforum UM890 Pro.

## Voraussetzungen vor dem Start
- Auf C: mindestens **10 GB frei** (echte Ticks brauchen mehrere GB).
- MetaTrader (RoboForex) geschlossen.
- Startskript: `MT5\tools\Run-MT5Optimization.ps1`
  (`-Model 1` = 1-Minute-OHLC, `-Model 4` = jeder Tick basierend auf echten Ticks)

## 1. Zeitrahmen-Optimierungen (vorbereitet)
Set-Dateien liegen schon im MT5-Testerordner
`%APPDATA%\MetaQuotes\Terminal\5FFA568149E88FCD5B44D926DCFEAA79\MQL5\Profiles\Tester\TrendBandEA_Auto\`.
Grundlage ist Nr. 4010, getestet werden Signale, Filter und Chance-Risiko 1:3 bis 1:7, mit 2 % Risiko.

| Reihenfolge | Set-Datei | Markt | Zeitrahmen | Stand |
|---|---|---|---|---|
| **1** | GOLD1_M15.set | XAUUSD | **M15** | offen (wichtigster) |
| 2 | GOLD1_M30.set | XAUUSD | M30 | offen |
| 3 | GOLD1_H1.set | XAUUSD | H1 | offen |
| 4 | GOLD1_H4.set | XAUUSD | H4 | abgebrochen bei 3 % (Platz/RAM) |
| 5 | GOLD1_D1.set | XAUUSD | D1 | offen |
| 6 | GOLD1_M1.set | XAUUSD | M1 | offen |
| 7 | BTC1_M30.set | BTCUSD | M30 | offen |
| 8 | BTC1_H4.set | BTCUSD | H4 | offen |
| 9 | BTC1_D1.set | BTCUSD | D1 | offen |

Schon getestet und deshalb nicht hier: Gold M5 (Lauf 1–4), BTC M1/M5/M15/H1 (Lauf 5–10).

## 2. Nachtest mit echten Ticks (Model 4)
Gleicher Zeitraum 01.11.2024 bis 31.10.2026, Start 10.000, jeweils 2 %, 4 %, 6 % und 8 % Risiko:

| Nr. | Markt | Warum |
|---|---|---|
| **4010** | Gold M5 | beste Gesamtwahl (DD am kleinsten, PF 2,02) |
| 4002 | Gold M5 | ähnlich, nur ADX-Filter |
| 3004 | Gold M5 | höchster Gewinn bei 2 % |
| 5108 | BTC M15 | beste BTC-Einstellung |
| K1 | Gold M5 | Kamikaze-Modus |

## 3. Danach
- Neue Set-Dateien und Bericht wie gewohnt, **Testmethode oben im Bericht**.
- Gesamtbericht neu bauen: `python -I MT5\tools\build_all_reports.py`
