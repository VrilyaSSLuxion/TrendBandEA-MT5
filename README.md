# Trend-Band EA (MetaTrader 5)

Expert Advisor für Gold und Bitcoin. Er steigt in Trendrichtung ein, wenn der Kurs an ein Band aus EMA 20 und EMA 50 zurückläuft und dort wieder dreht.

**Erklärung mit Bildern und alle Backtests zum Durchklicken: [vrilyassluxion.github.io/tools/trendband](https://vrilyassluxion.github.io/tools/trendband/)**

**[🔴 Live-Bestenliste mit Kontokurven](https://vrilyassluxion.github.io/tools/trendband/bestenliste.html)**: alle Einstellungen, beide Zeiträume, sortierbar, mit durchschnittlichem Gewinn- und Verlustmonat.

![Trend-Band mit Signalen](Bilder/trend-band.jpg)

## Was liegt wo?

| Ordner | Inhalt |
|---|---|
| [`mql5/`](mql5) | Quellcode: EA und Anzeige-Indikator, Version 1.04 |
| [`Empfohlene_Einstellungen/`](Empfohlene_Einstellungen) | die besten Set-Dateien für Gold und BTC mit Beschreibung |
| [`Backtests/`](Backtests) | 10 Läufe mit 562 nummerierten Einstellungen, dazu 5 Kamikaze-Versuche, je mit Bericht, CSV und Set-Dateien |
| [`Dokumentation/`](Dokumentation) | Anleitung und Schnellstart fürs Demo-Konto |
| [`TradingView/`](TradingView) | Pine-Prototyp des Indikators |
| [`tools/`](tools) | Skripte für Tests, Berichte und Website |
| [`OFFENE_TESTS.md`](OFFENE_TESTS.md) | was noch getestet werden muss |

Die Pfade in Anleitung und Skripten stammen aus dem Original-Projekt (dort liegt alles in einem Unterordner `MT5`).

## Beste Einstellungen (2 % Risiko je Trade, November 2024 bis Oktober 2026)

| Nr. | Markt | Ergebnis | Profitfaktor | Größter Rückgang | Trades/Monat | Gegentest |
|---|---|---|---|---|---|---|
| **4010** | Gold M5 | +898 % | 2,02 | 13,7 % | 10,1 | **−16 %** (2022–2024, Rückgang 33 %) |
| **8001** | BTC M15 | +187 % | 1,76 | 18,7 % | 6,0 | 2022–2024 nur +9,9 %, Rückgang 26 % (Nr. 9002) |

## Wie getestet wurde

MT5-Strategietester, RoboForex-Kurse, Startkapital 10.000, Zinseszins. **Testmethode „1 Minute OHLC“, keine echten Ticks.** Nachtest mit echten Ticks („Jeder Tick anhand realer Ticks“) für Nr. 4010: +919 % statt +898 %. Die Einstellungen wurden auf demselben Zeitraum ausgesucht, auf dem sie gezeigt werden. Von 562 Tests waren 189 im Plus.

Eigener Nachbau nach der Idee aus einem Trading-Livestream von „Funded Maik“, kein Originalcode.

*Backtests zeigen die Vergangenheit und sind keine Zusage für die Zukunft. Keine Anlageberatung. Nur im Demo-Konto testen.*
