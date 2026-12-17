//+------------------------------------------------------------------+
//| Logger.mqh                                                       |
//| Trend-Band EA · einheitliches Protokoll                          |
//+------------------------------------------------------------------+
// ZWECK
//   Eine Stelle, über die alle Bausteine in das Journal ("Experten"-Reiter)
//   schreiben. So tragen alle Zeilen dasselbe Präfix und lassen sich über
//   eine Eingabe leiser oder ausführlicher stellen.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh (ENUM_TB_LOG_LEVEL)
//
// VERWENDUNG
//   CLogger log;  log.Init("TB 12345 XAUUSD", TB_LOG_INFO);
//   log.Info("Text");   Andere Bausteine bekommen einen Zeiger (CLogger*).
//+------------------------------------------------------------------+
#ifndef TB_LOGGER_MQH
#define TB_LOGGER_MQH

#include "Types.mqh"

class CLogger
  {
private:
   string            m_prefix;  // steht vor jeder Zeile
   ENUM_TB_LOG_LEVEL m_level;   // höchste Stufe, die noch ausgegeben wird

   // Gibt eine Zeile aus, wenn ihre Stufe zugelassen ist.
   void              Write(const ENUM_TB_LOG_LEVEL level, const string tag, const string msg)
     {
      if(level > m_level)
         return;
      Print(m_prefix, " [", tag, "] ", msg);
     }

public:
                     CLogger(void) : m_prefix("TB"), m_level(TB_LOG_INFO) {}

   // @param prefix Kennung vor jeder Zeile (z. B. Magic Number und Symbol)
   // @param level  Ausführlichkeit
   void              Init(const string prefix, const ENUM_TB_LOG_LEVEL level)
     {
      m_prefix = prefix;
      m_level  = level;
     }

   void              Error(const string msg) { Write(TB_LOG_ERROR, "FEHLER", msg); }
   void              Warn(const string msg)  { Write(TB_LOG_WARN,  "WARNUNG", msg); }
   void              Info(const string msg)  { Write(TB_LOG_INFO,  "INFO", msg); }
   void              Debug(const string msg) { Write(TB_LOG_DEBUG, "DEBUG", msg); }

   // @return true, wenn Debug-Zeilen ausgegeben würden (spart teure Textbildung)
   bool              IsDebug(void) { return (m_level >= TB_LOG_DEBUG); }
  };

#endif // TB_LOGGER_MQH
