//+------------------------------------------------------------------+
//| MtfTablePanel.mqh                                                |
//| Trend-Band EA · MTF-Tabelle im Chart                             |
//+------------------------------------------------------------------+
// ZWECK
//   Zeichnet die Tabelle aus dem Stream: Spalten MTF / Status / SMAs / EMA 20,
//   eine Zeile je Zeitrahmen. Bekommt fertige STfState-Werte und rechnet
//   selbst nichts (reine Anzeige).
//
// AUFBAU
//   Jede Zelle = ein Rechteck (OBJ_RECTANGLE_LABEL) + ein Text (OBJ_LABEL).
//   Positioniert wird immer von links oben aus; die Ecke rechnet die Klasse
//   aus der Chartgröße selbst aus. Nach einer Größenänderung des Charts
//   einfach Render() erneut aufrufen.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh (STfState, TbStatusName, TbTfName)
//+------------------------------------------------------------------+
#ifndef TB_MTFTABLEPANEL_MQH
#define TB_MTFTABLEPANEL_MQH

#include <TrendBandEA\Core\Types.mqh>

//--- Ecke, in der die Tabelle steht.
enum ENUM_TB_PANEL_POS
  {
   TB_PANEL_BOTTOM_RIGHT = 0,  // unten rechts
   TB_PANEL_TOP_RIGHT    = 1,  // oben rechts
   TB_PANEL_BOTTOM_LEFT  = 2,  // unten links
   TB_PANEL_TOP_LEFT     = 3   // oben links
  };

class CMtfTablePanel
  {
private:
   string            m_prefix;
   ENUM_TB_PANEL_POS m_pos;
   int               m_colW[4];      // Spaltenbreiten in Pixel
   int               m_rowH;         // Zeilenhöhe in Pixel
   int               m_margin;       // Abstand zum Chartrand
   color             m_bull, m_bear, m_neutral;   // Signalfarben (Text)
   color             m_bullBg, m_bearBg;          // gedeckte Hintergründe
   color             m_headerBg, m_cellBg, m_text;

   // Zeichnet eine Zelle.
   void              Cell(const int row, const int col, const int x0, const int y0, const string text,
                          const color bg, const color fg)
     {
      int x = x0;
      for(int c = 0; c < col; c++)
         x += m_colW[c];
      int y = y0 + row * m_rowH;
      string rn = m_prefix + "R" + IntegerToString(row) + "_" + IntegerToString(col);
      string tn = m_prefix + "T" + IntegerToString(row) + "_" + IntegerToString(col);
      if(ObjectFind(0, rn) < 0)
        {
         ObjectCreate(0, rn, OBJ_RECTANGLE_LABEL, 0, 0, 0);
         ObjectSetInteger(0, rn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, rn, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, rn, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, rn, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, rn, OBJPROP_BACK, false);
        }
      ObjectSetInteger(0, rn, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, rn, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, rn, OBJPROP_XSIZE, m_colW[col]);
      ObjectSetInteger(0, rn, OBJPROP_YSIZE, m_rowH);
      ObjectSetInteger(0, rn, OBJPROP_BGCOLOR, bg);
      ObjectSetInteger(0, rn, OBJPROP_COLOR, clrBlack);

      if(ObjectFind(0, tn) < 0)
        {
         ObjectCreate(0, tn, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, tn, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_CENTER);
         ObjectSetString(0, tn, OBJPROP_FONT, "Segoe UI Semibold");
         ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, tn, OBJPROP_HIDDEN, true);
        }
      ObjectSetInteger(0, tn, OBJPROP_XDISTANCE, x + m_colW[col] / 2);
      ObjectSetInteger(0, tn, OBJPROP_YDISTANCE, y + m_rowH / 2);
      ObjectSetString(0, tn, OBJPROP_TEXT, text);
      ObjectSetInteger(0, tn, OBJPROP_COLOR, fg);
     }

public:
                     CMtfTablePanel(void)
     {
      m_prefix   = "TB_TBL_";
      m_pos      = TB_PANEL_BOTTOM_RIGHT;
      m_colW[0]  = 42;
      m_colW[1]  = 118;
      m_colW[2]  = 66;
      m_colW[3]  = 56;
      m_rowH     = 20;
      m_margin   = 12;
      m_bull     = C'38,166,154';
      m_bear     = C'239,83,80';
      m_neutral  = C'158,158,158';
      m_bullBg   = C'46,125,91';
      m_bearBg   = C'123,45,74';
      m_headerBg = C'30,34,45';
      m_cellBg   = C'19,23,34';
      m_text     = clrWhite;
     }

   // @param prefix eindeutiges Präfix der Objektnamen
   // @param pos    Ecke im Chart
   // @param bull, bear, neutral Textfarben für Long, Short, Neutral
   void              Init(const string prefix, const ENUM_TB_PANEL_POS pos, const color bull, const color bear, const color neutral)
     {
      m_prefix  = prefix;
      m_pos     = pos;
      m_bull    = bull;
      m_bear    = bear;
      m_neutral = neutral;
     }

   // Löscht die Tabelle.
   void              Clear(void) { ObjectsDeleteAll(0, m_prefix); }

   // Zeichnet die Tabelle neu.
   // @param states         eine Zeile je Zeitrahmen
   // @param alignThreshold ab diesem Betrag zeigt die Spalte "SMAs" einen Wert (sonst "-")
   // @param emaLen         Länge der schnellen Bandlinie (Spaltenkopf "EMA 20")
   void              Render(const STfState &states[], const double alignThreshold, const int emaLen)
     {
      int rows   = ArraySize(states) + 1;
      int width  = m_colW[0] + m_colW[1] + m_colW[2] + m_colW[3];
      int height = rows * m_rowH;
      int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
      int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);
      bool right  = (m_pos == TB_PANEL_BOTTOM_RIGHT || m_pos == TB_PANEL_TOP_RIGHT);
      bool bottom = (m_pos == TB_PANEL_BOTTOM_RIGHT || m_pos == TB_PANEL_BOTTOM_LEFT);
      int x0 = (right ? MathMax(chartW - width - m_margin, 0) : m_margin);
      int y0 = (bottom ? MathMax(chartH - height - m_margin, 0) : m_margin);

      Cell(0, 0, x0, y0, "MTF", m_headerBg, m_text);
      Cell(0, 1, x0, y0, "Status", m_headerBg, m_text);
      Cell(0, 2, x0, y0, "SMAs", m_headerBg, m_text);
      Cell(0, 3, x0, y0, "EMA " + IntegerToString(emaLen), m_headerBg, m_text);

      string up   = ShortToString(0x25B2);   // ▲
      string down = ShortToString(0x25BC);   // ▼
      string dot  = ShortToString(0x25CF);   // ●
      for(int i = 0; i < ArraySize(states); i++)
        {
         int   r      = i + 1;
         int   st     = (int)states[i].status;
         color stCol  = (st > 0 ? m_bull : (st < 0 ? m_bear : m_neutral));
         color nameBg = (st > 0 ? m_bullBg : (st < 0 ? m_bearBg : m_cellBg));
         bool  cross  = (states[i].status == TB_STATUS_LONG_CROSS || states[i].status == TB_STATUS_SHORT_CROSS);
         Cell(r, 0, x0, y0, TbTfName(states[i].tf), nameBg, m_text);
         Cell(r, 1, x0, y0, (cross ? "~ " : dot + " ") + TbStatusName(states[i].status), m_cellBg, stCol);

         double al     = states[i].alignment;
         bool   strong = (MathAbs(al) >= alignThreshold && al != 0.0);
         Cell(r, 2, x0, y0, (strong ? (al > 0 ? up : down) + " " + DoubleToString(MathAbs(al), 0) + "%" : "-"),
              (strong ? (al > 0 ? m_bullBg : m_bearBg) : m_cellBg), m_text);

         int bd = states[i].bandDir;
         Cell(r, 3, x0, y0, (bd > 0 ? up : (bd < 0 ? down : "-")), (bd > 0 ? m_bullBg : (bd < 0 ? m_bearBg : m_cellBg)), m_text);
        }
     }
  };

#endif // TB_MTFTABLEPANEL_MQH
