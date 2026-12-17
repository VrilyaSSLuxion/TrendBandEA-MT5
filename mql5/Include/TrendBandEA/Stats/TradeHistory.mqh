//+------------------------------------------------------------------+
//| TradeHistory.mqh                                                 |
//| Trend-Band EA · abgeschlossene eigene Trades aus der Historie    |
//+------------------------------------------------------------------+
// ZWECK
//   Baut aus der Konto-Historie die Liste der abgeschlossenen Trades DIESES EA
//   (Symbol + Magic Number). Grundlage für Statistik, Monatsbericht und die
//   Martingale-Stufe (Verluste in Folge).
//   Weil die Historie beim Broker liegt, ist nach einem Neustart alles wieder da.
//
// ERKENNUNG EIGENER TRADES
//   Eigen ist eine Position, deren EINSTIEGS-Deal unsere Magic Number trägt.
//   Alle weiteren Deals dieser Position (auch Stop-Loss/Take-Profit des Servers)
//   werden über die Positionskennung zugeordnet.
//
// ABLAUF
//   LoadAll()  einmal beim Start: komplette Historie lesen
//   OnDeal()   bei jedem neuen Deal (aus OnTradeTransaction): nur diese Position lesen
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh (STradeResult)
//+------------------------------------------------------------------+
#ifndef TB_TRADEHISTORY_MQH
#define TB_TRADEHISTORY_MQH

#include <TrendBandEA\Core\Types.mqh>

class CTradeHistory
  {
private:
   string            m_symbol;
   ulong             m_magic;
   STradeResult      m_trades[];   // nach Schließzeit sortiert
   ulong             m_ownIds[];   // Positionskennungen eigener Positionen, sortiert

   bool              IsOwnId(const ulong id)
     {
      int n = ArraySize(m_ownIds);
      if(n == 0)
         return false;
      int i = ArrayBsearch(m_ownIds, id);
      return (i >= 0 && i < n && m_ownIds[i] == id);
     }

   void              AddOwnId(const ulong id)
     {
      if(IsOwnId(id))
         return;
      int n = ArraySize(m_ownIds);
      ArrayResize(m_ownIds, n + 1);
      m_ownIds[n] = id;
      ArraySort(m_ownIds);
     }

   bool              HasTrade(const ulong id)
     {
      for(int i = ArraySize(m_trades) - 1; i >= 0; i--)
         if(m_trades[i].positionId == id)
            return true;
      return false;
     }

   // Fügt einen Trade nach Schließzeit sortiert ein.
   void              InsertSorted(const STradeResult &r)
     {
      int n = ArraySize(m_trades);
      ArrayResize(m_trades, n + 1);
      int pos = n;
      while(pos > 0 && m_trades[pos - 1].closeTime > r.closeTime)
        {
         m_trades[pos] = m_trades[pos - 1];
         pos--;
        }
      m_trades[pos] = r;
     }

   // Liest alle Deals EINER Position und fasst sie zusammen.
   // @return true, wenn die Position vollständig geschlossen ist
   bool              BuildPosition(const ulong posId, STradeResult &r)
     {
      if(!HistorySelectByPosition(posId))
         return false;
      double inVol = 0.0, outVol = 0.0, inValue = 0.0, net = 0.0;
      datetime openT = 0, closeT = 0;
      double closeP = 0.0;
      int dir = 0;
      int total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
        {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0)
            continue;
         ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(d, DEAL_ENTRY);
         ENUM_DEAL_TYPE  type  = (ENUM_DEAL_TYPE)HistoryDealGetInteger(d, DEAL_TYPE);
         double vol   = HistoryDealGetDouble(d, DEAL_VOLUME);
         double price = HistoryDealGetDouble(d, DEAL_PRICE);
         datetime t   = (datetime)HistoryDealGetInteger(d, DEAL_TIME);
         net += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
                + HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
         if(entry == DEAL_ENTRY_IN)
           {
            if(dir == 0)
               dir = (type == DEAL_TYPE_BUY ? 1 : -1);
            if(openT == 0 || t < openT)
               openT = t;
            inVol   += vol;
            inValue += vol * price;
           }
         else
            if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY || entry == DEAL_ENTRY_INOUT)
              {
               outVol += vol;
               if(t >= closeT)
                 {
                  closeT = t;
                  closeP = price;
                 }
              }
        }
      if(inVol <= 0.0 || outVol < inVol - 1e-8)
         return false;
      r.positionId = posId;
      r.openTime   = openT;
      r.closeTime  = closeT;
      r.direction  = dir;
      r.volume     = inVol;
      r.openPrice  = inValue / inVol;
      r.closePrice = closeP;
      r.netProfit  = net;
      return true;
     }

public:
                     CTradeHistory(void) : m_symbol(""), m_magic(0) {}

   void              Init(const string symbol, const ulong magic)
     {
      m_symbol = symbol;
      m_magic  = magic;
      ArrayResize(m_trades, 0);
      ArrayResize(m_ownIds, 0);
     }

   // Liest die komplette Historie (einmal beim Start).
   // @return true bei Erfolg
   bool              LoadAll(void)
     {
      ArrayResize(m_trades, 0);
      ArrayResize(m_ownIds, 0);
      if(!HistorySelect(0, TimeCurrent() + 86400))
         return false;
      // 1) eigene Positionen über ihre Einstiegs-Deals finden
      int total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
        {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0)
            continue;
         if(HistoryDealGetString(d, DEAL_SYMBOL) != m_symbol)
            continue;
         if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != m_magic)
            continue;
         ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(d, DEAL_ENTRY);
         if(entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT)
            AddOwnId((ulong)HistoryDealGetInteger(d, DEAL_POSITION_ID));
        }
      // 2) jede eigene Position einzeln zusammenfassen
      ulong ids[];
      ArrayCopy(ids, m_ownIds);
      for(int i = 0; i < ArraySize(ids); i++)
        {
         STradeResult r;
         if(BuildPosition(ids[i], r))
            InsertSorted(r);
        }
      return true;
     }

   // Verarbeitet einen neuen Deal (aus OnTradeTransaction, Typ DEAL_ADD).
   // @param dealTicket Ticket des Deals
   // @param closed     (out) der gerade vollständig geschlossene Trade
   // @return true, wenn mit diesem Deal ein eigener Trade fertig geschlossen wurde
   bool              OnDeal(const ulong dealTicket, STradeResult &closed)
     {
      if(!HistoryDealSelect(dealTicket))
         return false;
      if(HistoryDealGetString(dealTicket, DEAL_SYMBOL) != m_symbol)
         return false;
      ulong posId = (ulong)HistoryDealGetInteger(dealTicket, DEAL_POSITION_ID);
      ulong magic = (ulong)HistoryDealGetInteger(dealTicket, DEAL_MAGIC);
      ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_IN)
        {
         if(magic == m_magic)
            AddOwnId(posId);
         return false;
        }
      if(!IsOwnId(posId) && magic != m_magic)
         return false;
      if(HasTrade(posId))
         return false;
      STradeResult r;
      if(!BuildPosition(posId, r))
         return false;
      InsertSorted(r);
      closed = r;
      return true;
     }

   int               Total(void) { return ArraySize(m_trades); }

   // Kopiert alle Trades (nach Schließzeit sortiert).
   void              CopyTo(STradeResult &dst[])
     {
      ArrayResize(dst, ArraySize(m_trades));
      for(int i = 0; i < ArraySize(m_trades); i++)
         dst[i] = m_trades[i];
     }

   // @return Verluste in Folge, vom letzten Trade rückwärts gezählt
   int               LossStreak(void)
     {
      int streak = 0;
      for(int i = ArraySize(m_trades) - 1; i >= 0; i--)
        {
         if(m_trades[i].netProfit < 0.0)
            streak++;
         else
            break;
        }
      return streak;
     }

   // @return Summe aller Ergebnisse
   double            NetSum(void)
     {
      double s = 0.0;
      for(int i = 0; i < ArraySize(m_trades); i++)
         s += m_trades[i].netProfit;
      return s;
     }
  };

#endif // TB_TRADEHISTORY_MQH
