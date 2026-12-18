"""Erzeugt die Website-Seiten (Uebersicht, Liste, Daten, Bilder) aus den Backtest-Berichten.

Aufruf:  python build_website.py <Ordner einer vorhandenen EA-Seite als CSS-Vorlage> <Zielordner>
"""
import glob, html, json, os, re, shutil, sys
from datetime import datetime
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TPL, OUT = sys.argv[1], sys.argv[2]
REPO = 'https://github.com/VrilyaSSLuxion/TrendBandEA-MT5'
PAGES = 'https://vrilyassluxion.github.io/TrendBandEA-MT5/'
os.makedirs(os.path.join(OUT, 'img'), exist_ok=True)
DT = lambda s: datetime.strptime(s[:16], '%Y-%m-%d %H:%M')


def load():
    """Liest alle Laeufe; gibt (Tests fuer die Seite, Original-Zeilen nach Nummer) zurueck."""
    tests, raw, runs = [], {}, []
    for f in glob.glob(os.path.join(ROOT, 'Backtests', '*', 'Bericht_*.html')):
        d = json.loads(re.search(r'const DATA = (\{.*?\});\s*\n', open(f, encoding='utf-8').read(), re.S).group(1))
        folder = os.path.basename(os.path.dirname(f)); lauf = int(re.search(r'Lauf(\d+)', folder).group(1))
        sets = {os.path.basename(p): os.path.relpath(p, ROOT).replace('\\', '/') for p in glob.glob(os.path.join(os.path.dirname(f), '**', '*.set'), recursive=True)}
        market = {'XAUUSD': 'Gold', 'BTCUSD': 'BTC'}[d['symbol']]
        runs.append((lauf, market, d['tf'], len(d['rows']), os.path.relpath(f, ROOT).replace('\\', '/'), d['from'], d['to'], d['rows']))
        for r in d['rows']:
            t0 = DT(r['curve'][0][0]); c = r['curve']; step = max(1, len(c) // 70)
            pts = c[::step] + ([c[-1]] if (len(c) - 1) % step else [])
            label = ' · '.join(f'{k} {v}' for k, v in r['params'].items())
            if 'Chance-Risiko' not in r['params']: label += f" · Ziel {r['rr']}"
            tests.append(dict(n=r['nr'], r=lauf, l=label, s=market, t=d['tf'], a=d['from'], b=d['to'], g=round(r['netPct'], 1), p=r['pf'], w=r['maxDd'],
                x=r['trades'], y=r['tradesPerMonth'], u=r['monthsPos'], k=r['monthsTotal'], cl=r['maxStreak'], h=r['winRate'], z=r['worstMonth'],
                m0=r['months'][0]['m'], m=[round(m['ret'], 1) for m in r['months']], f=sets.get(r['set'], ''),
                c=[[round((DT(p[0]) - t0).total_seconds() / 86400, 1), round(p[1])] for p in pts]))
            raw[r['nr']] = r
    return sorted(tests, key=lambda t: (t['r'], t['n'])), raw, sorted(runs, key=lambda r: r[0])


TESTS, RAW, RUNS = load()
assert len({t['n'] for t in TESTS}) == len(TESTS), 'doppelte Nummern'
assert all(t['f'] for t in TESTS), 'Set-Datei fehlt: %s' % [t['n'] for t in TESTS if not t['f']][:5]
open(os.path.join(OUT, 'daten.js'), 'w', encoding='utf-8').write('// erzeugt von build_website.py\nconst TESTS=' + json.dumps(TESTS, ensure_ascii=False, separators=(',', ':')) + ';\n')

# ---------- Zahlen und Bilder ----------
num = lambda v, n=0: f'{abs(v):,.{n}f}'.replace(',', 'X').replace('.', ',').replace('X', '.')
pct = lambda v, n=0: num(0, n) + ' %' if round(v, n) == 0 else ('+' if v > 0 else '−' if v < 0 else '') + num(v, n) + ' %'
cls = lambda v: 'pos' if v > 0 else 'neg' if v < 0 else ''
MON = ['Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez']
plt.rcParams.update({'figure.facecolor': '#0d0710', 'axes.facecolor': '#0d0710', 'axes.edgecolor': '#3a2747', 'text.color': '#f4eef8', 'axes.labelcolor': '#d9cfe2',
                     'xtick.color': '#d9cfe2', 'ytick.color': '#d9cfe2', 'font.size': 13, 'grid.color': '#2a1b33', 'font.family': 'Segoe UI'})


def save(fig, name):
    fig.tight_layout(); fig.savefig(os.path.join(OUT, 'img', name), dpi=110, pil_kwargs={'quality': 88}); plt.close(fig)


def equity(nr, name, title, color):
    r = RAW[nr]; fig, ax = plt.subplots(figsize=(11, 6))
    ax.step([DT(c[0]) for c in r['curve']], [c[1] for c in r['curve']], where='post', color=color, lw=2.4)
    ax.axhline(10000, color='#6f6479', ls='--', lw=1); ax.grid(True); ax.set_title(title, fontsize=17, fontweight='bold', loc='left', pad=12)
    ax.set_yscale('log'); ticks = [t for t in (10000, 15000, 20000, 30000, 50000, 100000) if t <= r['final'] * 1.15]
    ax.yaxis.set_major_locator(matplotlib.ticker.FixedLocator(ticks)); ax.yaxis.set_minor_locator(matplotlib.ticker.NullLocator())
    ax.yaxis.set_major_formatter(lambda v, _: num(v)); ax.set_ylabel('Kontostand (logarithmisch)')
    ax.annotate(f"{num(r['final'])}", (DT(r['curve'][-1][0]), r['final']), textcoords='offset points', xytext=(-8, 8), ha='right', color=color, fontweight='bold')
    save(fig, name)


def months(nr, name, title):
    r = RAW[nr]; v = [m['ret'] for m in r['months']]; fig, ax = plt.subplots(figsize=(11, 6))
    ax.bar(range(len(v)), v, color=['#33d39a' if x > 0 else '#ef4d5a' for x in v]); ax.axhline(0, color='#a397ae', lw=1); ax.grid(True, axis='y'); ax.set_axisbelow(True)
    ax.set_xticks(range(len(v)), [MON[int(m['m'][5:]) - 1] + ' ' + m['m'][2:4] for m in r['months']], rotation=60, ha='right', fontsize=11)
    ax.yaxis.set_major_formatter(lambda x, _: f'{x:.0f} %'); ax.set_title(title, fontsize=17, fontweight='bold', loc='left', pad=12); save(fig, name)


equity(4010, 'gold-kurve.jpg', 'Nr. 4010 · Gold M5 · 2 % Risiko je Trade', '#f6c453')
months(4010, 'gold-monate.jpg', 'Nr. 4010 · Gold M5 · Ergebnis je Monat')
equity(8001, 'btc-kurve.jpg', 'Nr. 8001 · BTC M15 · 2 % Risiko je Trade', '#33d39a')

# ---------- Bausteine der Seiten ----------
src = open(os.path.join(TPL, 'liste.html'), encoding='utf-8').read()
STYLE = re.search(r'<style>.*?</style>', src, re.S).group(0).replace('WealthWarriors EA', 'Trend-Band EA')
shutil.copy(os.path.join(TPL, 'zoom.js'), os.path.join(OUT, 'zoom.js'))


def head(title, desc):
    return f'''<!doctype html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
<link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<link rel="stylesheet" href="../../links.css">
<link rel="stylesheet" href="../../nav.css">
{STYLE}
</head>
<body>
<div class="page">
  <nav class="apptabs" id="siteNav" data-page="tools"></nav>
'''


T = {t['n']: t for t in TESTS}; N = len(TESTS); plus = sum(t['g'] > 0 for t in TESTS); trades = sum(t['x'] for t in TESTS)


def setcard(nr, title, rule, note):
    r, t = RAW[nr], T[nr]; y = r['years']
    mo = ''.join(f'<span class="{cls(m["ret"])}">{MON[int(m["m"][5:]) - 1]} {m["m"][2:4]} {pct(m["ret"])}</span>' for m in r['months'])
    return f'''<div class="ov-card"><h3><b class="nr">Nr. {nr}</b>{title}</h3><p>{rule}</p>
      <div class="kz"><span><b class="pos">{pct(r['netPct'])}</b>in 24 Monaten</span><span><b>{num(r['pf'], 2)}</b>Profitfaktor</span><span><b>{num(r['maxDd'], 1)} %</b>größter Rückgang</span><span><b>{num(r['tradesPerMonth'], 1)}</b>Trades/Monat</span><span><b>{num(r['winRate'], 1)} %</b>Trefferquote</span><span><b>{r['maxStreak']}</b>Verluste in Folge</span><span><b>{r['monthsPos']} von {r['monthsTotal']}</b>Monate im Plus</span></div>
      <p>1. Jahr <b>{pct(y[0]['ret'])}</b> · 2. Jahr <b>{pct(y[1]['ret'])}</b></p><div class="mo">{mo}</div><p class="kontr">{note}</p>
      <div class="ov-btns"><a class="ov-btn" href="liste.html#{nr}">In der Liste ansehen<small>Kurve und Werte</small></a><a class="ov-btn" href="{REPO}/blob/main/{t['f']}">Set-Datei<small>Nr. {nr}</small></a></div></div>'''


rows = ''
for lauf, m, tf, cnt, rep, a, b, rs in RUNS:
    best = max(rs, key=lambda r: r['netPct']); p = sum(r['netPct'] > 0 for r in rs)
    rows += f'<tr><td><b>Lauf {lauf}</b></td><td>{m} {tf}</td><td>{a} – {b}</td><td class="r">{cnt}</td><td class="r">{p}</td><td class="r"><a href="liste.html#{best["nr"]}" style="color:#f6c453">Nr. {best["nr"]}</a> <b class="{cls(best["netPct"])}">{pct(best["netPct"])}</b></td><td class="r">{num(best["maxDd"], 1)} %</td><td><a href="{PAGES}{rep}" style="color:#f6c453">Bericht öffnen</a></td></tr>'
gegen = [r[7] for r in RUNS if r[0] == 9][0]; g5 = [r for r in gegen if r['nr'] == 9002][0]

index = head('Trend-Band EA · MT5 · VrilyaSS', f'Trend-Band EA – Expert Advisor für MetaTrader 5: Erklärung und {N} nummerierte Backtests auf Gold und Bitcoin mit Set-Dateien.') + f'''  <div class="ov-backs"><a class="ov-back" href="../?bereich=mtbacktest#cat-mtbacktest">← Trading Tools · MetaTrader + Backtests</a></div>
  <section class="ov-head">
    <div>
      <h1>🌊 Trend-Band <span>EA</span></h1>
      <div class="ov-tags"><span>MetaTrader 5</span><span>Expert Advisor</span><span>Gold + BTC</span><span>Version 1.04</span><span>{N} Backtests</span></div>
      <p>Zwei Linien bilden ein <b>Trend-Band</b> (EMA 20 und EMA 50). Läuft der Kurs im Trend an das Band zurück und dreht dort wieder, steigt der EA in Trendrichtung ein. Vorher prüft er, ob auch die höheren Zeitrahmen in dieselbe Richtung zeigen.</p>
      <p>Von 2024 bis 2026 lief er auf <b>Gold im 5-Minuten-Chart</b> am besten. Über beide geprüften Zeiträume (2022–2026) ist <b>Gold M15</b> bisher stabiler, siehe Bestenliste.</p>
      <div class="ov-btns"><a class="ov-btn primary" href="bestenliste.html">🔴 Live-Bestenliste mit Kontokurven<small>alle Einstellungen, beide Zeiträume</small></a><a class="ov-btn" href="liste.html">📈 Alle {N} Backtests<small>sortieren, filtern, Kurven</small></a><a class="ov-btn" href="#sets">Empfohlene Sets<small>Gold und BTC</small></a><a class="ov-btn" href="{REPO}">GitHub<small>Code und Set-Dateien</small></a></div>
    </div>
    <img src="img/trend-band.jpg" alt="Trend-Band aus EMA 20 und EMA 50 mit FLIP- und Folgesignalen auf Gold M15" data-big>
  </section>

  <section class="ov-sec" id="so"><h2>So funktioniert's</h2><div class="ov-grid">
    <div class="ov-card"><h3><b class="n">1</b>Das Band zeigt den Trend</h3><p>EMA 20 <b>über</b> der EMA 50: nur Long. EMA 20 <b>darunter</b>: nur Short.</p><svg viewBox="0 0 260 130" aria-label="Skizze: Band aus EMA 20 und EMA 50"><polygon points="8,100 70,84 130,62 190,42 250,22 250,52 190,70 130,86 70,102 8,112" fill="rgba(51,211,154,.25)"/><polyline points="8,100 70,84 130,62 190,42 250,22" fill="none" stroke="#33d39a" stroke-width="3"/><polyline points="8,112 70,102 130,86 190,70 250,52" fill="none" stroke="#f6c453" stroke-width="3"/><text x="150" y="30" fill="#33d39a" font-size="12" font-weight="800">EMA 20</text><text x="180" y="92" fill="#f6c453" font-size="12" font-weight="800">EMA 50</text></svg></div>
    <div class="ov-card"><h3><b class="n">2</b>Höhere Zeitrahmen passen</h3><p>Auf allen Zeitrahmen vom Chart <b>bis H4</b> muss die SMA 50 auf der richtigen Seite der SMA 100 liegen.</p><svg viewBox="0 0 260 130" aria-label="Skizze: fünf Zeitrahmen zeigen Long"><g font-size="13" font-weight="800" fill="#e6e0ea"><text x="60" y="24">M5</text><text x="60" y="47">M15</text><text x="60" y="70">M30</text><text x="60" y="93">H1</text><text x="60" y="116">H4</text></g><g font-size="13" font-weight="800" fill="#33d39a"><text x="140" y="24">▲ Long</text><text x="140" y="47">▲ Long</text><text x="140" y="70">▲ Long</text><text x="140" y="93">▲ Long</text><text x="140" y="116">▲ Long</text></g></svg></div>
    <div class="ov-card"><h3><b class="n">3</b>Rücklauf und Einstieg</h3><p>Der Kurs berührt die EMA 20. Schließt danach eine Kerze wieder <b>in Trendrichtung</b>, kommt der Einstieg.</p><svg viewBox="0 0 260 130" aria-label="Skizze: Rücklauf an die EMA 20"><polyline points="8,104 250,44" fill="none" stroke="#33d39a" stroke-width="3"/><polyline points="8,86 50,50 90,62 130,76 160,46 200,30 250,10" fill="none" stroke="#e6e0ea" stroke-width="2"/><circle cx="130" cy="75" r="7" fill="none" stroke="#f6c453" stroke-width="3"/><text x="110" y="106" fill="#f6c453" font-size="12" font-weight="800">Berührung</text><text x="172" y="60" fill="#33d39a" font-size="12" font-weight="800">▲ Long</text></svg></div>
    <div class="ov-card"><h3><b class="n">4</b>Stop und Ziel</h3><p>Der Stop liegt <b>hinter dem Band</b> (EMA 50). Das Ziel ist <b>4 × Risiko</b> bei Gold und 5 × bei BTC. Das Lot wird so berechnet, dass ein Stop immer gleich viel Prozent kostet.</p><svg viewBox="0 0 260 130" aria-label="Skizze: Ziel viermal so weit wie der Stop"><rect x="60" y="8" width="180" height="88" fill="rgba(38,166,154,.35)" stroke="#26a69a"/><rect x="60" y="96" width="180" height="22" fill="rgba(239,77,90,.5)" stroke="#ef4d5a"/><text x="70" y="28" fill="#33d39a" font-size="12" font-weight="800">Ziel: 4 × Risiko</text><text x="70" y="91" fill="#e6e0ea" font-size="12">Einstieg</text><text x="14" y="112" fill="#ff7b85" font-size="12" font-weight="800">Stop</text></svg></div>
  </div></section>

  <section class="ov-sec" id="sets"><h2>Empfohlene Sets</h2>
    <p class="ov-note" style="margin:0 0 12px">Die Einstellungen wurden auf denselben zwei Jahren <b>ausgesucht</b>, auf denen sie hier gezeigt werden. Solche Ergebnisse sehen fast immer besser aus als die Zukunft. Nur im Demo-Konto testen.</p>
    <div class="g2">{setcard(4010, 'Gold · M5 · nur im neuen Zeitraum stark', 'Nur Folgesignale · Statusfilter bis H4 · Stop hinter dem Band · Ziel 4 × Risiko · ATR- und ADX-Filter · 2 % Risiko', '<b>Gegentest 11/2022 bis 10/2024:</b> −16 % bei 33 % Rückgang. Gold M5 fiel dort mit allen 20 Einstellungen durch, der Gewinn hängt also an der starken Phase seit 2024. Mit echten Ticks nachgeprüft (2024–2026): +919 %.')}
    {setcard(8001, 'BTC · M15 · zweite Wahl', 'Nur Folgesignale · Statusfilter bis H4 · Stop hinter dem Band · Ziel 5 × Risiko · ADX-Filter · 2 % Risiko', f'<b>Gegentest 11/2022 bis 10/2024:</b> nur {pct(g5["netPct"], 1)} bei {num(g5["maxDd"])} % Rückgang (Nr. 9002). Deutlich schwächer als hier.')}</div></section>

  <section class="ov-sec" id="bilder"><h2>Bilder</h2><div class="ov-shots">
    <figure><img src="img/gold-monate.jpg" alt="Monatsergebnisse Nr. 4010" data-big><figcaption><b>Gold, Monat für Monat:</b> Wenige starke Monate bringen den größten Teil, dazwischen liegen kleine Verluste.</figcaption></figure>
    <figure><img src="img/gold-kurve.jpg" alt="Kontokurve Nr. 4010" data-big><figcaption><b>Gold, Kontokurve:</b> aus 10.000 wurden im Test {num(RAW[4010]['final'])}, mit Zinseszins.</figcaption></figure>
    <figure><img src="img/btc-kurve.jpg" alt="Kontokurve Nr. 8001" data-big><figcaption><b>BTC, Kontokurve:</b> längste Zeit ohne neuen Höchststand {RAW[8001]['maxUnderDays']} Tage.</figcaption></figure>
  </div></section>

  <section class="ov-sec" id="backtests"><h2>Backtests</h2>
    <div class="ov-stats"><div><b>{N}</b><small>nummerierte Tests</small></div><div><b>{num(trades)}</b><small>Trades zusammen</small></div><div><b>{plus}</b><small>im Plus ({round(100 * plus / N)} %)</small></div><div><b>{len(RUNS)}</b><small>Läufe</small></div></div>
    <p class="ov-warn">MT5-Strategietester mit RoboForex-Kursen, Startkapital 10.000. <b>Testmethode: „1 Minute OHLC“, also keine echten Ticks.</b> Der Nachtest mit echten Ticks steht noch aus. Er kann schlechter ausfallen, vor allem auf kleinen Zeitrahmen. Gold ist im Testzeitraum außerdem stark gestiegen, das hilft einem Trendfolger.</p>
    <div class="tw"><table class="ov-tf"><tr><th>Lauf</th><th>Markt</th><th>Zeitraum</th><th class="r">Tests</th><th class="r">im Plus</th><th class="r">höchster Gewinn</th><th class="r">Rückgang dabei</th><th>Details</th></tr>{rows}</table></div>
    <p class="ov-warn">Dazu kommen fünf Versuche mit dem riskanten „Kamikaze“-Modus. Sie liegen nur auf GitHub und sind nicht empfohlen.</p>
    <div class="ov-btns"><a class="ov-btn primary" href="bestenliste.html">🔴 Live-Bestenliste mit Kontokurven<small>alle Einstellungen, beide Zeiträume</small></a><a class="ov-btn" href="liste.html">📈 Alle {N} Backtests ansehen<small>mit Kontokurve und Monaten</small></a></div>
    <p class="ov-note">Backtests zeigen die Vergangenheit und sind keine Zusage für die Zukunft. Keine Anlageberatung.</p></section>

  <section class="ov-sec"><h2>Versionen</h2><div class="ov-card ov-vers">
    <div><b>1.04</b>Kamikaze-Modus: Spielkapital je Monat oder Tag, Stopp je Periode (standardmäßig aus)</div>
    <div><b>1.03</b>Zusatzfilter: ATR, Kaufman, Tick-Volumen und ADX</div>
    <div><b>1.01</b>Risiko 2 % als Vorgabe</div></div>
    <p class="ov-warn">Eigener Nachbau nach der Idee aus einem Trading-Livestream, kein Originalcode.</p></section>
  <div style="height:40px"></div>
</div>
<script src="../../nav.js"></script>
<script src="zoom.js"></script>
</body>
</html>
'''
open(os.path.join(OUT, 'index.html'), 'w', encoding='utf-8').write(index)

LISTE_JS = r'''
const f=(v,n=0)=>Number(v).toLocaleString('de-DE',{minimumFractionDigits:n,maximumFractionDigits:n}),sg=(v,n=0)=>(+v.toFixed(n)>0?'+':+v.toFixed(n)<0?'−':'')+f(Math.abs(v),n);
const e=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c])),$=i=>document.getElementById(i);
const COL=[['n','Nr.',1,t=>`<span class="nr">${t.n}</span>`],['l','Einstellung',0,t=>e(t.l)],['s','Markt',0,t=>`${t.s} ${t.t}<br><small>${t.r===9?'2022–2024':'2024–2026'}</small>`],['g','Gewinn',1,t=>`<b class="${t.g>0?'pos':'neg'}">${sg(t.g,1)} %</b>`],['w','Rückgang',1,t=>f(t.w,1)+' %'],['p','PF',1,t=>f(t.p,2)],['x','Trades',1,t=>f(t.x)],['y','je Monat',1,t=>f(t.y,1)],['h','Treffer',1,t=>f(t.h,1)+' %'],['u','Monate +',1,t=>t.u+' / '+t.k],['c','Kurve',0,t=>svg(t,110,30,0)]];
function svg(t,w,h,big){const c=t.c,X=Math.max(1,c[c.length-1][0]),ys=c.map(p=>p[1]),lo=Math.min(10000,...ys),hi=Math.max(10000,...ys),r=hi-lo||1,R=big?74:2,B=big?22:2,x=p=>2+(w-R-2)*p/X,P=big?14:3,y=v=>P+(h-B-P-2)*(1-(v-lo)/r),last=ys[ys.length-1],col=last>=10000?'#33d39a':'#ff7b85';
 let o=`<svg viewBox="0 0 ${w} ${h}" ${big?'':`width="${w}" height="${h}"`} role="img" aria-label="Kontokurve Test ${t.n}"><line x1="2" x2="${w-R}" y1="${y(10000)}" y2="${y(10000)}" stroke="#6f6479" stroke-dasharray="4 4" stroke-width="${big?1:.7}"/><polyline points="${c.map(p=>x(p[0]).toFixed(1)+','+y(p[1]).toFixed(1)).join(' ')}" fill="none" stroke="${col}" stroke-width="${big?2.2:1.4}"/>`;
 if(big){o+=`<text x="${w-R+6}" y="${y(last)+4}" fill="${col}" font-size="12" font-weight="800">${f(last)}</text>`;if(Math.abs(y(last)-y(10000))>14)o+=`<text x="${w-R+6}" y="${y(10000)+4}" fill="#a397ae" font-size="12">10.000</text>`;}
 return o+'</svg>';}
let SK='g',DIR=-1,CUR=+(location.hash.slice(1))||4010;
function show(n){const t=TESTS.find(a=>a.n===n)||TESTS[0];CUR=t.n;const[,m]=t.m0.split('-').map(Number),M=['Jan','Feb','Mär','Apr','Mai','Jun','Jul','Aug','Sep','Okt','Nov','Dez'];
 $('big').innerHTML=`<h2><b>Nr. ${t.n}</b>${t.s} ${t.t} · ${e(t.l)}</h2><div style="color:var(--muted);font-size:13px">Lauf ${t.r} · ${t.a} – ${t.b} · 1-Minute-OHLC, keine echten Ticks</div>${svg(t,900,230,1)}<div class="kz"><span><b class="${t.g>0?'pos':'neg'}">${sg(t.g,1)} %</b>Gewinn</span><span><b>${f(t.p,2)}</b>Profitfaktor</span><span><b>${f(t.w,1)} %</b>größter Rückgang</span><span><b>${f(t.x)}</b>Trades (${f(t.y,1)}/Monat)</span><span><b>${f(t.h,1)} %</b>Trefferquote</span><span><b>${t.cl}</b>Verluste in Folge</span><span><b class="${t.z<0?'neg':'pos'}">${sg(t.z,1)} %</b>schlechtester Monat</span></div><div class="mo">${t.m.map((v,i)=>`<span class="${v>0?'pos':v<0?'neg':''}">${M[(m-1+i)%12]} ${sg(v)} %</span>`).join('')}</div><div class="ov-btns"><a class="ov-btn" href="@REPO@/blob/main/${encodeURI(t.f)}">Set-Datei auf GitHub<small>Nr. ${t.n}</small></a></div>`;
 document.querySelectorAll('#bd tr').forEach(r=>r.classList.toggle('on',+r.dataset.n===CUR));}
function draw(){const q=$('q').value.trim().toLowerCase().split(/\s+/).filter(Boolean);
 const L=TESTS.filter(t=>(!$('fs').value||t.s===$('fs').value)&&(!$('ft').value||t.t===$('ft').value)&&(!$('fr').value||t.r===+$('fr').value)&&(!$('fp').checked||t.g>0)&&(!$('fd').checked||t.w<=25)&&q.every(w=>/^\d{4}$/.test(w)?t.n===+w:(t.l+' '+t.s+' '+t.t).toLowerCase().includes(w)));
 L.sort((a,b)=>{const x=a[SK],y=b[SK];return(typeof x==='string'?x.localeCompare(y,'de'):x-y)*DIR||a.n-b.n});
 $('cnt').textContent=`${L.length} von ${TESTS.length} Tests`;
 $('hd').innerHTML=COL.map(c=>`<th class="${c[2]?'r':''}" data-k="${c[0]}" aria-sort="${SK===c[0]?(DIR>0?'ascending':'descending'):'none'}">${c[1]}${SK===c[0]?(DIR>0?' ▲':' ▼'):''}</th>`).join('');
 $('bd').innerHTML=L.map(t=>`<tr data-n="${t.n}" class="${t.n===CUR?'on':''}">${COL.map(c=>`<td class="${c[2]?'r':''}${c[0]==='l'?' l':''}">${c[3](t)}</td>`).join('')}</tr>`).join('')||'<tr><td colspan="11">Kein Test passt zu diesen Filtern.</td></tr>';}
$('hd').onclick=ev=>{const k=ev.target.closest('th')?.dataset.k;if(!k||k==='c')return;if(SK===k)DIR=-DIR;else{SK=k;DIR=['n','l','s','w'].includes(k)?1:-1}draw()};
$('bd').onclick=ev=>{const n=ev.target.closest('tr')?.dataset.n;if(n){show(+n);history.replaceState(null,'','#'+n);$('big').scrollIntoView({block:'nearest'})}};
for(const i of['q','fs','ft','fr','fp','fd'])$(i).addEventListener('input',draw);
draw();show(CUR);
'''.replace('@REPO@', REPO)
opts = ''.join(f'<option value="{r[0]}">Lauf {r[0]} · {r[1]} {r[2]}</option>' for r in RUNS)
liste = head('Alle Backtests · Trend-Band EA · VrilyaSS', 'Alle nummerierten Backtests des Trend-Band EA für MetaTrader 5 mit Kontokurve und Monatswerten.') + f'''  <div class="ov-backs"><a class="ov-back" href="index.html">← Trend-Band EA · Übersicht</a><a class="ov-back" href="../?bereich=mtbacktest#cat-mtbacktest">Trading Tools</a></div>
  <h1 style="margin:14px 0 4px;font-size:28px">Alle Backtests</h1>
  <p style="color:#d9cfe2;font-size:14px;line-height:1.5;max-width:860px">Auf eine Zeile tippen zeigt Kontokurve, Monate und Set-Datei. Startkapital immer 10.000, Testdauer zwei Jahre. Getestet mit „1 Minute OHLC“, nicht mit echten Ticks.</p>
  <div class="flt"><input type="search" id="q" placeholder="Suchen: Nummer, 1:4, ADX …" aria-label="Suchen">
    <select id="fs" aria-label="Markt"><option value="">Gold + BTC</option><option>Gold</option><option>BTC</option></select>
    <select id="ft" aria-label="Zeitrahmen"><option value="">alle Zeitrahmen</option><option>M1</option><option>M5</option><option>M15</option><option>H1</option></select>
    <select id="fr" aria-label="Lauf"><option value="">alle Läufe</option>{opts}</select>
    <label><input type="checkbox" id="fp"> nur im Plus</label><label><input type="checkbox" id="fd"> Rückgang bis 25 %</label><span id="cnt" style="color:var(--muted);font-size:13px"></span></div>
  <div id="big" aria-live="polite"></div>
  <div class="tw" style="max-height:78vh;overflow:auto;border:2px solid var(--line2);border-radius:12px"><table class="ls"><thead><tr id="hd"></tr></thead><tbody id="bd"></tbody></table></div>
  <p class="ov-note">Sehr hohe Gewinne entstehen meist durch hohes Risiko je Trade und Zinseszins. Deshalb immer auch auf den Rückgang schauen. Vergangene Ergebnisse sind keine Zusage für die Zukunft.</p>
  <div style="height:40px"></div>
</div>
<script src="../../nav.js"></script>
<script src="daten.js"></script>
<script>{LISTE_JS}</script>
</body>
</html>
'''
open(os.path.join(OUT, 'liste.html'), 'w', encoding='utf-8').write(liste)
print(N, 'Tests', plus, 'im Plus', trades, 'Trades')
for r in RUNS: print(r[:4], r[4], max(x['netPct'] for x in r[7]), sum(x['netPct'] > 0 for x in r[7]))
print('Gold erster/letzter Kurs', RAW[4010]['sim'][0][3], RAW[4010]['sim'][-1][3], 'Top-Monate', sorted(T[4010]['m'])[-4:])
