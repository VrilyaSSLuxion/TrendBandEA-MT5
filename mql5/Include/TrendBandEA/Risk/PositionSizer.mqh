//+------------------------------------------------------------------+
//| PositionSizer.mqh                                                |
//| Trend-Band EA · Losgröße berechnen                               |
//+------------------------------------------------------------------+
// ZWECK
//   Rechnet die Losgröße für einen Trade:
//     Grundlage TB_LOT_FIXED : feste Lots
//     Grundlage TB_LOT_RISK  : so viele Lots, dass ein Treffer des Stops genau
//                              riskPercent des Kontos kostet
//   Martingale (eigener Schalter, mit beiden Grundlagen nutzbar):
//     Lots × martingaleFactor ^ Verluste-in-Folge, höchstens martingaleMaxSteps
//     Stufen. Nach einem Gewinn beginnt es wieder bei Stufe 0.
//   Danach: eigene Obergrenze, Grenzen und Schrittweite des Brokers, Margin-Prüfung.
//
// WARNUNG
//   Martingale erhöht das Risiko nach jedem Verlust. Bei 0,5 % Risiko, Faktor 2
//   und 3 Stufen riskiert der vierte Trade einer Verlustserie 4 %.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh, Market\SymbolSpec.mqh
//+------------------------------------------------------------------+
#ifndef TB_POSITIONSIZER_MQH
#define TB_POSITIONSIZER_MQH

#include <TrendBandEA\Core\Types.mqh>
#include <TrendBandEA\Market\SymbolSpec.mqh>

class CPositionSizer
  {
private:
   SSizingParams     m_p;
   CSymbolSpec      *m_sym;

public:
                     CPositionSizer(void) : m_sym(NULL) {}

   void              Init(const SSizingParams &p, CSymbolSpec *sym) { m_p = p; m_sym = sym; }

   // @param lossStreak Verluste in Folge (aus CTradeHistory)
   // @return Faktor der Martingale-Stufe (1.0 wenn aus)
   double            MartingaleMultiplier(const int lossStreak)
     {
      if(!m_p.martingale || m_p.martingaleFactor <= 0.0 || lossStreak <= 0)
         return 1.0;
      int steps = MathMin(lossStreak, MathMax(m_p.martingaleMaxSteps, 0));
      return MathPow(m_p.martingaleFactor, steps);
     }

   // Berechnet die Lots.
   // @param dir        +1 Long, -1 Short
   // @param entry      Einstiegskurs
   // @param sl         Stop-Loss-Kurs
   // @param lossStreak Verluste in Folge
   // @param note       (out) Erklärung der Rechnung oder Grund für 0
   // @param capitalOverride Grundlage statt Konto (Kamikaze-Spielkapital), 0 = Konto
   // @return gültige Lots oder 0 (dann Trade auslassen)
   double            Calculate(const int dir, const double entry, const double sl, const int lossStreak, string &note,
                               const double capitalOverride = 0.0)
     {
      note = "";
      if(CheckPointer(m_sym) == POINTER_INVALID)
        {
         note = "Symbol-Baustein fehlt";
         return 0.0;
        }
      double lots = 0.0;
      if(m_p.mode == TB_LOT_FIXED)
        {
         lots = m_p.fixedLots;
         note = "fest " + DoubleToString(lots, 2);
        }
      else
        {
         double capital   = (capitalOverride > 0.0 ? capitalOverride :
                             (m_p.useEquity ? AccountInfoDouble(ACCOUNT_EQUITY) : AccountInfoDouble(ACCOUNT_BALANCE)));
         double riskMoney = capital * m_p.riskPercent / 100.0;
         double perLot    = m_sym.LossPerLot(dir, entry, sl);
         if(perLot <= 0.0)
           {
            note = "Verlust je Lot nicht berechenbar";
            return 0.0;
           }
         lots = riskMoney / perLot;
         note = StringFormat("Risiko %.2f %% = %.2f, Verlust je Lot %.2f", m_p.riskPercent, riskMoney, perLot);
        }

      double mult = MartingaleMultiplier(lossStreak);
      if(mult != 1.0)
        {
         lots *= mult;
         note += StringFormat(", Martingale x%.2f (%d Verluste in Folge)", mult, lossStreak);
        }
      if(m_p.maxLots > 0.0 && lots > m_p.maxLots)
        {
         lots = m_p.maxLots;
         note += ", auf Obergrenze gekappt";
        }

      double norm = m_sym.NormalizeLots(lots);
      if(norm <= 0.0)
        {
         note += StringFormat(", ergibt %.4f Lots und liegt unter dem Minimum des Brokers", lots);
         return 0.0;
        }

      double margin = m_sym.MarginFor(dir, norm, entry);
      double free   = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      if(margin < 0.0 || margin > free * 0.95)
        {
         note += StringFormat(", Margin %.2f reicht nicht (frei %.2f)", margin, free);
         return 0.0;
        }
      return norm;
     }
  };

#endif // TB_POSITIONSIZER_MQH
