//+------------------------------------------------------------------+
//| SymbolSpec.mqh                                                   |
//| Trend-Band EA · Eigenschaften und Rechenregeln eines Symbols     |
//+------------------------------------------------------------------+
// ZWECK
//   Beantwortet alle Fragen, die vom Symbol abhängen: Kurse, Spread,
//   Rundung von Preisen und Lots, Mindestabstand für Stops, Geldwert einer
//   Kursstrecke. Dadurch läuft der EA auf jedem Symbol (Forex, Gold, Krypto),
//   ohne dass andere Bausteine Sonderfälle kennen müssen.
//
// ABHÄNGIGKEITEN
//   keine (nur MQL5-Standardfunktionen)
//+------------------------------------------------------------------+
#ifndef TB_SYMBOLSPEC_MQH
#define TB_SYMBOLSPEC_MQH

class CSymbolSpec
  {
private:
   string            m_symbol;

public:
                     CSymbolSpec(void) : m_symbol("") {}

   // @return true, wenn das Symbol im Marktfenster verfügbar ist
   bool              Init(const string symbol)
     {
      m_symbol = symbol;
      return SymbolSelect(symbol, true);
     }

   string            Name(void)   { return m_symbol; }
   double            Point(void)  { return SymbolInfoDouble(m_symbol, SYMBOL_POINT); }
   int               Digits(void) { return (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS); }
   double            Ask(void)    { return SymbolInfoDouble(m_symbol, SYMBOL_ASK); }
   double            Bid(void)    { return SymbolInfoDouble(m_symbol, SYMBOL_BID); }

   // @return aktueller Spread in Punkten
   double            SpreadPoints(void)
     {
      double pt = Point();
      if(pt <= 0.0)
         return 0.0;
      return (Ask() - Bid()) / pt;
     }

   // @return kleinster erlaubter Abstand eines Stops vom Kurs, als Kursstrecke
   double            MinStopDistance(void)
     {
      long level = SymbolInfoInteger(m_symbol, SYMBOL_TRADE_STOPS_LEVEL);
      return (double)level * Point();
     }

   // Rundet einen Preis auf die Tick-Größe des Symbols.
   double            NormalizePrice(const double price)
     {
      double tick = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tick <= 0.0)
         return NormalizeDouble(price, Digits());
      return NormalizeDouble(MathRound(price / tick) * tick, Digits());
     }

   // Rundet Lots auf die Schrittweite ab und begrenzt sie auf die Grenzen des Brokers.
   // @return gültige Lots oder 0, wenn weniger als das Minimum herauskommt
   double            NormalizeLots(const double lots)
     {
      double vMin  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
      double vMax  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX);
      double vStep = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
      if(vStep <= 0.0)
         vStep = vMin;
      if(vStep <= 0.0)
         return 0.0;
      double v = MathFloor(lots / vStep + 1e-9) * vStep;
      if(v < vMin)
         return 0.0;
      if(v > vMax)
         v = vMax;
      // Anzahl Nachkommastellen aus der Schrittweite ableiten (z. B. 0.01 -> 2).
      int digits = 0;
      double s = vStep;
      while(digits < 8 && MathAbs(s - MathRound(s)) > 1e-9)
        {
         s *= 10.0;
         digits++;
        }
      return NormalizeDouble(v, digits);
     }

   // Geldverlust von 1 Lot, wenn der Kurs vom Einstieg zum Stop läuft.
   // Rechnet über den Broker (OrderCalcProfit), damit Kontowährung und
   // Kontraktgröße stimmen. Fällt das aus, wird über den Tick-Wert geschätzt.
   // @param direction +1 Long, -1 Short
   // @return positiver Betrag in Kontowährung, 0 wenn nicht berechenbar
   double            LossPerLot(const int direction, const double entry, const double stop)
     {
      double profit = 0.0;
      ENUM_ORDER_TYPE type = (direction > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
      if(OrderCalcProfit(type, m_symbol, 1.0, entry, stop, profit) && profit < 0.0)
         return -profit;
      double tickSize  = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickValue = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tickValue <= 0.0)
         tickValue = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE);
      if(tickSize <= 0.0 || tickValue <= 0.0)
         return 0.0;
      return MathAbs(entry - stop) / tickSize * tickValue;
     }

   // @return benötigte Margin für die Lots oder -1, wenn nicht berechenbar
   double            MarginFor(const int direction, const double lots, const double price)
     {
      double margin = 0.0;
      ENUM_ORDER_TYPE type = (direction > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
      if(!OrderCalcMargin(type, m_symbol, lots, price, margin))
         return -1.0;
      return margin;
     }

   // @return true, wenn das Symbol gerade in beide Richtungen handelbar ist
   bool              TradeAllowed(void)
     {
      long mode = SymbolInfoInteger(m_symbol, SYMBOL_TRADE_MODE);
      return (mode == SYMBOL_TRADE_MODE_FULL);
     }
  };

#endif // TB_SYMBOLSPEC_MQH
