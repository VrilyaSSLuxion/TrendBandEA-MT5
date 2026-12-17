//+------------------------------------------------------------------+
//| MarketFilters.mqh                                                |
//| Trend-Band EA · Zusatzfilter für den Einstieg                    |
//+------------------------------------------------------------------+
// ZWECK
//   Vier unabhängige Filter, die ein Signal zusätzlich zum Statusfilter
//   prüfen. Jeder ist einzeln ein- und ausschaltbar (Vorgabe aus), damit
//   der Strategietester zeigen kann, ob er hilft.
//
//   CVolatilityFilter  ATR(14) im Verhältnis zu seinem eigenen Durchschnitt
//                      (z. B. 100 Kerzen). Nur handeln, wenn das Verhältnis
//                      zwischen min und max liegt: keine toten Phasen und
//                      keine extremen Ausschläge (Nachrichten).
//                      Verhältnis statt fester Punkte -> gilt für jedes Symbol.
//   CEfficiencyFilter  Kaufman Efficiency Ratio über N Kerzen:
//                      |Schluss - Schluss vor N| / Summe der Einzelbewegungen.
//                      1 = Kurs lief geradlinig, 0 = reines Hin und Her.
//                      Nur handeln ab einem Mindestwert.
//   CVolumeFilter      Tick-Volumen der Signalkerze im Verhältnis zum
//                      Durchschnitt der letzten N Kerzen. Bei CFDs gibt es nur
//                      Tick-Volumen (Anzahl Kursänderungen).
//   CAdxFilter         ADX(14) ab einem Mindestwert (Trendstärke), wahlweise
//                      muss auch +DI/-DI in Handelsrichtung zeigen.
//
//   Alle Filter prüfen die Signalkerze (Shift 1, abgeschlossen).
//
// VERTRAG
//   Init(...)  legt Handles an.
//   Check(dir, note) -> true = Filter lässt den Trade zu (oder ist aus);
//                       note = Messwert und Grenze als Text fürs Protokoll.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh (TbValid)
//+------------------------------------------------------------------+
#ifndef TB_MARKETFILTERS_MQH
#define TB_MARKETFILTERS_MQH

#include <TrendBandEA\Core\Types.mqh>

//--- Einstellungen aller vier Filter (wird aus den Eingaben gefüllt).
struct SMarketFilterParams
  {
   bool              useVolatility;   // ATR-Filter an
   int               atrPeriod;       // ATR-Länge (14)
   int               atrAvgPeriod;    // Länge des ATR-Durchschnitts (100)
   double            atrMinRatio;     // ATR / Durchschnitt mindestens (0.7)
   double            atrMaxRatio;     // ATR / Durchschnitt höchstens (2.0)
   bool              useEfficiency;   // Kaufman-Filter an
   int               erPeriod;        // Kerzen für die Efficiency Ratio (10)
   double            erMin;           // Mindestwert 0..1 (0.30)
   bool              useVolume;       // Tick-Volumen-Filter an
   int               volPeriod;       // Kerzen für den Volumen-Durchschnitt (20)
   double            volFactor;       // Volumen / Durchschnitt mindestens (1.0)
   bool              useAdx;          // ADX-Filter an
   int               adxPeriod;       // ADX-Länge (14)
   double            adxMin;          // Mindest-ADX (20)
   bool              adxDirection;    // +DI/-DI muss in Handelsrichtung zeigen
  };

//+------------------------------------------------------------------+
//| ATR im Verhältnis zum eigenen Durchschnitt                        |
//+------------------------------------------------------------------+
class CVolatilityFilter
  {
private:
   int               m_handle;
   int               m_avg;
   double            m_min, m_max;
public:
                     CVolatilityFilter(void) : m_handle(INVALID_HANDLE), m_avg(100), m_min(0), m_max(0) {}
                    ~CVolatilityFilter(void) { if(m_handle != INVALID_HANDLE) IndicatorRelease(m_handle); }
   bool              Init(const string sym, const ENUM_TIMEFRAMES tf, const int period, const int avgPeriod, const double minR, const double maxR)
     {
      m_avg = MathMax(avgPeriod, 2);
      m_min = minR;
      m_max = maxR;
      m_handle = iATR(sym, tf, MathMax(period, 1));
      return (m_handle != INVALID_HANDLE);
     }
   // @return true, wenn ATR/Durchschnitt zwischen min und max liegt
   bool              Check(string &note)
     {
      double atr[];
      ArraySetAsSeries(atr, true);
      if(CopyBuffer(m_handle, 0, 1, m_avg, atr) != m_avg)
        {
         note = "ATR: keine Daten";
         return false;
        }
      double sum = 0.0;
      for(int i = 0; i < m_avg; i++)
         sum += atr[i];
      double avg = sum / m_avg;
      double ratio = (avg > 0.0 ? atr[0] / avg : 0.0);
      note = StringFormat("ATR-Verhältnis %.2f (erlaubt %.2f bis %.2f)", ratio, m_min, m_max);
      return (ratio >= m_min && (m_max <= 0.0 || ratio <= m_max));
     }
  };

//+------------------------------------------------------------------+
//| Kaufman Efficiency Ratio                                          |
//+------------------------------------------------------------------+
class CEfficiencyFilter
  {
private:
   string            m_sym;
   ENUM_TIMEFRAMES   m_tf;
   int               m_n;
   double            m_min;
public:
                     CEfficiencyFilter(void) : m_sym(""), m_tf(PERIOD_CURRENT), m_n(10), m_min(0.3) {}
   bool              Init(const string sym, const ENUM_TIMEFRAMES tf, const int n, const double minEr)
     {
      m_sym = sym;
      m_tf  = tf;
      m_n   = MathMax(n, 2);
      m_min = minEr;
      return true;
     }
   // @return Efficiency Ratio der letzten N abgeschlossenen Kerzen (0..1), -1 bei fehlenden Daten
   double            Value(void)
     {
      double c[];
      ArraySetAsSeries(c, true);
      if(CopyClose(m_sym, m_tf, 1, m_n + 1, c) != m_n + 1)
         return -1.0;
      double path = 0.0;
      for(int i = 0; i < m_n; i++)
         path += MathAbs(c[i] - c[i + 1]);
      if(path <= 0.0)
         return 0.0;
      return MathAbs(c[0] - c[m_n]) / path;
     }
   bool              Check(string &note)
     {
      double er = Value();
      note = StringFormat("Kaufman ER %.2f (mindestens %.2f)", er, m_min);
      return (er >= m_min);
     }
  };

//+------------------------------------------------------------------+
//| Tick-Volumen im Verhältnis zum Durchschnitt                       |
//+------------------------------------------------------------------+
class CVolumeFilter
  {
private:
   string            m_sym;
   ENUM_TIMEFRAMES   m_tf;
   int               m_n;
   double            m_factor;
public:
                     CVolumeFilter(void) : m_sym(""), m_tf(PERIOD_CURRENT), m_n(20), m_factor(1.0) {}
   bool              Init(const string sym, const ENUM_TIMEFRAMES tf, const int n, const double factor)
     {
      m_sym    = sym;
      m_tf     = tf;
      m_n      = MathMax(n, 2);
      m_factor = factor;
      return true;
     }
   bool              Check(string &note)
     {
      long v[];
      ArraySetAsSeries(v, true);
      // [0] = Signalkerze, [1..n] = die n Kerzen davor für den Durchschnitt
      if(CopyTickVolume(m_sym, m_tf, 1, m_n + 1, v) != m_n + 1)
        {
         note = "Volumen: keine Daten";
         return false;
        }
      double sum = 0.0;
      for(int i = 1; i <= m_n; i++)
         sum += (double)v[i];
      double avg = sum / m_n;
      double ratio = (avg > 0.0 ? (double)v[0] / avg : 0.0);
      note = StringFormat("Volumen-Verhältnis %.2f (mindestens %.2f)", ratio, m_factor);
      return (ratio >= m_factor);
     }
  };

//+------------------------------------------------------------------+
//| ADX mit optionaler Richtung über +DI / -DI                        |
//+------------------------------------------------------------------+
class CAdxFilter
  {
private:
   int               m_handle;
   double            m_min;
   bool              m_dir;
public:
                     CAdxFilter(void) : m_handle(INVALID_HANDLE), m_min(20), m_dir(true) {}
                    ~CAdxFilter(void) { if(m_handle != INVALID_HANDLE) IndicatorRelease(m_handle); }
   bool              Init(const string sym, const ENUM_TIMEFRAMES tf, const int period, const double minAdx, const bool needDirection)
     {
      m_min = minAdx;
      m_dir = needDirection;
      m_handle = iADX(sym, tf, MathMax(period, 1));
      return (m_handle != INVALID_HANDLE);
     }
   // @param dir +1 Long, -1 Short
   bool              Check(const int dir, string &note)
     {
      double adx[], pdi[], mdi[];
      if(CopyBuffer(m_handle, 0, 1, 1, adx) != 1 || CopyBuffer(m_handle, 1, 1, 1, pdi) != 1 || CopyBuffer(m_handle, 2, 1, 1, mdi) != 1)
        {
         note = "ADX: keine Daten";
         return false;
        }
      bool strong = (adx[0] >= m_min);
      bool dirOk  = (!m_dir || (dir > 0 ? pdi[0] > mdi[0] : mdi[0] > pdi[0]));
      note = StringFormat("ADX %.1f (mindestens %.1f), +DI %.1f / -DI %.1f", adx[0], m_min, pdi[0], mdi[0]);
      return (strong && dirOk);
     }
  };

//+------------------------------------------------------------------+
//| Bündelt die vier Filter. Ausgeschaltete Filter lassen alles durch.|
//+------------------------------------------------------------------+
class CMarketFilters
  {
private:
   SMarketFilterParams m_p;
   CVolatilityFilter m_vol;
   CEfficiencyFilter m_eff;
   CVolumeFilter     m_volume;
   CAdxFilter        m_adx;

public:
   // Füllt die Vorgaben (alle Filter aus).
   static void       Defaults(SMarketFilterParams &p)
     {
      p.useVolatility = false;
      p.atrPeriod     = 14;
      p.atrAvgPeriod  = 100;
      p.atrMinRatio   = 0.7;
      p.atrMaxRatio   = 2.0;
      p.useEfficiency = false;
      p.erPeriod      = 10;
      p.erMin         = 0.30;
      p.useVolume     = false;
      p.volPeriod     = 20;
      p.volFactor     = 1.0;
      p.useAdx        = false;
      p.adxPeriod     = 14;
      p.adxMin        = 20.0;
      p.adxDirection  = true;
     }

   // Legt nur die eingeschalteten Filter an.
   // @return true bei Erfolg
   bool              Init(const string sym, const ENUM_TIMEFRAMES tf, const SMarketFilterParams &p)
     {
      m_p = p;
      bool ok = true;
      if(p.useVolatility)
         ok &= m_vol.Init(sym, tf, p.atrPeriod, p.atrAvgPeriod, p.atrMinRatio, p.atrMaxRatio);
      if(p.useEfficiency)
         ok &= m_eff.Init(sym, tf, p.erPeriod, p.erMin);
      if(p.useVolume)
         ok &= m_volume.Init(sym, tf, p.volPeriod, p.volFactor);
      if(p.useAdx)
         ok &= m_adx.Init(sym, tf, p.adxPeriod, p.adxMin, p.adxDirection);
      return ok;
     }

   // @return "aus" oder z. B. "ATR, Kaufman"
   string            Describe(void)
     {
      string s = "";
      if(m_p.useVolatility) s += (s == "" ? "" : ", ") + "ATR";
      if(m_p.useEfficiency) s += (s == "" ? "" : ", ") + "Kaufman";
      if(m_p.useVolume)     s += (s == "" ? "" : ", ") + "Volumen";
      if(m_p.useAdx)        s += (s == "" ? "" : ", ") + "ADX";
      return (s == "" ? "aus" : s);
     }

   // Prüft alle eingeschalteten Filter.
   // @param dir    +1 Long, -1 Short
   // @param report (out) Messwerte aller eingeschalteten Filter
   // @return true, wenn alle eingeschalteten Filter zustimmen
   bool              Allows(const int dir, string &report)
     {
      report = "";
      bool ok = true;
      string note;
      if(m_p.useVolatility)
        {
         bool pass = m_vol.Check(note);
         ok &= pass;
         report += note + (pass ? "" : " (passt nicht)") + " | ";
        }
      if(m_p.useEfficiency)
        {
         bool pass = m_eff.Check(note);
         ok &= pass;
         report += note + (pass ? "" : " (passt nicht)") + " | ";
        }
      if(m_p.useVolume)
        {
         bool pass = m_volume.Check(note);
         ok &= pass;
         report += note + (pass ? "" : " (passt nicht)") + " | ";
        }
      if(m_p.useAdx)
        {
         bool pass = m_adx.Check(dir, note);
         ok &= pass;
         report += note + (pass ? "" : " (passt nicht)") + " | ";
        }
      if(report == "")
         report = "Zusatzfilter aus";
      return ok;
     }
  };

#endif // TB_MARKETFILTERS_MQH
