"""Baut aus exportierten Testläufen des Trend-Band EA einen grafischen HTML-Bericht
und zu jeder nummerierten Einstellung die passende Set-Datei.

Aufruf:
    python -I tools/build_backtest_report.py <Exportordner> <Zielordner> [--lauf 1] [--titel "..."]

    <Exportordner>  z. B. %APPDATA%/MetaQuotes/Terminal/Common/Files/TrendBandEA/Export/Lauf1
                    (eine CSV-Datei je Testlauf, geschrieben von CPassExporter im EA)
    <Zielordner>    hier entstehen:
                      Bericht_<Name>.html        eigenständige Datei, läuft ohne Internet und ohne Claude
                      Set-Dateien/<Nr>_....set   eine Set-Datei je Einstellung (Nummer = Nummer im Bericht)
                      Einstellungen.csv          alle Kennzahlen als Tabelle für Excel
    --lauf N        Laufnummer; die Einstellungen bekommen die Nummern N001, N002, ...

Nummerierung: Die Einstellungen werden nach den Werten sortiert, die sich zwischen den
Läufen unterscheiden (z. B. Signale, Filter, Risiko). Gleiche Daten ergeben also immer
dieselben Nummern. Die Magic Number in jeder Set-Datei ist "2026" + Nummer
(Nr. 1005 -> 20261005), damit mehrere Einstellungen nebeneinander laufen können.

Kennzahlen (gleiche Definitionen wie im EA, CStatistics):
    Drawdown       größter Rückgang der Kurve Startkapital + Ergebnisse vom Höchststand,
                   nur geschlossene Trades
    Monatsrendite  Ergebnis des Monats / Kontostand am Monatsanfang
    Ø Monat        (Endkapital / Startkapital) ^ (1 / Anzahl Monate) - 1  (mit Zinseszins)
"""
import csv
import html
import json
import math
import os
import sys
from datetime import datetime

# --- Bedeutung der Aufzählungen (müssen zu Core/Types.mqh passen) -------------------
LABELS = {
    "InpEntryMode": {0: "FLIP + Folgesignale", 1: "Nur Folgesignale", 2: "Nur FLIP"},
    "InpFilterPreset": {0: "Chart + M15 + H1", 1: "Nur Chart", 2: "Chart bis H4", 3: "Kein Filter", 4: "Eigene Liste"},
    "InpSlMode": {0: "Hinter dem Band", 1: "Prozent", 2: "Hoch/Tief", 3: "Punkte"},
    "InpLotMode": {0: "Feste Lots", 1: "Risiko in %"},
    "InpWarnMode": {0: "Streng", 1: "Nur Grundstatus", 2: "Früh"},
}
SHORT = {
    "InpEntryMode": {0: "FlipFolge", 1: "NurFolge", 2: "NurFlip"},
    "InpFilterPreset": {0: "M15H1", 1: "NurChart", 2: "BisH4", 3: "OhneFilter", 4: "Eigene"},
    "InpSlMode": {0: "StopBand", 1: "StopProzent", 2: "StopHochTief", 3: "StopPunkte"},
}
NAMES = {
    "InpEntryMode": "Signale", "InpFilterPreset": "Statusfilter", "InpRiskPercent": "Risiko je Trade",
    "InpRewardRisk": "Chance-Risiko", "InpSlMode": "Stop-Variante", "InpLotMode": "Losgröße",
    "InpFixedLots": "Feste Lots", "InpMartingale": "Martingale", "InpWarnMode": "Kreuzung",
    "InpUseVolFilter": "ATR-Filter", "InpUseErFilter": "Kaufman-Filter", "InpUseVolumeFilter": "Volumen-Filter",
    "InpUseAdxFilter": "ADX-Filter",
}
# Kurzname für Schalter im Set-Dateinamen: erscheint nur, wenn der Schalter an ist
BOOL_SHORT = {"InpUseVolFilter": "ATR", "InpUseErFilter": "KER", "InpUseVolumeFilter": "VOL", "InpUseAdxFilter": "ADX",
              "InpMartingale": "MART"}
SKIP_IN_DIFF = {"InpMagic", "InpExportTag", "InpComment"}
TIME_FMT = "%Y.%m.%d %H:%M:%S"


def num(v):
    """Text aus der Set-Datei als Zahl, sonst unverändert."""
    try:
        f = float(v)
        return int(f) if f.is_integer() else f
    except ValueError:
        return v


def label(key, value):
    """Lesbarer Wert einer Einstellung."""
    if value in ("true", "false"):
        return "an" if value == "true" else "aus"
    v = num(value)
    if key in LABELS and isinstance(v, int):
        return LABELS[key].get(v, str(v))
    if key == "InpRiskPercent":
        return f"{v:g} %".replace(".", ",")
    if key == "InpRewardRisk":
        return f"1:{v:g}".replace(".", ",") if v else "ohne Ziel"
    if isinstance(v, float):
        return f"{v:g}".replace(".", ",")
    return str(v)


def read_export(path):
    """Liest eine Exportdatei: Kopfdaten, Einstellungen (Reihenfolge erhalten), Trades."""
    meta, settings, trades = {}, [], []
    with open(path, encoding="cp1252") as f:
        for line in f:
            line = line.rstrip("\r\n")
            if line.startswith("#SET:"):
                k, _, v = line[5:].partition("=")
                settings.append((k, v))
            elif line.startswith("#"):
                k, _, v = line[1:].partition("=")
                meta[k] = v
            elif line.startswith("Schliesszeit") or not line.strip():
                continue
            else:
                p = line.split(";")
                trades.append({
                    "close": datetime.strptime(p[0], TIME_FMT), "open": datetime.strptime(p[1], TIME_FMT),
                    "dir": int(p[2]), "lots": float(p[3]), "entry": float(p[4]), "exit": float(p[5]),
                    "net": float(p[6]),
                })
    trades.sort(key=lambda t: t["close"])
    return meta, settings, trades


def month_keys(start, end):
    """Alle Kalendermonate von start bis end als (Jahr, Monat)."""
    y, m = start.year, start.month
    out = []
    while (y, m) <= (end.year, end.month):
        out.append((y, m))
        m += 1
        if m == 13:
            y, m = y + 1, 1
    return out


def weekdays_between(a, b):
    """Anzahl Werktage (Mo-Fr) von a bis b, als Näherung für Handelstage."""
    days = (b.date() - a.date()).days + 1
    full, rest = divmod(days, 7)
    count = full * 5
    start_wd = a.weekday()
    for i in range(rest):
        if (start_wd + i) % 7 < 5:
            count += 1
    return max(count, 1)


def stats(meta, trades):
    """Alle Kennzahlen eines Laufs."""
    start = float(meta.get("START", 10000))
    t_from = datetime.strptime(meta["FROM"], TIME_FMT)
    t_to = datetime.strptime(meta["TO"], TIME_FMT)
    eq, peak, max_dd, max_dd_abs = start, start, 0.0, 0.0
    min_eq = start
    peak_time, max_under_days = t_from, 0     # längste Zeit vom Höchststand bis zum nächsten neuen Höchststand
    curve = [[t_from.strftime("%Y-%m-%d %H:%M"), round(start, 2)]]
    wins = losses = streak = max_streak = wstreak = max_wstreak = 0
    gp = gl = 0.0
    rets = []
    per_month = {}
    for t in trades:
        p = t["net"]
        rets.append(p / eq if eq > 0 else 0.0)
        key = (t["close"].year, t["close"].month)
        mo = per_month.setdefault(key, {"trades": 0, "wins": 0, "net": 0.0, "start": eq})
        mo["trades"] += 1
        mo["net"] += p
        if p >= 0:
            wins += 1
            gp += p
            streak = 0
            wstreak += 1
            max_wstreak = max(max_wstreak, wstreak)
            mo["wins"] += 1
        else:
            losses += 1
            gl -= p
            streak += 1
            wstreak = 0
            max_streak = max(max_streak, streak)
        eq += p
        min_eq = min(min_eq, eq)
        if eq > peak:
            max_under_days = max(max_under_days, (t["close"] - peak_time).days)
            peak, peak_time = eq, t["close"]
        if peak - eq > max_dd_abs:
            max_dd_abs = peak - eq
        if peak > 0:
            max_dd = max(max_dd, (peak - eq) / peak * 100)
        curve.append([t["close"].strftime("%Y-%m-%d %H:%M"), round(eq, 2)])
    # Liegt der Kontostand am Testende noch unter dem letzten Höchststand, zählt auch diese Phase.
    max_under_days = max(max_under_days, (t_to - peak_time).days) if eq < peak else max_under_days

    # Monate mit Kontostand am Monatsanfang (auch Monate ohne Trades)
    months, bal = [], start
    for (y, m) in month_keys(t_from, t_to):
        mo = per_month.get((y, m))
        if mo:
            ret = mo["net"] / mo["start"] * 100 if mo["start"] > 0 else 0.0
            months.append({"m": f"{y}-{m:02d}", "trades": mo["trades"], "wins": mo["wins"], "net": round(mo["net"], 2),
                           "startBal": round(mo["start"], 2), "ret": round(ret, 2)})
            bal = mo["start"] + mo["net"]
        else:
            months.append({"m": f"{y}-{m:02d}", "trades": 0, "wins": 0, "net": 0.0, "startBal": round(bal, 2), "ret": 0.0})
    # Ein angefangener letzter Monat (z. B. nur der 1. November) zählt nicht mit.
    if months and months[-1]["trades"] == 0 and t_to.day <= 2:
        months.pop()

    n = len(trades)
    final = eq
    n_months = max(len(months), 1)
    avg_month = ((final / start) ** (1 / n_months) - 1) * 100 if final > 0 else -100.0
    traded = [mo for mo in months if mo["trades"] > 0]
    pos_rets = [mo["ret"] for mo in months if mo["ret"] > 0]
    neg_rets = [mo["ret"] for mo in months if mo["ret"] < 0]
    pos, neg = len(pos_rets), len(neg_rets)
    # Minusmonate in Folge und Monate, die unter dem Startkapital enden
    neg_row = max_neg_row = 0
    below_start = 0
    for mo in months:
        neg_row = neg_row + 1 if mo["ret"] < 0 else 0
        max_neg_row = max(max_neg_row, neg_row)
        if mo["startBal"] + mo["net"] < start:
            below_start += 1

    # Jahre: je 12 Monate ab Testbeginn (Jahr 1 = erste 12 Monate)
    years = []
    for i in range(0, len(months), 12):
        chunk = months[i:i + 12]
        if not chunk:
            continue
        s_bal = chunk[0]["startBal"]
        net = sum(mo["net"] for mo in chunk)
        years.append({"label": f"{chunk[0]['m']} bis {chunk[-1]['m']}", "net": round(net, 2),
                      "ret": round(net / s_bal * 100, 2) if s_bal > 0 else 0.0,
                      "trades": sum(mo["trades"] for mo in chunk)})

    sharpe = 0.0
    if n >= 2:
        mean = sum(rets) / n
        var = sum((r - mean) ** 2 for r in rets) / (n - 1)
        if var > 0:
            years_span = max((t_to - t_from).days / 365.25, 1 / 52)
            sharpe = mean / math.sqrt(var) * math.sqrt(n / years_span)

    return {
        "start": start, "final": round(final, 2), "netPct": round((final - start) / start * 100, 2),
        "net": round(final - start, 2), "trades": n, "wins": wins, "losses": losses,
        "winRate": round(wins / n * 100, 1) if n else 0.0,
        "pf": round(gp / gl, 2) if gl > 0 else (99.0 if gp > 0 else 0.0),
        "avgWin": round(gp / wins, 2) if wins else 0.0, "avgLoss": round(gl / losses, 2) if losses else 0.0,
        "payoff": round((gp / wins) / (gl / losses), 2) if wins and losses else 0.0,
        "expectancy": round((gp - gl) / n, 2) if n else 0.0,
        "maxDd": round(max_dd, 2), "maxDdAbs": round(max_dd_abs, 2), "maxStreak": max_streak,
        "maxWinStreak": max_wstreak,
        "tradesPerMonth": round(n / n_months, 1), "tradesPerDay": round(n / weekdays_between(t_from, t_to), 2),
        "avgPosMonth": round(sum(pos_rets) / pos, 2) if pos else 0.0,
        "avgNegMonth": round(sum(neg_rets) / neg, 2) if neg else 0.0,
        "maxNegMonthsRow": max_neg_row, "monthsBelowStart": below_start,
        "minBalPct": round((min_eq - start) / start * 100, 2), "maxUnderDays": max_under_days,
        "avgMonth": round(avg_month, 2), "monthsPos": pos, "monthsNeg": neg, "monthsTotal": len(months),
        "monthsTraded": len(traded),
        "worstMonth": round(min((mo["ret"] for mo in months), default=0.0), 2),
        "bestMonth": round(max((mo["ret"] for mo in months), default=0.0), 2),
        "sharpe": round(sharpe, 2), "years": years, "months": months, "curve": curve,
        "from": t_from.strftime("%d.%m.%Y"), "to": t_to.strftime("%d.%m.%Y"),
    }


def sim_trades(meta, settings, trades):
    """Daten für den Kamikaze-Simulator im Bericht.

    Jeder Trade wird in ein Vielfaches des eingesetzten Risikos umgerechnet (R):
        R = Ergebnis / (Kontostand vor dem Trade x Risiko %)
    Damit lässt sich derselbe Handelsverlauf mit jedem anderen Risiko, Neustart-Rhythmus
    und Martingale nachrechnen, ohne den Strategietester erneut laufen zu lassen.
    Zusätzlich: Stop-Abstand in Kurspunkten (für die Margin-Prüfung) und Einstiegskurs.
    @return Liste [Zeit, R, Stop-Abstand, Einstiegskurs] oder None, wenn der Lauf nicht mit
            "Risiko in %" ohne Martingale gerechnet wurde (dann ist R nicht bestimmbar).
    """
    s = dict(settings)
    if s.get("InpLotMode") != "1" or s.get("InpMartingale") == "true":
        return None
    risk = float(s.get("InpRiskPercent", "0")) / 100.0
    if risk <= 0:
        return None
    bal = float(meta.get("START", 10000))
    out = []
    for t in trades:
        risk_money = bal * risk
        r = t["net"] / risk_money if risk_money > 0 else 0.0
        move = abs(t["exit"] - t["entry"])
        dist = move / abs(r) if abs(r) >= 0.3 and move > 0 else 0.0
        out.append([t["close"].strftime("%Y-%m-%d %H:%M"), round(r, 4), round(dist, 3), round(t["entry"], 3)])
        bal += t["net"]
    return out


def write_set(path, nr, settings, run_title):
    """Schreibt eine Set-Datei (UTF-16 LE wie MetaTrader) mit eigener Magic Number."""
    lines = [f"; Trend-Band EA - Einstellung Nr. {nr} aus {run_title}",
             f"; Erzeugt von tools/build_backtest_report.py am {datetime.now():%d.%m.%Y %H:%M}"]
    for k, v in settings:
        if k == "InpMagic":
            v = f"2026{nr}"
        elif k == "InpExportTag":
            v = ""
        lines.append(f"{k}={v}")
    with open(path, "w", encoding="utf-16", newline="\r\n") as f:
        f.write("\n".join(lines) + "\n")


def main():
    args = sys.argv[1:]
    if len(args) < 2:
        print(__doc__)
        sys.exit(1)
    src, dst = args[0], args[1]
    run_no = int(args[args.index("--lauf") + 1]) if "--lauf" in args else 1
    run_title = args[args.index("--titel") + 1] if "--titel" in args else f"Lauf {run_no}"
    # --empfehlung N: diese Nummer wird im Bericht markiert und vorausgewählt (mehrere mit Komma)
    recommend = [int(x) for x in args[args.index("--empfehlung") + 1].split(",")] if "--empfehlung" in args else []
    # --datei NAME: Dateiname des Berichts (Bericht_TrendBandEA_<NAME>.html), sonst aus dem Titel
    file_tag = args[args.index("--datei") + 1] if "--datei" in args else run_title.replace(" ", "")
    files = sorted(f for f in os.listdir(src) if f.lower().endswith(".csv"))
    if not files:
        print("Keine Exportdateien gefunden in", src)
        sys.exit(1)

    runs = []
    for f in files:
        meta, settings, trades = read_export(os.path.join(src, f))
        runs.append({"file": f, "meta": meta, "settings": settings, "trades": trades})

    # Welche Einstellungen unterscheiden sich zwischen den Läufen?
    keys = [k for k, _ in runs[0]["settings"]]
    varying = [k for k in keys if k not in SKIP_IN_DIFF and len({dict(r["settings"]).get(k) for r in runs}) > 1]
    common = [(k, v) for k, v in runs[0]["settings"] if k not in varying and k not in SKIP_IN_DIFF]
    runs.sort(key=lambda r: tuple(num(dict(r["settings"]).get(k, "")) for k in varying))

    os.makedirs(os.path.join(dst, "Set-Dateien"), exist_ok=True)
    rows = []
    for i, r in enumerate(runs, start=1):
        nr = run_no * 1000 + i
        s = dict(r["settings"])
        st = stats(r["meta"], r["trades"])
        parts = []
        for k in varying:
            v = num(s[k])
            if k in BOOL_SHORT:
                if s[k] == "true":
                    parts.append(BOOL_SHORT[k])
                continue
            if k in SHORT and isinstance(v, int):
                parts.append(SHORT[k].get(v, f"{k[3:]}{v}"))
            elif k == "InpRiskPercent":
                parts.append(f"R{v:g}".replace(".", "-"))
            elif k == "InpRewardRisk":
                parts.append(f"CRV1zu{v:g}".replace(".", "-"))
            else:
                parts.append(f"{k[3:]}{v}".replace(".", "-"))
        sym = r["meta"].get("SYMBOL", "")
        tf = r["meta"].get("TF", "")
        set_name = f"{nr}_TrendBandEA_{sym}_{tf}_" + ("_".join(parts) if parts else "OhneZusatzfilter") + ".set"
        write_set(os.path.join(dst, "Set-Dateien", set_name), nr, r["settings"], run_title)
        rr = num(s.get("InpRewardRisk", "0"))
        rows.append({"nr": nr, "set": set_name, "magic": f"2026{nr}",
                     "rr": f"1:{rr:g}".replace(".", ",") if rr else "ohne Ziel",
                     "params": {NAMES.get(k, k[3:]): label(k, s[k]) for k in varying},
                     "raw": {k: num(s[k]) for k in varying},
                     "sim": sim_trades(r["meta"], r["settings"], r["trades"]), **st})

    # Kennzahlen als CSV für Excel
    with open(os.path.join(dst, "Einstellungen.csv"), "w", encoding="cp1252", newline="") as f:
        w = csv.writer(f, delimiter=";")
        pnames = [NAMES.get(k, k[3:]) for k in varying]
        rr_is_param = "InpRewardRisk" in varying   # dann steht Chance-Risiko schon bei den Parametern
        w.writerow(["Nr", *pnames, *([] if rr_is_param else ["Chance-Risiko"]), "Trades", "Trades pro Monat", "Trades pro Tag", "Trefferquote %",
                    "Profit-Faktor", "Netto %", "Ø Monat %", "Max. Drawdown %", "Plusmonate", "Minusmonate",
                    "Ø Plusmonat %", "Ø Minusmonat %", "Schlechtester Monat %", "Bester Monat %",
                    "Verluste in Folge (max)", "Gewinne in Folge (max)", "Minusmonate in Folge (max)",
                    "Tiefster Kontostand vs. Start %", "Monate unter Startkapital", "Längste Erholungszeit (Tage)", "Set-Datei"])
        for row in rows:
            w.writerow([row["nr"], *[row["params"][p] for p in pnames], *([] if rr_is_param else [row["rr"]]), row["trades"], f"{row['tradesPerMonth']:.1f}",
                        f"{row['tradesPerDay']:.2f}", f"{row['winRate']:.1f}", f"{row['pf']:.2f}", f"{row['netPct']:.1f}",
                        f"{row['avgMonth']:.2f}", f"{row['maxDd']:.1f}", row["monthsPos"], row["monthsNeg"],
                        f"{row['avgPosMonth']:.2f}", f"{row['avgNegMonth']:.2f}", f"{row['worstMonth']:.1f}",
                        f"{row['bestMonth']:.1f}", row["maxStreak"], row["maxWinStreak"], row["maxNegMonthsRow"],
                        f"{row['minBalPct']:.1f}", row["monthsBelowStart"], row["maxUnderDays"], row["set"]])

    meta0 = runs[0]["meta"]
    data = {
        "title": run_title, "symbol": meta0.get("SYMBOL", ""), "tf": meta0.get("TF", ""),
        "from": rows[0]["from"], "to": rows[0]["to"], "start": rows[0]["start"],
        "created": datetime.now().strftime("%d.%m.%Y %H:%M"),
        "paramNames": [NAMES.get(k, k[3:]) for k in varying],
        "common": [[NAMES.get(k, k), label(k, v)] for k, v in common if k in NAMES],
        "recommend": recommend,
        "rows": rows,
    }
    tpl_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "report_template.html")
    with open(tpl_path, encoding="utf-8") as f:
        tpl = f.read()
    page = tpl.replace("__TITLE__", html.escape(f"Trend-Band EA – Backtest {run_title}"))
    page = page.replace("__DATA__", json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/"))
    out = os.path.join(dst, f"Bericht_TrendBandEA_{file_tag}.html")
    with open(out, "w", encoding="utf-8") as f:
        f.write(page)
    print(f"{len(rows)} Einstellungen -> {out}")
    print("Unterschiedliche Einstellungen:", ", ".join(data["paramNames"]))
    for row in sorted(rows, key=lambda x: -x["netPct"])[:6]:
        print(f"  Nr {row['nr']}: {row['params']}  Netto {row['netPct']:.1f} %  DD {row['maxDd']:.1f} %  PF {row['pf']:.2f}  "
              f"Ø Monat {row['avgMonth']:.2f} %  Monate +{row['monthsPos']}/-{row['monthsNeg']}")


if __name__ == "__main__":
    main()
