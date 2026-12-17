//+------------------------------------------------------------------+
//| TradeJournal.mqh                                                 |
//| Trend-Band EA · Handelsprotokoll als CSV                         |
//+------------------------------------------------------------------+
// ZWECK
//   Schreibt jede Entscheidung des EA als eine Zeile in eine CSV-Datei:
//   Signal, gefiltert (mit Grund), eröffnet, geschlossen, Fehler.
//   Trennzeichen ";" (öffnet in deutschem Excel direkt in Spalten),
//   Dezimalpunkt ".".
//   Ort: %APPDATA%\MetaQuotes\Terminal\Common\Files\TrendBandEA\
//   (gemeinsamer Ordner, auch aus dem Strategietester erreichbar).
//
//   Die Datei wird für jede Zeile geöffnet und wieder geschlossen. Das ist etwas
//   langsamer, aber nach einem Absturz fehlt so keine Zeile.
//
// ABHÄNGIGKEITEN
//   keine
//+------------------------------------------------------------------+
#ifndef TB_TRADEJOURNAL_MQH
#define TB_TRADEJOURNAL_MQH

class CTradeJournal
  {
private:
   string            m_file;
   bool              m_enabled;
   int               m_digits;

   // Zahl als Text; 0 bleibt leer, damit die Tabelle lesbar bleibt.
   string            Num(const double v, const int digits)
     {
      if(v == 0.0)
         return "";
      return DoubleToString(v, digits);
     }

   // Entfernt Zeichen, die die CSV-Spalten verschieben würden.
   static string     Clean(string s)
     {
      StringReplace(s, ";", ",");
      StringReplace(s, "\r", " ");
      StringReplace(s, "\n", " ");
      return s;
     }

public:
                     CTradeJournal(void) : m_file(""), m_enabled(false), m_digits(5) {}

   // @param file    Dateiname relativ zum gemeinsamen Ordner, z. B. "TrendBandEA\XAUUSD_123_Journal.csv"
   // @param enabled false = nichts schreiben
   // @param digits  Nachkommastellen für Kurse
   // @return true, wenn die Datei geschrieben werden kann (oder das Protokoll aus ist)
   bool              Init(const string file, const bool enabled, const int digits)
     {
      m_file    = file;
      m_enabled = enabled;
      m_digits  = digits;
      if(!m_enabled)
         return true;
      FolderCreate("TrendBandEA", FILE_COMMON);
      int h = FileOpen(m_file, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(h == INVALID_HANDLE)
        {
         m_enabled = false;
         return false;
        }
      if(FileSize(h) == 0)
         FileWriteString(h, "Zeit;Ereignis;Richtung;Signal;Kurs;StopLoss;TakeProfit;Lots;Ergebnis;Hinweis\r\n");
      FileClose(h);
      return true;
     }

   // Schreibt eine Zeile.
   // @param t      Zeitpunkt (Serverzeit)
   // @param event  SIGNAL, GEFILTERT, ERÖFFNET, GESCHLOSSEN, FEHLER, START, ENDE
   // @param dir    "Long", "Short" oder ""
   // @param signal Signalname, z. B. "FLIP LONG"
   // @param price, sl, tp, lots, result  Zahlen (0 = leer)
   // @param note   freier Text (Grund, Filterzustand ...)
   void              Write(const datetime t, const string event, const string dir, const string signal,
                           const double price, const double sl, const double tp, const double lots,
                           const double result, const string note)
     {
      if(!m_enabled)
         return;
      int h = FileOpen(m_file, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(h == INVALID_HANDLE)
         return;
      FileSeek(h, 0, SEEK_END);
      string line = TimeToString(t, TIME_DATE | TIME_SECONDS) + ";" + Clean(event) + ";" + Clean(dir) + ";" + Clean(signal) + ";"
                    + Num(price, m_digits) + ";" + Num(sl, m_digits) + ";" + Num(tp, m_digits) + ";"
                    + Num(lots, 2) + ";" + Num(result, 2) + ";" + Clean(note) + "\r\n";
      FileWriteString(h, line);
      FileClose(h);
     }

   bool              Enabled(void) { return m_enabled; }
   string            File(void) { return m_file; }
  };

#endif // TB_TRADEJOURNAL_MQH
