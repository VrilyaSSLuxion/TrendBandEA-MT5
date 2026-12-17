//+------------------------------------------------------------------+
//| TrendBandEA.mq5                                                  |
//| Trend-Band EA (MetaTrader 5)                                     |
//+------------------------------------------------------------------+
// WAS DIESER EA TUT
//   Handelt die Signale des Trend-Band-Indikators aus dem Livestream von
//   "Funded Maik" (eigener Nachbau, KEIN Originalcode):
//     Band        = EMA 20 gegen EMA 50
//     FLIP        = Band dreht (eine Kerze nach der Kreuzung)
//     LONG/SHORT  = Rücklauf an die EMA 20 im laufenden Trend, danach Schluss in Trendrichtung
//     Status      = SMA 50 gegen SMA 100 je Zeitrahmen (Trendfilter)
//   Die Regeln sind gegen die OANDA-Kerzen vom 12.11.2026 nachgerechnet,
//   siehe pine\TrendBandMTF_Prototype.pine und Dokumentation.
//
// AUFBAU
//   Diese Datei enthält nur die Eingaben und gibt sie an CTrendBandStrategy
//   weiter. Alle Logik liegt in Include\TrendBandEA\ (kleine Bausteine mit
//   je einer Aufgabe). Übersicht des Ablaufs: Strategy\TrendBandStrategy.mqh.
//
// SICHERHEIT
//   - Öffnet, ändert und schließt nur Positionen mit der eigenen Magic Number
//     auf dem eigenen Symbol. Andere EAs und Handtrades bleiben unberührt.
//   - Nach einem Neustart wird der Zustand aus Kursdaten, offenen Positionen
//     und Konto-Historie neu hergeleitet (nichts geht verloren).
//+------------------------------------------------------------------+
#property copyright   "Eigenbau nach dem Livestream von Funded Maik (kein Originalcode)"
#property version     "1.04"   // 1.04 (14.11.2026): Kamikaze-Modus: Spielkapital je Periode und Perioden-Stopp (Vorgabe aus)
                               // 1.03 (14.11.2026): Zusatzfilter ATR, Kaufman, Tick-Volumen, ADX (Vorgabe aus)
                               // 1.02 (14.11.2026): Export der Testläufe für den grafischen Bericht
                               // 1.01 (14.11.2026): Statusfilter-Vorgabe "Chart bis H4", Risiko-Vorgabe 2 %
#property description "Trend-Band EA: EMA 20/50-Band mit FLIP- und Folgesignalen, Statusfilter über mehrere Zeitrahmen."
#property description "Nur Positionen mit eigener Magic Number werden angefasst."

#include <TrendBandEA\Strategy\TrendBandStrategy.mqh>

//+------------------------------------------------------------------+
//| Eingaben                                                         |
//+------------------------------------------------------------------+
input group "1 · Allgemein"
input ulong                 InpMagic            = 20261113;                   // Magic Number (nur Trades mit dieser Nummer)
input string                InpComment          = "TrendBandEA";              // Kommentar der Orders
input ENUM_TB_LOG_LEVEL     InpLogLevel         = TB_LOG_INFO;                // Ausführlichkeit des Protokolls
input bool                  InpJournal          = true;                       // Handelsprotokoll als CSV schreiben
input bool                  InpReport           = true;                       // Bericht und Monatsübersicht beim Beenden
input bool                  InpShowPanel        = true;                       // Info-Text im Chart anzeigen

input group "2 · Einstieg"
input ENUM_TB_ENTRY_MODE    InpEntryMode        = TB_ENTRY_FLIP_AND_PULLBACK; // Gehandelte Signale
input bool                  InpAllowLong        = true;                       // Long-Trades erlauben
input bool                  InpAllowShort       = true;                       // Short-Trades erlauben
input bool                  InpCloseOnOpposite  = true;                       // Offene Position bei Gegensignal schließen

input group "3 · Trend-Band (bestätigt: EMA 20 gegen EMA 50)"
input int                   InpFastLen          = 20;                         // Schnelle Linie: Länge
input ENUM_MA_METHOD        InpFastMethod       = MODE_EMA;                   // Schnelle Linie: Art
input int                   InpSlowLen          = 50;                         // Langsame Linie: Länge
input ENUM_MA_METHOD        InpSlowMethod       = MODE_EMA;                   // Langsame Linie: Art
input int                   InpFlipConfirm      = 1;                          // FLIP: so viele Kerzen nach der Kreuzung
input bool                  InpBandHold         = true;                       // Rücklauf scheitert bei Schluss jenseits der langsamen Linie
input bool                  InpBreakResets      = true;                       // Bandbruch startet die Sperre neu
input int                   InpMinBarsAfterFlip = 10;                         // Folgesignal frühestens so viele Kerzen nach FLIP
input int                   InpCooldown         = 10;                         // Mindestabstand zwischen Folgesignalen (Kerzen)

input group "4 · Statusfilter (Status = SMA 50 gegen SMA 100)"
// Vorgabe "Chart bis H4": in beiden Testjahren (11/2024-11/2025 und 11/2025-11/2026,
// XAUUSD M5) im Plus und mit dem kleinsten Drawdown, siehe Dokumentation Abschnitt 10.
input ENUM_TB_FILTER_PRESET InpFilterPreset     = TB_FILTER_CHART_TO_H4;      // Geprüfte Zeitrahmen
input string                InpFilterCustom     = "M5,M15,H1";                // Eigene Liste (nur bei "Eigene Liste")
input ENUM_TB_WARN_MODE     InpWarnMode         = TB_WARN_BASE_ONLY;          // Umgang mit der Vorwarnung "Kreuzung"
input int                   InpStFastLen        = 50;                         // Status: schnelle Linie, Länge
input ENUM_MA_METHOD        InpStFastMethod     = MODE_SMA;                   // Status: schnelle Linie, Art
input int                   InpStSlowLen        = 100;                        // Status: langsame Linie, Länge
input ENUM_MA_METHOD        InpStSlowMethod     = MODE_SMA;                   // Status: langsame Linie, Art
input int                   InpStLeadLen        = 20;                         // Kreuzung: Vorläufer-Linie, Länge
input ENUM_MA_METHOD        InpStLeadMethod     = MODE_SMA;                   // Kreuzung: Vorläufer-Linie, Art
input int                   InpWarnConfirm      = 2;                          // Kreuzung: muss so viele Kerzen halten
input bool                  InpWarnNeedsBand    = true;                       // Kreuzung nur, wenn das Band schon gedreht hat
input bool                  InpWarnNeedsConverge = true;                      // Kreuzung nur, wenn sich die Status-Linien annähern
input int                   InpConvergeLookback = 3;                          // Annäherung: Vergleich mit so vielen Kerzen vorher

input group "4b · Zusatzfilter (Vorgabe aus)"
input bool                  InpUseVolFilter     = false;                      // ATR-Filter: an
input int                   InpAtrPeriod        = 14;                         // ATR-Filter: ATR-Länge
input int                   InpAtrAvgPeriod     = 100;                        // ATR-Filter: Durchschnitt über so viele Kerzen
input double                InpAtrMinRatio      = 0.7;                        // ATR-Filter: ATR / Durchschnitt mindestens
input double                InpAtrMaxRatio      = 2.0;                        // ATR-Filter: ATR / Durchschnitt höchstens (0 = ohne)
input bool                  InpUseErFilter      = false;                      // Kaufman-Filter: an
input int                   InpErPeriod         = 10;                         // Kaufman-Filter: Kerzen
input double                InpErMin            = 0.30;                       // Kaufman-Filter: Efficiency Ratio mindestens (0 bis 1)
input bool                  InpUseVolumeFilter  = false;                      // Volumen-Filter: an
input int                   InpVolPeriod        = 20;                         // Volumen-Filter: Durchschnitt über so viele Kerzen
input double                InpVolFactor        = 1.0;                        // Volumen-Filter: Tick-Volumen / Durchschnitt mindestens
input bool                  InpUseAdxFilter     = false;                      // ADX-Filter: an
input int                   InpAdxPeriod        = 14;                         // ADX-Filter: ADX-Länge
input double                InpAdxMin           = 20.0;                       // ADX-Filter: ADX mindestens
input bool                  InpAdxDirection     = true;                       // ADX-Filter: +DI/-DI muss in Handelsrichtung zeigen

input group "5 · Stop-Loss und Ziel"
input ENUM_TB_SL_MODE       InpSlMode           = TB_SL_BAND;                 // Stop-Loss-Variante
input double                InpSlPercent        = 0.30;                       // Variante Prozent: Prozent vom Einstiegskurs
input double                InpSlPoints         = 500;                        // Variante Punkte: Abstand in Punkten
input double                InpSlBufferPct      = 0.02;                       // Puffer hinter Band bzw. Hoch/Tief (% vom Kurs)
input int                   InpSwingBars        = 10;                         // Variante Hoch/Tief: letzte N Kerzen
input ENUM_TB_SL_COMBINE    InpSlCombine        = TB_SLC_OFF;                 // Zusätzliche Prozent-Grenze
input double                InpSlCombinePct     = 0.50;                       // Zusätzliche Grenze: Prozent vom Einstiegskurs
input double                InpRewardRisk       = 3.0;                        // Ziel = Risiko x diesem Wert (0 = ohne Ziel)

input group "6 · Losgröße"
input ENUM_TB_LOT_MODE      InpLotMode          = TB_LOT_RISK;                // Grundlage der Losgröße
input double                InpFixedLots        = 0.01;                       // Feste Losgröße
// Vorgabe 2 %: im Test 11/2024-11/2026 etwa 8 bis 10 % pro Monat bei 20 bis 24 % Drawdown
// (Dokumentation Abschnitt 10.5). 1 % ergab etwa 5 % pro Monat bei rund 10 bis 12 % Drawdown.
input double                InpRiskPercent      = 2.0;                        // Risiko je Trade in % des Kontos
input bool                  InpUseEquity        = false;                      // Equity statt Kontostand als Basis
input bool                  InpMartingale       = false;                      // Martingale-Zuschlag nach Verlusten
input double                InpMartFactor       = 2.0;                        // Martingale: Faktor je Verlust in Folge
input int                   InpMartMaxSteps     = 3;                          // Martingale: höchstens so viele Stufen
input double                InpMaxLots          = 0.0;                        // Obergrenze Lots (0 = nur Grenze des Brokers)

input group "6b · Kamikaze-Modus (Vorgabe aus, nur Demo!)"
// Spielkapital: jede Periode zählt nur dieses Kapital, alles darüber gilt als
// abgehoben (Reserve auf dem Konto). Perioden-Stopp: sperrt neue Trades bis zur
// nächsten Periode bei Crash oder erreichtem Ziel. Details: Risk\PeriodGuard.mqh.
input ENUM_TB_PERIOD        InpKamiPeriod       = TB_PERIOD_MONTH;            // Periode für Spielkapital und Stopp
input double                InpKamiCapital      = 0.0;                        // Spielkapital je Periode (0 = ganzes Konto)
input bool                  InpKamiStop         = false;                      // Perioden-Stopp an
input double                InpKamiStopBelow    = 20.0;                       // Stopp, wenn Periodenkapital unter so viel % des Starts
input double                InpKamiTarget       = 0.0;                        // Stopp, wenn Periodengewinn so viel % erreicht (0 = aus)

input group "7 · Schutz"
input double                InpMaxSpreadRiskPct = 20.0;                       // Max. Spread in % des Stop-Abstands (0 = aus)
input int                   InpSlippage         = 30;                         // Erlaubte Kursabweichung beim Eröffnen (Punkte)
input bool                  InpUseHours         = false;                      // Nur zu bestimmten Stunden handeln
input int                   InpHourFrom         = 7;                          // Handelszeit ab Stunde (Serverzeit)
input int                   InpHourTo           = 21;                         // Handelszeit bis Stunde (Serverzeit, exklusiv)
input int                   InpWarmupBars       = 1500;                       // Kerzen, die beim Start eingespielt werden

input group "8 · Optimierung (Strategietester)"
input int                   InpCritMinTrades    = 30;                         // Bewertung 0, wenn weniger Trades
input double                InpCritMaxDdPct     = 10.0;                       // Bewertung 0, wenn Drawdown in % darüber
input string                InpExportTag        = "";                         // Testläufe exportieren: Name des Laufs (leer = aus)

//--- die eine Strategie-Instanz dieses EA
CTrendBandStrategy g_strategy;

//+------------------------------------------------------------------+
//| Helfer für SettingsText: Zahlen und Wahrheitswerte wie in einer  |
//| Set-Datei schreiben (Punkt als Dezimalzeichen, ohne Nullen am    |
//| Ende, true/false).                                               |
//+------------------------------------------------------------------+
string SetNum(const double v)
  {
   string s = DoubleToString(v, 8);
   while(StringLen(s) > 1 && StringGetCharacter(s, StringLen(s) - 1) == '0')
      s = StringSubstr(s, 0, StringLen(s) - 1);
   if(StringGetCharacter(s, StringLen(s) - 1) == '.')
      s = StringSubstr(s, 0, StringLen(s) - 1);
   return s;
  }
string SetInt(const long v)  { return IntegerToString(v); }
string SetBool(const bool b) { return (b ? "true" : "false"); }

//+------------------------------------------------------------------+
//| Alle Eingaben als "Name=Wert"-Zeilen, genau im Format einer       |
//| MetaTrader-Set-Datei (Aufzählungen als Zahl).                     |
//| WICHTIG: Bei jeder neuen Eingabe hier eine Zeile ergänzen, sonst  |
//| fehlt sie in den Set-Dateien aus dem Bericht.                     |
//+------------------------------------------------------------------+
string SettingsText(void)
  {
   string s = "";
   s += "InpMagic=" + SetInt((long)InpMagic) + "\n";
   s += "InpComment=" + InpComment + "\n";
   s += "InpLogLevel=" + SetInt(InpLogLevel) + "\n";
   s += "InpJournal=" + SetBool(InpJournal) + "\n";
   s += "InpReport=" + SetBool(InpReport) + "\n";
   s += "InpShowPanel=" + SetBool(InpShowPanel) + "\n";
   s += "InpEntryMode=" + SetInt(InpEntryMode) + "\n";
   s += "InpAllowLong=" + SetBool(InpAllowLong) + "\n";
   s += "InpAllowShort=" + SetBool(InpAllowShort) + "\n";
   s += "InpCloseOnOpposite=" + SetBool(InpCloseOnOpposite) + "\n";
   s += "InpFastLen=" + SetInt(InpFastLen) + "\n";
   s += "InpFastMethod=" + SetInt(InpFastMethod) + "\n";
   s += "InpSlowLen=" + SetInt(InpSlowLen) + "\n";
   s += "InpSlowMethod=" + SetInt(InpSlowMethod) + "\n";
   s += "InpFlipConfirm=" + SetInt(InpFlipConfirm) + "\n";
   s += "InpBandHold=" + SetBool(InpBandHold) + "\n";
   s += "InpBreakResets=" + SetBool(InpBreakResets) + "\n";
   s += "InpMinBarsAfterFlip=" + SetInt(InpMinBarsAfterFlip) + "\n";
   s += "InpCooldown=" + SetInt(InpCooldown) + "\n";
   s += "InpFilterPreset=" + SetInt(InpFilterPreset) + "\n";
   s += "InpFilterCustom=" + InpFilterCustom + "\n";
   s += "InpWarnMode=" + SetInt(InpWarnMode) + "\n";
   s += "InpStFastLen=" + SetInt(InpStFastLen) + "\n";
   s += "InpStFastMethod=" + SetInt(InpStFastMethod) + "\n";
   s += "InpStSlowLen=" + SetInt(InpStSlowLen) + "\n";
   s += "InpStSlowMethod=" + SetInt(InpStSlowMethod) + "\n";
   s += "InpStLeadLen=" + SetInt(InpStLeadLen) + "\n";
   s += "InpStLeadMethod=" + SetInt(InpStLeadMethod) + "\n";
   s += "InpWarnConfirm=" + SetInt(InpWarnConfirm) + "\n";
   s += "InpWarnNeedsBand=" + SetBool(InpWarnNeedsBand) + "\n";
   s += "InpWarnNeedsConverge=" + SetBool(InpWarnNeedsConverge) + "\n";
   s += "InpConvergeLookback=" + SetInt(InpConvergeLookback) + "\n";
   s += "InpUseVolFilter=" + SetBool(InpUseVolFilter) + "\n";
   s += "InpAtrPeriod=" + SetInt(InpAtrPeriod) + "\n";
   s += "InpAtrAvgPeriod=" + SetInt(InpAtrAvgPeriod) + "\n";
   s += "InpAtrMinRatio=" + SetNum(InpAtrMinRatio) + "\n";
   s += "InpAtrMaxRatio=" + SetNum(InpAtrMaxRatio) + "\n";
   s += "InpUseErFilter=" + SetBool(InpUseErFilter) + "\n";
   s += "InpErPeriod=" + SetInt(InpErPeriod) + "\n";
   s += "InpErMin=" + SetNum(InpErMin) + "\n";
   s += "InpUseVolumeFilter=" + SetBool(InpUseVolumeFilter) + "\n";
   s += "InpVolPeriod=" + SetInt(InpVolPeriod) + "\n";
   s += "InpVolFactor=" + SetNum(InpVolFactor) + "\n";
   s += "InpUseAdxFilter=" + SetBool(InpUseAdxFilter) + "\n";
   s += "InpAdxPeriod=" + SetInt(InpAdxPeriod) + "\n";
   s += "InpAdxMin=" + SetNum(InpAdxMin) + "\n";
   s += "InpAdxDirection=" + SetBool(InpAdxDirection) + "\n";
   s += "InpSlMode=" + SetInt(InpSlMode) + "\n";
   s += "InpSlPercent=" + SetNum(InpSlPercent) + "\n";
   s += "InpSlPoints=" + SetNum(InpSlPoints) + "\n";
   s += "InpSlBufferPct=" + SetNum(InpSlBufferPct) + "\n";
   s += "InpSwingBars=" + SetInt(InpSwingBars) + "\n";
   s += "InpSlCombine=" + SetInt(InpSlCombine) + "\n";
   s += "InpSlCombinePct=" + SetNum(InpSlCombinePct) + "\n";
   s += "InpRewardRisk=" + SetNum(InpRewardRisk) + "\n";
   s += "InpLotMode=" + SetInt(InpLotMode) + "\n";
   s += "InpFixedLots=" + SetNum(InpFixedLots) + "\n";
   s += "InpRiskPercent=" + SetNum(InpRiskPercent) + "\n";
   s += "InpUseEquity=" + SetBool(InpUseEquity) + "\n";
   s += "InpMartingale=" + SetBool(InpMartingale) + "\n";
   s += "InpMartFactor=" + SetNum(InpMartFactor) + "\n";
   s += "InpMartMaxSteps=" + SetInt(InpMartMaxSteps) + "\n";
   s += "InpMaxLots=" + SetNum(InpMaxLots) + "\n";
   s += "InpKamiPeriod=" + SetInt(InpKamiPeriod) + "\n";
   s += "InpKamiCapital=" + SetNum(InpKamiCapital) + "\n";
   s += "InpKamiStop=" + SetBool(InpKamiStop) + "\n";
   s += "InpKamiStopBelow=" + SetNum(InpKamiStopBelow) + "\n";
   s += "InpKamiTarget=" + SetNum(InpKamiTarget) + "\n";
   s += "InpMaxSpreadRiskPct=" + SetNum(InpMaxSpreadRiskPct) + "\n";
   s += "InpSlippage=" + SetInt(InpSlippage) + "\n";
   s += "InpUseHours=" + SetBool(InpUseHours) + "\n";
   s += "InpHourFrom=" + SetInt(InpHourFrom) + "\n";
   s += "InpHourTo=" + SetInt(InpHourTo) + "\n";
   s += "InpWarmupBars=" + SetInt(InpWarmupBars) + "\n";
   s += "InpCritMinTrades=" + SetInt(InpCritMinTrades) + "\n";
   s += "InpCritMaxDdPct=" + SetNum(InpCritMaxDdPct) + "\n";
   s += "InpExportTag=" + InpExportTag + "\n";
   return s;
  }

//+------------------------------------------------------------------+
//| Baut die Konfiguration aus den Eingaben.                         |
//+------------------------------------------------------------------+
void BuildConfig(SStrategyConfig &c)
  {
   c.magic                    = InpMagic;
   c.symbol                   = _Symbol;
   c.tf                       = (ENUM_TIMEFRAMES)_Period;
   c.comment                  = InpComment;
   c.logLevel                 = InpLogLevel;
   c.journal                  = InpJournal;
   c.report                   = InpReport;
   c.showPanel                = InpShowPanel;

   c.entryMode                = InpEntryMode;
   c.allowLong                = InpAllowLong;
   c.allowShort               = InpAllowShort;
   c.closeOnOpposite          = InpCloseOnOpposite;

   c.band.fastLen             = InpFastLen;
   c.band.fastMethod          = InpFastMethod;
   c.band.slowLen             = InpSlowLen;
   c.band.slowMethod          = InpSlowMethod;
   c.band.flipConfirm         = InpFlipConfirm;
   c.band.requireBandHold     = InpBandHold;
   c.band.breakResets         = InpBreakResets;
   c.band.minBarsAfterFlip    = InpMinBarsAfterFlip;
   c.band.cooldownBars        = InpCooldown;

   c.filterPreset             = InpFilterPreset;
   c.filterCustom             = InpFilterCustom;
   c.warnMode                 = InpWarnMode;
   c.status.fastLen           = InpStFastLen;
   c.status.fastMethod        = InpStFastMethod;
   c.status.slowLen           = InpStSlowLen;
   c.status.slowMethod        = InpStSlowMethod;
   c.status.leadLen           = InpStLeadLen;
   c.status.leadMethod        = InpStLeadMethod;
   c.status.warnConfirm       = InpWarnConfirm;
   c.status.warnNeedsBand     = InpWarnNeedsBand;
   c.status.warnNeedsConverge = InpWarnNeedsConverge;
   c.status.convergeLookback  = InpConvergeLookback;

   c.market.useVolatility     = InpUseVolFilter;
   c.market.atrPeriod         = InpAtrPeriod;
   c.market.atrAvgPeriod      = InpAtrAvgPeriod;
   c.market.atrMinRatio       = InpAtrMinRatio;
   c.market.atrMaxRatio       = InpAtrMaxRatio;
   c.market.useEfficiency     = InpUseErFilter;
   c.market.erPeriod          = InpErPeriod;
   c.market.erMin             = InpErMin;
   c.market.useVolume         = InpUseVolumeFilter;
   c.market.volPeriod         = InpVolPeriod;
   c.market.volFactor         = InpVolFactor;
   c.market.useAdx            = InpUseAdxFilter;
   c.market.adxPeriod         = InpAdxPeriod;
   c.market.adxMin            = InpAdxMin;
   c.market.adxDirection      = InpAdxDirection;

   c.stop.mode                = InpSlMode;
   c.stop.points              = InpSlPoints;
   c.stop.percent             = InpSlPercent;
   c.stop.bufferPercent       = InpSlBufferPct;
   c.stop.swingBars           = InpSwingBars;
   c.stop.combine             = InpSlCombine;
   c.stop.combinePercent      = InpSlCombinePct;
   c.stop.rewardRisk          = InpRewardRisk;

   c.sizing.mode              = InpLotMode;
   c.sizing.fixedLots         = InpFixedLots;
   c.sizing.riskPercent       = InpRiskPercent;
   c.sizing.useEquity         = InpUseEquity;
   c.sizing.martingale        = InpMartingale;
   c.sizing.martingaleFactor  = InpMartFactor;
   c.sizing.martingaleMaxSteps = InpMartMaxSteps;
   c.sizing.maxLots           = InpMaxLots;

   c.guard.period             = InpKamiPeriod;
   c.guard.capital            = InpKamiCapital;
   c.guard.enabled            = InpKamiStop;
   c.guard.stopBelowPct       = InpKamiStopBelow;
   c.guard.targetPct          = InpKamiTarget;

   c.maxSpreadRiskPct         = InpMaxSpreadRiskPct;
   c.slippagePoints           = InpSlippage;
   c.useHours                 = InpUseHours;
   c.hourFrom                 = InpHourFrom;
   c.hourTo                   = InpHourTo;
   c.warmupBars               = InpWarmupBars;

   c.criterionMinTrades       = InpCritMinTrades;
   c.criterionMaxDdPct        = InpCritMaxDdPct;
   c.exportTag                = InpExportTag;
   c.settingsText             = SettingsText();
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SStrategyConfig cfg;
   BuildConfig(cfg);
   string err;
   if(!CTrendBandStrategy::Validate(cfg, err))
     {
      Print("TrendBandEA: Einstellungen ungültig - ", err);
      return INIT_PARAMETERS_INCORRECT;
     }
   if(!g_strategy.Init(cfg))
      return INIT_FAILED;
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   g_strategy.Deinit(reason);
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   g_strategy.OnTick();
  }

//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   g_strategy.OnTradeTransaction(trans);
  }

//+------------------------------------------------------------------+
double OnTester()
  {
   return g_strategy.TesterCriterion();
  }
//+------------------------------------------------------------------+
