"""
Trend-Band EA - Gesamtbericht aller Backtests in EINER HTML-Datei.

Liest jeden Bericht MT5/Backtests/*/Bericht_*.html, baut oben eine Übersicht
(Lauf, Markt, Zeitraum, Empfehlung, beste Einstellung) und hängt darunter jeden
Lauf als aufklappbaren, vollständigen Bericht an. Ein Bericht wird erst beim
Aufklappen geladen, damit Firefox auf einem schwachen PC flüssig bleibt.
Die Originalberichte bleiben unverändert liegen.

Aufruf:  python -I tools/build_all_reports.py
Ergebnis: MT5/Backtests/Alle_Backtests_TrendBandEA.html
"""
import html
import json
import re
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent           # ...\MT5
BT = ROOT / "Backtests"
OUT = BT / "Alle_Backtests_TrendBandEA.html"

# Alle bisherigen Läufe liefen mit Model=1. Bei neuen Läufen hier anpassen.
TEST_METHOD = "1-Minute-OHLC (keine echten Ticks)"

# Gleiche Darstellungs-Korrekturen wie in tools/report_template.html,
# damit auch die alten Berichte schmale, zweizeilige Spalten bekommen.
FIXES = [
    (".wrap{max-width:1280px;", ".wrap{max-width:none;"),
    ("th.l,td.l{text-align:left}", "th.l,td.l{text-align:left} td.l{white-space:normal;overflow-wrap:anywhere;min-width:40px}"),
    ("th,td{padding:6px 8px;", "th,td{padding:5px 4px;"),
    ("th{position:sticky;top:0;", "th{white-space:pre-line;vertical-align:bottom;line-height:1.25;position:sticky;top:0;"),
    ("t: 'Trades / Monat'", "t: 'Trades\\n/ Monat'"), ("t: 'Ø Monat'", "t: 'Ø\\nMonat'"),
    ("t: 'Max. DD'", "t: 'Max.\\nDD'"), ("t: 'Monate +/−'", "t: 'Monate\\n+/−'"),
    ("t: 'Ø Plusmonat'", "t: 'Ø Plus-\\nmonat'"), ("t: 'Ø Minusmonat'", "t: 'Ø Minus-\\nmonat'"),
    ("t: 'Schlechtester Monat'", "t: 'Schlechtester\\nMonat'"),
    ("t: 'Verluste in Folge'", "t: 'Verluste\\nin Folge'"), ("t: 'Gewinne in Folge'", "t: 'Gewinne\\nin Folge'"),
    ("t: 'Chance-Risiko'}", "t: 'Chance-\\nRisiko'}"), ("t: 'Set-Datei', l: true", "t: 'Set-\\nDatei', l: true"),
]

# Kamikaze-Ergebnisse (EA 1.04, Gold M5, aus Dokumentation 10.8)
KAMIKAZE = [
    ("K1", "2 % + Martingale ×2, 3 Stufen, Monat", "52 %", "26 %", "19 / 4", "−35 %", "+249 %"),
    ("K2", "5 % + Martingale ×2, 3 Stufen, Monat", "137 %", "56 %", "17 / 6", "−83 %", "+808 %"),
    ("K3", "10 %, Monat", "81 %", "28 %", "15 / 8", "−35 %", "+832 %"),
    ("K4", "20 %, Monat", "276 %", "47 %", "13 / 10", "−65 %", "+4517 %"),
    ("K5", "10 %, Tag (Werte je Tag)", "10 %", "−1,8 %", "62 / 73 Tage", "−34 %", "+122 %"),
]


def num(v, d=1, sign=False):
    s = f"{v:+,.{d}f}" if sign else f"{v:,.{d}f}"
    return s.replace(",", "X").replace(".", ",").replace("X", ".")


def lauf_nr(folder):
    m = re.search(r"Lauf(\d+)", folder.name)
    return int(m.group(1)) if m else 999


def load(report):
    t = report.read_text(encoding="utf-8")
    m = re.search(r"const DATA = (\{.*?\});\n", t, re.S)
    data = json.loads(m.group(1))
    for a, b in FIXES:
        t = t.replace(a, b)
    note = f'<p class="sub"><b>Testmethode:</b> {TEST_METHOD}</p>'
    t = t.replace('<p class="sub" id="hSub"></p>', '<p class="sub" id="hSub"></p>' + note, 1)
    return data, t


def row_stats(r):
    return (f"<td>{r['nr']}</td><td class='{ 'pos' if r['netPct']>=0 else 'neg'}'>{num(r['netPct'],0,True)} %</td>"
            f"<td>{num(r['avgMonth'],1,True)} %</td><td>{num(r['maxDd'])} %</td><td>{num(r['pf'],2)}</td>"
            f"<td>{r['monthsPos']} / {r['monthsNeg']}</td><td>{num(r['worstMonth'],1,True)} %</td>")


def main():
    runs = []
    for folder in sorted(BT.iterdir(), key=lauf_nr):
        reps = sorted(folder.glob("Bericht_*.html")) if folder.is_dir() else []
        if reps:
            data, page = load(reps[0])
            runs.append((folder, reps[0], data, page))

    ov, sections, pages = [], [], []
    for i, (folder, rep, d, page) in enumerate(runs):
        rows = d["rows"]
        best = max(rows, key=lambda r: r["netPct"])
        rec = [r for r in rows if r["nr"] in d.get("recommend", [])]
        recs = rec[0] if rec else None
        rel = rep.relative_to(BT).as_posix()
        ov.append(
            f"<tr><td class='l'><a href='#lauf{i}'>{html.escape(d['title'])}</a></td>"
            f"<td class='l'>{d['symbol']} {d['tf']}</td><td class='l'>{d['from']} – {d['to']}</td><td>{len(rows)}</td>"
            f"<td class='l'>{', '.join(str(r['nr']) for r in rec) or '–'}</td>"
            + (row_stats(recs) if recs else "<td colspan='7' class='l small'>keine Empfehlung</td>")
            + row_stats(best) + "</tr>")
        sections.append(
            f"<details id='lauf{i}' data-i='{i}'><summary><b>{html.escape(d['title'])}</b>"
            f" <span class='small'>· {len(rows)} Einstellungen · {d['from']} – {d['to']} · Ordner {html.escape(folder.name)}</span></summary>"
            f"<p class='small'>Originaldatei: <code>MT5\\Backtests\\{html.escape(rel.replace('/', chr(92)))}</code></p>"
            f"<div class='frame'></div></details>")
        pages.append(page)

    kami = "".join("<tr>" + "".join(f"<td class='{'l' if j < 2 else ''}'>{html.escape(c)}</td>" for j, c in enumerate(k)) + "</tr>"
                   for k in KAMIKAZE)
    pages_js = json.dumps(pages, ensure_ascii=False).replace("</", "<\\/")
    stat_h = ("<th>Nr.</th><th>Netto</th><th>Ø\nMonat</th><th>Max.\nDD</th><th>PF</th><th>Monate\n+/−</th><th>Schlechtester\nMonat</th>")

    out = f"""<!doctype html>
<html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Alle Backtests TrendBandEA</title>
<style>
:root{{--page:#f6f7f9;--surface:#fff;--surface-2:#eef1f5;--ink:#1d2430;--ink-2:#5b6575;--border:#dde2ea;--pos:#0a8a0a;--neg:#d14b4b;--accent:#2f74c8}}
@media (prefers-color-scheme:dark){{:root{{--page:#14171c;--surface:#1c2027;--surface-2:#252a33;--ink:#e6e9ee;--ink-2:#a3acba;--border:#323844;--pos:#3fbf3f;--neg:#ef7a7a;--accent:#6aa6f0}}}}
*{{box-sizing:border-box}} body{{margin:0;background:var(--page);color:var(--ink);font:14px/1.45 system-ui,"Segoe UI",sans-serif}}
.wrap{{padding:20px 16px 60px}} h1{{font-size:22px;margin:0 0 4px}} h2{{font-size:17px;margin:26px 0 10px}}
.small{{color:var(--ink-2);font-size:12px}} .card{{background:var(--surface);border:1px solid var(--border);border-radius:10px;padding:12px 16px;margin:10px 0}}
.warn{{border-left:4px solid #d9a400}} a{{color:var(--accent)}}
.tw{{overflow-x:auto;border:1px solid var(--border);border-radius:10px;background:var(--surface)}}
table{{border-collapse:collapse;width:100%;font-variant-numeric:tabular-nums}}
th,td{{padding:5px 7px;border-bottom:1px solid var(--border);text-align:right}}
th{{background:var(--surface-2);font-size:12px;color:var(--ink-2);white-space:pre-line;vertical-align:bottom;line-height:1.25}}
td{{white-space:nowrap}} .l{{text-align:left}} td.l{{white-space:normal}} .pos{{color:var(--pos)}} .neg{{color:var(--neg)}}
th.grp{{text-align:center;border-left:2px solid var(--border)}}
details{{background:var(--surface);border:1px solid var(--border);border-radius:10px;margin:10px 0;padding:8px 12px}}
summary{{cursor:pointer;font-size:15px;padding:4px 0}} iframe{{width:100%;border:0;display:block;min-height:400px}}
</style></head><body><div class="wrap">
<h1>Alle Backtests · Trend-Band EA (MT5)</h1>
<p class="small">Erstellt {datetime.now():%d.%m.%Y %H:%M} · {len(runs)} Läufe · Startkapital 10.000 · Die Originalberichte bleiben in ihren Ordnern unter MT5\\Backtests.</p>
<div class="card warn"><b>Testmethode aller Läufe: {TEST_METHOD}.</b> Das ist nicht die genaueste Methode.
Die besten Einstellungen müssen noch mit <b>„Jeder Tick basierend auf echten Ticks“</b> bestätigt werden, besonders bei hohem Risiko.</div>

<h2>Übersicht</h2>
<div class="tw"><table><thead>
<tr><th class="l" rowspan="2">Lauf</th><th class="l" rowspan="2">Markt</th><th class="l" rowspan="2">Zeitraum</th><th rowspan="2">Ein-\nstellungen</th><th class="l" rowspan="2">Emp-\nfohlen</th>
<th class="grp" colspan="7">Empfohlene Einstellung</th><th class="grp" colspan="7">Höchster Gewinn (nur zum Vergleich)</th></tr>
<tr>{stat_h}{stat_h}</tr></thead><tbody>{''.join(ov)}</tbody></table></div>

<h2>Kamikaze-Modus (Gold M5, EA 1.04, Grundlage Nr. 4010)</h2>
<p class="small">Monatsergebnis in % des Spielkapitals (10.000 je Monat). Set-Dateien: MT5\\Backtests\\2026-11-14_Kamikaze_XAUUSD_M5\\Set-Dateien</p>
<div class="tw"><table><thead><tr><th class="l">Set</th><th class="l">Einstellung</th><th>Ø\nMonat</th><th>Median\nMonat</th><th>Monate\n+ / −</th><th>Schlechtester\nMonat</th><th>Bester\nMonat</th></tr></thead>
<tbody>{kami}</tbody></table></div>

<h2>Alle Läufe im Detail <span class="small">(zum Öffnen anklicken)</span></h2>
{''.join(sections)}
</div>
<script>
const PAGES = {pages_js};
function fit(f) {{ try {{ f.style.height = f.contentDocument.documentElement.scrollHeight + 'px'; }} catch (e) {{}} }}
document.querySelectorAll('details[data-i]').forEach(d => d.addEventListener('toggle', () => {{
  const box = d.querySelector('.frame');
  if (!d.open || box.firstChild) return;
  const f = document.createElement('iframe');
  f.srcdoc = PAGES[+d.dataset.i];
  f.onload = () => {{ fit(f); new ResizeObserver(() => fit(f)).observe(f.contentDocument.body); }};
  box.appendChild(f);
}}));
if (location.hash) {{ const d = document.querySelector(location.hash); if (d) d.open = true; }}
document.querySelectorAll('a[href^="#lauf"]').forEach(a => a.addEventListener('click', () => {{ document.querySelector(a.getAttribute('href')).open = true; }}));
</script></body></html>"""
    with open(OUT, "w", encoding="utf-8") as fh:   # in Stücken: wenig Arbeitsspeicher nötig
        for k in range(0, len(out), 1_000_000):
            fh.write(out[k:k + 1_000_000])
    print(f"{OUT}  ({OUT.stat().st_size / 1e6:.1f} MB, {len(runs)} Läufe)")


if __name__ == "__main__":
    main()
