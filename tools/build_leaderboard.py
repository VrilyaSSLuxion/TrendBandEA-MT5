"""Live-Bestenliste mit Kontokurven (Vorlage: Seite des 8EMATC EA).

Aufruf: python -I build_leaderboard.py <Zielordner> [<weiterer Zielordner> ...] [--live]
  1. Fertige Läufe der Testreihe (Datei fertig_<Tag>) werden einmalig zu Berichten verarbeitet.
  2. Alle Berichte werden gelesen und als bestenliste-daten.js + bestenliste.html geschrieben.
  --live: alle 60 s neu, bis die Testreihe fertig ist.
"""
import glob
import importlib.util
import json
import math
import os
import re
import shutil
import subprocess
import sys
import time
from datetime import datetime

HERE = os.path.dirname(os.path.abspath(__file__))
MT5 = os.path.dirname(HERE)
SERIE = os.path.join(MT5, 'Testreihe_2026-12-17')
BT = os.path.join(MT5, 'Backtests')
CLONE = os.path.join(os.path.dirname(MT5), 'TrendBandEA-GitHub')
EXP = os.path.join(os.environ['APPDATA'], 'MetaQuotes', 'Terminal', 'Common', 'Files', 'TrendBandEA', 'Export')
_spec = importlib.util.spec_from_file_location('rep', os.path.join(HERE, 'build_backtest_report.py'))
rep = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rep)

# Laufnummern der Tests mit echten Ticks (alle anderen tragen ihre Nummer im Namen: L17_...)
RT = {'RT_4010': 24, 'RT_4002': 25, 'RT_3004': 26, 'RT_M15': 27, 'RT_8001': 28}
SHOW = ['InpEntryMode', 'InpFilterPreset', 'InpSlMode', 'InpRewardRisk', 'InpRiskPercent']
MARKET = {'XAUUSD': 'Gold', 'BTCUSD': 'BTC'}


def parse_time(s):
    return datetime.strptime(s[:16], '%Y-%m-%d %H:%M')


def jobs():
    """Alle Läufe der Reihe als (Tag, Symbol, Zeitrahmen)."""
    text = open(os.path.join(SERIE, 'run.ps1'), encoding='utf-8-sig').read()
    found = re.findall(r"@\('((?:L|RT|KA)[^']+)',[^\n]*?,'(XAUUSD|BTCUSD)','(\w+)',\$[AB]", text)
    return [('RT_4010', 'XAUUSD', 'M5')] + found


def is_done(tag):
    return tag == 'RT_4010' or os.path.exists(os.path.join(SERIE, 'fertig_' + tag))


def make_reports():
    """Baut für jeden fertigen Lauf ohne Bericht den Bericht samt Set-Dateien."""
    for tag, sym, tf in jobs():
        if tag.startswith('KA_'):
            continue
        n = RT.get(tag) or int(tag[1:3])
        if not is_done(tag) or glob.glob(os.path.join(BT, f'*_Lauf{n}_*', 'Bericht_*.html')):
            continue
        kind = 'EchteTicks' if tag in RT else tag.split('_')[-1].replace('alt', '2022-2024').replace('neu', '2024-2026')
        dst = os.path.join(BT, f'2026-12-17_Lauf{n}_{sym}_{tf}_{kind}')
        subprocess.run([sys.executable, '-I', os.path.join(HERE, 'build_backtest_report.py'), os.path.join(EXP, tag), dst,
                        '--lauf', str(n), '--titel', f'Lauf {n}: {sym} {tf} {kind}', '--datei', f'Lauf{n}'],
                       check=True, stdout=subprocess.DEVNULL)


def read_set(path):
    """Einstellungen einer Set-Datei, ohne Anzeige- und Verwaltungswerte."""
    s = {}
    for line in open(path, encoding='utf-16'):
        if '=' in line and not line.startswith(';'):
            k, _, v = line.strip().partition('=')
            s[k] = str(rep.num(v.split('||')[0]))
    skip = ('InpCrit', 'InpLog', 'InpJournal', 'InpReport', 'InpShow')
    return {k: v for k, v in s.items() if k not in rep.SKIP_IN_DIFF and not k.startswith(skip)}


def describe(s):
    """Kurzbeschreibung der Einstellung für die Tabelle."""
    stop = rep.label('InpSlMode', s['InpSlMode'])
    parts = [rep.label('InpEntryMode', s['InpEntryMode']), rep.label('InpFilterPreset', s['InpFilterPreset']),
             'Stop hinter Band' if s['InpSlMode'] == '0' else f'Stop {stop}',
             'Ziel ' + rep.label('InpRewardRisk', s['InpRewardRisk']), rep.label('InpRiskPercent', s['InpRiskPercent']) + ' Risiko']
    if s['InpSlMode'] == '1':
        parts[2] += f" {s['InpSlPercent']}".replace('.', ',')
    on = [v for k, v in rep.BOOL_SHORT.items() if s.get(k) == 'true']
    parts.append('Filter ' + '+'.join(on) if on else 'ohne Zusatzfilter')
    for key, std, name in (('InpAdxMin', '20', 'ADX ab'), ('InpCooldown', '10', 'Abstand'), ('InpSlBufferPct', '0.02', 'Stop-Puffer')):
        if s.get(key) != std and (key != 'InpAdxMin' or s.get('InpUseAdxFilter') == 'true'):
            parts.append(f'{name} {s[key]}'.replace('.', ','))
    return ' · '.join(parts)


def clamp(v):
    return max(0.0, min(1.0, v))


def metrics(pts, months):
    """Alle Werte aus Kontostand je Trade [(Zeit, Stand)] und den Monatsrenditen in %."""
    t0, start = pts[0]
    net = [b[1] - a[1] for a, b in zip(pts, pts[1:])]
    n = len(net)
    gp, gl = sum(x for x in net if x >= 0), -sum(x for x in net if x < 0)
    peak, peak_t, dd, under = start, t0, 0.0, 0
    cl = cw = lose = win = 0
    for (t, bal), x in zip(pts[1:], net):
        lose, win = (lose + 1, 0) if x < 0 else (0, win + 1)
        cl, cw = max(cl, lose), max(cw, win)
        if bal > peak:
            under = max(under, (t - peak_t).days)
            peak, peak_t = bal, t
        dd = max(dd, (peak - bal) / peak * 100)
    if pts[-1][1] < peak:
        under = max(under, (pts[-1][0] - peak_t).days)
    # Geradheit (R²) auf dem logarithmischen Kontostand, sonst bestraft der Zinseszins jede gute Kurve
    xs = [(t - t0).total_seconds() for t, _ in pts]
    ys = [math.log(max(b, 1)) for _, b in pts]
    mx, my = sum(xs) / len(xs), sum(ys) / len(ys)
    sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
    sxx, syy = sum((x - mx) ** 2 for x in xs), sum((y - my) ** 2 for y in ys)
    straight = sxy * sxy / sxx / syy if sxx and syy else 0.0
    gain = (pts[-1][1] / start - 1) * 100
    pf = min(gp / gl, 9.99) if gl else 9.99
    pos, neg = [v for v in months if v > 0], [v for v in months if v < 0]
    per_month = ((max(pts[-1][1], .01) / start) ** (1 / len(months)) - 1) * 100
    per_year = ((1 + per_month / 100) ** 12 - 1) * 100
    score = (30 * clamp((pf - 1) / .6) + 20 * clamp(per_year / max(dd, 1) / 3) + 20 * (straight if sxy > 0 else 0)
             + 15 * clamp((len(pos) / len(months) - .4) / .3) + 15 * clamp(n / (len(months) / 12) / 50))
    if gain <= 0:
        score = min(score, 20)
    step = max(1, len(pts) // 90)
    curve = pts[::step] + ([pts[-1]] if (len(pts) - 1) % step else [])
    return dict(g=round(gain, 1), p=round(pf, 2), w=round(dd, 1), pm=round(per_month, 2), x=n,
                h=round(sum(x >= 0 for x in net) / n * 100, 1) if n else 0, cl=cl, cw=cw, lr=round(straight, 2),
                gm=round(sum(pos) / len(pos), 2) if pos else 0, vm=round(sum(neg) / len(neg), 2) if neg else 0,
                mn=len(neg), bm=max(months), sm=min(months), ut=under, q=round(score), m=[round(v, 1) for v in months],
                c=[[round((t - t0).total_seconds() / 3600), round(b / start * 10000)] for t, b in curve])


KAMI = {'K1': '2 % Risiko + Martingale (bis 3 Stufen) · neues Spielkapital je Monat', 'K2': '5 % Risiko + Martingale (bis 3 Stufen) · neues Spielkapital je Monat',
        'K3': '10 % Risiko · neues Spielkapital je Monat', 'K4': '20 % Risiko · neues Spielkapital je Monat', 'K5': '10 % Risiko · neues Spielkapital je Tag'}
KAMI_BASE = {'M5': 'Nr. 4010', 'M15': 'Nr. 15078'}


def kami_trades(tag, tf, code, part):
    """Trades eines Kamikaze-Laufs als [(Zeit, Ergebnis in % vom Spielkapital)], None = noch nicht getestet."""
    files = glob.glob(os.path.join(EXP, tag, '*.csv')) if os.path.exists(os.path.join(SERIE, 'fertig_' + tag)) else []
    if not files and tf == 'M5' and part == 'neu':       # erster Test vom 14.11. gilt, bis der neue Lauf fertig ist
        files = glob.glob(os.path.join(BT, '2026-11-14_Kamikaze_XAUUSD_M5', 'Export', code + '_*.csv'))
    if not files:
        return None
    _, settings, trades = rep.read_export(files[0])
    capital = float(dict(settings)['InpKamiCapital'])
    return [(t['close'], t['net'] / capital * 100) for t in trades]


def load_kamikaze():
    """Kamikaze-Tests: jeder Monat zählt nur in % vom Spielkapital, kein Zinseszins."""
    out, t0 = [], datetime(2022, 11, 1)
    for tf in ('M5', 'M15'):
        for code, text in KAMI.items():
            alt, neu = (kami_trades(f'KA_{code}_{tf}_{p}', tf, code, p) for p in ('alt', 'neu'))
            if alt is None and neu is None:
                continue
            trades, months = (alt or []) + (neu or []), [0.0] * 48
            for when, v in trades:
                months[(when.year - 2022) * 12 + when.month - 11] += v
            used = months[0 if alt is not None else 24:48 if neu is not None else 24]
            pos, neg = [v for v in used if v > 0], [v for v in used if v < 0]
            total = peak = need = 0.0
            row = streak = 0
            curve = [[0 if alt is not None else 17544, 10000]]
            for when, v in trades:
                total += v
                peak = max(peak, total)
                need = max(need, peak - total)
                curve.append([round((when - t0).total_seconds() / 3600), round(10000 + total * 100)])
            for v in used:
                streak = streak + 1 if v < 0 else 0
                row = max(row, streak)
            step = max(1, len(curve) // 110)
            sets = glob.glob(os.path.join(CLONE, 'Backtests', '*Kamikaze*', 'Set-Dateien', f'{code}_*_{tf}_*.set'))
            out.append(dict(id=f'ka{code}{tf}', n=f'{code} {tf}', s='Gold', t=tf, l=f'{text} · Grundlage {KAMI_BASE[tf]}', g=round(total, 1),
                            z1=round(sum(months[:24]), 1) if alt is not None else None, z2=round(sum(months[24:]), 1) if neu is not None else None,
                            ob=round(total - max(used), 1), w=round(need, 1), gm=round(sum(pos) / len(pos), 1) if pos else 0, vm=round(sum(neg) / len(neg), 1) if neg else 0,
                            bm=round(max(used), 1), sm=round(min(used), 1), mn=len(neg), mz=len(used), cr=sum(v <= -75 for v in used), cl=row, x=len(trades),
                            h=round(sum(v >= 0 for _, v in trades) / len(trades) * 100, 1) if trades else 0, m=[round(v, 1) for v in months],
                            f=os.path.relpath(sets[0], os.path.join(CLONE, 'Backtests')).replace('\\', '/') if sets else '',
                            c=curve[::step] + ([curve[-1]] if (len(curve) - 1) % step else [])))
    return out


def load():
    """Liest alle Berichte. Ansichten: bz = beide Zeiträume, neu, alt, rt = echte Ticks."""
    views = {'bz': [], 'neu': [], 'alt': [], 'rt': [], 'hr': [], 'ka': load_kamikaze()}
    seen, raw, files = {}, {}, {}
    for f in glob.glob(os.path.join(BT, '*', 'Bericht_*.html')):
        m = re.search(r'Lauf(\d+)', os.path.basename(os.path.dirname(f)))
        if m:
            files[int(m.group(1))] = f
    for lauf, f in sorted(files.items()):
        d = json.loads(re.search(r'const DATA = (\{.*?\});\s*\n', open(f, encoding='utf-8').read(), re.S).group(1))
        sets = {os.path.basename(p): p for p in glob.glob(os.path.join(os.path.dirname(f), '**', '*.set'), recursive=True)}
        view = 'rt' if lauf in RT.values() else 'alt' if d['from'].endswith('2022') else 'neu'
        for r in d['rows']:
            s = read_set(sets[r['set']])
            key = (d['symbol'], d['tf'], tuple(sorted(s.items())))
            if (view, key) in seen:      # gleiche Einstellung im gleichen Zeitraum nur einmal zeigen
                continue
            rel = os.path.relpath(sets[r['set']], BT).replace('\\', '/')
            pts = [(parse_time(a), b) for a, b in r['curve']]
            months = [m['ret'] for m in r['months']]
            t = dict(id=f"{view}{r['nr']}", n=r['nr'], s=MARKET[d['symbol']], t=d['tf'], l=describe(s),
                     f=rel if os.path.exists(os.path.join(CLONE, 'Backtests', rel)) else '', **metrics(pts, months))
            if float(s['InpRiskPercent']) >= 5 or s.get('InpMartingale') == 'true':   # hohes Risiko nie in der normalen Liste
                views['hr'].append(t)
                continue
            seen[view, key], raw[view, key] = t, (pts, months)
            views[view].append(t)
    for (view, key), a in list(seen.items()):      # beide Zeiträume aneinanderhängen, der Zinseszins läuft weiter
        b = seen.get(('neu', key))
        if view != 'alt' or not b:
            continue
        (p1, m1), (p2, m2) = raw['alt', key], raw['neu', key]
        k = p1[-1][1] / p2[0][1]
        t = dict(id=f"bz{b['n']}", n=b['n'], au=a['n'], s=b['s'], t=b['t'], l=b['l'], f=b['f'], z1=a['g'], z2=b['g'],
                 **metrics(p1 + [(x, y * k) for x, y in p2[1:]], m1 + m2))
        t['q'] = min(a['q'], b['q'])      # der schwächere Zeitraum zählt
        views['bz'].append(t)
    return views


def write(targets):
    """Schreibt Seite und Daten in alle Zielordner; True, wenn die Testreihe fertig ist."""
    make_reports()
    views, all_jobs, run = load(), jobs(), []
    done = sum(is_done(tag) for tag, _, _ in all_jobs)
    for tag, _, _ in all_jobs:
        folder = os.path.join(EXP, tag)
        if not is_done(tag) and os.path.isdir(folder):
            run.append([tag.replace('_', ' '), sum(f.endswith('.csv') for f in os.listdir(folder))])
    data = dict(stand=time.strftime('%d.%m.%Y %H:%M'), fertig=done, laeufe=len(all_jobs), run=run, S=views)
    js = 'window.BL=' + json.dumps(data, ensure_ascii=False, separators=(',', ':')) + ';\n'
    for out in targets:
        os.makedirs(out, exist_ok=True)
        target = os.path.join(out, 'bestenliste-daten.js')
        with open(target + '.tmp', 'w', encoding='utf-8') as fh:
            fh.write(js)
        os.replace(target + '.tmp', target)
        shutil.copy(os.path.join(HERE, 'leaderboard_template.html'), os.path.join(out, 'bestenliste.html'))
    print(data['stand'], f'{done}/{len(all_jobs)} Läufe', {k: len(v) for k, v in views.items()}, f'{len(js) / 1e6:.1f} MB', flush=True)
    return done >= len(all_jobs)


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    folders = [a for a in sys.argv[1:] if not a.startswith('--')]
    while not write(folders) and '--live' in sys.argv:
        time.sleep(60)
