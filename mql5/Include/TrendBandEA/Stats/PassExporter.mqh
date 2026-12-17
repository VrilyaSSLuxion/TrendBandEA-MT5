//+------------------------------------------------------------------+
//| PassExporter.mqh                                                 |
//| Trend-Band EA · Testlauf mit Einstellungen und Trades exportieren|
//+------------------------------------------------------------------+
// ZWECK
//   Schreibt am Ende eines Testlaufs (Einzeltest ODER jeder Durchlauf einer
//   Optimierung) eine Datei mit
//     1) allen Einstellungen im Format einer Set-Datei ("#SET:Name=Wert")
//     2) Rahmendaten (Symbol, Zeitrahmen, Startkapital, Zeitraum)
//     3) allen abgeschlossenen Trades
//   Daraus baut tools\build_backtest_report.py den grafischen HTML-Bericht und
//   zu jeder nummerierten Einstellung die passende Set-Datei. Weil beides aus
//   derselben Datei kommt, passt die Set-Datei immer zum Ergebnis.
//
// ORT
//   %APPDATA%\MetaQuotes\Terminal\Common\Files\TrendBandEA\Export\<Laufname>\<Kennung>.csv
//   Der gemeinsame Ordner ist auch für die Test-Agenten der Optimierung erreichbar.
//   <Kennung> = Prüfsumme über die Einstellungen; gleiche Einstellungen ergeben
//   dieselbe Datei (ein erneuter Lauf überschreibt sie).
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh (STradeResult)
//+------------------------------------------------------------------+
#ifndef TB_PASSEXPORTER_MQH
#define TB_PASSEXPORTER_MQH

#include <TrendBandEA\Core\Types.mqh>

class CPassExporter
  {
private:
   // FNV-1a-Prüfsumme (32 Bit) als 8 Hex-Zeichen. Rechnet über die Zeichen des Textes.
   static string     Hash(const string s)
     {
      uint h = 2166136261;
      int n = StringLen(s);
      for(int i = 0; i < n; i++)
        {
         h ^= (uint)StringGetCharacter(s, i);
         h *= 16777619;
        }
      return StringFormat("%08X", h);
     }

   // Legt die Ordnerkette im gemeinsamen Ordner an (FolderCreate legt nur eine Ebene an).
   static void       EnsureFolders(const string runTag)
     {
      FolderCreate("TrendBandEA", FILE_COMMON);
      FolderCreate("TrendBandEA\\Export", FILE_COMMON);
      FolderCreate("TrendBandEA\\Export\\" + runTag, FILE_COMMON);
     }

   // Entfernt Zeichen, die in einem Ordnernamen stören würden.
   static string     CleanTag(string tag)
     {
      string bad[] = {"\\", "/", ":", "*", "?", "\"", "<", ">", "|", " "};
      for(int i = 0; i < ArraySize(bad); i++)
         StringReplace(tag, bad[i], "_");
      return tag;
     }

public:
   // Schreibt die Exportdatei.
   // @param runTag       Name des Laufs (Ordner), leer = nichts tun
   // @param settingsText alle Eingaben als "Name=Wert"-Zeilen (wie in einer Set-Datei)
   // @param symbol, tf   Testsymbol und Zeitrahmen
   // @param startCapital Kapital vor dem ersten Trade
   // @param fromTime     Beginn des Tests (Zeit beim Start)
   // @param toTime       Ende des Tests (Zeit beim Export)
   // @param trades       abgeschlossene Trades, nach Schließzeit sortiert
   // @return Dateiname relativ zum gemeinsamen Ordner, "" bei Fehler oder ausgeschaltet
   static string     Write(const string runTag, const string settingsText, const string symbol, const ENUM_TIMEFRAMES tf,
                           const double startCapital, const datetime fromTime, const datetime toTime,
                           const STradeResult &trades[])
     {
      if(StringLen(runTag) == 0)
         return "";
      string tag = CleanTag(runTag);
      EnsureFolders(tag);
      string key  = Hash(settingsText);
      string file = "TrendBandEA\\Export\\" + tag + "\\" + key + ".csv";
      int h = FileOpen(file, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(h == INVALID_HANDLE)
         return "";

      FileWriteString(h, "#EA=TrendBandEA\r\n");
      FileWriteString(h, "#KEY=" + key + "\r\n");
      FileWriteString(h, "#SYMBOL=" + symbol + "\r\n");
      FileWriteString(h, "#TF=" + TbTfName(tf) + "\r\n");
      FileWriteString(h, "#START=" + DoubleToString(startCapital, 2) + "\r\n");
      FileWriteString(h, "#FROM=" + TimeToString(fromTime, TIME_DATE | TIME_SECONDS) + "\r\n");
      FileWriteString(h, "#TO=" + TimeToString(toTime, TIME_DATE | TIME_SECONDS) + "\r\n");
      string lines[];
      int n = StringSplit(settingsText, '\n', lines);
      for(int i = 0; i < n; i++)
         if(StringLen(lines[i]) > 0)
            FileWriteString(h, "#SET:" + lines[i] + "\r\n");

      FileWriteString(h, "Schliesszeit;Eroeffnung;Richtung;Lots;Einstieg;Ausstieg;Ergebnis\r\n");
      for(int i = 0; i < ArraySize(trades); i++)
         FileWriteString(h, TimeToString(trades[i].closeTime, TIME_DATE | TIME_SECONDS) + ";"
                         + TimeToString(trades[i].openTime, TIME_DATE | TIME_SECONDS) + ";"
                         + IntegerToString(trades[i].direction) + ";"
                         + DoubleToString(trades[i].volume, 2) + ";"
                         + DoubleToString(trades[i].openPrice, 5) + ";"
                         + DoubleToString(trades[i].closePrice, 5) + ";"
                         + DoubleToString(trades[i].netProfit, 2) + "\r\n");
      FileClose(h);
      return file;
     }
  };

#endif // TB_PASSEXPORTER_MQH
