//+------------------------------------------------------------------+
//| PeriodGuard.mqh                                                  |
//| Trend-Band EA · Kamikaze-Modus: Perioden-Stopp und Spielkapital  |
//+------------------------------------------------------------------+
// ZWECK
//   Für den Handel mit sehr hohem Risiko und regelmäßigem Gewinn-Abziehen.
//   Zwei Bausteine, einzeln nutzbar:
//
//   1) SPIELKAPITAL (capital > 0)
//      Zu Beginn jeder Periode (Tag oder Monat) zählt nur das Spielkapital,
//      z. B. 10 000. Alles darüber gilt als "abgehoben" und liegt als Reserve
//      auf dem Konto. Die Losgröße wird nur aus dem Spielkapital plus dem
//      Ergebnis der laufenden Periode berechnet.
//        Beispiel: Kontostand 25 000, Spielkapital 10 000
//          -> diese Periode wird mit 10 000 gerechnet, 15 000 sind Reserve.
//        Nach einem Crash (z. B. nur noch 18 000 auf dem Konto) startet die
//        nächste Periode wieder mit 10 000 aus der Reserve.
//        Ist der Kontostand kleiner als das Spielkapital, zählt der Kontostand.
//      So lässt sich "jeden Monat mit 10 000 neu, Gewinne abziehen" auch auf
//      einem Demokonto nachspielen, auf dem man nichts abheben kann.
//
//   2) PERIODEN-STOPP (enabled)
//      Sperrt neue Trades bis zur nächsten Periode, wenn
//        - das Periodenkapital unter X % des Periodenstarts fällt ("Crash"), oder
//        - (optional) der Gewinn der Periode Y % erreicht ("Ziel erreicht").
//      Offene Positionen laufen normal mit ihrem Stop und Ziel weiter.
//
// NEUSTART-SICHER
//   Periodenbeginn und Kontostand zu Periodenbeginn stehen in globalen
//   Variablen des Terminals (Name enthält Magic Number und Symbol). Nach einem
//   Neustart in derselben Periode geht es mit denselben Werten weiter.
//   Im Strategietester wird nichts gespeichert (jeder Test beginnt frisch).
//
// HINWEIS
//   Gemessen wird der Kontostand des ganzen Kontos. Laufen andere EAs auf
//   demselben Konto, zählen ihre Ergebnisse mit. Für den Kamikaze-Modus am
//   besten ein eigenes Konto verwenden.
//
// ABHÄNGIGKEITEN
//   Core\Logger.mqh
//+------------------------------------------------------------------+
#ifndef TB_PERIODGUARD_MQH
#define TB_PERIODGUARD_MQH

#include <TrendBandEA\Core\Logger.mqh>

//--- Länge einer Periode
enum ENUM_TB_PERIOD
  {
   TB_PERIOD_DAY   = 0,  // Tag
   TB_PERIOD_MONTH = 1   // Monat
  };

struct SPeriodGuardParams
  {
   ENUM_TB_PERIOD    period;         // Tag oder Monat (gilt für Spielkapital und Stopp)
   double            capital;        // Spielkapital je Periode (0 = ganzes Konto)
   bool              enabled;        // Perioden-Stopp an
   double            stopBelowPct;   // Sperre, wenn Periodenkapital unter so viel % des Periodenstarts (z. B. 20)
   double            targetPct;      // Sperre, wenn Gewinn der Periode mindestens so viel % (0 = aus)
  };

class CPeriodGuard
  {
private:
   SPeriodGuardParams m_p;
   CLogger          *m_log;
   bool              m_persist;      // false im Strategietester
   string            m_gvStart;      // globale Variable: Beginn der Periode (Zeit)
   string            m_gvBal;        // globale Variable: Kontostand zu Periodenbeginn
   datetime          m_periodStart;
   double            m_startBal;     // echter Kontostand zu Periodenbeginn
   bool              m_blocked;
   string            m_reason;

   // @return Beginn der Periode, in der t liegt (00:00 Uhr Serverzeit, bei Monat am 1.)
   datetime          PeriodStartOf(const datetime t)
     {
      MqlDateTime dt;
      TimeToStruct(t, dt);
      dt.hour = 0;
      dt.min  = 0;
      dt.sec  = 0;
      if(m_p.period == TB_PERIOD_MONTH)
         dt.day = 1;
      return StructToTime(dt);
     }

   string            PeriodName(void) { return (m_p.period == TB_PERIOD_MONTH ? "Monat" : "Tag"); }

   bool              Active(void) { return (m_p.enabled || m_p.capital > 0.0); }

   // @return Periodenkapital zu Beginn: Spielkapital oder (wenn kleiner / aus) der echte Kontostand
   double            RefStart(void)
     {
      if(m_p.capital > 0.0 && m_startBal > m_p.capital)
         return m_p.capital;
      return m_startBal;
     }

   // @param current echter Kontostand oder Equity
   // @return dasselbe, umgerechnet auf das Periodenkapital (Reserve abgezogen)
   double            ToPeriodCapital(const double current) { return RefStart() + (current - m_startBal); }

public:
                     CPeriodGuard(void) : m_log(NULL), m_persist(true), m_periodStart(0), m_startBal(0), m_blocked(false), m_reason("") {}

   static void       Defaults(SPeriodGuardParams &p)
     {
      p.period       = TB_PERIOD_MONTH;
      p.capital      = 0.0;
      p.enabled      = false;
      p.stopBelowPct = 20.0;
      p.targetPct    = 0.0;
     }

   // @param magic, symbol bilden den Namen der globalen Variablen
   void              Init(const SPeriodGuardParams &p, const ulong magic, const string symbol, CLogger *log)
     {
      m_p       = p;
      m_log     = log;
      m_persist = !(bool)MQLInfoInteger(MQL_TESTER);
      string base = "TBEA_" + IntegerToString((long)magic) + "_" + symbol;
      m_gvStart = base + "_PeriodStart";
      m_gvBal   = base + "_PeriodBalance";
      m_periodStart = 0;
      m_startBal    = 0.0;
      m_blocked     = false;
      m_reason      = "";
      // Gespeicherten Stand übernehmen, wenn er zur laufenden Periode gehört
      if(m_persist && GlobalVariableCheck(m_gvStart) && GlobalVariableCheck(m_gvBal))
        {
         datetime saved = (datetime)GlobalVariableGet(m_gvStart);
         if(saved == PeriodStartOf(TimeCurrent()))
           {
            m_periodStart = saved;
            m_startBal    = GlobalVariableGet(m_gvBal);
           }
        }
     }

   // Prüft den Periodenwechsel und die Grenzen. Bei jedem Tick und vor jedem Einstieg aufrufen.
   void              Update(void)
     {
      datetime ps = PeriodStartOf(TimeCurrent());
      double bal  = AccountInfoDouble(ACCOUNT_BALANCE);
      if(ps != m_periodStart)
        {
         m_periodStart = ps;
         m_startBal    = bal;
         m_blocked     = false;
         m_reason      = "";
         if(m_persist)
           {
            GlobalVariableSet(m_gvStart, (double)ps);
            GlobalVariableSet(m_gvBal, bal);
           }
         if(Active() && CheckPointer(m_log) != POINTER_INVALID)
            m_log.Info(StringFormat("Neue Periode (%s) ab %s: Kontostand %.2f, Periodenkapital %.2f, Reserve %.2f.",
                                    PeriodName(), TimeToString(ps, TIME_DATE), bal, RefStart(), bal - RefStart()));
        }
      if(!m_p.enabled || m_blocked)
         return;
      double ref = RefStart();
      if(ref <= 0.0)
         return;
      double cur = ToPeriodCapital(bal);
      if(m_p.stopBelowPct > 0.0 && cur <= ref * m_p.stopBelowPct / 100.0)
        {
         m_blocked = true;
         m_reason  = StringFormat("Periodenkapital %.2f unter %.0f %% des Periodenstarts %.2f", cur, m_p.stopBelowPct, ref);
        }
      else
         if(m_p.targetPct > 0.0 && cur >= ref * (1.0 + m_p.targetPct / 100.0))
           {
            m_blocked = true;
            m_reason  = StringFormat("Periodenziel +%.0f %% erreicht (Periodenkapital %.2f)", m_p.targetPct, cur);
           }
      if(m_blocked && CheckPointer(m_log) != POINTER_INVALID)
         m_log.Warn("Perioden-Stopp: " + m_reason + ". Keine neuen Trades bis zur nächsten Periode.");
     }

   // @param why (out) Grund, wenn gesperrt
   // @return true, wenn neue Trades erlaubt sind
   bool              AllowsNewTrades(string &why)
     {
      Update();
      why = m_reason;
      return !(m_p.enabled && m_blocked);
     }

   // @param useEquity true = Equity statt Kontostand
   // @return Grundlage für die Losgröße, wenn ein Spielkapital gesetzt ist; sonst 0 (= normales Konto)
   double            SizingCapital(const bool useEquity)
     {
      if(m_p.capital <= 0.0)
         return 0.0;
      Update();
      double cur = (useEquity ? AccountInfoDouble(ACCOUNT_EQUITY) : AccountInfoDouble(ACCOUNT_BALANCE));
      return MathMax(ToPeriodCapital(cur), 0.0);
     }

   // @return Kurztext für den Info-Text im Chart
   string            Describe(void)
     {
      if(!Active())
         return "aus";
      double ref = RefStart();
      double cur = ToPeriodCapital(AccountInfoDouble(ACCOUNT_BALANCE));
      double pnl = (ref > 0.0 ? (cur - ref) / ref * 100.0 : 0.0);
      string s = StringFormat("%s seit %s: %.2f (%+.1f %%)", PeriodName(), TimeToString(m_periodStart, TIME_DATE), cur, pnl);
      if(m_p.capital > 0.0)
         s += StringFormat(", Reserve %.2f", AccountInfoDouble(ACCOUNT_BALANCE) - cur);
      if(m_p.enabled && m_blocked)
         s += " (gesperrt)";
      return s;
     }
  };

#endif // TB_PERIODGUARD_MQH
