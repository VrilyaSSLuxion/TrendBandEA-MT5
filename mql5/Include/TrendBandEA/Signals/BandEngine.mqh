//+------------------------------------------------------------------+
//| BandEngine.mqh                                                   |
//| Trend-Band EA · Band-Richtung, FLIP und Folgesignale             |
//+------------------------------------------------------------------+
// ZWECK
//   Rechnet für EINE Zeitreihe Kerze für Kerze nach, was der Indikator im
//   Stream anzeigt: Richtung des Bandes, FLIP LONG / FLIP SHORT und die
//   Folgesignale LONG / SHORT nach einem Rücklauf.
//   1:1 portiert aus pine\TrendBandMTF_Prototype.pine (f_bandState,
//   f_pullbackSignal, FLIP-Label-Regel). Regeln A1, A2, A4 sind dort
//   gegen die OANDA-Kerzen vom 12.11.2026 bestätigt.
//
// WICHTIG: NUR ABGESCHLOSSENE KERZEN
//   Update() darf nur mit fertigen Kerzen gefüttert werden, in zeitlicher
//   Reihenfolge, jede genau einmal. Dann ist das Ergebnis unabhängig davon,
//   wann der EA gestartet wurde: Nach einem Neustart spielt der EA einfach die
//   letzten Kerzen erneut ein und hat denselben Zustand wie vorher.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh (SBar, SBandParams, ENUM_TB_SIGNAL, TbValid)
//   Keine Abhängigkeit zu Kursdaten oder Handel: der Baustein rechnet nur.
//   Deshalb nutzen ihn EA und Anzeige-Indikator gemeinsam.
//+------------------------------------------------------------------+
#ifndef TB_BANDENGINE_MQH
#define TB_BANDENGINE_MQH

#include <TrendBandEA\Core\Types.mqh>

// Obergrenze für Zähler, damit sie bei sehr langen Läufen nicht überlaufen.
#define TB_COUNTER_MAX 1000000000

class CBandEngine
  {
private:
   SBandParams       m_p;                // Einstellungen (siehe SBandParams)
   int               m_dir;              // +1 Band Long, -1 Band Short, 0 noch keine Daten
   int               m_barsSinceFlip;    // 0 auf der Kreuzungskerze, danach hochzählend
   int               m_barsSinceSignal;  // Kerzen seit dem letzten Folgesignal (oder Bandbruch)
   bool              m_pulledBack;       // Kurs hat die schnelle Linie berührt, Signal steht aus
   bool              m_bandBroken;       // letzte Kerze(n) schlossen jenseits der langsamen Linie
   double            m_fast;             // letzter gültiger Wert der schnellen Linie
   double            m_slow;             // letzter gültiger Wert der langsamen Linie
   datetime          m_lastTime;         // Zeit der zuletzt verarbeiteten Kerze

   // Zählt um eins hoch, bleibt aber unter TB_COUNTER_MAX.
   static int        Inc(const int v) { return (v < TB_COUNTER_MAX ? v + 1 : v); }

public:
                     CBandEngine(void) { Defaults(m_p); Reset(); }

   // Füllt die Einstellungen mit den im Stream bestätigten Werten.
   // @param p (out) Einstellungen
   static void       Defaults(SBandParams &p)
     {
      p.fastLen          = 20;
      p.fastMethod       = MODE_EMA;
      p.slowLen          = 50;
      p.slowMethod       = MODE_EMA;
      p.flipConfirm      = 1;
      p.requireBandHold  = true;
      p.breakResets      = true;
      p.minBarsAfterFlip = 10;
      p.cooldownBars     = 10;
     }

   // Übernimmt Einstellungen und setzt den Zustand zurück.
   void              Init(const SBandParams &p) { m_p = p; Reset(); }

   // Vergisst alles Gelernte. Danach muss die Historie neu eingespielt werden.
   void              Reset(void)
     {
      m_dir             = 0;
      m_barsSinceFlip   = 100000;   // "lange her": vor der ersten Kreuzung gibt es kein FLIP
      m_barsSinceSignal = 100000;
      m_pulledBack      = false;
      m_bandBroken      = false;
      m_fast            = EMPTY_VALUE;
      m_slow            = EMPTY_VALUE;
      m_lastTime        = 0;
     }

   // Verarbeitet EINE abgeschlossene Kerze.
   // @param bar  die Kerze (Eröffnung, Hoch, Tief, Schluss)
   // @param fast Wert der schnellen Linie auf dieser Kerze (EMA 20)
   // @param slow Wert der langsamen Linie auf dieser Kerze (EMA 50)
   // @return Signal dieser Kerze oder TB_SIG_NONE.
   //         FLIP und Folgesignal fallen nie auf dieselbe Kerze.
   ENUM_TB_SIGNAL    Update(const SBar &bar, const double fast, const double slow)
     {
      m_lastTime = bar.time;

      //--- 1) Band-Richtung (Pine: f_bandState) ---------------------------
      bool ready   = (TbValid(fast) && TbValid(slow));
      int  prevDir = m_dir;
      if(ready)
        {
         m_fast = fast;
         m_slow = slow;
         if(fast > slow)
            m_dir = 1;
         else
            if(fast < slow)
               m_dir = -1;
        }
      // Der allererste gültige Wert (prevDir == 0) ist kein Trendwechsel.
      bool flipped = (ready && prevDir != 0 && m_dir != prevDir);
      m_barsSinceFlip = (flipped ? 0 : Inc(m_barsSinceFlip));

      //--- 2) Folgesignal (Pine: f_pullbackSignal) --------------------------
      bool pullLong  = false;
      bool pullShort = false;
      m_barsSinceSignal = Inc(m_barsSinceSignal);
      // Das FLIP-Label sitzt flipConfirm Kerzen nach der Kreuzung; ab dort zählt der Abstand.
      int sinceLabel = m_barsSinceFlip - m_p.flipConfirm;

      if(flipped || m_dir == 0)
        {
         // Neuer Trend oder keine Daten: ein alter Rücklauf oder Bruch zählt nicht mehr.
         m_pulledBack = false;
         m_bandBroken = false;
        }
      else
         if(ready && sinceLabel > 0)
           {
            bool isLong      = (m_dir == 1);
            bool touched     = isLong ? (bar.low <= fast)    : (bar.high >= fast);
            bool beyondSlow  = isLong ? (bar.close < slow)   : (bar.close > slow);
            bool onTrendSide = isLong ? (bar.close > fast)   : (bar.close < fast);
            bool candleOk    = isLong ? (bar.close > bar.open) : (bar.close < bar.open);

            if(beyondSlow && m_p.requireBandHold)
              {
               // Rücklauf gescheitert: Kerze schloss jenseits der langsamen Linie.
               m_pulledBack = false;
               if(m_p.breakResets && !m_bandBroken)
                  m_barsSinceSignal = 0;   // erster Bruch startet die Sperre neu
               m_bandBroken = true;
              }
            else
              {
               if(m_bandBroken && onTrendSide)
                  m_bandBroken = false;
               if(touched)
                  m_pulledBack = true;
               bool allowed = (sinceLabel >= m_p.minBarsAfterFlip && m_barsSinceSignal >= m_p.cooldownBars);
               if(m_pulledBack && onTrendSide && candleOk && allowed)
                 {
                  pullLong          = isLong;
                  pullShort         = !isLong;
                  m_pulledBack      = false;
                  m_barsSinceSignal = 0;
                 }
              }
           }

      //--- 3) FLIP-Label: genau flipConfirm Kerzen nach der Kreuzung ---------
      //    Dreht das Band vorher zurück, beginnt m_barsSinceFlip wieder bei 0
      //    und das erste Label entfällt.
      if(m_barsSinceFlip == m_p.flipConfirm)
        {
         if(m_dir == 1)
            return TB_SIG_FLIP_LONG;
         if(m_dir == -1)
            return TB_SIG_FLIP_SHORT;
        }
      if(pullLong)
         return TB_SIG_PULL_LONG;
      if(pullShort)
         return TB_SIG_PULL_SHORT;
      return TB_SIG_NONE;
     }

   //--- Abfragen (lesen nur, ändern nichts) -------------------------------
   int               Direction(void)     const { return m_dir; }
   int               BarsSinceFlip(void) const { return m_barsSinceFlip; }
   double            LastFast(void)      const { return m_fast; }
   double            LastSlow(void)      const { return m_slow; }
   datetime          LastTime(void)      const { return m_lastTime; }
   void              Params(SBandParams &p) const { p = m_p; }
  };

#endif // TB_BANDENGINE_MQH
