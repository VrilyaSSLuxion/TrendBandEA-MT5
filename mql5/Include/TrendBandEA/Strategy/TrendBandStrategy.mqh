//+------------------------------------------------------------------+
//| TrendBandStrategy.mqh                                            |
//| Trend-Band EA · Steuerung (verbindet alle Bausteine)             |
//+------------------------------------------------------------------+
// ZWECK
//   Die Steuerklasse des EA. Sie enthält keine eigene Rechenlogik, sondern
//   ruft die Bausteine in fester Reihenfolge auf:
//
//   OnTick ─► neue Kerze? ─► CBandEngine (Signal) ─► HandleSignal:
//               1 veraltet?            (Signal älter als eine Kerze, z. B. nach dem Wochenende)
//               2 eigene Position?     (gleiche Richtung: nichts tun; Gegenrichtung: schließen)
//               3 Einstiegssignal?     (Einstellung "Gehandelte Signale")
//               4 Richtung erlaubt, Netting-Konto frei, Handelszeit
//               5 CStatusFilter        (Status der gewählten Zeitrahmen)
//               6 CStopCalculator      (Stop und Ziel)
//               7 Spread-Prüfung       (Spread im Verhältnis zum Stop-Abstand)
//               8 CPositionSizer       (Lots, Martingale-Stufe aus CTradeHistory)
//               9 CTradeExecutor       (Order mit eigener Magic Number)
//   OnTradeTransaction ─► CTradeHistory ─► Protokoll "GESCHLOSSEN"
//   Deinit ─► CStatistics ─► Bericht und Monatsübersicht
//
// ZUSTAND NACH NEUSTART
//   Nichts wird in Dateien gespeichert, alles wird neu hergeleitet:
//   Signalzustand  = letzte Kerzen neu einspielen (WarmUp)
//   offene Trades  = CPositionBook (beim Broker gespeichert)
//   Statistik und Martingale-Stufe = CTradeHistory (Konto-Historie)
//
// WIEDERVERWENDUNG
//   Für den späteren Einbau als Modus in einen anderen EA: diese Klasse mit
//   eigener SStrategyConfig anlegen und OnTick/OnTradeTransaction/Deinit
//   weiterreichen. Sie hat keine globalen Variablen und keine Eingaben.
//
// ABHÄNGIGKEITEN
//   alle Bausteine unter Include\TrendBandEA\
//+------------------------------------------------------------------+
#ifndef TB_TRENDBANDSTRATEGY_MQH
#define TB_TRENDBANDSTRATEGY_MQH

#include <TrendBandEA\Core\Types.mqh>
#include <TrendBandEA\Core\Logger.mqh>
#include <TrendBandEA\Market\SymbolSpec.mqh>
#include <TrendBandEA\Market\MaSeries.mqh>
#include <TrendBandEA\Signals\BandEngine.mqh>
#include <TrendBandEA\Signals\TfSnapshot.mqh>
#include <TrendBandEA\Filters\StatusFilter.mqh>
#include <TrendBandEA\Filters\MarketFilters.mqh>
#include <TrendBandEA\Risk\StopCalculator.mqh>
#include <TrendBandEA\Risk\PositionSizer.mqh>
#include <TrendBandEA\Risk\PeriodGuard.mqh>
#include <TrendBandEA\Trade\PositionBook.mqh>
#include <TrendBandEA\Trade\TradeExecutor.mqh>
#include <TrendBandEA\Stats\TradeHistory.mqh>
#include <TrendBandEA\Stats\Statistics.mqh>
#include <TrendBandEA\Stats\TradeJournal.mqh>
#include <TrendBandEA\Stats\PassExporter.mqh>

//+------------------------------------------------------------------+
//| Komplette Konfiguration. Der EA füllt sie aus seinen Eingaben.    |
//+------------------------------------------------------------------+
struct SStrategyConfig
  {
   //--- Allgemein
   ulong                 magic;              // eigene Magic Number
   string                symbol;             // Symbol, auf dem gehandelt wird
   ENUM_TIMEFRAMES       tf;                 // Signal-Zeitrahmen (Chart)
   string                comment;            // Kommentar der Orders
   ENUM_TB_LOG_LEVEL     logLevel;
   bool                  journal;            // CSV-Handelsprotokoll
   bool                  report;             // Bericht beim Beenden
   bool                  showPanel;          // Info-Text im Chart
   //--- Einstieg
   ENUM_TB_ENTRY_MODE    entryMode;
   bool                  allowLong;
   bool                  allowShort;
   bool                  closeOnOpposite;
   //--- Signale und Filter
   SBandParams           band;
   ENUM_TB_FILTER_PRESET filterPreset;
   string                filterCustom;
   ENUM_TB_WARN_MODE     warnMode;
   SStatusParams         status;
   SMarketFilterParams   market;             // Zusatzfilter ATR / Kaufman / Volumen / ADX
   //--- Risiko
   SStopParams           stop;
   SSizingParams         sizing;
   SPeriodGuardParams    guard;              // Kamikaze-Modus: Perioden-Stopp
   //--- Schutz
   double                maxSpreadRiskPct;   // Spread höchstens so viel Prozent des Stop-Abstands (0 = aus)
   int                   slippagePoints;
   bool                  useHours;
   int                   hourFrom;           // Serverzeit, inklusive
   int                   hourTo;             // Serverzeit, exklusive; kleiner als hourFrom = über Mitternacht
   int                   warmupBars;         // so viele Kerzen werden beim Start eingespielt
   //--- Optimierung und Auswertung
   int                   criterionMinTrades;
   double                criterionMaxDdPct;
   string                exportTag;          // Name des Laufs für den Export (leer = kein Export)
   string                settingsText;       // alle Eingaben als "Name=Wert"-Zeilen (für Export und Set-Dateien)
  };

class CTrendBandStrategy
  {
private:
   SStrategyConfig   m_cfg;
   CLogger           m_log;
   CSymbolSpec       m_sym;
   CMaSeries         m_fast;            // schnelle Bandlinie auf dem Signal-Zeitrahmen
   CMaSeries         m_slow;            // langsame Bandlinie auf dem Signal-Zeitrahmen
   CBandEngine       m_engine;
   CStatusFilter     m_filter;
   CMarketFilters    m_market;
   CStopCalculator   m_stop;
   CPositionSizer    m_sizer;
   CPeriodGuard      m_guard;
   CPositionBook     m_book;
   CTradeExecutor    m_exec;
   CTradeHistory     m_history;
   CTradeJournal     m_journal;

   bool              m_warm;            // Historie eingespielt?
   datetime          m_lastProcessed;   // Zeit der zuletzt verarbeiteten Kerze
   ENUM_TB_SIGNAL    m_lastSignal;
   datetime          m_lastSignalTime;
   string            m_lastDecision;
   double            m_startCapital;    // Kapital vor dem ersten eigenen Trade (für Statistik)
   bool              m_isTester;
   bool              m_isOptimization;
   bool              m_isVisual;
   string            m_fileBase;        // "TrendBandEA\<Symbol>_<Magic>[_Test]"
   datetime          m_startTime;       // Zeit beim Start (Beginn des Testzeitraums)
   bool              m_exported;        // Export schon geschrieben (nur einmal je Lauf)

   //--- kleine Helfer ---------------------------------------------------
   static void       ToBar(const MqlRates &r, SBar &b)
     {
      b.time  = r.time;
      b.open  = r.open;
      b.high  = r.high;
      b.low   = r.low;
      b.close = r.close;
     }

   // Merkt sich eine Entscheidung, schreibt sie ins Journal und ins Protokoll.
   void              Decide(const string event, const ENUM_TB_SIGNAL sig, const string text)
     {
      m_lastDecision = TbSignalName(sig) + ": " + text;
      m_log.Info(m_lastDecision);
      m_journal.Write(TimeCurrent(), event, TbDirName(TbSignalDirection(sig)), TbSignalName(sig), 0.0, 0.0, 0.0, 0.0, 0.0, text);
     }

   // Liest "count" abgeschlossene Kerzen samt Bandlinien, älteste zuerst.
   // @return false, wenn Daten fehlen oder Kerzen und Linien nicht zusammenpassen
   bool              LoadClosedBars(const int count, MqlRates &rates[], double &fast[], double &slow[])
     {
      ArraySetAsSeries(rates, false);
      if(CopyRates(m_cfg.symbol, m_cfg.tf, 1, count, rates) != count)
         return false;
      if(!m_fast.ReadChrono(1, count, fast) || !m_slow.ReadChrono(1, count, slow))
         return false;
      return (rates[count - 1].time == iTime(m_cfg.symbol, m_cfg.tf, 1));
     }

   // Spielt die letzten Kerzen ein, damit der Signalzustand stimmt (auch nach Neustart).
   // Signale aus dieser Phase werden NICHT gehandelt.
   // @return true, wenn der Zustand bereit ist
   bool              WarmUp(void)
     {
      int bars = Bars(m_cfg.symbol, m_cfg.tf);
      int n    = MathMin(m_cfg.warmupBars, bars - 1);
      if(n < m_cfg.band.slowLen * 3)
         return false;
      MqlRates rates[];
      double f[], s[];
      if(!LoadClosedBars(n, rates, f, s))
         return false;
      m_engine.Reset();
      for(int i = 0; i < n; i++)
        {
         SBar b;
         ToBar(rates[i], b);
         m_engine.Update(b, f[i], s[i]);
        }
      m_lastProcessed = rates[n - 1].time;
      m_warm = true;
      m_log.Info(StringFormat("%d Kerzen eingespielt (bis %s). Band: %s, Kerzen seit Kreuzung: %d.",
                              n, TimeToString(m_lastProcessed), (m_engine.Direction() > 0 ? "Long" : (m_engine.Direction() < 0 ? "Short" : "-")),
                              m_engine.BarsSinceFlip()));
      return true;
     }

   // Verarbeitet alle seit dem letzten Aufruf abgeschlossenen Kerzen.
   // @param sig       (out) Signal der NEUESTEN abgeschlossenen Kerze
   // @param bar       (out) diese Kerze
   // @param slowAtBar (out) langsame Bandlinie auf dieser Kerze
   // @return true, wenn mindestens eine neue Kerze verarbeitet wurde
   bool              ProcessNewBars(ENUM_TB_SIGNAL &sig, SBar &bar, double &slowAtBar)
     {
      sig = TB_SIG_NONE;
      slowAtBar = 0.0;
      datetime lastClosed = iTime(m_cfg.symbol, m_cfg.tf, 1);
      if(lastClosed == 0 || lastClosed <= m_lastProcessed)
         return false;
      const int count = 64;
      MqlRates rates[];
      double f[], s[];
      if(!LoadClosedBars(count, rates, f, s))
         return false;   // nächster Tick versucht es erneut
      if(rates[0].time > m_lastProcessed)
        {
         // Lücke größer als das Fenster (z. B. lange offline): sauber neu einspielen.
         m_log.Warn(StringFormat("Mehr als %d Kerzen verpasst - Historie wird neu eingespielt.", count));
         m_warm = false;
         WarmUp();
         return false;
        }
      for(int i = 0; i < count; i++)
        {
         if(rates[i].time <= m_lastProcessed)
            continue;
         SBar b;
         ToBar(rates[i], b);
         ENUM_TB_SIGNAL one = m_engine.Update(b, f[i], s[i]);
         if(i == count - 1)
           {
            sig       = one;
            bar       = b;
            slowAtBar = s[i];
           }
         else
            if(one != TB_SIG_NONE)
               m_log.Info("Verpasstes Signal (nicht gehandelt): " + TbSignalName(one) + " auf " + TimeToString(b.time));
        }
      m_lastProcessed = rates[count - 1].time;
      return true;
     }

   // @return true, wenn das Signal laut Einstellung ein Einstieg ist
   bool              IsEntrySignal(const ENUM_TB_SIGNAL sig)
     {
      bool flip = TbSignalIsFlip(sig);
      switch(m_cfg.entryMode)
        {
         case TB_ENTRY_PULLBACK_ONLY:
            return !flip;
         case TB_ENTRY_FLIP_ONLY:
            return flip;
        }
      return true;
     }

   // @return true innerhalb der erlaubten Handelszeit (Serverzeit)
   bool              SessionOk(void)
     {
      if(!m_cfg.useHours)
         return true;
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      int h = dt.hour;
      if(m_cfg.hourFrom <= m_cfg.hourTo)
         return (h >= m_cfg.hourFrom && h < m_cfg.hourTo);
      return (h >= m_cfg.hourFrom || h < m_cfg.hourTo);
     }

   // Kernablauf für ein Signal (siehe Übersicht oben).
   void              HandleSignal(const ENUM_TB_SIGNAL sig, const SBar &bar, const double slowAtBar)
     {
      int      dir = (int)TbSignalDirection(sig);
      datetime now = TimeCurrent();
      int      sec = PeriodSeconds(m_cfg.tf);
      m_lastSignal     = sig;
      m_lastSignalTime = bar.time;
      m_journal.Write(now, "SIGNAL", TbDirName((ENUM_TB_DIRECTION)dir), TbSignalName(sig), bar.close, 0.0, 0.0, 0.0, 0.0,
                      "Kerze " + TimeToString(bar.time));

      //--- 1) veraltet? (Kerze schloss vor mehr als einer Kerzenlänge, z. B. Freitagabend)
      if(now - (bar.time + sec) > sec)
        {
         Decide("AUSGELASSEN", sig, "Signal veraltet (Kerze zu alt, z. B. nach Wochenende)");
         return;
        }

      //--- 2) eigene offene Positionen
      SOwnPosition pos[];
      int open = m_book.Collect(pos);
      for(int i = 0; i < open; i++)
        {
         if(pos[i].direction == dir)
           {
            Decide("AUSGELASSEN", sig, "Position in gleicher Richtung ist schon offen");
            return;
           }
         if(!m_cfg.closeOnOpposite)
           {
            Decide("AUSGELASSEN", sig, "Gegenposition offen und 'bei Gegensignal schließen' ist aus");
            return;
           }
         string err;
         if(m_exec.Close(pos[i].ticket, err))
           {
            m_log.Info(StringFormat("Position %I64u (%s) wegen Gegensignal geschlossen.", pos[i].ticket, TbDirName((ENUM_TB_DIRECTION)pos[i].direction)));
            m_journal.Write(now, "SCHLIESSEN", TbDirName((ENUM_TB_DIRECTION)pos[i].direction), TbSignalName(sig), 0.0, 0.0, 0.0,
                            pos[i].volume, 0.0, "Gegensignal");
           }
         else
           {
            m_log.Error("Schließen fehlgeschlagen: " + err);
            m_journal.Write(now, "FEHLER", "", TbSignalName(sig), 0.0, 0.0, 0.0, 0.0, 0.0, "Schließen fehlgeschlagen: " + err);
            return;
           }
        }

      //--- 3) Einstiegssignal laut Einstellung?
      if(!IsEntrySignal(sig))
        {
         Decide("KEIN EINSTIEG", sig, "Signalart wird laut Einstellung nicht gehandelt");
         return;
        }
      //--- 4) Richtung, Konto, Zeit
      if((dir > 0 && !m_cfg.allowLong) || (dir < 0 && !m_cfg.allowShort))
        {
         Decide("AUSGELASSEN", sig, "Richtung ist abgeschaltet");
         return;
        }
      if(CPositionBook::IsNetting() && m_book.ForeignPositionOnSymbol())
        {
         Decide("AUSGELASSEN", sig, "Netting-Konto: fremde Position auf dem Symbol");
         return;
        }
      if(!SessionOk())
        {
         Decide("AUSGELASSEN", sig, "außerhalb der Handelszeit");
         return;
        }
      string guardWhy;
      if(!m_guard.AllowsNewTrades(guardWhy))
        {
         Decide("AUSGELASSEN", sig, "Perioden-Stopp: " + guardWhy);
         return;
        }
      //--- 5) Statusfilter
      string report;
      if(!m_filter.Allows(dir, report))
        {
         Decide("GEFILTERT", sig, report);
         return;
        }
      //--- 5b) Zusatzfilter (ATR, Kaufman, Volumen, ADX; einzeln abschaltbar)
      string marketReport;
      if(!m_market.Allows(dir, marketReport))
        {
         Decide("GEFILTERT", sig, "Zusatzfilter: " + marketReport);
         return;
        }
      if(marketReport != "Zusatzfilter aus")
         report += " | " + marketReport;
      //--- 6) Stop und Ziel
      double entry = (dir > 0 ? m_sym.Ask() : m_sym.Bid());
      SStopContext ctx;
      ctx.bandSlow  = slowAtBar;
      int hiIdx     = iHighest(m_cfg.symbol, m_cfg.tf, MODE_HIGH, m_cfg.stop.swingBars, 1);
      int loIdx     = iLowest(m_cfg.symbol, m_cfg.tf, MODE_LOW, m_cfg.stop.swingBars, 1);
      ctx.swingHigh = (hiIdx >= 0 ? iHigh(m_cfg.symbol, m_cfg.tf, hiIdx) : 0.0);
      ctx.swingLow  = (loIdx >= 0 ? iLow(m_cfg.symbol, m_cfg.tf, loIdx) : 0.0);
      SStopResult st;
      if(!m_stop.Calculate(dir, entry, ctx, st))
        {
         Decide("AUSGELASSEN", sig, "Stop: " + st.note);
         return;
        }
      //--- 7) Spread im Verhältnis zum Stop-Abstand
      double spread = m_sym.Ask() - m_sym.Bid();
      if(m_cfg.maxSpreadRiskPct > 0.0 && spread > st.distance * m_cfg.maxSpreadRiskPct / 100.0)
        {
         Decide("AUSGELASSEN", sig, StringFormat("Spread %.1f %% des Stop-Abstands (erlaubt %.1f %%)",
                                                 spread / st.distance * 100.0, m_cfg.maxSpreadRiskPct));
         return;
        }
      //--- 8) Losgröße
      string sizeNote;
      int streak  = m_history.LossStreak();
      double lots = m_sizer.Calculate(dir, entry, st.sl, streak, sizeNote, m_guard.SizingCapital(m_cfg.sizing.useEquity));
      if(lots <= 0.0)
        {
         Decide("AUSGELASSEN", sig, "Losgröße: " + sizeNote);
         return;
        }
      //--- 9) Order
      ulong ticket = 0;
      double price = 0.0;
      string err;
      if(!m_exec.Open(dir, lots, st.sl, st.tp, m_cfg.comment, ticket, price, err))
        {
         m_lastDecision = TbSignalName(sig) + ": Order fehlgeschlagen";
         m_log.Error("Order fehlgeschlagen: " + err);
         m_journal.Write(now, "FEHLER", TbDirName((ENUM_TB_DIRECTION)dir), TbSignalName(sig), entry, st.sl, st.tp, lots, 0.0, err);
         return;
        }
      string detail = StringFormat("Stop %s (%s) %s | Lots: %s | Filter: %s", StopName(st.usedMode), DoubleToString(st.distance, m_sym.Digits()),
                                   st.note, sizeNote, report);
      m_lastDecision = TbSignalName(sig) + ": eröffnet " + DoubleToString(lots, 2) + " Lots";
      m_log.Info(StringFormat("ERÖFFNET %s %.2f Lots zu %s, SL %s, TP %s. %s", TbDirName((ENUM_TB_DIRECTION)dir), lots,
                              DoubleToString(price, m_sym.Digits()), DoubleToString(st.sl, m_sym.Digits()),
                              DoubleToString(st.tp, m_sym.Digits()), detail));
      m_journal.Write(now, "ERÖFFNET", TbDirName((ENUM_TB_DIRECTION)dir), TbSignalName(sig), price, st.sl, st.tp, lots, 0.0, detail);
     }

   static string     StopName(const ENUM_TB_SL_MODE m) { return CStopCalculator::Name(m); }

   // Rechnet die Statistik aus der Historie.
   void              ComputeStats(SStatsSummary &s, SMonthStats &months[])
     {
      STradeResult trades[];
      m_history.CopyTo(trades);
      CStatistics::Compute(trades, m_startCapital, s, months);
     }

   // Schreibt den Info-Text in den Chart.
   void              UpdatePanel(void)
     {
      if(!m_cfg.showPanel || m_isOptimization || (m_isTester && !m_isVisual))
         return;
      string t = "Trend-Band EA   Magic " + IntegerToString((long)m_cfg.magic) + "   " + m_cfg.symbol + " " + TbTfName(m_cfg.tf) + "\n";
      int d = m_engine.Direction();
      t += StringFormat("Band: %s, Kerzen seit Kreuzung: %d\n", (d > 0 ? "Long" : (d < 0 ? "Short" : "-")), m_engine.BarsSinceFlip());
      t += "Letztes Signal: " + (m_lastSignal == TB_SIG_NONE ? "-" : TbSignalName(m_lastSignal) + " (" + TimeToString(m_lastSignalTime) + ")") + "\n";
      t += "Statusfilter (" + m_filter.Describe() + "):";
      for(int i = 0; i < m_filter.Count(); i++)
        {
         STfState st;
         m_filter.State(i, st);
         t += "  " + TbTfName(st.tf) + " " + TbStatusName(st.status);
        }
      t += "\nLetzte Entscheidung: " + (m_lastDecision == "" ? "-" : m_lastDecision) + "\n";
      t += "Perioden-Stopp: " + m_guard.Describe() + "\n";
      SStatsSummary s;
      SMonthStats months[];
      ComputeStats(s, months);
      t += StringFormat("Trades %d | Treffer %.1f %% | PF %.2f | Netto %.2f | max. DD %.2f %%", s.trades, s.winRate, s.profitFactor, s.netProfit, s.maxDrawdownPct);
      Comment(t);
     }

public:
                     CTrendBandStrategy(void) : m_warm(false), m_lastProcessed(0), m_lastSignal(TB_SIG_NONE), m_lastSignalTime(0),
                     m_lastDecision(""), m_startCapital(0.0), m_isTester(false), m_isOptimization(false), m_isVisual(false), m_fileBase(""),
                     m_startTime(0), m_exported(false) {}

   // Schreibt den Export dieses Laufs (nur im Strategietester und nur einmal).
   // Wird aus TesterCriterion() aufgerufen, also am Ende jedes Testlaufs und jedes Optimierungs-Durchlaufs.
   void              ExportRun(void)
     {
      if(m_exported || !m_isTester || StringLen(m_cfg.exportTag) == 0)
         return;
      STradeResult trades[];
      m_history.CopyTo(trades);
      string file = CPassExporter::Write(m_cfg.exportTag, m_cfg.settingsText, m_cfg.symbol, m_cfg.tf, m_startCapital,
                                         m_startTime, TimeCurrent(), trades);
      m_exported = true;
      if(file == "")
         m_log.Error("Export des Testlaufs fehlgeschlagen.");
      else
         m_log.Info("Testlauf exportiert: Common\\Files\\" + file);
     }

   // Prüft die Konfiguration auf Widersprüche.
   // @param cfg Konfiguration
   // @param err (out) erster gefundener Fehler
   // @return true, wenn alles passt
   static bool       Validate(const SStrategyConfig &cfg, string &err)
     {
      err = "";
      if(cfg.magic == 0)
         err = "Magic Number darf nicht 0 sein (0 ist für Handtrades reserviert).";
      else
         if(cfg.band.fastLen < 1 || cfg.band.slowLen <= cfg.band.fastLen)
            err = "Trend-Band: die langsame Linie muss länger sein als die schnelle.";
         else
            if(cfg.band.flipConfirm < 0 || cfg.band.minBarsAfterFlip < 0 || cfg.band.cooldownBars < 0)
               err = "Trend-Band: Kerzenzahlen dürfen nicht negativ sein.";
            else
               if(cfg.status.fastLen < 1 || cfg.status.slowLen <= cfg.status.fastLen || cfg.status.leadLen < 1)
                  err = "Status: die langsame Linie muss länger sein als die schnelle.";
               else
                  if(cfg.status.warnConfirm < 1 || cfg.status.convergeLookback < 1)
                     err = "Status: Bestätigung und Annäherung brauchen mindestens 1 Kerze.";
                  else
                     if(cfg.stop.rewardRisk < 0.0 || cfg.stop.bufferPercent < 0.0 || cfg.stop.swingBars < 1)
                        err = "Stop: Ziel-Faktor und Puffer dürfen nicht negativ sein, Hoch/Tief braucht mindestens 1 Kerze.";
                     else
                        if(cfg.stop.mode == TB_SL_PERCENT && cfg.stop.percent <= 0.0)
                           err = "Stop: Prozent-Variante braucht einen Prozentwert über 0.";
                        else
                           if(cfg.stop.mode == TB_SL_POINTS && cfg.stop.points <= 0.0)
                              err = "Stop: Punkte-Variante braucht einen Abstand über 0.";
                           else
                              if(cfg.sizing.mode == TB_LOT_FIXED && cfg.sizing.fixedLots <= 0.0)
                                 err = "Losgröße: feste Lots müssen über 0 liegen.";
                              else
                                 if(cfg.sizing.mode == TB_LOT_RISK && (cfg.sizing.riskPercent <= 0.0 || cfg.sizing.riskPercent > 100.0))
                                    err = "Losgröße: Risiko muss zwischen 0 und 100 % liegen.";
                                 else
                                    if(cfg.sizing.martingale && (cfg.sizing.martingaleFactor < 1.0 || cfg.sizing.martingaleMaxSteps < 0))
                                       err = "Martingale: Faktor mindestens 1, Stufen nicht negativ.";
                                    else
                                       if(cfg.useHours && (cfg.hourFrom < 0 || cfg.hourFrom > 23 || cfg.hourTo < 0 || cfg.hourTo > 24 || cfg.hourFrom == cfg.hourTo))
                                          err = "Handelszeit: Stunden 0 bis 24, Beginn und Ende verschieden.";
                                       else
                                          if(cfg.warmupBars < cfg.band.slowLen * 3)
                                             err = "Einspielen: mindestens dreimal so viele Kerzen wie die langsame Linie lang ist.";
                                          else
                                             if(cfg.filterPreset == TB_FILTER_CUSTOM)
                                               {
                                                ENUM_TIMEFRAMES tfs[];
                                                if(CStatusFilter::BuildTimeframes(cfg.filterPreset, cfg.tf, cfg.filterCustom, tfs) == 0)
                                                   err = "Statusfilter: eigene Liste enthält keinen gültigen Zeitrahmen (Beispiel: M5,M15,H1).";
                                               }
      if(err == "" && cfg.guard.capital < 0.0)
         err = "Kamikaze: Spielkapital darf nicht negativ sein (0 = ganzes Konto).";
      if(err == "" && cfg.guard.enabled && (cfg.guard.stopBelowPct < 0.0 || cfg.guard.stopBelowPct >= 100.0 || cfg.guard.targetPct < 0.0))
         err = "Kamikaze: Stopp-Grenze zwischen 0 und unter 100 %, Ziel nicht negativ.";
      return (err == "");
     }

   // Startet die Strategie. @return true bei Erfolg
   bool              Init(const SStrategyConfig &cfg)
     {
      m_cfg            = cfg;
      m_isTester       = (MQLInfoInteger(MQL_TESTER) != 0);
      m_isOptimization = (MQLInfoInteger(MQL_OPTIMIZATION) != 0);
      m_isVisual       = (MQLInfoInteger(MQL_VISUAL_MODE) != 0);
      m_log.Init("TrendBandEA " + IntegerToString((long)cfg.magic) + " " + cfg.symbol, (m_isOptimization ? TB_LOG_ERROR : cfg.logLevel));

      if(!m_sym.Init(cfg.symbol))
        {
         m_log.Error("Symbol " + cfg.symbol + " ist nicht verfügbar.");
         return false;
        }
      if(!m_fast.Init(cfg.symbol, cfg.tf, cfg.band.fastLen, cfg.band.fastMethod) ||
         !m_slow.Init(cfg.symbol, cfg.tf, cfg.band.slowLen, cfg.band.slowMethod))
        {
         m_log.Error("Bandlinien konnten nicht angelegt werden.");
         return false;
        }
      m_engine.Init(cfg.band);
      if(!m_filter.Init(cfg.symbol, cfg.tf, cfg.filterPreset, cfg.filterCustom, cfg.band, cfg.status, cfg.warnMode, GetPointer(m_log)))
         return false;
      if(!m_market.Init(cfg.symbol, cfg.tf, cfg.market))
        {
         m_log.Error("Zusatzfilter konnten nicht angelegt werden.");
         return false;
        }
      m_stop.Init(cfg.stop, GetPointer(m_sym));
      m_sizer.Init(cfg.sizing, GetPointer(m_sym));
      m_guard.Init(cfg.guard, cfg.magic, cfg.symbol, GetPointer(m_log));
      m_guard.Update();
      m_book.Init(cfg.symbol, cfg.magic);
      m_exec.Init(cfg.magic, cfg.slippagePoints, GetPointer(m_sym), GetPointer(m_book), GetPointer(m_log));
      m_history.Init(cfg.symbol, cfg.magic);
      m_history.LoadAll();
      m_startCapital = AccountInfoDouble(ACCOUNT_BALANCE) - m_history.NetSum();

      m_fileBase = "TrendBandEA\\" + cfg.symbol + "_" + IntegerToString((long)cfg.magic) + (m_isTester ? "_Test" : "");
      bool journalOn = (cfg.journal && !m_isOptimization);
      if(journalOn && m_isTester)
         FileDelete(m_fileBase + "_Journal.csv", FILE_COMMON);   // jeder Testlauf beginnt mit leerem Protokoll
      if(!m_journal.Init(m_fileBase + "_Journal.csv", journalOn, m_sym.Digits()))
         m_log.Warn("Handelsprotokoll kann nicht geschrieben werden - es bleibt aus.");

      SOwnPosition pos[];
      int open = m_book.Collect(pos);
      m_log.Info(StringFormat("Start: %s %s, Signale %s, Statusfilter %s, Zusatzfilter %s, Stop %s, Ziel %.1f x Risiko, %d eigene offene Position(en), %d abgeschlossene Trades in der Historie.",
                              cfg.symbol, TbTfName(cfg.tf), EnumToString(cfg.entryMode), m_filter.Describe(), m_market.Describe(), StopName(cfg.stop.mode),
                              cfg.stop.rewardRisk, open, m_history.Total()));
      if(cfg.sizing.martingale)
         m_log.Warn(StringFormat("Martingale ist an: Faktor %.2f, höchstens %d Stufen. Das Risiko steigt nach Verlusten.",
                                 cfg.sizing.martingaleFactor, cfg.sizing.martingaleMaxSteps));
      m_journal.Write(TimeCurrent(), "START", "", "", 0.0, 0.0, 0.0, 0.0, 0.0,
                      "Filter " + m_filter.Describe() + ", " + IntegerToString(open) + " offene Position(en)");
      m_warm = false;
      m_lastProcessed = 0;
      m_startTime = TimeCurrent();
      m_exported = false;
      return true;
     }

   // Wird bei jedem Tick aufgerufen. Arbeit fällt nur bei einer neuen Kerze an.
   void              OnTick(void)
     {
      if(!m_warm)
        {
         if(WarmUp())
            UpdatePanel();
         return;
        }
      m_guard.Update();   // Periodenwechsel und Grenzen (billig: nur Zeit und Kontostand)
      ENUM_TB_SIGNAL sig;
      SBar bar;
      double slowAtBar;
      if(!ProcessNewBars(sig, bar, slowAtBar))
         return;
      if(sig != TB_SIG_NONE)
         HandleSignal(sig, bar, slowAtBar);
      UpdatePanel();
     }

   // Wird bei jeder Handelstransaktion aufgerufen (auch Stop/Ziel durch den Server).
   void              OnTradeTransaction(const MqlTradeTransaction &trans)
     {
      if(trans.type != TRADE_TRANSACTION_DEAL_ADD)
         return;
      STradeResult r;
      if(!m_history.OnDeal(trans.deal, r))
         return;
      string dir = TbDirName((ENUM_TB_DIRECTION)r.direction);
      m_log.Info(StringFormat("GESCHLOSSEN %s %.2f Lots, %s -> %s, Ergebnis %.2f", dir, r.volume,
                              DoubleToString(r.openPrice, m_sym.Digits()), DoubleToString(r.closePrice, m_sym.Digits()), r.netProfit));
      m_journal.Write(r.closeTime, "GESCHLOSSEN", dir, "", r.closePrice, 0.0, 0.0, r.volume, r.netProfit,
                      "Position " + IntegerToString((long)r.positionId) + ", eröffnet " + TimeToString(r.openTime));
      UpdatePanel();
     }

   // Beendet die Strategie: Zusammenfassung, Bericht, Monatsübersicht.
   void              Deinit(const int reason)
     {
      if(!m_isOptimization)
        {
         m_history.LoadAll();   // auch Trades, die der Tester am Ende geschlossen hat
         SStatsSummary s;
         SMonthStats months[];
         ComputeStats(s, months);
         string lines[];
         int n = StringSplit(CStatistics::SummaryText(s) + CStatistics::TargetsText(s, m_cfg.stop.rewardRisk), '\n', lines);
         m_log.Info("Zusammenfassung:");
         for(int i = 0; i < n; i++)
            if(StringLen(lines[i]) > 0)
               m_log.Info("  " + lines[i]);
         if(m_cfg.report && s.trades > 0)
           {
            FolderCreate("TrendBandEA", FILE_COMMON);
            string header = StringFormat("Trend-Band EA - Bericht\r\nSymbol %s, Zeitrahmen %s, Magic %s\r\nZeitraum %s bis %s\r\nErstellt %s%s\r\n",
                                         m_cfg.symbol, TbTfName(m_cfg.tf), IntegerToString((long)m_cfg.magic),
                                         TimeToString(s.firstTime, TIME_DATE), TimeToString(s.lastTime, TIME_DATE),
                                         TimeToString(TimeCurrent()), (m_isTester ? " (Strategietester)" : ""));
            if(CStatistics::WriteFiles(m_fileBase, header, s, months, m_cfg.stop.rewardRisk))
               m_log.Info("Bericht geschrieben: Common\\Files\\" + m_fileBase + "_Bericht.txt");
            else
               m_log.Warn("Bericht konnte nicht geschrieben werden.");
           }
         m_journal.Write(TimeCurrent(), "ENDE", "", "", 0.0, 0.0, 0.0, 0.0, s.netProfit, "Grund " + IntegerToString(reason));
        }
      Comment("");
     }

   // Bewertung für die Optimierung im Strategietester ("Benutzerdefiniertes Maximum").
   // @return Profit-Faktor; 0, wenn zu wenige Trades oder der Drawdown über der Grenze liegt
   double            TesterCriterion(void)
     {
      m_history.LoadAll();
      ExportRun();
      SStatsSummary s;
      SMonthStats months[];
      ComputeStats(s, months);
      if(s.trades < m_cfg.criterionMinTrades)
         return 0.0;
      if(m_cfg.criterionMaxDdPct > 0.0 && s.maxDrawdownPct > m_cfg.criterionMaxDdPct)
         return 0.0;
      return MathMin(s.profitFactor, 99.0);
     }
  };

#endif // TB_TRENDBANDSTRATEGY_MQH
