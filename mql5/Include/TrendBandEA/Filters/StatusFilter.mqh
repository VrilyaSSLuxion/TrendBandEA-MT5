//+------------------------------------------------------------------+
//| StatusFilter.mqh                                                 |
//| Trend-Band EA · Trendfilter über den Status mehrerer Zeitrahmen  |
//+------------------------------------------------------------------+
// ZWECK
//   Entscheidet, ob ein Signal in Richtung Long oder Short gehandelt werden
//   darf: Der Status (SMA 50 gegen SMA 100) aller gewählten Zeitrahmen muss
//   zur Richtung passen. Die Zeitrahmen kommen aus einer Vorgabe
//   (ENUM_TB_FILTER_PRESET) oder aus einer eigenen Liste ("M5,M15,H1").
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh, Core\Logger.mqh, Signals\TfSnapshot.mqh
//
// VORWARNUNG "KREUZUNG"
//   Ihre Formel ist nur angenommen. Deshalb ist einstellbar, wie sie zählt
//   (ENUM_TB_WARN_MODE): streng, ignorieren (Vorgabe) oder schon als neue
//   Richtung werten.
//+------------------------------------------------------------------+
#ifndef TB_STATUSFILTER_MQH
#define TB_STATUSFILTER_MQH

#include <TrendBandEA\Core\Types.mqh>
#include <TrendBandEA\Core\Logger.mqh>
#include <TrendBandEA\Signals\TfSnapshot.mqh>

class CStatusFilter
  {
private:
   CTfSnapshot      *m_snaps[];   // ein Baustein je geprüftem Zeitrahmen (gehört dieser Klasse)
   ENUM_TB_WARN_MODE m_warn;
   CLogger          *m_log;

   // Gibt alle Bausteine frei.
   void              Clear(void)
     {
      for(int i = 0; i < ArraySize(m_snaps); i++)
         if(CheckPointer(m_snaps[i]) == POINTER_DYNAMIC)
            delete m_snaps[i];
      ArrayResize(m_snaps, 0);
     }

   // Fügt tf ein, wenn er noch fehlt; hält die Liste nach Dauer sortiert.
   static void       AddUnique(ENUM_TIMEFRAMES &list[], const ENUM_TIMEFRAMES tf)
     {
      int n = ArraySize(list);
      for(int i = 0; i < n; i++)
         if(list[i] == tf)
            return;
      ArrayResize(list, n + 1);
      int pos = n;
      while(pos > 0 && PeriodSeconds(list[pos - 1]) > PeriodSeconds(tf))
        {
         list[pos] = list[pos - 1];
         pos--;
        }
      list[pos] = tf;
     }

   // Übersetzt "M5", "h1", "D1" usw. in einen Zeitrahmen.
   // @return true, wenn der Text erkannt wurde
   static bool       ParseTf(string token, ENUM_TIMEFRAMES &tf)
     {
      StringTrimLeft(token);
      StringTrimRight(token);
      StringToUpper(token);
      ENUM_TIMEFRAMES all[] = {PERIOD_M1, PERIOD_M2, PERIOD_M3, PERIOD_M4, PERIOD_M5, PERIOD_M6,
                               PERIOD_M10, PERIOD_M12, PERIOD_M15, PERIOD_M20, PERIOD_M30,
                               PERIOD_H1, PERIOD_H2, PERIOD_H3, PERIOD_H4, PERIOD_H6, PERIOD_H8,
                               PERIOD_H12, PERIOD_D1, PERIOD_W1, PERIOD_MN1
                              };
      for(int i = 0; i < ArraySize(all); i++)
         if(TbTfName(all[i]) == token)
           {
            tf = all[i];
            return true;
           }
      return false;
     }

public:
                     CStatusFilter(void) : m_warn(TB_WARN_BASE_ONLY), m_log(NULL) {}
                    ~CStatusFilter(void) { Clear(); }

   // Die acht Zeitrahmen der Tabelle aus dem Stream.
   static void       TableTimeframes(ENUM_TIMEFRAMES &list[])
     {
      ENUM_TIMEFRAMES t[] = {PERIOD_M1, PERIOD_M3, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4, PERIOD_D1};
      ArrayResize(list, ArraySize(t));
      for(int i = 0; i < ArraySize(t); i++)
         list[i] = t[i];
     }

   // Baut die Liste der zu prüfenden Zeitrahmen.
   // @param preset  Vorgabe
   // @param chartTf Zeitrahmen, auf dem der EA läuft
   // @param custom  eigene Liste, nur bei TB_FILTER_CUSTOM (Trennzeichen Komma, Semikolon oder Leerzeichen)
   // @param out     (out) Zeitrahmen, nach Dauer sortiert, ohne doppelte
   // @return Anzahl der Zeitrahmen (0 = kein Filter)
   static int        BuildTimeframes(const ENUM_TB_FILTER_PRESET preset, const ENUM_TIMEFRAMES chartTf,
                                     const string custom, ENUM_TIMEFRAMES &out[])
     {
      ArrayResize(out, 0);
      int chartSec = PeriodSeconds(chartTf);
      switch(preset)
        {
         case TB_FILTER_NONE:
            break;
         case TB_FILTER_CHART_ONLY:
            AddUnique(out, chartTf);
            break;
         case TB_FILTER_CHART_M15_H1:
            AddUnique(out, chartTf);
            // Nur Zeitrahmen, die nicht kleiner als der Chart sind.
            if(PeriodSeconds(PERIOD_M15) >= chartSec)
               AddUnique(out, PERIOD_M15);
            if(PeriodSeconds(PERIOD_H1) >= chartSec)
               AddUnique(out, PERIOD_H1);
            break;
         case TB_FILTER_CHART_TO_H4:
           {
            AddUnique(out, chartTf);
            ENUM_TIMEFRAMES table[];
            TableTimeframes(table);
            for(int i = 0; i < ArraySize(table); i++)
               if(PeriodSeconds(table[i]) >= chartSec && PeriodSeconds(table[i]) <= PeriodSeconds(PERIOD_H4))
                  AddUnique(out, table[i]);
            break;
           }
         case TB_FILTER_CUSTOM:
           {
            string text = custom;
            StringReplace(text, ";", ",");
            StringReplace(text, " ", ",");
            string parts[];
            int n = StringSplit(text, ',', parts);
            for(int i = 0; i < n; i++)
              {
               ENUM_TIMEFRAMES tf;
               if(StringLen(parts[i]) > 0 && ParseTf(parts[i], tf))
                  AddUnique(out, tf);
              }
            break;
           }
        }
      return ArraySize(out);
     }

   // Entscheidet für EINEN Zeitrahmen, ob sein Status die Richtung erlaubt.
   // @param status    Status des Zeitrahmens
   // @param direction +1 Long, -1 Short
   // @param warn      Behandlung der Vorwarnung
   // @return true = passt
   static bool       StatusAllows(const ENUM_TB_STATUS status, const int direction, const ENUM_TB_WARN_MODE warn)
     {
      if(status == TB_STATUS_NEUTRAL || direction == 0)
         return false;
      switch(warn)
        {
         case TB_WARN_STRICT:
            // Nur voller Status zählt; eine Vorwarnung sperrt beide Richtungen.
            return (direction > 0 ? status == TB_STATUS_LONG : status == TB_STATUS_SHORT);
         case TB_WARN_EARLY:
            // Vorwarnung zählt schon als neue Richtung (Vorzeichen des Codes).
            return (direction > 0 ? (int)status > 0 : (int)status < 0);
         default:
           {
            // Nur Grundstatus: "Long-Kreuzung" ist noch Short, "Short-Kreuzung" noch Long.
            bool baseLong = (status == TB_STATUS_LONG || status == TB_STATUS_SHORT_CROSS);
            return (direction > 0 ? baseLong : !baseLong);
           }
        }
     }

   // Legt für jeden Zeitrahmen der Vorgabe einen CTfSnapshot an.
   // @return true bei Erfolg (auch bei 0 Zeitrahmen = Filter aus)
   bool              Init(const string symbol, const ENUM_TIMEFRAMES chartTf, const ENUM_TB_FILTER_PRESET preset,
                          const string custom, const SBandParams &bp, const SStatusParams &sp,
                          const ENUM_TB_WARN_MODE warn, CLogger *log)
     {
      Clear();
      m_warn = warn;
      m_log  = log;
      ENUM_TIMEFRAMES tfs[];
      int n = BuildTimeframes(preset, chartTf, custom, tfs);
      if(preset == TB_FILTER_CUSTOM && n == 0 && CheckPointer(m_log) != POINTER_INVALID)
         m_log.Warn("Eigene Zeitrahmen-Liste ist leer oder unlesbar: \"" + custom + "\" - Statusfilter ist damit aus.");
      ArrayResize(m_snaps, n);
      for(int i = 0; i < n; i++)
        {
         m_snaps[i] = new CTfSnapshot();
         if(!m_snaps[i].Init(symbol, tfs[i], bp, sp, false))
           {
            if(CheckPointer(m_log) != POINTER_INVALID)
               m_log.Error("Statusfilter: Durchschnitte für " + TbTfName(tfs[i]) + " konnten nicht angelegt werden.");
            return false;
           }
        }
      return true;
     }

   // @return Anzahl geprüfter Zeitrahmen (0 = Filter aus)
   int               Count(void) { return ArraySize(m_snaps); }

   // @return z. B. "M5, M15, H1" oder "aus"
   string            Describe(void)
     {
      if(Count() == 0)
         return "aus";
      string s = "";
      for(int i = 0; i < Count(); i++)
         s += (i > 0 ? ", " : "") + TbTfName(m_snaps[i].Timeframe());
      return s;
     }

   // Prüft alle Zeitrahmen.
   // @param direction +1 Long, -1 Short
   // @param report    (out) Zustand aller Zeitrahmen als Text, z. B. "M5 Long | M15 Short"
   // @return true, wenn alle Zeitrahmen die Richtung erlauben (oder der Filter aus ist)
   bool              Allows(const int direction, string &report)
     {
      report = "";
      bool ok = true;
      for(int i = 0; i < Count(); i++)
        {
         STfState st;
         m_snaps[i].Evaluate(st);
         bool pass = StatusAllows(st.status, direction, m_warn);
         ok &= pass;
         report += (i > 0 ? " | " : "") + TbTfName(st.tf) + " " + TbStatusName(st.status) + (pass ? "" : " (passt nicht)");
        }
      if(Count() == 0)
         report = "Statusfilter aus";
      return ok;
     }

   // Liest den Zustand des i-ten Zeitrahmens (für die Anzeige im Chart).
   bool              State(const int i, STfState &st)
     {
      if(i < 0 || i >= Count())
         return false;
      return m_snaps[i].Evaluate(st);
     }
  };

#endif // TB_STATUSFILTER_MQH
