//+------------------------------------------------------------------+
//| StopCalculator.mqh                                               |
//| Trend-Band EA · Stop-Loss und Take-Profit berechnen              |
//+------------------------------------------------------------------+
// ZWECK
//   Rechnet aus Richtung, Einstiegskurs und Marktbezügen (Band, letztes Hoch
//   oder Tief) den Stop-Loss und das Ziel. Alle Varianten sind wählbar:
//     TB_SL_BAND    Stop hinter der langsamen Bandlinie (EMA 50) plus Puffer
//                   Begründung: Schließt eine Kerze jenseits der EMA 50, gilt der
//                   Rücklauf im Indikator als gescheitert.
//     TB_SL_PERCENT Prozent vom Einstiegskurs, z. B. 0,3 %
//     TB_SL_SWING   hinter dem tiefsten Tief (Long) bzw. höchsten Hoch (Short)
//                   der letzten N abgeschlossenen Kerzen plus Puffer
//     TB_SL_POINTS  fester Abstand in Punkten
//   Zusätzlich kann eine Prozent-Grenze den Stop enger oder weiter setzen
//   ("anstatt oder zusätzlich zu" aus den festen Anforderungen).
//   Ziel = Einstieg ± Risiko × rewardRisk (Vorgabe 3).
//
// RÜCKFALL
//   Liegt der Stop der gewählten Variante auf der falschen Seite des Einstiegs
//   (kann direkt nach einem FLIP vorkommen), wird zuerst "Hoch/Tief", dann
//   "Prozent" versucht. Das Ergebnis meldet, welche Variante benutzt wurde.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh, Market\SymbolSpec.mqh
//+------------------------------------------------------------------+
#ifndef TB_STOPCALCULATOR_MQH
#define TB_STOPCALCULATOR_MQH

#include <TrendBandEA\Core\Types.mqh>
#include <TrendBandEA\Market\SymbolSpec.mqh>

//--- Marktbezüge, die der Aufrufer beim Signal einsammelt.
struct SStopContext
  {
   double            bandSlow;   // langsame Bandlinie auf der Signalkerze
   double            swingHigh;  // höchstes Hoch der letzten N abgeschlossenen Kerzen
   double            swingLow;   // tiefstes Tief der letzten N abgeschlossenen Kerzen
  };

//--- Ergebnis der Berechnung.
struct SStopResult
  {
   bool              ok;         // false = kein gültiger Stop möglich, Trade auslassen
   double            sl;         // Stop-Loss-Kurs
   double            tp;         // Take-Profit-Kurs (0 = kein Ziel)
   double            distance;   // Abstand Einstieg - Stop als Kursstrecke
   ENUM_TB_SL_MODE   usedMode;   // tatsächlich benutzte Variante
   string            note;       // Hinweise (Rückfall, Mindestabstand ...)
  };

class CStopCalculator
  {
private:
   SStopParams       m_p;
   CSymbolSpec      *m_sym;

   // Stop einer Variante ohne Prüfungen. @return 0, wenn nicht berechenbar
   double            RawStop(const ENUM_TB_SL_MODE mode, const int dir, const double entry, const SStopContext &ctx)
     {
      double buf = m_p.bufferPercent / 100.0;
      switch(mode)
        {
         case TB_SL_BAND:
            if(!TbValid(ctx.bandSlow))
               return 0.0;
            return (dir > 0 ? ctx.bandSlow * (1.0 - buf) : ctx.bandSlow * (1.0 + buf));
         case TB_SL_PERCENT:
            if(m_p.percent <= 0.0)
               return 0.0;
            return entry * (1.0 - dir * m_p.percent / 100.0);
         case TB_SL_SWING:
            if(dir > 0)
               return (TbValid(ctx.swingLow) ? ctx.swingLow * (1.0 - buf) : 0.0);
            return (TbValid(ctx.swingHigh) ? ctx.swingHigh * (1.0 + buf) : 0.0);
         case TB_SL_POINTS:
            if(m_p.points <= 0.0)
               return 0.0;
            return entry - dir * m_p.points * m_sym.Point();
        }
      return 0.0;
     }

   // @return true, wenn der Stop auf der Verlustseite des Einstiegs liegt
   static bool       ValidSide(const int dir, const double entry, const double sl)
     {
      if(sl <= 0.0)
         return false;
      return (dir > 0 ? sl < entry : sl > entry);
     }

   static string     ModeName(const ENUM_TB_SL_MODE m)
     {
      switch(m)
        {
         case TB_SL_BAND:    return "Band";
         case TB_SL_PERCENT: return "Prozent";
         case TB_SL_SWING:   return "Hoch/Tief";
         case TB_SL_POINTS:  return "Punkte";
        }
      return "?";
     }

public:
                     CStopCalculator(void) : m_sym(NULL) {}

   // @param p   Einstellungen
   // @param sym Symbol-Baustein (gehört dem Aufrufer)
   void              Init(const SStopParams &p, CSymbolSpec *sym) { m_p = p; m_sym = sym; }

   // Berechnet Stop und Ziel.
   // @param dir   +1 Long, -1 Short
   // @param entry erwarteter Einstiegskurs (Ask bei Long, Bid bei Short)
   // @param ctx   Marktbezüge
   // @param res   (out) Ergebnis
   // @return res.ok
   bool              Calculate(const int dir, const double entry, const SStopContext &ctx, SStopResult &res)
     {
      res.ok       = false;
      res.sl       = 0.0;
      res.tp       = 0.0;
      res.distance = 0.0;
      res.usedMode = m_p.mode;
      res.note     = "";
      if(dir == 0 || entry <= 0.0 || CheckPointer(m_sym) == POINTER_INVALID)
        {
         res.note = "Ungültige Eingabe für die Stop-Berechnung";
         return false;
        }

      //--- 1) gewählte Variante, bei Bedarf Rückfall
      ENUM_TB_SL_MODE order[3];
      order[0] = m_p.mode;
      order[1] = TB_SL_SWING;
      order[2] = TB_SL_PERCENT;
      double sl = 0.0;
      for(int i = 0; i < 3; i++)
        {
         if(i > 0 && order[i] == m_p.mode)
            continue;
         double cand = RawStop(order[i], dir, entry, ctx);
         if(ValidSide(dir, entry, cand))
           {
            sl = cand;
            res.usedMode = order[i];
            if(i > 0)
               res.note += "Rückfall von " + ModeName(m_p.mode) + " auf " + ModeName(order[i]) + ". ";
            break;
           }
        }
      if(sl <= 0.0)
        {
         res.note += "Kein gültiger Stop (alle Varianten lagen auf der falschen Seite).";
         return false;
        }

      //--- 2) zusätzliche Prozent-Grenze
      if(m_p.combine != TB_SLC_OFF && m_p.combinePercent > 0.0)
        {
         double pct = entry * (1.0 - dir * m_p.combinePercent / 100.0);
         double before = sl;
         bool tighter = (m_p.combine == TB_SLC_TIGHTER);
         if(dir > 0)
            sl = (tighter ? MathMax(sl, pct) : MathMin(sl, pct));
         else
            sl = (tighter ? MathMin(sl, pct) : MathMax(sl, pct));
         if(sl != before)
            res.note += "Prozent-Grenze " + DoubleToString(m_p.combinePercent, 2) + " % angewendet. ";
        }

      //--- 3) Mindestabstand des Brokers plus Spread
      double minDist = m_sym.MinStopDistance() + (m_sym.Ask() - m_sym.Bid()) + m_sym.Point();
      if(dir * (entry - sl) < minDist)
        {
         sl = entry - dir * minDist;
         res.note += "Stop auf Mindestabstand erweitert. ";
        }
      sl = m_sym.NormalizePrice(sl);
      res.distance = MathAbs(entry - sl);
      if(res.distance <= 0.0)
        {
         res.note += "Stop-Abstand ist 0.";
         return false;
        }

      //--- 4) Ziel als Vielfaches des Risikos
      if(m_p.rewardRisk > 0.0)
        {
         double reach = MathMax(res.distance * m_p.rewardRisk, minDist);
         res.tp = m_sym.NormalizePrice(entry + dir * reach);
        }
      res.sl = sl;
      res.ok = true;
      return true;
     }

   static string     Name(const ENUM_TB_SL_MODE m) { return ModeName(m); }
  };

#endif // TB_STOPCALCULATOR_MQH
