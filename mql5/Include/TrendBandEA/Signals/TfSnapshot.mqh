//+------------------------------------------------------------------+
//| TfSnapshot.mqh                                                   |
//| Trend-Band EA · Zustand EINES Zeitrahmens (eine Tabellenzeile)   |
//+------------------------------------------------------------------+
// ZWECK
//   Liefert für einen Zeitrahmen die drei Werte der MTF-Tabelle aus dem Stream:
//     Status  : SMA 50 gegen SMA 100 (Regel A3, bestätigt), dazu die Vorwarnung
//               "Kreuzung" (Annahme, passt auf 9 beobachtete Fälle)
//     SMAs    : Reihenfolge von SMA 20/50/100/200 (Annahme A5, nur Anzeige)
//     EMA 20  : Bandrichtung EMA 20 gegen EMA 50 (Regel A6, bestätigt)
//   Gerechnet wird wie im Stream auf der LAUFENDEN Kerze (Shift 0). Das ist
//   kein Blick in die Zukunft: die laufende Kerze enthält nur Kurse bis jetzt.
//
// ZUSTANDSLOS
//   Evaluate() liest jedes Mal die wenigen nötigen Werte neu und merkt sich
//   nichts. Nach einem Neustart ist das Ergebnis sofort wieder dasselbe.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh, Market\MaSeries.mqh
//
// HINWEIS
//   Fehlen einem Zeitrahmen Kerzen für die langen Linien (z. B. D1 kurz nach dem
//   Start), ist der Status "Neutral" und ready = false. Genau so zeigte die
//   Tabelle im Stream D1 als "Neutral".
//+------------------------------------------------------------------+
#ifndef TB_TFSNAPSHOT_MQH
#define TB_TFSNAPSHOT_MQH

#include <TrendBandEA\Core\Types.mqh>
#include <TrendBandEA\Market\MaSeries.mqh>

class CTfSnapshot
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_tf;
   SStatusParams     m_sp;
   bool              m_withAlign;   // Spalte "SMAs" berechnen (nur der Anzeige-Indikator braucht sie)
   CMaSeries         m_bandFast;    // EMA 20
   CMaSeries         m_bandSlow;    // EMA 50
   CMaSeries         m_stFast;      // SMA 50
   CMaSeries         m_stSlow;      // SMA 100
   CMaSeries         m_stLead;      // SMA 20 (Vorläufer)
   CMaSeries         m_sma1;        // Spalte "SMAs": vier SMAs
   CMaSeries         m_sma2;
   CMaSeries         m_sma3;
   CMaSeries         m_sma4;

   // @return +1 wenn a > b, -1 wenn a < b, sonst 0
   static int        Sign(const double a, const double b) { return (a > b ? 1 : (a < b ? -1 : 0)); }

   // Prüft die Vorwarnung "Kreuzung" auf Shift s (Pine: warn in f_statusCode).
   // Alle Arrays sind als Zeitreihe gelesen: [0] = laufende Kerze, [1] = eine älter ...
   // @return true, wenn auf Kerze s alle eingeschalteten Bedingungen erfüllt sind
   bool              WarnAt(const int s, const double &stF[], const double &stS[], const double &ld[],
                            const double &bF[], const double &bS[])
     {
      if(!TbValid(stF[s]) || !TbValid(stS[s]) || !TbValid(ld[s]))
         return false;
      int base = Sign(stF[s], stS[s]);
      if(base == 0)
         return false;
      // 1) Vorläufer-Linie liegt schon auf der anderen Seite der langsamen Status-Linie
      bool leadAgainst = (base == 1 ? ld[s] < stS[s] : ld[s] > stS[s]);
      // 2) Band zeigt schon in die neue Richtung
      int  band        = (TbValid(bF[s]) && TbValid(bS[s])) ? Sign(bF[s], bS[s]) : 0;
      bool bandAgainst = (base == 1 ? band == -1 : band == 1);
      // 3) Abstand der Status-Linien schrumpft gegenüber "convergeLookback" Kerzen vorher
      int  t           = s + m_sp.convergeLookback;
      bool converging  = false;
      if(TbValid(stF[t]) && TbValid(stS[t]))
         converging = (MathAbs(stF[s] - stS[s]) < MathAbs(stF[t] - stS[t]));
      return (leadAgainst
              && (!m_sp.warnNeedsBand || bandAgainst)
              && (!m_sp.warnNeedsConverge || converging));
     }

   // Spalte "SMAs" (Annahme A5): wie sauber SMA 20 > 50 > 100 > 200 geordnet sind.
   // @return +100 alle drei Vergleiche aufwärts, -100 alle abwärts, Zwischenwerte anteilig, 0 = unklar
   double            Alignment(void)
     {
      double a = m_sma1.Value(0), b = m_sma2.Value(0), c = m_sma3.Value(0), d = m_sma4.Value(0);
      if(!TbValid(a) || !TbValid(b) || !TbValid(c) || !TbValid(d))
         return 0.0;
      int bull = (a > b ? 1 : 0) + (b > c ? 1 : 0) + (c > d ? 1 : 0);
      int bear = (a < b ? 1 : 0) + (b < c ? 1 : 0) + (c < d ? 1 : 0);
      if(bull > bear)
         return 100.0 * bull / 3.0;
      if(bear > bull)
         return -100.0 * bear / 3.0;
      return 0.0;
     }

public:
                     CTfSnapshot(void) : m_symbol(""), m_tf(PERIOD_CURRENT), m_withAlign(false) {}

   // Füllt die Status-Einstellungen mit den Vorgaben aus dem Abgleich.
   static void       Defaults(SStatusParams &p)
     {
      p.fastLen           = 50;
      p.fastMethod        = MODE_SMA;
      p.slowLen           = 100;
      p.slowMethod        = MODE_SMA;
      p.leadLen           = 20;
      p.leadMethod        = MODE_SMA;
      p.warnConfirm       = 2;
      p.warnNeedsBand     = true;
      p.warnNeedsConverge = true;
      p.convergeLookback  = 3;
     }

   // Legt alle Durchschnitte dieses Zeitrahmens an.
   // @param symbol    Symbol
   // @param tf        Zeitrahmen dieser Tabellenzeile
   // @param bp        Band-Einstellungen (für die Spalte "EMA 20" und die Vorwarnung)
   // @param sp        Status-Einstellungen
   // @param withAlign true = auch die vier SMAs der Spalte "SMAs" anlegen
   // @param l1..l4    Längen der vier SMAs (20, 50, 100, 200)
   // @return true, wenn alle Durchschnitte angelegt werden konnten
   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf, const SBandParams &bp,
                          const SStatusParams &sp, const bool withAlign,
                          const int l1 = 20, const int l2 = 50, const int l3 = 100, const int l4 = 200)
     {
      m_symbol    = symbol;
      m_tf        = tf;
      m_sp        = sp;
      m_withAlign = withAlign;
      bool ok = true;
      ok &= m_bandFast.Init(symbol, tf, bp.fastLen, bp.fastMethod);
      ok &= m_bandSlow.Init(symbol, tf, bp.slowLen, bp.slowMethod);
      ok &= m_stFast.Init(symbol, tf, sp.fastLen, sp.fastMethod);
      ok &= m_stSlow.Init(symbol, tf, sp.slowLen, sp.slowMethod);
      ok &= m_stLead.Init(symbol, tf, sp.leadLen, sp.leadMethod);
      if(withAlign)
        {
         ok &= m_sma1.Init(symbol, tf, l1, MODE_SMA);
         ok &= m_sma2.Init(symbol, tf, l2, MODE_SMA);
         ok &= m_sma3.Init(symbol, tf, l3, MODE_SMA);
         ok &= m_sma4.Init(symbol, tf, l4, MODE_SMA);
        }
      return ok;
     }

   // Berechnet den aktuellen Zustand.
   // @param out (out) Ergebnis; out.ready = false, wenn der Status mangels Daten "Neutral" ist
   // @return out.ready
   bool              Evaluate(STfState &out)
     {
      out.tf        = m_tf;
      out.ready     = false;
      out.status    = TB_STATUS_NEUTRAL;
      out.alignment = 0.0;
      out.bandDir   = 0;

      int count = m_sp.warnConfirm + m_sp.convergeLookback + 1;
      double bF[], bS[], stF[], stS[], ld[];

      // Spalte "EMA 20" zuerst: sie braucht nur 50 Kerzen und steht auch dann,
      // wenn für die SMA 100 noch zu wenig Daten da sind (D1 im Stream).
      bool bandOk = (m_bandFast.Read(0, count, bF) && m_bandSlow.Read(0, count, bS));
      if(bandOk && TbValid(bF[0]) && TbValid(bS[0]))
         out.bandDir = Sign(bF[0], bS[0]);

      if(m_withAlign)
         out.alignment = Alignment();

      if(!bandOk)
         return false;
      if(!m_stFast.Read(0, count, stF) || !m_stSlow.Read(0, count, stS) || !m_stLead.Read(0, count, ld))
         return false;
      if(!TbValid(stF[0]) || !TbValid(stS[0]) || !TbValid(ld[0]))
         return false;

      int base = Sign(stF[0], stS[0]);
      // Wie viele ABGESCHLOSSENE Kerzen direkt davor hielt die Vorwarnung schon?
      int closedWarn = 0;
      for(int s = 1; s <= m_sp.warnConfirm; s++)
        {
         if(!WarnAt(s, stF, stS, ld, bF, bS))
            break;
         closedWarn++;
        }
      bool warned = (WarnAt(0, stF, stS, ld, bF, bS) && closedWarn >= m_sp.warnConfirm);

      if(base == 1)
         out.status = (warned ? TB_STATUS_SHORT_CROSS : TB_STATUS_LONG);
      else
         if(base == -1)
            out.status = (warned ? TB_STATUS_LONG_CROSS : TB_STATUS_SHORT);
      out.ready = (base != 0);
      return out.ready;
     }

   ENUM_TIMEFRAMES   Timeframe(void) const { return m_tf; }
  };

#endif // TB_TFSNAPSHOT_MQH
