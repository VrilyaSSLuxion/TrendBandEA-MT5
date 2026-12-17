"""Kurzübersicht exportierter Testläufe: python -I show_exports.py <Tag> [<Tag> ...] [--top N]"""
import importlib.util, os, sys
sys.stdout.reconfigure(encoding="utf-8")
spec = importlib.util.spec_from_file_location("rep", os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_backtest_report.py"))
rep = importlib.util.module_from_spec(spec); spec.loader.exec_module(rep)
args = sys.argv[1:]; top = 8
if "--top" in args: i = args.index("--top"); top = int(args[i + 1]); del args[i:i + 2]
base = os.path.join(os.environ["APPDATA"], "MetaQuotes", "Terminal", "Common", "Files", "TrendBandEA", "Export")
KEYS = ["InpEntryMode", "InpFilterPreset", "InpSlMode", "InpRewardRisk", "InpRiskPercent", "InpUseVolFilter", "InpUseAdxFilter", "InpUseErFilter", "InpUseVolumeFilter"]
for tag in args:
    rows = []
    for f in os.listdir(os.path.join(base, tag)):
        if f.endswith(".csv"):
            m, s, t = rep.read_export(os.path.join(base, tag, f)); rows.append((rep.stats(m, t), dict(s), m))
    rows.sort(key=lambda r: -r[0]["netPct"])
    print(f"== {tag}: {len(rows)} Tests, {sum(r[0]['netPct'] > 0 for r in rows)} im Plus, {rows[0][2]['SYMBOL']} {rows[0][2].get('TF')} {rows[0][0]['from']}-{rows[0][0]['to']}")
    for st, s, _ in rows[:top]:
        print(f"  {st['netPct']:9.1f} % DD {st['maxDd']:5.1f} PF {st['pf']:.2f} n {st['trades']:4d} TQ {st['winRate']:.1f} Serie {st['maxStreak']:2d} Mon {st['monthsPos']}/{st['monthsTotal']} Jahre {[round(y['ret']) for y in st['years']]} | " + " ".join(f"{k[3:]}={s[k]}" for k in KEYS if k in s))
