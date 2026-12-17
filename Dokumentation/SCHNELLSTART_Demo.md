# Trend-Band EA – Schnellstart für den Demotest

Stand 14.11.2026, **Version 1.04** (MetaTrader 5). Eine MT4-Fassung gibt es noch nicht.

## Empfohlene Einstellung für den Demotest: Nr. 4010 (neu)

**Set-Datei:** `4010_TrendBandEA_XAUUSD_M5_ATR_ADX.set` im Ordner **TrendBandEA_Lauf4**

**Einstellungen:** wie Nr. 2009, zusätzlich mit ATR-Filter und ADX-Filter. Also: nur Folgesignale, Statusfilter Chart bis H4, Stop hinter dem Band, Ziel 1:4, 2 % Risiko je Trade, keine Martingale.

- **ATR-Filter:** handelt nur, wenn die Schwankung normal ist, nicht in toten oder wilden Phasen.
- **ADX-Filter:** handelt nur bei genug Trendstärke in Handelsrichtung.

**So legst du sie auf (MetaTrader 5, dein Demokonto):**

1. Chart **XAUUSD** öffnen und auf **M5** stellen.
2. Im Navigator **Expert Advisors → TrendBandEA → TrendBandEA** auf den Chart ziehen.
3. Reiter **Allgemein**: Häkchen bei **Algo Trading erlauben**.
4. Reiter **Eingaben**: unten rechts **Laden**, dann den Ordner **TrendBandEA_Lauf4** öffnen, die Datei **4010_…ATR_ADX.set** wählen und **Öffnen** klicken. Danach **OK**.
5. Oben in der Symbolleiste **Algo-Handel** einschalten (grün).

Im Reiter „Experten“ steht dann „1500 Kerzen eingespielt“. Ab da handelt der EA selbstständig.

**Läuft schon Nr. 2009 auf deinem Demokonto?** Dann kannst du 4010 auf einem zweiten XAUUSD-M5-Chart daneben laufen lassen. Die Magic Numbers sind verschieden (20262009 und 20264010).

**Was der Test über zwei Jahre (11/2024 bis 11/2026, Startkapital 10.000) ergab:**

| Frage | **Nr. 4010 (neu)** | Nr. 2009 (bisher) |
|---|---|---|
| Trades | etwa **10 pro Monat**, also etwa **0,5 pro Handelstag** | etwa 14 bis 15 pro Monat, 0,7 pro Handelstag |
| Ø pro Monat (mit Zinseszins) | **10,1 %** | 10,1 % |
| Jahr 1 / Jahr 2 | +152 % / +297 % | +214 % / +219 % |
| Monate im Plus / im Minus | 16 / 7 | 17 / 6 |
| Ø Plusmonat / Ø Minusmonat | +17,9 % / **−2,7 %** | +18,6 % / −5,5 % |
| Schlechtester Monat | **−7,1 %** | −13,1 % |
| Minusmonate hintereinander (max) | 2 | 1 |
| Tiefster Kontostand gegenüber Start | **−2,0 %** | −4,1 % |
| Monate, die unter dem Startkapital endeten | 0 | 0 |
| Max. Drawdown | **13,7 %** | 19,3 % |
| Längste Erholung bis zu einem neuen Höchststand | 97 Tage | 77 Tage |
| Verluste in Folge (max) / Gewinne in Folge (max) | 6 / 7 | 8 / 9 |
| Trefferquote / Profit-Faktor | 37,4 % / **2,02** | 34,6 % / 1,55 |

**Kurz:** gleicher Ertrag, aber Minusmonate nur halb so tief und deutlich weniger Drawdown. Der Ertrag ist allerdings ungleicher auf die zwei Jahre verteilt. Die Filterwerte sind auf denselben Daten gewählt, auf denen getestet wurde. Genau das soll der Demotest zeigen.

**Wichtig zu den Minusmonaten:**

- **Kein Monat mit Gewinn-Fresser:** Ein Minusmonat hat im Test nie die Gewinne der Vormonate ganz aufgefressen.
- **Unter dem Startkapital:** Das Konto lag nur ganz am Anfang kurz darunter (−4 %).
- **Startzeitpunkt zählt:** Fällt dein Start genau in einen schlechten Monat, kannst du am Ende des ersten Monats im Minus sein (schlimmstenfalls etwa −13 %).
- **Losgröße:** Sie ändert nicht, *welche* Monate negativ sind, nur *wie tief*. Mit 1 % Risiko sind die Minusmonate etwa halb so tief, die Rendite aber auch etwa halb so hoch.
- **Kein Monat ohne Minus:** Eine Einstellung ganz ohne Minusmonat gab es in keinem Test.

**Chance-Risiko 1:4:** Das Ziel (Take-Profit) liegt viermal so weit vom Einstieg wie der Stop-Loss. Es gibt ein festes Ziel je Trade, keine Teilschließung und keinen Trailing-Stop. Im Test lag 1:4 bei Rendite und Gleichmäßigkeit vorne. Bei 1:6 und 1:7 war der Gewinn höher, kam aber fast nur aus einem der beiden Jahre.

**Berichte zum Vergleichen:**

- Lauf 1, Signale, Filter und Risiko: `MT5\Backtests\2026-11-14_Lauf1_XAUUSD_M5_2Jahre\Bericht_TrendBandEA_Lauf1.html`
- Lauf 2, Chance-Risiko 1:2 bis 1:7: `MT5\Backtests\2026-11-14_Lauf2_XAUUSD_M5_ChanceRisiko\Bericht_TrendBandEA_Lauf2.html`
- Lauf 3, Stop-Varianten × Chance-Risiko 1:4 bis 1:10: `MT5\Backtests\2026-11-14_Lauf3_XAUUSD_M5_StopUndZiel\Bericht_TrendBandEA_Lauf3.html`
- Lauf 4, Zusatzfilter ATR, Kaufman, Volumen, ADX: `MT5\Backtests\2026-11-14_Lauf4_XAUUSD_M5_Zusatzfilter\Bericht_TrendBandEA_Lauf4.html`

Alle öffnen sich per Doppelklick im Browser. Jeder Bericht hat unten einen **Kamikaze-Simulator**: Wähle eine Einstellung, dann Risiko, Monats- oder Tagesreset, Martingale und Hebel. Der Simulator zeigt, was dabei herausgekommen wäre.

## Kamikaze-Modus (nur Demo, ab Version 1.04)

**Idee:** sehr hohes Risiko, aber jeden Monat (oder Tag) nur mit festem Spielkapital, z. B. 10 000. Was darüber liegt, gilt als abgehoben und wird nicht riskiert. Nach einem Crash startet die nächste Periode wieder mit 10 000 aus dieser Reserve.

**Set-Dateien:** Ordner **TrendBandEA_Kamikaze** (beim „Laden“ im EA-Fenster bzw. im Strategietester), Grundlage Nr. 4010.

| Set | Einstellung | Typischer Monat (Median) | Ø Monat | Plus/Minus | Schlechtester Monat |
|---|---|---|---|---|---|
| **K1** | 2 % + Martingale ×2, 3 Stufen | **+26 %** | +52 % | **19 / 4** | **−35 %** |
| K2 | 5 % + Martingale ×2, 3 Stufen | +56 % | +137 % | 17 / 6 | −83 % |
| K3 | 10 % | +28 % | +81 % | 15 / 8 | −35 % |
| K4 | 20 % | +47 % | +276 % | 13 / 10 | −65 % |
| K5 | 10 %, Spielkapital je **Tag** | Tag: −1,8 % (Monat: +31 %) | Tag: +10 % | 62 / 73 Tage | −34 % an einem Tag |

(Strategietester, EA 1.04, 11/2024 bis 11/2026, Monatsergebnis in % des Spielkapitals.)

**So liest du das:**

- **Durchschnitt vs. Median:** Der Durchschnitt kommt von wenigen Riesenmonaten, z. B. +4517 % im Januar 2026 bei K4. Ein **typischer** Monat ist der Median.
- **Empfehlung für den Kamikaze-Test: K1.** Sie hat die meisten Plusmonate und den kleinsten Absturz.
- **K2 und K4** bringen mehr, verlieren aber in schlechten Monaten 65 bis 83 % des Spielkapitals.
- **Täglich abheben (K5):** Mehr Tage enden im Minus als im Plus. Gewinn kommt von wenigen sehr guten Tagen.
- **Eigenes Demokonto** für den Kamikaze-Modus nehmen. Er misst den Kontostand des ganzen Kontos.

**Aufspielen:** wie oben, nur im Reiter Eingaben den Ordner **TrendBandEA_Kamikaze** und z. B. **K1_…Martingale.set** laden. Spielkapital und Perioden-Stopp stehen in der Gruppe **„6b · Kamikaze-Modus“**.

**Wie getestet wurde:**

- MetaTrader 5 bietet fünf Modellierungen: „Jeder Tick basierend auf echten Ticks“ (am genauesten, braucht viel Speicher und Zeit), „Jeder Tick“ (erzeugte Ticks), „1 Minute OHLC“, „Nur Eröffnungspreise“ und „Mathematische Berechnungen“.
- Getestet wurde mit **„1 Minute OHLC“**. Das passt zu diesem EA: Er entscheidet nur bei Kerzenschluss, und Stop und Ziel werden innerhalb jeder Minute geprüft.
- Eine Gegenprüfung mit echten Ticks ist sinnvoll. Sie braucht aber mehrere GB freien Speicher.

## Grafischer Backtest-Bericht (Lauf 1)

**Bericht** (Doppelklick öffnet ihn im Browser, kein Internet nötig, kann weitergeschickt werden):
`MT5\Backtests\2026-11-14_Lauf1_XAUUSD_M5_2Jahre\Bericht_TrendBandEA_Lauf1.html`

**Inhalt:** 24 Einstellungen, nummeriert 1001 bis 1024. Getestet auf XAUUSD M5 vom 01.11.2024 bis 01.11.2026, zwei Jahre am Stück mit Zinseszins.

**Set-Dateien mit derselben Nummer:**

- im Berichtsordner unter `MT5\Set-Dateien\`
- in MetaTrader unter `MQL5\Presets\TrendBandEA_Lauf1\` (beim „Laden“ im EA-Fenster)
- in MetaTrader unter `MQL5\Profiles\Tester\TrendBandEA_Lauf1\` (beim „Laden“ im Strategietester)

**Jede Set-Datei hat ihre eigene Magic Number** („2026“ + Nummer, z. B. 1020 → 20261020). Mehrere Einstellungen können also nebeneinander laufen.

| Nr. | Einstellung | Ø pro Monat | Max. Drawdown | Monate + / − | schlechtester Monat |
|---|---|---|---|---|---|
| 1019 | Nur Folgesignale, Filter bis H4, 1 % | 4,9 % | 10,0 % | 17 / 6 | −6,8 % |
| **1020** | **Nur Folgesignale, Filter bis H4, 2 %** | **9,5 %** | **19,2 %** | **17 / 6** | **−13,3 %** |
| 1021 | Nur Folgesignale, Filter bis H4, 3 % | 13,9 % | 27,6 % | 17 / 6 | −19,5 % |
| 1008 | FLIP + Folgesignale, Filter bis H4, 2 % (= „Standard 2 %“ unten) | 9,4 % | 24,8 % | 16 / 7 | −16,7 % |

**Für deinen Demotest empfohlen: Nr. 1020.** Sie bringt etwa dieselbe Rendite wie der Standard, hat aber weniger Drawdown. Ohne den Statusfilter höherer Zeitrahmen („Nur Chart“, „Kein Filter“) verlieren alle Varianten 50 bis 99 %.

## 1. Was du brauchst

| Was | Wert |
|---|---|
| Plattform | MetaTrader 5 (RoboForex MT5, dein Demokonto) |
| Symbol | **XAUUSD** (Gold) |
| Zeitrahmen | **M5** |
| EA | `TrendBandEA` (im Navigator unter Expert Advisors → TrendBandEA) |
| Set-Datei | `TrendBandEA_XAUUSD_M5_Standard_2Prozent.set` (oder `..._Vorsichtig_1Prozent.set`) |
| Optional | Indikator `Trend-Band MTF` (Navigator → Indikatoren → TrendBandEA) zum Mitschauen |

Der EA und die Set-Dateien sind in deinem MetaTrader 5 schon installiert und kompiliert. Du musst nichts kopieren.

## 2. Wo die Dateien liegen

**Projektordner (Quellcode, Anleitungen, Testergebnisse)**
`(Ordner dieses Projekts)`

| Was | Pfad im Projektordner |
|---|---|
| EA-Quellcode (neueste Version) | `MT5\mql5\Experts\TrendBandEA\TrendBandEA.mq5` |
| Indikator-Quellcode | `MT5\mql5\Indicators\TrendBandEA\TrendBandMTF.mq5` |
| Bausteine (Klassen) | `MT5\mql5\Include\TrendBandEA\` |
| Set-Dateien | `MT5\Set-Dateien\` |
| Ausführliche Anleitung | `Dokumentation\TrendBandEA_Anleitung.md` |
| Backtest-Berichte | `MT5\Backtests\` |
| Installation und Kompilieren | `MT5\tools\Deploy-MT5.ps1` |
| Set-Dateien neu erzeugen | `MT5\tools\New-SetFiles.ps1` |

**Im MetaTrader-5-Datenordner (dort, wo MT5 die Dateien benutzt)**
`%USERPROFILE%\AppData\Roaming\MetaQuotes\Terminal\5FFA568149E88FCD5B44D926DCFEAA79\MQL5\`

| Was | Pfad |
|---|---|
| EA (fertig kompiliert) | `Experts\TrendBandEA\TrendBandEA.ex5` |
| Indikator | `Indicators\TrendBandEA\TrendBandMTF.ex5` |
| Set-Dateien für den Chart | `Presets\TrendBandEA_XAUUSD_M5_*.set` |
| Set-Dateien für den Strategietester | `Profiles\Tester\TrendBandEA_XAUUSD_M5_*.set` |
| Protokoll, Bericht, Monatsübersicht | `..\..\Common\Files\TrendBandEA\` (also `…\MetaQuotes\Terminal\Common\Files\TrendBandEA\`) |

## 3. EA auf das Demokonto legen (Schritt für Schritt)

1. MetaTrader 5 öffnen und prüfen, dass oben im Fenstertitel **Demokonto** steht.
2. **Datei → Neuer Chart → XAUUSD** öffnen. Oben in der Leiste **M5** anklicken.
3. Im **Navigator** (Strg+N) unter **Expert Advisors → TrendBandEA** den Eintrag **TrendBandEA** auf den Chart ziehen.
4. Im Fenster, das sich öffnet:
   - Reiter **Allgemein**: Häkchen bei **Algo Trading erlauben**.
   - Reiter **Eingaben**: unten rechts **Laden** → `TrendBandEA_XAUUSD_M5_Standard_2Prozent.set` wählen → **Öffnen**.
   - **OK** klicken.
5. Oben in der Symbolleiste den Knopf **Algo-Handel** einschalten (Symbol wird grün).
6. Oben rechts im Chart erscheint ein kleiner Hut. Ist er blau, läuft der EA. Links oben im Chart steht ein Info-Text mit Band, letztem Signal, Statusfilter und Kennzahlen.
7. Reiter **Experten** unten im Werkzeugfenster: Dort steht nach ein paar Sekunden „1500 Kerzen eingespielt“. Ab dann wartet der EA auf das nächste Signal.

**Optional zum Mitschauen:** Den Indikator **Trend-Band MTF** auf denselben Chart ziehen. Er zeigt Band, FLIP/LONG/SHORT-Beschriftungen und die Tabelle M1 bis D1 wie im Stream.

**Wichtig:**

- **Ein Chart, ein EA, eine Magic Number.** Willst du Standard und Vorsichtig gleichzeitig laufen lassen, nimm zwei XAUUSD-M5-Charts. Die Set-Dateien haben schon verschiedene Magic Numbers (20261113 und 20261114).
- **PC muss laufen.** Der EA handelt nur, solange MetaTrader läuft und online ist. Schaltest du den PC ab, stellt er beim nächsten Start seinen Zustand selbst wieder her (offene Positionen, Statistik, Signalzustand).

## 4. Welche Set-Datei?

Beide: FLIP und Folgesignale (wie im Video), Statusfilter Chart bis H4, Stop hinter dem Band, Ziel 3 × Risiko, keine Martingale.

| | **Standard 2 %** | **Vorsichtig 1 %** |
|---|---|---|
| Risiko je Trade | 2 % des Kontostands | 1 % des Kontostands |
| Test 11/2024–11/2025 | **+215 %** (≈ 10 % pro Monat) | +81 % (≈ 5,1 % pro Monat) |
| Test 11/2025–11/2026 | **+169 %** (≈ 8,6 % pro Monat) | +66 % (≈ 4,3 % pro Monat) |
| Größter Drawdown | 20 % bzw. 24 % | 10 % bzw. 12 % |
| Schlechtester Monat | −11 % bzw. −16 % | −5 % bzw. −8,5 % |
| Monate im Minus | 3 von 11 bzw. 4 von 12 | 3 von 11 bzw. 4 von 12 |
| Profit-Faktor | 1,46 bzw. 1,39 | 1,45 bzw. 1,40 |
| Trefferquote | 36 % bzw. 34 % | 36 % bzw. 34 % |
| Längste Verlustserie | 7 bzw. 11 Trades | 7 bzw. 11 Trades |

(„pro Monat" = mit Zinseszins aus dem Jahresergebnis zurückgerechnet. Drawdown streng gerechnet vom höchsten Kontostand aus.)

**So liest du das:**

- **Viele kleine Verluste, wenige große Gewinne.** Nur etwa jeder dritte Trade gewinnt, dafür aber etwa das 2,6-Fache eines Verlusts. Verlustserien von 7 bis 11 Trades kamen vor.
- **Nicht jeder Monat ist im Plus.** In beiden Jahren war etwa jeder dritte Monat negativ. Das Jahresergebnis war trotzdem klar positiv, weil einzelne Monate sehr stark waren (z. B. +61 % im Oktober 2025 bei 2 %).
- **Risiko anpassen:** Du stellst **nicht** die Lots ein, sondern „Risiko je Trade in % des Kontos“ (Gruppe 6). Der EA rechnet die Lots für jeden Trade selbst aus. Doppeltes Risiko ergab im Test etwa doppelte Rendite und etwa doppelten Drawdown.
- **3 % Risiko** ergab im Test etwa +300 bis +440 % pro Jahr. Der Drawdown lag aber schon nahe an deiner 30-%-Grenze. Höher würde ich nicht gehen.
- **30 % pro Monat** würde etwa 6 bis 8 % Risiko je Trade verlangen. Eine Verlustserie von 11 Trades würde das Konto dann um mehr als die Hälfte drücken.

**Grenzen der Tests:**

- XAUUSD M5 über zwei Jahre, Modellierung „1 Minute OHLC“, Daten von RoboForex.
- Andere Märkte sind ungetestet.
- Echte Spreads, Slippage und Requotes können die Ergebnisse auf dem Demokonto verschlechtern.
- Vergangene Ergebnisse sind keine Garantie für die Zukunft.

## 5. Was du während des Demotests anschauen kannst

- **Info-Text im Chart:** Trades, Trefferquote, Profit-Faktor, Netto und Drawdown laufend.
- **Handelsprotokoll:** `…\MetaQuotes\Terminal\Common\Files\TrendBandEA\XAUUSD_20261113_Journal.csv` (in Excel öffnen). Jede Entscheidung steht dort mit Grund, also auch, warum ein Signal *nicht* gehandelt wurde.
- **Bericht mit Monatsübersicht:** Er entsteht, wenn du den EA vom Chart nimmst oder MetaTrader schließt: `…_Bericht.txt` und `…_Monate.csv` im selben Ordner.

## 6. Eigene Tests im Strategietester

1. **Strg+R**, Experte `TrendBandEA\TrendBandEA.ex5`, Symbol XAUUSD, M5, Modellierung „1 Minute OHLC“, Optimierung „Deaktiviert“.
2. Reiter **Eingaben** → Rechtsklick → **Laden** → Set-Datei wählen.
3. **Test starten**. Der Bericht landet im selben Common-Ordner (Name mit `_Test`).
