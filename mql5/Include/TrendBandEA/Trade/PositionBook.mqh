//+------------------------------------------------------------------+
//| PositionBook.mqh                                                 |
//| Trend-Band EA · eigene offene Positionen finden                  |
//+------------------------------------------------------------------+
// ZWECK
//   Findet die offenen Positionen DIESES EA: gleiches Symbol UND gleiche
//   Magic Number. Positionen anderer EAs oder von Hand werden nie gezählt.
//   Weil der Broker die Positionen speichert, findet der EA sie nach einem
//   Neustart des Terminals sofort wieder (Zustand wiederherstellen).
//
// ABHÄNGIGKEITEN
//   keine (nur MQL5-Standardfunktionen)
//+------------------------------------------------------------------+
#ifndef TB_POSITIONBOOK_MQH
#define TB_POSITIONBOOK_MQH

//--- Eine eigene offene Position.
struct SOwnPosition
  {
   ulong             ticket;
   int               direction;   // +1 Long, -1 Short
   double            volume;
   double            openPrice;
   double            sl;
   double            tp;
   datetime          openTime;
  };

class CPositionBook
  {
private:
   string            m_symbol;
   ulong             m_magic;

public:
                     CPositionBook(void) : m_symbol(""), m_magic(0) {}

   void              Init(const string symbol, const ulong magic) { m_symbol = symbol; m_magic = magic; }

   // @return true bei einem Netting-Konto (nur eine Position je Symbol möglich)
   static bool       IsNetting(void)
     {
      return ((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
     }

   // Sammelt alle eigenen offenen Positionen.
   // @param out (out) Positionen
   // @return Anzahl
   int               Collect(SOwnPosition &out[])
     {
      ArrayResize(out, 0);
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);   // wählt die Position zugleich aus
         if(ticket == 0)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         if((ulong)PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         int n = ArraySize(out);
         ArrayResize(out, n + 1);
         out[n].ticket    = ticket;
         out[n].direction = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1);
         out[n].volume    = PositionGetDouble(POSITION_VOLUME);
         out[n].openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
         out[n].sl        = PositionGetDouble(POSITION_SL);
         out[n].tp        = PositionGetDouble(POSITION_TP);
         out[n].openTime  = (datetime)PositionGetInteger(POSITION_TIME);
        }
      return ArraySize(out);
     }

   // @return Anzahl eigener offener Positionen
   int               Count(void)
     {
      SOwnPosition tmp[];
      return Collect(tmp);
     }

   // @return true, wenn auf dem Symbol eine Position liegt, die NICHT von diesem EA ist.
   //         Wichtig bei Netting-Konten: dort würde ein eigener Trade sie verändern.
   bool              ForeignPositionOnSymbol(void)
     {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if(PositionGetString(POSITION_SYMBOL) == m_symbol && (ulong)PositionGetInteger(POSITION_MAGIC) != m_magic)
            return true;
        }
      return false;
     }

   // @return true, wenn das Ticket eine offene Position dieses EA ist
   bool              IsOwn(const ulong ticket)
     {
      if(!PositionSelectByTicket(ticket))
         return false;
      return (PositionGetString(POSITION_SYMBOL) == m_symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == m_magic);
     }
  };

#endif // TB_POSITIONBOOK_MQH
