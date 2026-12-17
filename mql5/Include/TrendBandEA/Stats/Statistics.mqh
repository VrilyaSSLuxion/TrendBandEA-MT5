//+------------------------------------------------------------------+
//| Statistics.mqh                                                   |
//| Trend-Band EA · Kennzahlen und Monatsbericht                     |
//+------------------------------------------------------------------+
// ZWECK
//   Rechnet aus der Liste abgeschlossener Trades alle Kennzahlen:
//   Trefferquote, Profit-Faktor, maximaler Drawdown, Sharpe-Schätzung,
//   Erwartungswert, längste Verlustserie und eine Übersicht je Monat.
//   Schreibt einen lesbaren Bericht (Text) und die Monate als CSV.
//
// DEFINITIONEN (bewusst einfach und nachvollziehbar)
//   Profit-Faktor  = Summe Gewinne / Summe Verluste (Beträge)
//   Drawdown       = größter Rückgang der Kurve "Startkapital + Ergebnisse"
//                    von einem Hoch, gemessen nur an GESCHLOSSENEN Trades
//                    (Schwankungen offener Trades sind nicht enthalten)
//   Sharpe je Trade = Mittelwert / Standardabweichung der Trade-Renditen
//                    (Rendite = Ergebnis / Kapital vor dem Trade), risikofreier Zins 0
//   Sharpe jährlich = Sharpe je Trade × Wurzel(Trades pro Jahr). Nur eine
//                    Schätzung, weil Trades keine festen Zeitabstände haben.
//
// ABHÄNGIGKEITEN
//   Core\Types.mqh (STradeResult)
//+------------------------------------------------------------------+
#ifndef TB_STATISTICS_MQH
#define TB_STATISTICS_MQH

#include <TrendBandEA\Core\Types.mqh>

//--- Gesamtkennzahlen.
struct SStatsSummary
  {
   int               trades;
   int               wins;
   int               losses;
   double            winRate;          // Prozent
   double            grossProfit;
   double            grossLoss;        // als positiver Betrag
   double            profitFactor;     // 0 wenn keine Verluste und keine Gewinne
   double            netProfit;
   double            avgWin;
   double            avgLoss;          // als positiver Betrag
   double            payoff;           // Ø Gewinn / Ø Verlust
   double            expectancy;       // Ø Ergebnis je Trade
   double            maxDrawdown;      // Geld
   double            maxDrawdownPct;   // Prozent vom Hoch der Kurve
   int               maxLossStreak;
   double            sharpePerTrade;
   double            sharpeAnnual;
   double            startCapital;
   datetime          firstTime;
   datetime          lastTime;
  };

//--- Ein Monat.
struct SMonthStats
  {
   int               year;
   int               month;
   int               trades;
   int               wins;
   double            net;
   double            startCapital;     // Kapital am Monatsanfang (Startkapital + frühere Ergebnisse)
   double            returnPct;        // net / startCapital × 100
  };

class CStatistics
  {
public:
   // Rechnet alle Kennzahlen.
   // @param trades       abgeschlossene Trades, nach Schließzeit sortiert
   // @param startCapital Kapital vor dem ersten Trade
   // @param s            (out) Gesamtkennzahlen
   // @param months       (out) eine Zeile je Monat mit Trades
   static void       Compute(const STradeResult &trades[], const double startCapital, SStatsSummary &s, SMonthStats &months[])
     {
      ZeroMemory(s);
      ArrayResize(months, 0);
      s.startCapital = startCapital;
      int n = ArraySize(trades);
      s.trades = n;
      if(n == 0)
         return;

      double equity = startCapital, peak = startCapital;
      double sumR = 0.0, sumR2 = 0.0;
      int streak = 0;
      s.firstTime = trades[0].openTime;
      s.lastTime  = trades[n - 1].closeTime;

      for(int i = 0; i < n; i++)
        {
         double p = trades[i].netProfit;
         if(trades[i].openTime < s.firstTime)
            s.firstTime = trades[i].openTime;
         if(p >= 0.0)
           {
            s.wins++;
            s.grossProfit += p;
            streak = 0;
           }
         else
           {
            s.losses++;
            s.grossLoss += -p;
            streak++;
            if(streak > s.maxLossStreak)
               s.maxLossStreak = streak;
           }
         // Rendite bezogen auf das Kapital VOR dem Trade
         double r = (equity > 0.0 ? p / equity : 0.0);
         sumR  += r;
         sumR2 += r * r;
         equity += p;
         if(equity > peak)
            peak = equity;
         double dd = peak - equity;
         if(dd > s.maxDrawdown)
            s.maxDrawdown = dd;
         if(peak > 0.0 && dd / peak * 100.0 > s.maxDrawdownPct)
            s.maxDrawdownPct = dd / peak * 100.0;

         // Monat zuordnen (nach Schließzeit)
         MqlDateTime dt;
         TimeToStruct(trades[i].closeTime, dt);
         int m = ArraySize(months);
         if(m == 0 || months[m - 1].year != dt.year || months[m - 1].month != dt.mon)
           {
            ArrayResize(months, m + 1);
            months[m].year         = dt.year;
            months[m].month        = dt.mon;
            months[m].trades       = 0;
            months[m].wins         = 0;
            months[m].net          = 0.0;
            months[m].startCapital = equity - p;
            months[m].returnPct    = 0.0;
            m++;
           }
         months[m - 1].trades++;
         if(p >= 0.0)
            months[m - 1].wins++;
         months[m - 1].net += p;
        }
      for(int k = 0; k < ArraySize(months); k++)
         months[k].returnPct = (months[k].startCapital > 0.0 ? months[k].net / months[k].startCapital * 100.0 : 0.0);

      s.netProfit    = s.grossProfit - s.grossLoss;
      s.winRate      = 100.0 * s.wins / n;
      s.profitFactor = (s.grossLoss > 0.0 ? s.grossProfit / s.grossLoss : (s.grossProfit > 0.0 ? 999.0 : 0.0));
      s.avgWin       = (s.wins > 0 ? s.grossProfit / s.wins : 0.0);
      s.avgLoss      = (s.losses > 0 ? s.grossLoss / s.losses : 0.0);
      s.payoff       = (s.avgLoss > 0.0 ? s.avgWin / s.avgLoss : 0.0);
      s.expectancy   = s.netProfit / n;

      if(n >= 2)
        {
         double mean = sumR / n;
         double var  = (sumR2 - n * mean * mean) / (n - 1);
         double sd   = (var > 0.0 ? MathSqrt(var) : 0.0);
         s.sharpePerTrade = (sd > 0.0 ? mean / sd : 0.0);
         double years = (double)(s.lastTime - s.firstTime) / (365.25 * 86400.0);
         if(years > 1.0 / 52.0)
            s.sharpeAnnual = s.sharpePerTrade * MathSqrt(n / years);
        }
     }

   // @return mehrzeilige Zusammenfassung für Journal und Bericht
   static string     SummaryText(const SStatsSummary &s)
     {
      string t = "";
      t += StringFormat("Trades: %d (Gewinner %d, Verlierer %d)\n", s.trades, s.wins, s.losses);
      t += StringFormat("Trefferquote: %.1f %%\n", s.winRate);
      t += StringFormat("Profit-Faktor: %.2f\n", s.profitFactor);
      t += StringFormat("Nettoergebnis: %.2f (Brutto +%.2f / -%.2f)\n", s.netProfit, s.grossProfit, s.grossLoss);
      t += StringFormat("Durchschnitt Gewinn / Verlust: %.2f / %.2f (Verhältnis %.2f)\n", s.avgWin, s.avgLoss, s.payoff);
      t += StringFormat("Erwartungswert je Trade: %.2f\n", s.expectancy);
      t += StringFormat("Max. Drawdown (geschlossene Trades): %.2f = %.2f %%\n", s.maxDrawdown, s.maxDrawdownPct);
      t += StringFormat("Längste Verlustserie: %d\n", s.maxLossStreak);
      t += StringFormat("Sharpe je Trade: %.3f, jährlich geschätzt: %.2f\n", s.sharpePerTrade, s.sharpeAnnual);
      t += StringFormat("Startkapital der Rechnung: %.2f\n", s.startCapital);
      return t;
     }

   // @return Bewertung gegen die Optimierungsziele aus den Anforderungen
   static string     TargetsText(const SStatsSummary &s, const double rewardRisk)
     {
      string t = "Optimierungsziele (keine Garantie):\n";
      t += StringFormat("  Profit-Faktor > 1,5 ........ %.2f  %s\n", s.profitFactor, (s.profitFactor > 1.5 ? "erreicht" : "nicht erreicht"));
      t += StringFormat("  Trefferquote > 45 %% ........ %.1f %%  %s\n", s.winRate, (s.winRate > 45.0 ? "erreicht" : "nicht erreicht"));
      t += StringFormat("  Chance-Risiko >= 1:3 ....... eingestellt 1:%.1f, erzielt %.2f  %s\n", rewardRisk, s.payoff, (s.payoff >= 3.0 ? "erreicht" : "nicht erreicht"));
      t += StringFormat("  Max. Drawdown < 10 %% ....... %.2f %%  %s\n", s.maxDrawdownPct, (s.maxDrawdownPct < 10.0 ? "erreicht" : "nicht erreicht"));
      return t;
     }

   // @return Monatsübersicht als Text-Tabelle
   static string     MonthsText(const SMonthStats &months[])
     {
      string t = "Monat     Trades  Treffer  Ergebnis      Rendite\n";
      for(int i = 0; i < ArraySize(months); i++)
        {
         double wr = (months[i].trades > 0 ? 100.0 * months[i].wins / months[i].trades : 0.0);
         t += StringFormat("%04d-%02d  %6d  %6.1f%%  %10.2f  %8.2f %%\n",
                           months[i].year, months[i].month, months[i].trades, wr, months[i].net, months[i].returnPct);
        }
      return t;
     }

   // Schreibt Bericht (Text) und Monate (CSV) in den gemeinsamen Dateiordner
   // %APPDATA%\MetaQuotes\Terminal\Common\Files\<fileBase>_Bericht.txt / _Monate.csv
   // @return true bei Erfolg
   static bool       WriteFiles(const string fileBase, const string header, const SStatsSummary &s,
                                const SMonthStats &months[], const double rewardRisk)
     {
      int h = FileOpen(fileBase + "_Bericht.txt", FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(h == INVALID_HANDLE)
         return false;
      string body = header + "\n" + SummaryText(s) + "\n" + TargetsText(s, rewardRisk) + "\nMonatsbericht\n" + MonthsText(months);
      StringReplace(body, "\n", "\r\n");
      FileWriteString(h, body);
      FileClose(h);

      h = FileOpen(fileBase + "_Monate.csv", FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(h == INVALID_HANDLE)
         return false;
      FileWriteString(h, "Monat;Trades;Gewinner;Ergebnis;Kapital am Monatsanfang;Rendite %\r\n");
      for(int i = 0; i < ArraySize(months); i++)
         FileWriteString(h, StringFormat("%04d-%02d;%d;%d;%.2f;%.2f;%.2f\r\n", months[i].year, months[i].month,
                                         months[i].trades, months[i].wins, months[i].net, months[i].startCapital, months[i].returnPct));
      FileClose(h);
      return true;
     }
  };

#endif // TB_STATISTICS_MQH
