//+------------------------------------------------------------------+
//| TrendBandMTF.mq5                                                 |
//| Trend-Band MTF · Anzeige-Indikator für MetaTrader 5              |
//+------------------------------------------------------------------+
// ZWECK
//   Zeigt im MetaTrader-Chart dasselbe wie der Indikator im Stream und wie
//   der Pine-Prototyp: Band (EMA 20 / EMA 50), FLIP- und Folgesignal-
//   Beschriftungen und die MTF-Tabelle (M1 bis D1).
//   Damit lässt sich prüfen, ob der EA dieselben Signale sieht wie TradingView.
//   Der Indikator handelt NICHT.
//
// GEMEINSAME BAUSTEINE MIT DEM EA
//   CBandEngine  (Signale)        - identisch zum EA
//   CTfSnapshot  (Tabellenzeile)  - identisch zum Statusfilter des EA
//   CSignalLabels, CMtfTablePanel - nur Anzeige
//
// HINWEIS ZU ABWEICHUNGEN GEGENÜBER TRADINGVIEW
//   Andere Kursdaten (Broker statt OANDA) und eine andere Zeitzone verschieben
//   einzelne Kreuzungen um eine Kerze. Die Regeln sind dieselben.
//+------------------------------------------------------------------+
#property copyright   "Eigenbau nach dem Livestream von Funded Maik (kein Originalcode)"
#property version     "1.00"
#property description "Trend-Band MTF: Band EMA 20/50, FLIP- und Folgesignale, MTF-Tabelle. Handelt nicht."
#property indicator_chart_window
#property indicator_buffers 5
#property indicator_plots   3
#property indicator_label1  "Band oben;Band unten"
#property indicator_type1   DRAW_FILLING
#property indicator_color1  C'178,223,219',C'248,187,208'
#property indicator_label2  "Schnelle Linie"
#property indicator_type2   DRAW_LINE
#property indicator_color2  C'126,87,194'
#property indicator_width2  3
#property indicator_label3  "Langsame Linie"
#property indicator_type3   DRAW_COLOR_LINE
#property indicator_color3  C'38,166,154',C'239,83,80'
#property indicator_width3  2

#include <TrendBandEA\Core\Types.mqh>
#include <TrendBandEA\Signals\BandEngine.mqh>
#include <TrendBandEA\Signals\TfSnapshot.mqh>
#include <TrendBandEA\Filters\StatusFilter.mqh>
#include <TrendBandEA\View\SignalLabels.mqh>
#include <TrendBandEA\View\MtfTablePanel.mqh>

//--- Eingaben (gleiche Vorgaben wie im EA)
input group "1 · Trend-Band"
input int               InpFastLen          = 20;        // Schnelle Linie: Länge
input ENUM_MA_METHOD    InpFastMethod       = MODE_EMA;  // Schnelle Linie: Art
input int               InpSlowLen          = 50;        // Langsame Linie: Länge
input ENUM_MA_METHOD    InpSlowMethod       = MODE_EMA;  // Langsame Linie: Art
input int               InpFlipConfirm      = 1;         // FLIP: so viele Kerzen nach der Kreuzung
input bool              InpBandHold         = true;      // Rücklauf scheitert bei Schluss jenseits der langsamen Linie
input bool              InpBreakResets      = true;      // Bandbruch startet die Sperre neu
input int               InpMinBarsAfterFlip = 10;        // Folgesignal frühestens so viele Kerzen nach FLIP
input int               InpCooldown         = 10;        // Mindestabstand zwischen Folgesignalen (Kerzen)

input group "2 · Status in der Tabelle"
input int               InpStFastLen        = 50;        // Status: schnelle Linie, Länge
input ENUM_MA_METHOD    InpStFastMethod     = MODE_SMA;  // Status: schnelle Linie, Art
input int               InpStSlowLen        = 100;       // Status: langsame Linie, Länge
input ENUM_MA_METHOD    InpStSlowMethod     = MODE_SMA;  // Status: langsame Linie, Art
input int               InpStLeadLen        = 20;        // Kreuzung: Vorläufer-Linie, Länge
input ENUM_MA_METHOD    InpStLeadMethod     = MODE_SMA;  // Kreuzung: Vorläufer-Linie, Art
input int               InpWarnConfirm      = 2;         // Kreuzung: muss so viele Kerzen halten
input bool              InpWarnNeedsBand    = true;      // Kreuzung nur, wenn das Band schon gedreht hat
input bool              InpWarnNeedsConverge = true;     // Kreuzung nur, wenn sich die Status-Linien annähern
input int               InpConvergeLookback = 3;         // Annäherung: Vergleich mit so vielen Kerzen vorher

input group "3 · Darstellung"
input bool              InpShowLabels       = true;      // Signal-Beschriftungen zeigen
input bool              InpShowTable        = true;      // MTF-Tabelle zeigen
input ENUM_TB_PANEL_POS InpTablePos         = TB_PANEL_BOTTOM_RIGHT; // Position der Tabelle
input double            InpAlignThreshold   = 100.0;     // Spalte SMAs: Wert erst ab diesem Prozentsatz zeigen
input int               InpHistoryBars      = 5000;      // So viele Kerzen berechnen und beschriften
input color             InpColBull          = C'38,166,154';  // Farbe Long
input color             InpColBear          = C'239,83,80';   // Farbe Short
input color             InpColNeutral       = C'158,158,158'; // Farbe Neutral
input int               InpLabelSize        = 8;         // Schriftgröße der Beschriftungen

//--- Puffer
double         g_fillA[];      // Band: schnelle Linie (für die Füllung)
double         g_fillB[];      // Band: langsame Linie (für die Füllung)
double         g_fast[];       // sichtbare schnelle Linie
double         g_slow[];       // sichtbare langsame Linie
double         g_slowColor[];  // Farbindex der langsamen Linie: 0 Long, 1 Short

//--- Bausteine
int            g_hFast = INVALID_HANDLE;
int            g_hSlow = INVALID_HANDLE;
CBandEngine    g_engine;
CSignalLabels  g_labels;
CMtfTablePanel g_table;
CTfSnapshot   *g_snaps[];
STfState       g_states[];
int            g_lastEngineIdx = -1;   // letzte an CBandEngine übergebene Kerze
uint           g_lastTableMs   = 0;
string         g_prefix        = "";

//+------------------------------------------------------------------+
//| Tabelle neu berechnen und zeichnen.                               |
//+------------------------------------------------------------------+
void RefreshTable(void)
  {
   if(!InpShowTable)
      return;
   int n = ArraySize(g_snaps);
   ArrayResize(g_states, n);
   for(int i = 0; i < n; i++)
      g_snaps[i].Evaluate(g_states[i]);
   g_table.Render(g_states, InpAlignThreshold, InpFastLen);
   g_lastTableMs = GetTickCount();
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpFastLen < 1 || InpSlowLen <= InpFastLen || InpStSlowLen <= InpStFastLen || InpWarnConfirm < 1 || InpConvergeLookback < 1)
     {
      Print("TrendBandMTF: ungültige Längen - die langsame Linie muss länger sein als die schnelle.");
      return INIT_PARAMETERS_INCORRECT;
     }
   SetIndexBuffer(0, g_fillA, INDICATOR_DATA);
   SetIndexBuffer(1, g_fillB, INDICATOR_DATA);
   SetIndexBuffer(2, g_fast, INDICATOR_DATA);
   SetIndexBuffer(3, g_slow, INDICATOR_DATA);
   SetIndexBuffer(4, g_slowColor, INDICATOR_COLOR_INDEX);
   for(int p = 0; p < 3; p++)
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, 0, InpColBull);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, 1, InpColBear);
   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("Trend-Band MTF (%d/%d)", InpFastLen, InpSlowLen));
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   g_hFast = iMA(_Symbol, _Period, InpFastLen, 0, InpFastMethod, PRICE_CLOSE);
   g_hSlow = iMA(_Symbol, _Period, InpSlowLen, 0, InpSlowMethod, PRICE_CLOSE);
   if(g_hFast == INVALID_HANDLE || g_hSlow == INVALID_HANDLE)
      return INIT_FAILED;

   SBandParams bp;
   bp.fastLen          = InpFastLen;
   bp.fastMethod       = InpFastMethod;
   bp.slowLen          = InpSlowLen;
   bp.slowMethod       = InpSlowMethod;
   bp.flipConfirm      = InpFlipConfirm;
   bp.requireBandHold  = InpBandHold;
   bp.breakResets      = InpBreakResets;
   bp.minBarsAfterFlip = InpMinBarsAfterFlip;
   bp.cooldownBars     = InpCooldown;
   g_engine.Init(bp);

   SStatusParams sp;
   sp.fastLen           = InpStFastLen;
   sp.fastMethod        = InpStFastMethod;
   sp.slowLen           = InpStSlowLen;
   sp.slowMethod        = InpStSlowMethod;
   sp.leadLen           = InpStLeadLen;
   sp.leadMethod        = InpStLeadMethod;
   sp.warnConfirm       = InpWarnConfirm;
   sp.warnNeedsBand     = InpWarnNeedsBand;
   sp.warnNeedsConverge = InpWarnNeedsConverge;
   sp.convergeLookback  = InpConvergeLookback;

   // Eindeutiges Präfix je Instanz, damit zwei Charts sich nicht gegenseitig Objekte löschen.
   g_prefix = "TBMTF_" + IntegerToString(ChartID() % 100000) + "_";
   g_labels.Init(g_prefix + "L_", InpColBull, InpColBear, InpLabelSize);
   g_table.Init(g_prefix + "T_", InpTablePos, InpColBull, InpColBear, InpColNeutral);

   if(InpShowTable)
     {
      ENUM_TIMEFRAMES tfs[];
      CStatusFilter::TableTimeframes(tfs);
      ArrayResize(g_snaps, ArraySize(tfs));
      for(int i = 0; i < ArraySize(tfs); i++)
        {
         g_snaps[i] = new CTfSnapshot();
         g_snaps[i].Init(_Symbol, tfs[i], bp, sp, true);
        }
     }
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   g_labels.Clear();
   g_table.Clear();
   for(int i = 0; i < ArraySize(g_snaps); i++)
      if(CheckPointer(g_snaps[i]) == POINTER_DYNAMIC)
         delete g_snaps[i];
   ArrayResize(g_snaps, 0);
   if(g_hFast != INVALID_HANDLE)
      IndicatorRelease(g_hFast);
   if(g_hSlow != INVALID_HANDLE)
      IndicatorRelease(g_hSlow);
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   if(rates_total < InpSlowLen + 2)
      return 0;
   if(BarsCalculated(g_hFast) < rates_total || BarsCalculated(g_hSlow) < rates_total)
      return prev_calculated;   // Durchschnitte noch nicht fertig, beim nächsten Aufruf weiter

   //--- Bereich bestimmen: alles neu oder nur die letzten Kerzen
   int first = (prev_calculated == 0 ? MathMax(0, rates_total - InpHistoryBars) : prev_calculated - 1);
   if(prev_calculated == 0)
     {
      for(int i = 0; i < first; i++)
        {
         g_fillA[i] = EMPTY_VALUE;
         g_fillB[i] = EMPTY_VALUE;
         g_fast[i]  = EMPTY_VALUE;
         g_slow[i]  = EMPTY_VALUE;
         g_slowColor[i] = 0;
        }
      g_engine.Reset();
      g_labels.Clear();
      g_lastEngineIdx = first - 1;
     }
   int count = rates_total - first;
   double f[], s[];
   ArraySetAsSeries(f, false);
   ArraySetAsSeries(s, false);
   if(CopyBuffer(g_hFast, 0, 0, count, f) != count || CopyBuffer(g_hSlow, 0, 0, count, s) != count)
      return prev_calculated;

   //--- Linien und Füllung
   for(int i = first; i < rates_total; i++)
     {
      int k = i - first;
      bool ok = (TbValid(f[k]) && TbValid(s[k]));
      g_fast[i]      = (ok ? f[k] : EMPTY_VALUE);
      g_slow[i]      = (ok ? s[k] : EMPTY_VALUE);
      g_fillA[i]     = g_fast[i];
      g_fillB[i]     = g_slow[i];
      g_slowColor[i] = (ok && f[k] < s[k] ? 1 : 0);
     }

   //--- Signale nur auf abgeschlossenen Kerzen (die letzte Kerze läuft noch)
   for(int i = MathMax(g_lastEngineIdx + 1, first); i <= rates_total - 2; i++)
     {
      int k = i - first;
      SBar b;
      b.time  = time[i];
      b.open  = open[i];
      b.high  = high[i];
      b.low   = low[i];
      b.close = close[i];
      ENUM_TB_SIGNAL sig = g_engine.Update(b, f[k], s[k]);
      if(sig != TB_SIG_NONE && InpShowLabels)
         g_labels.Draw(time[i], sig, high[i], low[i]);
      g_lastEngineIdx = i;
     }

   //--- Tabelle höchstens einmal pro Sekunde
   if(prev_calculated == 0 || GetTickCount() - g_lastTableMs >= 1000)
      RefreshTable();
   return rates_total;
  }

//+------------------------------------------------------------------+
//| Größenänderung des Charts: Tabelle neu positionieren.             |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE && InpShowTable && ArraySize(g_states) > 0)
      g_table.Render(g_states, InpAlignThreshold, InpFastLen);
  }
//+------------------------------------------------------------------+
