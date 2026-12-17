//+------------------------------------------------------------------+
//| SignalLabels.mqh                                                 |
//| Trend-Band EA · Signal-Beschriftungen im Chart                   |
//+------------------------------------------------------------------+
// ZWECK
//   Zeichnet "FLIP LONG", "FLIP SHORT", "LONG" und "SHORT" wie im Stream:
//   Long-Beschriftungen unter das Tief der Kerze, Short-Beschriftungen über
//   das Hoch. Alle Objekte tragen ein gemeinsames Präfix und lassen sich
//   so gesammelt löschen.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh (ENUM_TB_SIGNAL, TbSignalName, TbSignalDirection)
//+------------------------------------------------------------------+
#ifndef TB_SIGNALLABELS_MQH
#define TB_SIGNALLABELS_MQH

#include <TrendBandEA\Core\Types.mqh>

class CSignalLabels
  {
private:
   string            m_prefix;
   color             m_bull;
   color             m_bear;
   int               m_fontSize;

public:
                     CSignalLabels(void) : m_prefix("TB_LBL_"), m_bull(clrTeal), m_bear(clrCrimson), m_fontSize(8) {}

   // @param prefix   eindeutiges Präfix der Objektnamen (je Indikator-Instanz)
   // @param bull     Farbe für Long
   // @param bear     Farbe für Short
   // @param fontSize Schriftgröße
   void              Init(const string prefix, const color bull, const color bear, const int fontSize)
     {
      m_prefix   = prefix;
      m_bull     = bull;
      m_bear     = bear;
      m_fontSize = fontSize;
     }

   // Löscht alle Beschriftungen dieser Instanz.
   void              Clear(void) { ObjectsDeleteAll(0, m_prefix); }

   // Zeichnet die Beschriftung eines Signals an einer Kerze.
   // @param t    Eröffnungszeit der Signalkerze
   // @param sig  Signal
   // @param high Hoch der Kerze (Anker für Short)
   // @param low  Tief der Kerze (Anker für Long)
   void              Draw(const datetime t, const ENUM_TB_SIGNAL sig, const double high, const double low)
     {
      if(sig == TB_SIG_NONE)
         return;
      bool   isLong = (TbSignalDirection(sig) == TB_DIR_LONG);
      string name   = m_prefix + IntegerToString((long)t);
      string arrow  = ShortToString((ushort)(isLong ? 0x25B2 : 0x25BC));   // ▲ oder ▼
      ObjectDelete(0, name);
      if(!ObjectCreate(0, name, OBJ_TEXT, 0, t, (isLong ? low : high)))
         return;
      ObjectSetString(0, name, OBJPROP_TEXT, (isLong ? arrow + " " + TbSignalName(sig) : TbSignalName(sig) + " " + arrow));
      ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, m_fontSize);
      ObjectSetInteger(0, name, OBJPROP_COLOR, (isLong ? m_bull : m_bear));
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, (isLong ? ANCHOR_UPPER : ANCHOR_LOWER));
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetString(0, name, OBJPROP_TOOLTIP, TbSignalName(sig) + " " + TimeToString(t));
     }
  };

#endif // TB_SIGNALLABELS_MQH
