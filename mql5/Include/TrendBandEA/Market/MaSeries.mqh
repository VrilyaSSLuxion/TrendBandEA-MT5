//+------------------------------------------------------------------+
//| MaSeries.mqh                                                     |
//| Trend-Band EA · ein gleitender Durchschnitt als Datenquelle      |
//+------------------------------------------------------------------+
// ZWECK
//   Kapselt genau einen gleitenden Durchschnitt (iMA) eines Symbols und
//   Zeitrahmens: anlegen, Bereitschaft prüfen, Werte lesen, freigeben.
//   Alle anderen Bausteine lesen Durchschnitte nur über diese Klasse.
//
// ABHÄNGIGKEITEN
//   keine (nur MQL5-Standardfunktionen)
//
// HINWEIS FÜR DIE MT4-FASSUNG
//   In MQL4 gibt es keine Handles. Dort liest dieselbe Schnittstelle direkt
//   mit iMA(symbol, tf, len, 0, method, price, shift).
//+------------------------------------------------------------------+
#ifndef TB_MASERIES_MQH
#define TB_MASERIES_MQH

class CMaSeries
  {
private:
   int               m_handle;  // Indikator-Handle oder INVALID_HANDLE
   int               m_len;     // Länge, nur für Meldungen

public:
                     CMaSeries(void) : m_handle(INVALID_HANDLE), m_len(0) {}
                    ~CMaSeries(void) { Release(); }

   // Legt den Durchschnitt an.
   // @param symbol Symbol, z. B. _Symbol
   // @param tf     Zeitrahmen
   // @param len    Länge in Kerzen (>= 1)
   // @param method MODE_EMA, MODE_SMA, MODE_SMMA oder MODE_LWMA
   // @param price  Preisquelle, Vorgabe Schlusskurs
   // @return true bei Erfolg
   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf, const int len,
                          const ENUM_MA_METHOD method, const ENUM_APPLIED_PRICE price = PRICE_CLOSE)
     {
      Release();
      m_len    = len;
      m_handle = iMA(symbol, tf, len, 0, method, price);
      return (m_handle != INVALID_HANDLE);
     }

   // Gibt das Handle frei. Mehrfacher Aufruf ist erlaubt.
   void              Release(void)
     {
      if(m_handle != INVALID_HANDLE)
        {
         IndicatorRelease(m_handle);
         m_handle = INVALID_HANDLE;
        }
     }

   // @param minBars so viele berechnete Kerzen werden mindestens gebraucht
   // @return true, wenn der Durchschnitt angelegt und weit genug berechnet ist
   bool              Ready(const int minBars)
     {
      if(m_handle == INVALID_HANDLE)
         return false;
      return (BarsCalculated(m_handle) >= minBars);
     }

   // Liest "count" Werte ab "startShift" (0 = laufende Kerze, 1 = letzte abgeschlossene).
   // Danach gilt: dst[0] = Wert bei startShift, dst[1] = eine Kerze älter usw.
   // @return true, wenn alle Werte geliefert wurden
   bool              Read(const int startShift, const int count, double &dst[])
     {
      if(m_handle == INVALID_HANDLE || count <= 0)
         return false;
      ArraySetAsSeries(dst, true);
      return (CopyBuffer(m_handle, 0, startShift, count, dst) == count);
     }

   // Wie Read, aber in zeitlicher Reihenfolge: dst[0] = ÄLTESTER Wert, dst[count-1] = Wert bei startShift.
   // Passt zu CopyRates in ein nicht als Zeitreihe gesetztes Array (gleiche Reihenfolge).
   // @return true, wenn alle Werte geliefert wurden
   bool              ReadChrono(const int startShift, const int count, double &dst[])
     {
      if(m_handle == INVALID_HANDLE || count <= 0)
         return false;
      ArraySetAsSeries(dst, false);
      return (CopyBuffer(m_handle, 0, startShift, count, dst) == count);
     }

   // @return einzelner Wert bei "shift" oder EMPTY_VALUE, wenn er fehlt
   double            Value(const int shift)
     {
      double tmp[];
      if(!Read(shift, 1, tmp))
         return EMPTY_VALUE;
      return tmp[0];
     }

   int               Handle(void) { return m_handle; }
   int               Length(void) { return m_len; }
  };

#endif // TB_MASERIES_MQH
