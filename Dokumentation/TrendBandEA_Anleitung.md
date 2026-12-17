# Trend-Band EA (MetaTrader 5) – Anleitung

Stand: 14.11.2026, Version 1.01. Für den schnellen Einstieg: `SCHNELLSTART_Demo.md` im Projektordner. Eigener Nachbau des Indikators aus dem Livestream von „Funded Maik" (kein Originalcode).

---

## 1. Strategie

### 1.1 Was der EA handelt

| Baustein | Regel | Herkunft |
|---|---|---|
| Trend-Band | Fläche zwischen EMA 20 (schnell) und EMA 50 (langsam). EMA 20 über EMA 50 = Band Long, darunter = Band Short. | im Stream nachgerechnet, bestätigt |
| FLIP LONG / FLIP SHORT | Das Band dreht. Das Signal kommt eine Kerze nach der Kreuzung. Dreht das Band in dieser Kerze zurück, entfällt es. | bestätigt |
| LONG / SHORT (Folgesignal) | Im laufenden Trend berührt der Kurs die EMA 20. Danach schließt eine Kerze in Trendrichtung jenseits der EMA 20 (Long: grüne Kerze über der EMA 20). Frühestens 10 Kerzen nach dem letzten Signal. | bestätigt (alle 7 Labels des M5-Standbilds) |
| Bandbruch | Schließt eine Kerze jenseits der EMA 50, ist der Rücklauf gescheitert. Die erste solche Kerze startet die 10-Kerzen-Sperre neu. | bestätigt |
| Status je Zeitrahmen | SMA 50 über SMA 100 = Long, darunter = Short. Berechnet auf der laufenden Kerze, wie die Tabelle im Stream. | bestätigt |
| „Kreuzung" (Vorwarnung) | SMA 20 hat die SMA 100 schon gekreuzt, das Band zeigt in die neue Richtung, SMA 50 und SMA 100 nähern sich, seit 2 Kerzen. | **Annahme** (passt auf 9 Fälle) |

Signale zählen nur auf **abgeschlossenen** Kerzen. Ein Signal wird beim ersten Tick der nächsten Kerze ausgewertet.

### 1.2 Ablauf bei einem Signal

1. **Veraltet?** Ist die Signalkerze älter als eine Kerzenlänge (z. B. Freitagabend, ausgewertet am Montag), wird nicht gehandelt.
2. **Eigene Position offen?** Gleiche Richtung: nichts tun. Gegenrichtung: schließen, wenn „Offene Position bei Gegensignal schließen" an ist. Das gilt für jedes Gegensignal, auch für Signalarten, die nicht als Einstieg gehandelt werden.
3. **Signalart:** laut „Gehandelte Signale" (FLIP und Folgesignale / nur Folgesignale / nur FLIP).
4. **Richtung, Konto, Uhrzeit:** Long/Short erlaubt? Bei Netting-Konten keine fremde Position auf dem Symbol? Innerhalb der Handelszeit?
5. **Statusfilter:** Der Status aller gewählten Zeitrahmen muss zur Richtung passen.
6. **Stop und Ziel** (Abschnitt 1.3).
7. **Spread:** höchstens 20 % des Stop-Abstands (einstellbar).
8. **Losgröße** (Abschnitt 1.4).
9. **Order** mit eigener Magic Number.

Jeder Schritt, der einen Trade verhindert, steht mit Grund im Protokoll und in der CSV-Datei.

### 1.3 Stop-Loss und Ziel

| Variante | Stop liegt … |
|---|---|
| **Hinter dem Band** (Vorgabe) | an der EMA 50 der Signalkerze, plus Puffer (Vorgabe 0,02 % vom Kurs) |
| Prozent vom Einstiegskurs | z. B. 0,30 % unter dem Einstieg (Long) |
| Letztes Hoch / Tief | hinter dem tiefsten Tief (Long) bzw. höchsten Hoch (Short) der letzten 10 Kerzen, plus Puffer |
| Fester Abstand in Punkten | z. B. 500 Punkte (bei Gold mit 2 Nachkommastellen = 5,00 USD) |

- **Zusätzliche Prozent-Grenze** („zusätzlich zum" Stop): nimmt wahlweise den engeren oder den weiteren der beiden Stops.
- **Rückfall:** Liegt der gewählte Stop auf der falschen Seite (kann direkt nach einem FLIP vorkommen), nimmt der EA „Hoch/Tief", danach „Prozent". Das Protokoll nennt die tatsächlich benutzte Variante.
- **Mindestabstand:** Ist der Stop näher als Stop-Level des Brokers plus Spread, wird er auf diesen Abstand erweitert. Die Losgröße rechnet mit dem endgültigen Stop, das Risiko bleibt also gleich.
- **Ziel:** Einstieg ± Risiko × 3 (einstellbar, 0 = ohne Ziel).

> Hinweis: Du hast ein Bild angekündigt, auf dem man sieht, wo beim Original das Stop-Band liegt. Bis es da ist, ist „hinter dem Band = EMA 50 plus Puffer" eine Annahme.

### 1.4 Losgröße

| Grundlage | Rechnung |
|---|---|
| Feste Lots | immer die eingestellte Losgröße |
| **Risiko in %** (Vorgabe 0,5 %) | Lots = Kontostand × Risiko % ÷ Verlust je Lot bis zum Stop. Der Verlust je Lot kommt vom Broker (`OrderCalcProfit`), damit Kontowährung und Kontraktgröße stimmen. |

**Martingale** ist ein eigener Schalter und funktioniert mit beiden Grundlagen: Lots × Faktor ^ (Verluste in Folge), höchstens N Stufen, nach einem Gewinn wieder Stufe 0. Die Verluste in Folge liest der EA aus der Konto-Historie, sie überstehen also einen Neustart.

> **Warnung:** Bei 0,5 % Risiko, Faktor 2 und 3 Stufen riskiert der vierte Trade einer Verlustserie 4 %. Martingale ist deshalb standardmäßig aus.

Danach gelten: eigene Obergrenze, Mindest- und Höchstlots des Brokers, Schrittweite (es wird abgerundet) und die freie Margin. Kommt weniger als das Minimum heraus, lässt der EA den Trade aus, statt das Risiko zu überschreiten.

---

## 2. Installation

### 2.1 Automatisch (empfohlen)

PowerShell im Projektordner öffnen und ausführen:

```powershell
powershell -ExecutionPolicy Bypass -File tools\Deploy-MT5.ps1
```

Das Skript findet den MT5-Datenordner, kopiert nur die Ordner `TrendBandEA` und kompiliert EA und Indikator. Am Ende muss „Alles kompiliert." stehen.

### 2.2 Von Hand

1. In MetaTrader 5: **Datei → Dateiordner öffnen**.
2. Aus dem Projektordner `MT5\mql5\` kopieren:
   - `MT5\mql5\Experts\TrendBandEA\` nach `MQL5\Experts\TrendBandEA\`
   - `MT5\mql5\Indicators\TrendBandEA\` nach `MQL5\Indicators\TrendBandEA\`
   - `MT5\mql5\Include\TrendBandEA\` nach `MQL5\Include\TrendBandEA\`
3. `TrendBandEA.mq5` und `TrendBandMTF.mq5` in MetaEditor öffnen und mit **F7** kompilieren.
4. Im Navigator mit Rechtsklick → **Aktualisieren**.

### 2.3 Auf den Chart legen

1. Chart **XAUUSD M5** öffnen.
2. **Trend-Band MTF** (Indikator) auf den Chart ziehen: Band, Beschriftungen und Tabelle zum Vergleich mit TradingView.
3. **TrendBandEA** (Experte) auf denselben Chart ziehen, Reiter „Allgemein": **Algo Trading erlauben** anhaken.
4. In der Symbolleiste **Algo Trading** einschalten.
5. Pro Symbol bzw. Chart eine **eigene Magic Number** vergeben, wenn der EA mehrfach läuft.

---

## 3. Eingaben

| Gruppe | Eingabe | Vorgabe | Bedeutung |
|---|---|---|---|
| 1 Allgemein | Magic Number | 20261113 | nur Trades mit dieser Nummer werden angefasst |
| | Kommentar der Orders | TrendBandEA | |
| | Ausführlichkeit des Protokolls | Normal | Fehler / Warnungen / Normal / Alles |
| | Handelsprotokoll als CSV | an | siehe Abschnitt 8 |
| | Bericht beim Beenden | an | Kennzahlen und Monatsübersicht |
| | Info-Text im Chart | an | Band, letztes Signal, Statusfilter, Kennzahlen |
| 2 Einstieg | Gehandelte Signale | FLIP und Folgesignale (wie im Video) | oder nur Folgesignale, nur FLIP |
| | Long / Short erlauben | an / an | |
| | Bei Gegensignal schließen | an | |
| 3 Trend-Band | Längen und Arten | EMA 20 / EMA 50 | bestätigte Werte, nicht optimieren |
| | FLIP: Kerzen nach der Kreuzung | 1 | |
| | Rücklauf scheitert jenseits der langsamen Linie | an | |
| | Bandbruch startet die Sperre neu | an | |
| | Folgesignal frühestens nach FLIP / Mindestabstand | 10 / 10 | |
| 4 Statusfilter | Geprüfte Zeitrahmen | Chart bis H4 (seit 14.11.2026, vorher Chart + M15 + H1) | oder Chart + M15 + H1, nur Chart, kein Filter, eigene Liste |
| | Eigene Liste | M5,M15,H1 | nur bei „Eigene Liste" |
| | Umgang mit „Kreuzung" | Nur Grundstatus | Streng: Vorwarnung sperrt; Früh: Vorwarnung zählt als neue Richtung |
| | Status-Linien | SMA 50 / SMA 100 | bestätigt |
| | Vorwarnung | SMA 20, 2 Kerzen, Band und Annäherung nötig, 3 Kerzen zurück | Annahme |
| 4b Zusatzfilter (ab 1.03) | ATR-Filter | aus; ATR 14 ÷ Ø 100 Kerzen zwischen 0,7 und 2,0 | handelt nur bei normaler Schwankung, nicht in toten oder wilden Phasen |
| | Kaufman-Filter | aus; Efficiency Ratio über 10 Kerzen ≥ 0,30 | 1 = gerade Trendlinie, 0 = reines Hin und Her |
| | Volumen-Filter | aus; Tick-Volumen ≥ 1,0 × Ø 20 Kerzen | Tick-Volumen, kein echtes Börsenvolumen |
| | ADX-Filter | aus; ADX 14 ≥ 20, +DI/−DI in Handelsrichtung | Trendstärke und Richtung |
| 5 Stop und Ziel | Variante | Hinter dem Band | Abschnitt 1.3 |
| | Prozent / Punkte / Puffer / Hoch-Tief-Kerzen | 0,30 % / 500 / 0,02 % / 10 | |
| | Zusätzliche Prozent-Grenze | aus (0,50 %) | engerer oder weiterer Stop |
| | Ziel = Risiko × | 3,0 | 0 = ohne Ziel |
| 6 Losgröße | Grundlage | Risiko in % | oder feste Lots |
| | Feste Lots / Risiko | 0,01 / 2 % (seit Version 1.01, vorher 0,5 %) | |
| | Equity statt Kontostand | aus | |
| | Martingale, Faktor, Stufen | aus, 2,0, 3 | |
| | Obergrenze Lots | 0 (nur Broker) | |
| 6b Kamikaze (ab 1.04) | Periode | Monat | oder Tag; gilt für Spielkapital und Perioden-Stopp |
| | Spielkapital je Periode | 0 (= ganzes Konto) | z. B. 10 000: jede Periode zählt nur dieses Kapital, Gewinne darüber gelten als abgehoben (Abschnitt 10.8) |
| | Perioden-Stopp | aus | sperrt neue Trades bis zur nächsten Periode |
| | Stopp unter % des Periodenstarts | 20 % | „Crash": Periodenkapital unter 20 % des Starts |
| | Stopp bei Periodengewinn | 0 (aus) | z. B. 100: nach +100 % in der Periode Pause bis zur nächsten |
| 7 Schutz | Max. Spread in % des Stop-Abstands | 20 % | 0 = aus |
| | Kursabweichung beim Eröffnen | 30 Punkte | |
| | Handelszeit | aus (7 bis 21 Uhr Serverzeit) | Ende exklusiv, über Mitternacht möglich (z. B. 22 bis 6) |
| | Einspielen beim Start | 1500 Kerzen | stellt den Signalzustand nach Neustart her |
| 8 Optimierung | Mindest-Trades / max. Drawdown | 30 / 10 % | für die Bewertung im Tester (Abschnitt 5) |

---

## 4. Backtest im Strategietester

1. **Ansicht → Strategietester** (Strg+R).
2. Reiter **Einstellungen**:
   - Experte: `TrendBandEA\TrendBandEA`
   - Symbol: `XAUUSD`, Zeitrahmen: `M5`
   - Zeitraum: z. B. **letztes Jahr** (mindestens 6 Monate, besser 2 Jahre)
   - Modellierung: zuerst **„1 Minute OHLC"** (schnell), das Endergebnis mit **„Jeder Tick basierend auf echten Ticks"** bestätigen
   - Einzahlung: 10 000 USD, Hebel: wie auf deinem Konto
   - Optimierung: **deaktiviert**
3. Reiter **Parameter**: Vorgaben lassen.
4. **Start**.
5. Ergebnisse:
   - Reiter **Backtest** und **Diagramm**: Bericht von MetaTrader
   - Reiter **Journal**: Zeilen „TrendBandEA … Zusammenfassung" mit Trefferquote, Profit-Faktor, Drawdown, Sharpe und der Bewertung gegen die Ziele
   - Datei `…\MetaQuotes\Terminal\Common\Files\TrendBandEA\XAUUSD_20261113_Test_Bericht.txt` (Bericht und Monatsübersicht), dazu `_Monate.csv` und `_Journal.csv`

**Visuell prüfen:** Häkchen **Visualisierung** setzen. Dann siehst du die Trades im Chart. Den Indikator „Trend-Band MTF" im Testchart dazulegen, um Signale und Trades zu vergleichen.

---

## 5. Optimierung (ohne Curve-Fitting)

**Grundsatz:** Die Indikator-Regeln (EMA 20/50, SMA 50/100, 10 Kerzen) sind aus dem Stream bestätigt und werden **nicht** optimiert. Optimiert wird nur, wie der EA sie handelt, und das mit wenigen, groben Stufen.

| Eingabe | sinnvoller Bereich | Schritt |
|---|---|---|
| Gehandelte Signale | alle 3 | – |
| Geprüfte Zeitrahmen | Chart / Chart+M15+H1 / Chart bis H4 / kein Filter | – |
| Stop-Loss-Variante | Band / Prozent / Hoch-Tief | – |
| Ziel = Risiko × | 1,5 bis 4,0 | 0,5 |
| Puffer hinter dem Band | 0,00 bis 0,10 % | 0,02 |

Einstellungen im Tester:

- Optimierung: **„Schneller genetischer Algorithmus"** oder **„Langsamer vollständiger Algorithmus"** (bei so wenigen Kombinationen geht auch der vollständige).
- Kriterium: **„Benutzerdefiniertes Maximum"**. Der EA liefert dann den Profit-Faktor, aber **0**, wenn weniger als 30 Trades entstehen oder der Drawdown über 10 % liegt (Gruppe 8). So gewinnen keine Zufallstreffer mit 5 Trades.
- **Vorwärtstest:** 1/3 (siehe Abschnitt 6).

**Woran man Curve-Fitting erkennt:**

- Das beste Ergebnis liegt allein, die Nachbarwerte sind deutlich schlechter. Gut ist eine breite „Hochebene" ähnlicher Ergebnisse.
- Der Vorwärtszeitraum ist viel schlechter als der Optimierungszeitraum.
- Weniger als etwa 100 Trades im Optimierungszeitraum.
- Die Einstellung funktioniert nur auf einem Symbol oder nur in einem Jahr.

---

## 6. Walk-Forward

**Einfach (im Tester eingebaut):**

1. Reiter Einstellungen: **Vorwärts: 1/3**. Der Tester optimiert auf den ersten zwei Dritteln und testet die besten Einstellungen auf dem letzten Drittel.
2. Reiter **Vorwärtsergebnisse** ansehen. Gut ist, wenn Profit-Faktor und Trefferquote im Vorwärtszeitraum ähnlich bleiben.

**Gründlich (rollierend, von Hand):**

| Runde | Optimieren auf | Testen auf |
|---|---|---|
| 1 | Monate 1–12 | Monate 13–15 |
| 2 | Monate 4–15 | Monate 16–18 |
| 3 | Monate 7–18 | Monate 19–21 |
| 4 | Monate 10–21 | Monate 22–24 |

Für jede Runde die beste Einstellung aus dem Optimierungsfenster **unverändert** auf das folgende Testfenster anwenden und das Ergebnis notieren. Bewertet wird nur die Summe der Testfenster. Wechselt die „beste" Einstellung von Runde zu Runde stark, ist die Strategie nicht stabil.

---

## 7. Empfohlene Märkte und Zeitrahmen

| Markt | Zeitrahmen | Einschätzung |
|---|---|---|
| **XAUUSD** | **M5** (Vorgabe), M3, M15 | So im Stream gehandelt, Regeln dort nachgerechnet. M5 über zwei Jahre getestet (Abschnitt 10). |
| EURUSD, GBPUSD, USDJPY | M5, M15 | Gleiche Logik, aber ungetestet. Spreads sind relativ zum Stop klein, das hilft. |
| BTCUSD | M15 | Ungetestet. Wochenendhandel: Die Veraltet-Regel greift dann nicht. Hohe Spreads beim Broker beachten. |
| GER40 | M3, M5 | Im Stream gezeigt, aber nicht in deiner Zielliste. |

**Wichtig:** Diese Liste ist noch keine Empfehlung aus Testergebnissen. Erst wenn der Backtest je Markt die Ziele erreicht, wird sie dazu. Die Ziele (Profit-Faktor über 1,5, Trefferquote über 45 %, Chance-Risiko mindestens 1:3, Drawdown unter 10 %) sind Optimierungsziele und keine Garantie. Bei 1:3 reicht rechnerisch schon eine Trefferquote von 25 % für die Gewinnschwelle (ohne Kosten). 45 % Treffer **und** 1:3 gleichzeitig wären außergewöhnlich gut.

---

## 8. Dateien, die der EA schreibt

Alle im gemeinsamen Ordner `%APPDATA%\MetaQuotes\Terminal\Common\Files\TrendBandEA\` (bei Tests mit `_Test` im Namen):

| Datei | Inhalt |
|---|---|
| `<Symbol>_<Magic>_Journal.csv` | jede Entscheidung: SIGNAL, GEFILTERT (mit Status aller Zeitrahmen), AUSGELASSEN (mit Grund), ERÖFFNET (Kurs, Stop, Ziel, Lots, Rechnung), GESCHLOSSEN (Ergebnis), FEHLER, START, ENDE |
| `<Symbol>_<Magic>_Bericht.txt` | Kennzahlen, Bewertung gegen die Ziele, Monatsübersicht |
| `<Symbol>_<Magic>_Monate.csv` | Monatsübersicht für Excel |

CSV-Dateien: Trennzeichen `;`, Dezimalpunkt `.`.

**Definitionen der Kennzahlen:**

- **Drawdown:** größter Rückgang der Kurve „Startkapital + Ergebnisse", gemessen nur an geschlossenen Trades.
- **Sharpe je Trade:** Mittelwert ÷ Standardabweichung der Trade-Renditen.
- **Sharpe jährlich:** Sharpe je Trade × √(Trades pro Jahr). Das ist eine Schätzung.
- **Startkapital:** Kontostand beim Start abzüglich der Ergebnisse dieses EA. Laufen andere EAs auf demselben Konto, ist das eine Näherung.

---

## 9. Aufbau des Codes

```
mql5\
  Experts\TrendBandEA\TrendBandEA.mq5      Eingaben -> SStrategyConfig -> CTrendBandStrategy
  Indicators\TrendBandEA\TrendBandMTF.mq5  Anzeige (handelt nicht)
  Include\TrendBandEA\
    Core\Types.mqh             Verträge: Aufzählungen, Strukturen, kleine Helfer
    Core\Logger.mqh            CLogger: einheitliches Protokoll
    Market\MaSeries.mqh        CMaSeries: ein gleitender Durchschnitt
    Market\SymbolSpec.mqh      CSymbolSpec: Kurse, Rundung, Geldwert, Margin
    Signals\BandEngine.mqh     CBandEngine: Band, FLIP, Folgesignale (Kerze für Kerze)
    Signals\TfSnapshot.mqh     CTfSnapshot: Status, SMAs, EMA-Spalte eines Zeitrahmens
    Filters\StatusFilter.mqh   CStatusFilter: Zeitrahmen-Vorgaben, Filterentscheidung
    Risk\StopCalculator.mqh    CStopCalculator: Stop-Varianten, Ziel
    Risk\PositionSizer.mqh     CPositionSizer: feste Lots, Risiko %, Martingale
    Risk\PeriodGuard.mqh       CPeriodGuard: Kamikaze-Spielkapital je Periode, Perioden-Stopp
    Filters\MarketFilters.mqh  CMarketFilters: ATR-, Kaufman-, Volumen-, ADX-Filter
    Trade\PositionBook.mqh     CPositionBook: eigene offene Positionen
    Trade\TradeExecutor.mqh    CTradeExecutor: Orders über CTrade, nur eigene Magic Number
    Stats\TradeHistory.mqh     CTradeHistory: abgeschlossene eigene Trades
    Stats\Statistics.mqh       CStatistics: Kennzahlen, Monatsbericht, Dateien
    Stats\TradeJournal.mqh     CTradeJournal: CSV-Protokoll
    Strategy\TrendBandStrategy.mqh  CTrendBandStrategy: verbindet alles
    View\SignalLabels.mqh      CSignalLabels: Beschriftungen im Chart
    View\MtfTablePanel.mqh     CMtfTablePanel: Tabelle im Chart
tools\Deploy-MT5.ps1           kopieren und kompilieren
pine\TrendBandMTF_Prototype.pine  TradingView-Prototyp mit denselben Regeln
```

**Zustand nach Neustart:** Nichts wird in eigenen Dateien gespeichert, alles wird neu hergeleitet:

- **Signalzustand:** Die letzten 1500 Kerzen werden neu eingespielt.
- **Offene Positionen:** kommen vom Broker.
- **Statistik und Martingale-Stufe:** kommen aus der Konto-Historie.

**Einbau als Modus in einen anderen EA (für später vorgemerkt):** `CTrendBandStrategy` hat keine globalen Variablen und keine Eingaben. Ein anderer EA legt sie mit einer eigenen `SStrategyConfig` an und reicht `OnTick`, `OnTradeTransaction` und `Deinit` weiter. Für MultiScalper bzw. SL/TP Manager wird dazu deren Quellcode gebraucht.

---

## 10. Testergebnisse

### 10.1 Erster Backtest (13.11.2026, Vorgaben unverändert)

XAUUSD M5, 01.11.2025 bis 01.11.2026, RoboForex-Pro-Daten, Modellierung „1 Minute OHLC", 10 000 EUR, Hebel 1:100, 0,5 % Risiko je Trade.

| Kennzahl | Ergebnis | Ziel |
|---|---|---|
| Trades | 442 | – |
| Trefferquote | 29,9 % | > 45 % – nicht erreicht |
| Profit-Faktor | 1,14 | > 1,5 – nicht erreicht |
| Nettoergebnis | +2 110 EUR (+21 %) | – |
| Ø Gewinn / Ø Verlust | 127,47 / 47,47 = 2,69 | ≥ 3 – nicht erreicht |
| Max. Drawdown (geschlossene Trades) | 11,6 % | < 10 % – nicht erreicht |
| Längste Verlustserie | 15 | – |
| Sharpe jährlich (Schätzung) | 1,27 | – |

Aufschlüsselung aus dem Handelsprotokoll:

| Gruppe | Trades | Trefferquote | Profit-Faktor | Netto (EUR) |
|---|---|---|---|---|
| FLIP LONG | 51 | 21,6 % | 0,85 | −302 |
| FLIP SHORT | 48 | 31,2 % | 1,30 | +498 |
| LONG (Folgesignal) | 176 | 30,1 % | 1,05 | +272 |
| SHORT (Folgesignal) | 166 | 31,3 % | 1,30 | +1 577 |
| Ausstieg am Ziel | 109 | 100 % | – | +16 067 |
| Ausstieg am Stop | 272 | 0 % | – | −13 918 |
| Ausstieg durch Gegensignal | 60 | 36,7 % | 0,87 | −105 |

Weitere Zahlen:

- **Signale:** Von 4 312 Signalen hat der Statusfilter 3 329 aussortiert. 517 kamen, während schon eine Position in gleicher Richtung offen war.
- **Stop-Abstand:** im Median 9,99 USD, 90 % der Stops lagen unter 24,61 USD.
- **Technik:** Das Einspielen der Historie lief wie geplant. Zwei Orders lehnte der Server ab, weil der Markt geschlossen war; der EA hat das protokolliert und weitergearbeitet.

**Einordnung:**

- Die Regeln aus dem Stream ergeben ohne jede Anpassung ein leicht positives Jahr.
- Short-Signale schneiden in diesem Jahr deutlich besser ab als Long-Signale. Das kann am Markt dieses Jahres liegen und ist für sich noch kein Grund, Long abzuschalten.
- FLIP LONG ist die einzige Signalart mit Verlust.
### 10.2 Vergleich der wählbaren Varianten (14.11.2026)

Gleicher Zeitraum und gleiche Daten wie 10.1. Verglichen wurden alle 3 Signalarten mit allen 4 Filtervorgaben (12 Durchläufe, sonst Vorgaben). „Drawdown" ist hier der Wert des Strategietesters.

| Signale | Statusfilter | Trades | Netto (EUR) | Erwartung je Trade | Drawdown |
|---|---|---|---|---|---|
| Nur Folgesignale | Chart + M15 + H1 | 369 | **+3 039** | 8,23 | 7,1 % |
| FLIP und Folgesignale | Chart bis H4 | 235 | +2 871 | 12,22 | 6,6 % |
| Nur Folgesignale | Chart bis H4 | 201 | +2 620 | 13,03 | **5,2 %** |
| FLIP und Folgesignale (Vorgabe) | Chart + M15 + H1 (Vorgabe) | 442 | +2 110 | 4,77 | 11,8 % |
| Nur FLIP | nur Chart | 402 | +544 | 1,35 | 23,1 % |
| Nur FLIP | Chart + M15 + H1 | 101 | +425 | 4,21 | 11,2 % |
| Nur FLIP | Chart bis H4 | 52 | +83 | 1,60 | 7,5 % |
| Nur FLIP | kein Filter | 1 299 | −1 212 | −0,93 | 39,6 % |
| FLIP und Folgesignale | kein Filter | 2 086 | −2 990 | −1,43 | 43,2 % |
| FLIP und Folgesignale | nur Chart | 1 391 | −3 810 | −2,74 | 45,1 % |
| Nur Folgesignale | kein Filter | 1 353 | −4 486 | −3,32 | 46,7 % |
| Nur Folgesignale | nur Chart | 1 123 | −4 535 | −4,04 | 48,8 % |

**Wichtigste Erkenntnis:** Der Statusfilter über **höhere** Zeitrahmen ist der entscheidende Baustein. Ohne ihn (oder nur mit dem Chart-Zeitrahmen) verlieren alle Signalarten 12 bis 45 % des Kontos. Mit M15 und H1 (oder bis H4) liegen alle im Plus.

Einzeltest der besten Zeile („Nur Folgesignale, Chart + M15 + H1"):

| Kennzahl | Ergebnis |
|---|---|
| Trades | 369 |
| Trefferquote | 31,7 % |
| Profit-Faktor | 1,24 |
| Netto | +3 039 EUR (+30 %) |
| Ø Gewinn zu Ø Verlust | 2,66 |
| Max. Drawdown (geschlossene Trades) | 6,6 % |
| Längste Verlustserie | 13 |
| Sharpe jährlich (Schätzung) | 1,85 |

Weitere Zahlen aus diesem Lauf:

- **Richtung:** Long und Short sind beide im Plus (Profit-Faktor 1,18 bzw. 1,28).
- **Dateien:** liegen in `MT5\Backtests\2026-11-14_XAUUSD_M5_2025-11_bis_2026-11\`.

**Vorsicht:** Die beste Zeile wurde auf denselben Daten ausgewählt, auf denen sie getestet wurde. Deshalb folgt in 10.3 die Prüfung auf einem anderen Zeitraum.

### 10.3 Prüfung auf dem Vorjahr (01.11.2024 bis 01.11.2025)

Dieselben 12 Varianten, ohne jede Änderung, auf dem Jahr davor:

| Signale | Statusfilter | Trades | Netto (EUR) | Erwartung je Trade | Drawdown |
|---|---|---|---|---|---|
| Nur Folgesignale | Chart bis H4 | 193 | **+3 519** | 18,23 | **4,2 %** |
| FLIP und Folgesignale | Chart bis H4 | 236 | +3 505 | 14,85 | 5,6 % |
| FLIP und Folgesignale | Chart + M15 + H1 | 480 | +3 150 | 6,56 | 12,3 % |
| Nur Folgesignale | Chart + M15 + H1 | 389 | +2 337 | 6,01 | 9,2 % |
| FLIP und Folgesignale | nur Chart | 1 302 | +1 971 | 1,51 | 26,3 % |
| Nur Folgesignale | kein Filter | 1 274 | +1 523 | 1,20 | 18,6 % |
| Nur Folgesignale | nur Chart | 1 062 | +831 | 0,78 | 18,1 % |
| FLIP und Folgesignale | kein Filter | 1 942 | +779 | 0,40 | 32,4 % |
| Nur FLIP | Chart + M15 + H1 | 129 | +685 | 5,31 | 8,7 % |
| Nur FLIP | Chart bis H4 | 61 | +324 | 5,31 | 6,3 % |
| Nur FLIP | nur Chart | 375 | −421 | −1,12 | 21,2 % |
| Nur FLIP | kein Filter | 1 244 | −2 898 | −2,33 | 39,7 % |

Gold stieg in diesem Jahr stark. Deshalb verdienen hier auch Varianten ohne Filter etwas, allerdings mit hohem Drawdown.

**Einzeltests der stabilsten Variante „Nur Folgesignale, Chart bis H4"** (in beiden Jahren unter den besten drei, jeweils mit dem kleinsten Drawdown):

| Kennzahl | 11/2024 bis 11/2025 | 11/2025 bis 11/2026 | Ziel |
|---|---|---|---|
| Trades | 193 | 201 | – |
| Trefferquote | 37,8 % | 35,3 % | > 45 % |
| Profit-Faktor | **1,59** | 1,43 | > 1,5 |
| Netto | +3 519 EUR (+35 %) | +2 620 EUR (+26 %) | – |
| Ø Gewinn zu Ø Verlust | 2,61 | 2,62 | ≥ 3 |
| Max. Drawdown (geschlossene Trades) | **3,0 %** | **4,6 %** | < 10 % |
| Längste Verlustserie | 6 | 9 | – |
| Sharpe jährlich (Schätzung) | 2,79 | 2,18 | – |

### 10.4 Folgerung

- **Statusfilter bis H4** ist in beiden Jahren die stärkste Filtereinstellung. Er ist deshalb seit dem 14.11.2026 die Vorgabe im EA. Du hattest beim Filter „meine Empfehlung als Vorgabe" festgelegt.
- **Signale:** Bei der Signalart bleibt die Vorgabe wie gewünscht „wie im Video" (FLIP und Folgesignale). Mit dem Filter bis H4 liegt sie in beiden Jahren nur knapp hinter „nur Folgesignale" (+2 871 und +3 505 EUR, Drawdown 6,6 und 5,6 %). Wer den kleinsten Drawdown will, stellt „nur Folgesignale" ein.
- **Ziele:** Das Drawdown-Ziel (unter 10 %) ist in beiden Jahren erreicht. Das Profit-Faktor-Ziel (über 1,5) ist in einem von zwei Jahren erreicht. Die Trefferquote über 45 % und ein erzieltes Chance-Risiko von 3 werden nicht erreicht. Das erzielte Verhältnis liegt bei etwa 2,6, weil Spread, Kommission und vorzeitige Ausstiege die Gewinne kürzen.
- **Ungetestet:** andere Märkte (EURUSD, GBPUSD, USDJPY, BTCUSD) und die Modellierung mit echten Ticks.

### 10.5 Risiko je Trade (14.11.2026)

Wunsch des Nutzers: 5 bis 10 % pro Monat, Drawdown möglichst unter 30 %, höchstens 50 %. Getestet: Statusfilter bis H4, Risiko 0,5 bis 3 %, beide Signalvarianten, beide Jahre. Werte des Strategietesters (Netto auf 10 000 EUR / Drawdown):

| Risiko | FLIP+Folge 24/25 | FLIP+Folge 25/26 | Nur Folge 24/25 | Nur Folge 25/26 |
|---|---|---|---|---|
| 0,5 % | +3 505 / 5,6 % | +2 871 / 6,6 % | +3 519 / 4,2 % | +2 620 / 5,2 % |
| 1,0 % | +8 134 / 11,1 % | +6 634 / 10,2 % | +8 707 / 8,2 % | +6 579 / 10,9 % |
| 1,5 % | +14 184 / 9,3 % | +11 501 / 15,0 % | +14 835 / 12,0 % | +11 161 / 16,3 % |
| 2,0 % | +21 512 / 12,3 % | +16 934 / 13,3 % | +22 777 / 15,5 % | +16 511 / 21,3 % |
| 2,5 % | +31 034 / 15,1 % | +23 628 / 16,4 % | +32 756 / 13,0 % | +23 228 / 26,1 % |
| 3,0 % | +43 802 / 17,8 % | +30 381 / 19,4 % | +45 230 / 15,4 % | +30 424 / 30,5 % |

Einzeltests mit FLIP und Folgesignalen (Drawdown hier nach der strengeren Rechnung des EA, vom höchsten Kontostand aus):

| Risiko | Jahr | Netto | ≈ pro Monat | Drawdown | Monate im Minus | schlechtester Monat | PF |
|---|---|---|---|---|---|---|---|
| 1 % | 24/25 | +81 % | 5,1 % | 10,1 % | 3 von 11 | −5,3 % | 1,45 |
| 1 % | 25/26 | +66 % | 4,3 % | 12,2 % | 4 von 12 | −8,5 % | 1,40 |
| 2 % | 24/25 | +215 % | 10,0 % | 20,0 % | 3 von 11 | −11,1 % | 1,46 |
| 2 % | 25/26 | +169 % | 8,6 % | 24,2 % | 4 von 12 | −16,4 % | 1,39 |

**Folgerung:**

- **Version 1.01:** Die Vorgabe ist 2 % Risiko je Trade.
- **Set-Dateien** (`MT5\Set-Dateien\`, erzeugt mit `MT5\tools\New-SetFiles.ps1`): „Standard 2 %“ und „Vorsichtig 1 %“.
- **Schnellstart** für den Demotest: `SCHNELLSTART_Demo.md` im Projektordner.

### 10.6 Grafischer Bericht „Lauf 1“ (14.11.2026)

**Ab Version 1.02** exportiert der EA jeden Testlauf, sobald die Eingabe „Testläufe exportieren: Name des Laufs“ gesetzt ist. `MT5\tools\build_backtest_report.py` baut daraus:

- einen eigenständigen HTML-Bericht
- eine Set-Datei je Einstellung, mit derselben Nummer wie im Bericht

**Lauf 1:** 2 Signalarten × 4 Filter × Risiko 1/2/3 %, XAUUSD M5, 01.11.2024 bis 01.11.2026 am Stück. Bericht und Set-Dateien liegen in `MT5\Backtests\2026-11-14_Lauf1_XAUUSD_M5_2Jahre\`.

**Ergebnisse:**

- Beste Kombination: „Nur Folgesignale, Filter bis H4“.
  - Bei 2 % Risiko (Nr. 1020): 9,5 % pro Monat, Drawdown 19,2 %, Profit-Faktor 1,44, 17 Plus- und 6 Minusmonate.
- „Nur Chart“ und „Kein Filter“ verlieren in allen Varianten 50 bis 99 %.

**Neuen Lauf auswerten:**

1. Im Strategietester die Eingabe „Testläufe exportieren“ auf einen neuen Namen setzen, z. B. `Lauf2`.
2. Optimierung starten.
3. Danach ausführen:

```
python -I tools\build_backtest_report.py "%APPDATA%\MetaQuotes\Terminal\Common\Files\TrendBandEA\Export\Lauf2" "Backtests\<Datum>_Lauf2" --lauf 2 --titel "Lauf 2"
```

### 10.7 Lauf 2 bis 4: Chance-Risiko, Stop-Varianten, Zusatzfilter (14.11.2026)

Alle Läufe: XAUUSD M5, 01.11.2024 bis 01.11.2026, 1-Minute-OHLC, 10 000 EUR, 2 % Risiko, Statusfilter „Chart bis H4“. Berichte mit Set-Dateien in `MT5\Backtests\2026-11-14_Lauf2…`, `…_Lauf3…`, `…_Lauf4…`.

**Lauf 2 – Chance-Risiko 1:2 bis 1:7, beide Signalarten:**
- „Nur Folgesignale“ ist in jeder Stufe besser als „FLIP + Folgesignale“.
- Nr. 2009 (Nur Folgesignale, 1:4): 10,1 % pro Monat, Drawdown 19,3 %, 17 Plus- und 6 Minusmonate, schlechtester Monat −13,1 %.

**Lauf 3 – Stop-Varianten × Chance-Risiko 1:4 bis 1:10:**

| Stop | 1:4 | 1:7 | 1:10 | Drawdown |
|---|---|---|---|---|
| Hinter dem Band | 10,1 %/Monat, 17/6 Monate | 12,2 %, 16/7 | 12,0 %, 14/9 | 19 bis 25 % |
| Prozent (0,30 %) | 8,7 %, 16/7 | 12,1 %, 14/9 | 11,0 %, 14/9 | 20 bis 22 % |
| Hoch/Tief (10 Kerzen) | 9,4 %, 17/6 | 11,3 %, 15/8 | 12,1 %, 15/8 | 25 bis 26 % |

- Ab 1:7 steigt der Monatsdurchschnitt kaum noch. Die Zahl der Minusmonate steigt, weil weniger Trades ihr Ziel erreichen.
- Der Band-Stop bleibt die Vorgabe. 1:4 hat die wenigsten Minusmonate, 1:7 den höchsten Ertrag.

**Lauf 4 – Zusatzfilter (alle 16 Kombinationen aus ATR, Kaufman, Volumen, ADX), Nur Folgesignale, Band-Stop, 1:4:**

| Nr. | Filter | Ø Monat | Drawdown | Plus/Minus | Schlechtester Monat | Profit-Faktor |
|---|---|---|---|---|---|---|
| 4001 | ohne | 10,1 % | 19,3 % | 17/6 | −13,1 % | 1,55 |
| 4002 | ADX | 10,2 % | 16,6 % | 15/8 | −7,1 % | 1,88 |
| **4010** | **ATR + ADX** | **10,1 %** | **13,7 %** | 16/7 | **−7,1 %** | **2,02** |
| 4014 | ATR + Kaufman + ADX | 7,2 % | 13,1 % | 18/5 | −4,2 % | 2,11 |
| 4011 | ATR + Volumen | 5,9 % | 19,1 % | 20/3 | −5,8 % | 1,57 |

- **ATR + ADX (Nr. 4010)** behält den Ertrag und senkt den Drawdown von 19,3 auf 13,7 % und den schlechtesten Monat von −13,1 auf −7,1 %. Neue Empfehlung.
- Der Volumen-Filter (Tick-Volumen) kostet viel Ertrag.
- Achtung: Die Filterwerte sind auf denselben zwei Jahren gewählt, auf denen getestet wurde. Ein Teil des Vorteils kann Zufall sein.

### 10.8 Kamikaze-Modus (14.11.2026, ab Version 1.04)

**Idee:** Sehr hohes Risiko, aber jede Periode (Monat oder Tag) nur mit einem festen Spielkapital, z. B. 10 000. Gewinne darüber gelten als abgehoben. Ein Totalverlust kostet höchstens das Spielkapital einer Periode.

**So funktioniert es im EA (Gruppe „6b · Kamikaze-Modus“):**
- **Spielkapital je Periode:** Zu Beginn jeder Periode zählt nur das Spielkapital. Alles darüber bleibt als Reserve auf dem Konto und wird nicht riskiert. Die Losgröße rechnet mit Spielkapital plus Ergebnis der laufenden Periode.
- **Nach einem Crash:** Die nächste Periode beginnt wieder mit dem vollen Spielkapital aus der Reserve. Ist keine Reserve da, zählt der Kontostand.
- **Perioden-Stopp:** Fällt das Periodenkapital unter 20 % des Starts, macht der EA bis zur nächsten Periode keine neuen Trades. Optional gibt es auch ein Periodenziel.
- Der Zustand steht in globalen Variablen des Terminals und übersteht einen Neustart.
- Gemessen wird das ganze Konto. Den Kamikaze-Modus deshalb auf einem eigenen Demokonto laufen lassen.

**Set-Dateien:** `MT5\Backtests\2026-11-14_Kamikaze_XAUUSD_M5\Set-Dateien\K1 … K5`. Grundlage ist Nr. 4010, Spielkapital 10 000, Lots-Obergrenze 50.

**Ergebnisse im Strategietester** (EA 1.04, gleicher Zeitraum; Monatsergebnis in % des Spielkapitals; Monatstabelle in `Monatsergebnisse_Prozent_vom_Spielkapital.csv`):

| Set | Einstellung | Ø Monat | **Median Monat** | Plus/Minus | Schlechtester | Bester |
|---|---|---|---|---|---|---|
| **K1** | 2 % + Martingale ×2, 3 Stufen, Monat | 52 % | **26 %** | **19/4** | **−35 %** | +249 % |
| K2 | 5 % + Martingale ×2, 3 Stufen, Monat | 137 % | 56 % | 17/6 | −83 % | +808 % |
| K3 | 10 %, Monat | 81 % | 28 % | 15/8 | −35 % | +832 % |
| K4 | 20 %, Monat | 276 % | 47 % | 13/10 | −65 % | +4517 % |
| K5 | 10 %, **Tag** | je Tag 10 % | je Tag −1,8 % | 62/73 Tage | −34 % am Tag | +122 % am Tag |

**Lesart:**
- Der Durchschnitt wird von wenigen Riesenmonaten getrieben (z. B. +4517 % im Januar 2026 bei K4). Der **Median** ist der typische Monat.
- **K1** hat die wenigsten Minusmonate und den kleinsten schlechtesten Monat. Ein typischer Monat bringt etwa 25 %.
- **K5 (Tag):** Mehr Tage enden im Minus als im Plus. Gewinne kommen von wenigen sehr guten Tagen. Auf den Monat gerechnet liegt K5 bei einem Median von etwa 31 % und 16/7 Monaten, aber täglich Gewinne abheben klappt meist nicht.
- Der Simulator im Bericht von Lauf 4 sagte dasselbe voraus (K1: Median 25 %, 20/3 Monate, schlechtester −35 %). Der EA bestätigt ihn.
- **Alle Zahlen gelten nur für die Vergangenheit** und für Filter, die auf denselben Daten gewählt wurden. Bei 5 bis 20 % Risiko je Trade sind Totalverluste des Spielkapitals jederzeit möglich. Nur auf Demo.

### 10.9 BTCUSD (15.11.2026, Lauf 5 bis 9)

Gleiche Testbedingungen wie bei Gold (1 Minute OHLC, 10 000 EUR, 01.11.2024 bis 01.11.2026). Berichte in `MT5\Backtests\2026-11-15_Lauf5_BTCUSD_M15` bis `..._Lauf9_...`.

**Schritt 1: Gold-Einstellungen unverändert auf BTCUSD.** 4010, 3004 und 2009 verlieren auf M5 (−17 bis −36 %) und H1 (−10 bis −39 %). Auf M15 liegen alle acht geprüften Varianten im Plus (+75 bis +122 %).

**Schritt 2: eigene Optimierung je Zeitrahmen** (Signale × Statusfilter × Chance-Risiko 1:3 bis 1:7 × ATR × ADX, je 120 Einstellungen, 2 % Risiko):

| Zeitrahmen | Bestes Ergebnis | Ø Monat | Max. DD | PF |
|---|---|---|---|---|
| **M15** (Nr. 5108) | +187 % | 4,5 % | 18,7 % | 1,76 |
| M5 (Nr. 6059) | +88 % | 2,7 % | 24,3 % | 1,30 |
| H1 (Nr. 7066) | +23 % | 0,9 % | 20,8 % | 1,10 |
| M1 (Nr. 10050, Lauf 10) | +252 % | 5,4 % | 48,7 % | 1,51 |

M1 bringt am meisten, aber nur dank eines Ausreißer-Monats (+91 %). Der Kontostand lag 19 von 24 Monaten unter dem Start, zeitweise −48,7 %. Die Erholung dauerte 578 Tage. Außerdem ist „1 Minute OHLC“ auf dem M1-Chart besonders grob: Stop und Ziel in derselben Minute werden nur geschätzt. Nicht empfohlen.

Sieger auf M15: nur Folgesignale, Statusfilter bis H4, ADX an, ATR aus, Stop Band, Ziel 1:5. Die Nachbarn (1:6, ATR+ADX) liegen ebenfalls bei +130 bis +145 %.

**Risiko (Lauf 8):** 2 % → 4,5 %/Monat, DD 18,7 % · **3 % → 6,4 %/Monat, DD 27,2 % (Empfehlung Nr. 8002)** · 4 % → 8,1 %/Monat, DD 35,1 %.

**Gegentest 01.11.2022 bis 01.11.2024 (Lauf 9):** dieselbe Einstellung mit 2 % brachte nur +9,9 % (PF 1,15, DD 26 %, etwa 2 Trades im Monat). Mit ATR-Filter +14,5 %. Die Strategie verliert dort nicht, aber der größte Teil des Ergebnisses aus 2024 bis 2026 ist Anpassung an diese Jahre. Bei Gold war der Gegentest stabiler.

**Grundeinstellungen auf BTCUSD H1** (FLIP + Folge, bis H4, 1:3, ohne Zusatzfilter): −58 %, DD 64 %. Nicht verwenden.

Set-Dateien und Infotext: `MT5\Empfohlene_Einstellungen\2026-11-15_BTCUSD\`, in MetaTrader unter `Presets\TrendBandEA_BTCUSD_2026-11-15`.

## 11. Grenzen und offene Punkte

- **Vorwarnung „Kreuzung":** ihre Formel ist angenommen. Deshalb zählt sie in der Vorgabe nicht („Nur Grundstatus").
- **Spalte „SMAs" der Tabelle:** ihre Formel ist unbekannt. Der Indikator zeigt die Reihenfolge-Variante, der EA nutzt die Spalte nicht.
- **Stop-Band des Originals:** noch nicht gesehen (Bild angekündigt).
- **Maiks Trades im Stream:** von Hand gesetzt (Kaufzone, Fibonacci-Ziele). Der EA handelt dagegen nur die Indikatorsignale, nicht seine Handentscheidungen.
- **Andere Kursdaten:** Kerzen deines Brokers weichen von OANDA (TradingView) leicht ab. Einzelne Signale können sich um eine Kerze verschieben.
- **MT4-Fassung:** folgt als Nächstes mit demselben Klassenaufbau.
