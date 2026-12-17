//+------------------------------------------------------------------+
//| TradeExecutor.mqh                                                |
//| Trend-Band EA · Orders senden (nur mit eigener Magic Number)     |
//+------------------------------------------------------------------+
// ZWECK
//   Einzige Stelle, die Orders an den Broker schickt. Nutzt CTrade aus der
//   MQL5-Standardbibliothek (CTrade = fertige Hilfsklasse von MetaQuotes, die
//   eine Order zusammenbaut, abschickt und die Antwort auswertet).
//   - Jede Order trägt die Magic Number dieses EA.
//   - Schließen und Ändern nur nach Prüfung, dass die Position diesem EA gehört.
//   - Wiederholung bei vorübergehenden Fehlern (Requote, Kurs geändert ...).
//
// ABHÄNGIGKEITEN
//   <Trade\Trade.mqh> (Standardbibliothek), Core\Logger.mqh,
//   Market\SymbolSpec.mqh, Trade\PositionBook.mqh
//+------------------------------------------------------------------+
#ifndef TB_TRADEEXECUTOR_MQH
#define TB_TRADEEXECUTOR_MQH

#include <Trade\Trade.mqh>
#include <TrendBandEA\Core\Logger.mqh>
#include <TrendBandEA\Market\SymbolSpec.mqh>
#include <TrendBandEA\Trade\PositionBook.mqh>

class CTradeExecutor
  {
private:
   CTrade            m_trade;
   CSymbolSpec      *m_sym;
   CPositionBook    *m_book;
   CLogger          *m_log;
   int               m_retries;

   // @return true bei Antwortcodes, nach denen ein neuer Versuch sinnvoll ist
   static bool       Retryable(const uint code)
     {
      return (code == TRADE_RETCODE_REQUOTE || code == TRADE_RETCODE_PRICE_CHANGED ||
              code == TRADE_RETCODE_PRICE_OFF || code == TRADE_RETCODE_CONNECTION ||
              code == TRADE_RETCODE_TIMEOUT || code == TRADE_RETCODE_TOO_MANY_REQUESTS ||
              code == TRADE_RETCODE_LOCKED);
     }

   // @return true bei Erfolg
   static bool       Success(const uint code)
     {
      return (code == TRADE_RETCODE_DONE || code == TRADE_RETCODE_DONE_PARTIAL || code == TRADE_RETCODE_PLACED);
     }

public:
                     CTradeExecutor(void) : m_sym(NULL), m_book(NULL), m_log(NULL), m_retries(3) {}

   // @param magic    Magic Number dieses EA
   // @param slippage erlaubte Abweichung vom Kurs in Punkten
   void              Init(const ulong magic, const int slippage, CSymbolSpec *sym, CPositionBook *book, CLogger *log)
     {
      m_sym  = sym;
      m_book = book;
      m_log  = log;
      m_trade.SetExpertMagicNumber(magic);
      m_trade.SetDeviationInPoints((ulong)MathMax(slippage, 0));
      m_trade.SetTypeFillingBySymbol(sym.Name());
      m_trade.SetMarginMode();
      m_trade.LogLevel(LOG_LEVEL_ERRORS);
     }

   // Eröffnet eine Marktorder.
   // @param dir     +1 Kauf, -1 Verkauf
   // @param lots    Losgröße (schon normalisiert)
   // @param sl, tp  Stop und Ziel (tp 0 = ohne Ziel)
   // @param comment Kommentar der Order
   // @param ticket  (out) Ticket der Position (Hedging) bzw. der Order
   // @param price   (out) Ausführungskurs
   // @param err     (out) Fehlertext
   // @return true bei Erfolg
   bool              Open(const int dir, const double lots, const double sl, const double tp, const string comment,
                          ulong &ticket, double &price, string &err)
     {
      ticket = 0;
      price  = 0.0;
      err    = "";
      for(int attempt = 1; attempt <= m_retries; attempt++)
        {
         bool sent = (dir > 0 ? m_trade.Buy(lots, m_sym.Name(), 0.0, sl, tp, comment)
                      : m_trade.Sell(lots, m_sym.Name(), 0.0, sl, tp, comment));
         uint code = m_trade.ResultRetcode();
         if(sent && Success(code))
           {
            ticket = m_trade.ResultOrder();
            price  = m_trade.ResultPrice();
            if(price <= 0.0)
               price = (dir > 0 ? m_sym.Ask() : m_sym.Bid());
            return true;
           }
         err = StringFormat("Code %u: %s", code, m_trade.ResultRetcodeDescription());
         if(!Retryable(code))
            break;
         if(CheckPointer(m_log) != POINTER_INVALID)
            m_log.Warn("Order abgelehnt (" + err + "), Versuch " + IntegerToString(attempt) + " von " + IntegerToString(m_retries));
         Sleep(300);
        }
      return false;
     }

   // Schließt eine eigene Position vollständig.
   // @return true bei Erfolg; false auch, wenn das Ticket nicht diesem EA gehört
   bool              Close(const ulong ticket, string &err)
     {
      err = "";
      if(CheckPointer(m_book) == POINTER_INVALID || !m_book.IsOwn(ticket))
        {
         err = "Position " + IntegerToString((long)ticket) + " gehört nicht zu diesem EA";
         return false;
        }
      for(int attempt = 1; attempt <= m_retries; attempt++)
        {
         bool sent = m_trade.PositionClose(ticket);
         uint code = m_trade.ResultRetcode();
         if(sent && Success(code))
            return true;
         err = StringFormat("Code %u: %s", code, m_trade.ResultRetcodeDescription());
         if(!Retryable(code))
            break;
         Sleep(300);
        }
      return false;
     }

   // Ändert Stop und Ziel einer eigenen Position.
   // @return true bei Erfolg
   bool              Modify(const ulong ticket, const double sl, const double tp, string &err)
     {
      err = "";
      if(CheckPointer(m_book) == POINTER_INVALID || !m_book.IsOwn(ticket))
        {
         err = "Position " + IntegerToString((long)ticket) + " gehört nicht zu diesem EA";
         return false;
        }
      bool sent = m_trade.PositionModify(ticket, sl, tp);
      uint code = m_trade.ResultRetcode();
      if(sent && Success(code))
         return true;
      err = StringFormat("Code %u: %s", code, m_trade.ResultRetcodeDescription());
      return false;
     }
  };

#endif // TB_TRADEEXECUTOR_MQH
