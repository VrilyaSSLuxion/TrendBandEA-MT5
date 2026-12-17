//+------------------------------------------------------------------+
//| Types.mqh                                                        |
//| Trend-Band EA · gemeinsame Verträge (Aufzählungen und Strukturen)|
//+------------------------------------------------------------------+
// ZWECK
//   Diese Datei ist der "Vertrag" zwischen allen Bausteinen. Jeder Baustein
//   (Signal, Filter, Stop, Losgröße, Handel, Statistik) tauscht Daten nur über
//   die hier definierten Typen aus. Wer einen Baustein austauscht oder in einen
//   anderen EA übernimmt, muss nur diese Typen kennen.
//
// REGELN
//   - Keine Logik außer kleinen, zustandslosen Hilfsfunktionen (Namen, Richtung).
//   - Keine Abhängigkeit zu anderen Dateien des Projekts.
//   - Neue Werte am Ende der Aufzählungen ergänzen, damit gespeicherte
//     Eingaben (Set-Dateien) gültig bleiben.
//
// HERKUNFT DER REGELN
//   Die Signal- und Statusregeln stammen aus dem Abgleich mit dem Livestream
//   vom 12.11.2026 (siehe pine\TrendBandMTF_Prototype.pine, Kopf der Datei).
//+------------------------------------------------------------------+
#ifndef TB_TYPES_MQH
#define TB_TYPES_MQH

//--- Handelsrichtung. Die Zahlenwerte sind Absicht: +1 / -1 lassen sich direkt verrechnen.
enum ENUM_TB_DIRECTION
  {
   TB_DIR_SHORT = -1,   // Short
   TB_DIR_NONE  =  0,   // keine Richtung
   TB_DIR_LONG  =  1    // Long
  };

//--- Signal, das CBandEngine für eine abgeschlossene Kerze meldet.
enum ENUM_TB_SIGNAL
  {
   TB_SIG_NONE       = 0,  // kein Signal
   TB_SIG_FLIP_LONG  = 1,  // FLIP LONG  (Trendwechsel nach oben, bestätigt)
   TB_SIG_FLIP_SHORT = 2,  // FLIP SHORT (Trendwechsel nach unten, bestätigt)
   TB_SIG_PULL_LONG  = 3,  // LONG  (Folgesignal nach Rücklauf)
   TB_SIG_PULL_SHORT = 4   // SHORT (Folgesignal nach Rücklauf)
  };

//--- Status eines Zeitrahmens (Tabellenspalte "Status").
//    Betrag 2 = Status steht. Betrag 1 = Vorwarnung "Kreuzung": der Grundstatus
//    liegt noch auf der Gegenseite, ein Wechsel in Richtung des Vorzeichens bahnt sich an.
enum ENUM_TB_STATUS
  {
   TB_STATUS_SHORT       = -2,  // Short
   TB_STATUS_SHORT_CROSS = -1,  // noch Long, Short-Kreuzung erwartet
   TB_STATUS_NEUTRAL     =  0,  // Neutral (zu wenig Daten)
   TB_STATUS_LONG_CROSS  =  1,  // noch Short, Long-Kreuzung erwartet
   TB_STATUS_LONG        =  2   // Long
  };

//--- Welche Signale der EA handelt.
enum ENUM_TB_ENTRY_MODE
  {
   TB_ENTRY_FLIP_AND_PULLBACK = 0,  // FLIP und Folgesignale (wie im Video)
   TB_ENTRY_PULLBACK_ONLY     = 1,  // Nur Folgesignale
   TB_ENTRY_FLIP_ONLY         = 2   // Nur FLIP
  };

//--- Welche Zeitrahmen der Statusfilter prüft.
enum ENUM_TB_FILTER_PRESET
  {
   TB_FILTER_CHART_M15_H1 = 0,  // Chart-Zeitrahmen + M15 + H1
   TB_FILTER_CHART_ONLY   = 1,  // Nur Chart-Zeitrahmen
   TB_FILTER_CHART_TO_H4  = 2,  // Alle vom Chart-Zeitrahmen bis H4
   TB_FILTER_NONE         = 3,  // Kein Statusfilter
   TB_FILTER_CUSTOM       = 4   // Eigene Liste (Textfeld)
  };

//--- Wie der Filter die Vorwarnung "Kreuzung" behandelt.
enum ENUM_TB_WARN_MODE
  {
   TB_WARN_STRICT    = 0,  // Streng: nur voller Status zählt, Kreuzung sperrt
   TB_WARN_BASE_ONLY = 1,  // Nur Grundstatus: Kreuzung wird ignoriert
   TB_WARN_EARLY     = 2   // Früh: Kreuzung in Handelsrichtung zählt schon
  };

//--- Stop-Loss-Varianten.
enum ENUM_TB_SL_MODE
  {
   TB_SL_BAND    = 0,  // Hinter dem Band (langsame Linie + Puffer)
   TB_SL_PERCENT = 1,  // Prozent vom Einstiegskurs
   TB_SL_SWING   = 2,  // Letztes Hoch / Tief + Puffer
   TB_SL_POINTS  = 3   // Fester Abstand in Punkten
  };

//--- Zusätzliche Prozent-Grenze für den Stop ("zusätzlich zum" gewählten Stop).
enum ENUM_TB_SL_COMBINE
  {
   TB_SLC_OFF     = 0,  // Aus
   TB_SLC_TIGHTER = 1,  // Engeren der beiden Stops nehmen
   TB_SLC_WIDER   = 2   // Weiteren der beiden Stops nehmen
  };

//--- Grundlage der Losgröße. Martingale ist ein Zuschlag darauf (eigener Schalter).
enum ENUM_TB_LOT_MODE
  {
   TB_LOT_FIXED = 0,  // Feste Losgröße
   TB_LOT_RISK  = 1   // Risiko in Prozent des Kontos
  };

//--- Ausführlichkeit des Protokolls.
enum ENUM_TB_LOG_LEVEL
  {
   TB_LOG_ERROR = 0,  // Nur Fehler
   TB_LOG_WARN  = 1,  // Fehler und Warnungen
   TB_LOG_INFO  = 2,  // Normal (jede Entscheidung)
   TB_LOG_DEBUG = 3   // Alles (Fehlersuche)
  };

//+------------------------------------------------------------------+
//| Eine Kerze. Eingang für CBandEngine::Update.                      |
//+------------------------------------------------------------------+
struct SBar
  {
   datetime          time;    // Eröffnungszeit der Kerze
   double            open;
   double            high;
   double            low;
   double            close;
  };

//+------------------------------------------------------------------+
//| Einstellungen des Trend-Bandes und der Folgesignale.              |
//| Vorgaben = bestätigte Regeln A1, A2, A4.                          |
//+------------------------------------------------------------------+
struct SBandParams
  {
   int               fastLen;           // Länge der schnellen Linie (20)
   ENUM_MA_METHOD    fastMethod;        // Art der schnellen Linie (EMA)
   int               slowLen;           // Länge der langsamen Linie (50)
   ENUM_MA_METHOD    slowMethod;        // Art der langsamen Linie (EMA)
   int               flipConfirm;       // FLIP gilt so viele Kerzen nach der Kreuzung (1)
   bool              requireBandHold;   // Schluss jenseits der langsamen Linie = Rücklauf gescheitert
   bool              breakResets;       // erster Bandbruch startet die Sperre neu
   int               minBarsAfterFlip;  // frühestens so viele Kerzen nach dem FLIP (10)
   int               cooldownBars;      // Mindestabstand zwischen Folgesignalen (10)
  };

//+------------------------------------------------------------------+
//| Einstellungen des Status (Regel A3).                              |
//+------------------------------------------------------------------+
struct SStatusParams
  {
   int               fastLen;           // schnelle Status-Linie (SMA 50)
   ENUM_MA_METHOD    fastMethod;
   int               slowLen;           // langsame Status-Linie (SMA 100)
   ENUM_MA_METHOD    slowMethod;
   int               leadLen;           // Vorläufer-Linie für "Kreuzung" (SMA 20)
   ENUM_MA_METHOD    leadMethod;
   int               warnConfirm;       // Vorwarnung muss so viele abgeschlossene Kerzen halten (2)
   bool              warnNeedsBand;     // Vorwarnung nur, wenn das Band schon gedreht hat
   bool              warnNeedsConverge; // Vorwarnung nur, wenn sich die Status-Linien annähern
   int               convergeLookback;  // Vergleich mit dem Abstand vor so vielen Kerzen (3)
  };

//+------------------------------------------------------------------+
//| Zustand eines Zeitrahmens. Ausgang von CTfSnapshot::Evaluate.     |
//+------------------------------------------------------------------+
struct STfState
  {
   ENUM_TIMEFRAMES   tf;         // Zeitrahmen
   bool              ready;      // false = Daten fehlen (noch)
   ENUM_TB_STATUS    status;     // Spalte "Status"
   double            alignment;  // Spalte "SMAs": +100 voll aufwärts, -100 voll abwärts, sonst dazwischen
   int               bandDir;    // Spalte "EMA 20": +1 Band Long, -1 Band Short, 0 unklar
  };

//+------------------------------------------------------------------+
//| Einstellungen des Stop-Rechners.                                  |
//+------------------------------------------------------------------+
struct SStopParams
  {
   ENUM_TB_SL_MODE    mode;            // Hauptvariante
   double             points;          // fester Abstand in Punkten (TB_SL_POINTS)
   double             percent;         // Prozent vom Einstiegskurs (TB_SL_PERCENT)
   double             bufferPercent;   // Puffer hinter Band bzw. Hoch/Tief in Prozent des Kurses
                                       // (Prozent statt Punkte, damit derselbe Wert auf Gold,
                                       //  Devisen und Bitcoin ähnlich wirkt)
   int                swingBars;       // so viele abgeschlossene Kerzen für Hoch/Tief
   ENUM_TB_SL_COMBINE combine;         // zusätzliche Prozent-Grenze
   double             combinePercent;  // Prozentwert der zusätzlichen Grenze
   double             rewardRisk;      // Ziel = Risiko x diesem Wert (0 = kein Ziel)
  };

//+------------------------------------------------------------------+
//| Einstellungen der Losgrößen-Berechnung.                           |
//+------------------------------------------------------------------+
struct SSizingParams
  {
   ENUM_TB_LOT_MODE  mode;                // feste Lots oder Risiko-Prozent
   double            fixedLots;           // Lots bei TB_LOT_FIXED
   double            riskPercent;         // Prozent des Kontos bei TB_LOT_RISK
   bool              useEquity;           // true = Equity statt Kontostand als Basis
   bool              martingale;          // Zuschlag nach Verlusten ein/aus
   double            martingaleFactor;    // Faktor je Verlust in Folge
   int               martingaleMaxSteps;  // höchstens so viele Stufen
   double            maxLots;             // Obergrenze (0 = nur Grenze des Brokers)
  };

//+------------------------------------------------------------------+
//| Ein abgeschlossener Trade (eine vollständig geschlossene Position).|
//| Ausgang von CTradeHistory::Collect, Eingang für Statistik/Journal.|
//+------------------------------------------------------------------+
struct STradeResult
  {
   ulong             positionId;  // Positionskennung des Brokers
   datetime          openTime;
   datetime          closeTime;
   int               direction;   // +1 Long, -1 Short
   double            volume;      // eröffnete Lots
   double            openPrice;
   double            closePrice;  // Kurs des letzten Schließens
   double            netProfit;   // Gewinn inkl. Swap, Kommission und Gebühren
  };

//+------------------------------------------------------------------+
//| Kleine zustandslose Helfer                                        |
//+------------------------------------------------------------------+

// @return Richtung, in die ein Signal zeigt (TB_DIR_NONE bei TB_SIG_NONE)
ENUM_TB_DIRECTION TbSignalDirection(const ENUM_TB_SIGNAL sig)
  {
   if(sig == TB_SIG_FLIP_LONG || sig == TB_SIG_PULL_LONG)
      return TB_DIR_LONG;
   if(sig == TB_SIG_FLIP_SHORT || sig == TB_SIG_PULL_SHORT)
      return TB_DIR_SHORT;
   return TB_DIR_NONE;
  }

// @return true, wenn das Signal ein FLIP (Trendwechsel) ist
bool TbSignalIsFlip(const ENUM_TB_SIGNAL sig)
  {
   return (sig == TB_SIG_FLIP_LONG || sig == TB_SIG_FLIP_SHORT);
  }

// @return Beschriftung wie im Chart des Streams
string TbSignalName(const ENUM_TB_SIGNAL sig)
  {
   switch(sig)
     {
      case TB_SIG_FLIP_LONG:  return "FLIP LONG";
      case TB_SIG_FLIP_SHORT: return "FLIP SHORT";
      case TB_SIG_PULL_LONG:  return "LONG";
      case TB_SIG_PULL_SHORT: return "SHORT";
     }
   return "-";
  }

// @return Text der Tabellenspalte "Status"
string TbStatusName(const ENUM_TB_STATUS status)
  {
   switch(status)
     {
      case TB_STATUS_LONG:        return "Long";
      case TB_STATUS_SHORT:       return "Short";
      case TB_STATUS_LONG_CROSS:  return "Long-Kreuzung";
      case TB_STATUS_SHORT_CROSS: return "Short-Kreuzung";
     }
   return "Neutral";
  }

// @return Kurzname eines Zeitrahmens, z. B. "M5" oder "H4"
string TbTfName(const ENUM_TIMEFRAMES tf)
  {
   string s = EnumToString(tf);   // z. B. "PERIOD_M5"
   StringReplace(s, "PERIOD_", "");
   return s;
  }

// @return "Long", "Short" oder "-"
string TbDirName(const ENUM_TB_DIRECTION dir)
  {
   if(dir == TB_DIR_LONG)
      return "Long";
   if(dir == TB_DIR_SHORT)
      return "Short";
   return "-";
  }

// @return true, wenn der Wert ein brauchbarer Indikatorwert ist
bool TbValid(const double v)
  {
   return (v != EMPTY_VALUE && v > 0.0 && MathIsValidNumber(v));
  }

#endif // TB_TYPES_MQH
