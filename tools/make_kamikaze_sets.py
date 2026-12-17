"""
make_kamikaze_sets.py
Trend-Band EA - Kamikaze-Set-Dateien erzeugen

ZWECK
  Baut die Set-Dateien K1 bis K5 für den Kamikaze-Modus (EA ab Version 1.04).
  Grundlage ist Einstellung Nr. 4010 aus Lauf 4 (ATR- und ADX-Filter,
  nur Folgesignale, Statusfilter Chart bis H4, Band-Stop, Chance-Risiko 1:4).
  Geändert werden nur Risiko, Martingale, Lots-Obergrenze und die
  Kamikaze-Eingaben (Spielkapital je Periode, Perioden-Stopp).

AUSGABE
  Backtests/2026-11-14_Kamikaze_XAUUSD_M5/Set-Dateien/K*.set (UTF-16 wie MT5)
  und Kopien nach MQL5/Presets/TrendBandEA_Kamikaze und
  MQL5/Profiles/Tester/TrendBandEA_Kamikaze.

AUFRUF
  python tools/make_kamikaze_sets.py
"""
from __future__ import annotations

import shutil
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE_SET = ROOT / "Backtests" / "2026-11-14_Lauf4_XAUUSD_M5_Zusatzfilter" / "Set-Dateien" / "4010_TrendBandEA_XAUUSD_M5_ATR_ADX.set"
OUT_DIR = ROOT / "Backtests" / "2026-11-14_Kamikaze_XAUUSD_M5" / "Set-Dateien"
MT5_DATA = Path.home() / "AppData" / "Roaming" / "MetaQuotes" / "Terminal" / "5FFA568149E88FCD5B44D926DCFEAA79" / "MQL5"


@dataclass
class KamikazeSet:
    """Eine Kamikaze-Variante: Kurzname, Beschreibung und geänderte Eingaben."""
    code: str                       # K1 ... K5
    name: str                       # Teil des Dateinamens
    title: str                      # Kommentarzeile in der Datei
    values: dict[str, str] = field(default_factory=dict)


# Gemeinsam für alle Varianten: Spielkapital 10 000 je Periode, Lots-Obergrenze 50
COMMON = {
    "InpKamiCapital": "10000",
    "InpKamiStop": "true",
    "InpKamiStopBelow": "20",
    "InpKamiTarget": "0",
    "InpMaxLots": "50",
}

SETS = [
    KamikazeSet("K1", "Monat_2Prozent_Martingale", "2 % Risiko + Martingale x2 (3 Stufen), Spielkapital je Monat",
                {"InpKamiPeriod": "1", "InpRiskPercent": "2", "InpMartingale": "true", "InpMartFactor": "2", "InpMartMaxSteps": "3"}),
    KamikazeSet("K2", "Monat_5Prozent_Martingale", "5 % Risiko + Martingale x2 (3 Stufen), Spielkapital je Monat",
                {"InpKamiPeriod": "1", "InpRiskPercent": "5", "InpMartingale": "true", "InpMartFactor": "2", "InpMartMaxSteps": "3"}),
    KamikazeSet("K3", "Monat_10Prozent", "10 % Risiko ohne Martingale, Spielkapital je Monat",
                {"InpKamiPeriod": "1", "InpRiskPercent": "10", "InpMartingale": "false"}),
    KamikazeSet("K4", "Monat_20Prozent", "20 % Risiko ohne Martingale, Spielkapital je Monat (reines Glücksspiel)",
                {"InpKamiPeriod": "1", "InpRiskPercent": "20", "InpMartingale": "false"}),
    KamikazeSet("K5", "Tag_10Prozent_Vergleich", "10 % Risiko, Spielkapital je TAG (nur zum Vergleich, im Test schwächer)",
                {"InpKamiPeriod": "0", "InpRiskPercent": "10", "InpMartingale": "false"}),
]


def read_base(path: Path) -> list[tuple[str, str]]:
    """Liest die Grund-Set-Datei als Liste (Name, Wert) in Dateireihenfolge."""
    pairs = []
    for line in path.read_text(encoding="utf-16").splitlines():
        line = line.strip()
        if not line or line.startswith(";") or "=" not in line:
            continue
        name, value = line.split("=", 1)
        pairs.append((name, value))
    return pairs


def build(kset: KamikazeSet, base: list[tuple[str, str]], number: int) -> str:
    """Setzt die Datei zusammen: Grundwerte, Änderungen, neue Kamikaze-Eingaben nach InpMaxLots."""
    changes = {**COMMON, **kset.values, "InpMagic": f"2026900{number}", "InpComment": f"TB_Kamikaze_{kset.code}"}
    kami_order = ["InpKamiPeriod", "InpKamiCapital", "InpKamiStop", "InpKamiStopBelow", "InpKamiTarget"]
    lines = [
        f"; Trend-Band EA ab Version 1.04 - Kamikaze {kset.code}: {kset.title}",
        "; Grundlage: Nr. 4010 aus Lauf 4 (ATR+ADX, nur Folgesignale, Chart bis H4, Band-Stop, 1:4)",
        "; NUR DEMO. Spielkapital 10 000 je Periode, Gewinne darueber gelten als abgehoben.",
        f"; Erzeugt von tools/make_kamikaze_sets.py am {datetime.now():%d.%m.%Y %H:%M}",
    ]
    for name, value in base:
        lines.append(f"{name}={changes.get(name, value)}")
        if name == "InpMaxLots":
            lines.extend(f"{k}={changes[k]}" for k in kami_order)
    return "\r\n".join(lines) + "\r\n"


def main() -> None:
    base = read_base(BASE_SET)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    targets = [MT5_DATA / "Presets" / "TrendBandEA_Kamikaze", MT5_DATA / "Profiles" / "Tester" / "TrendBandEA_Kamikaze"]
    for t in targets:
        t.mkdir(parents=True, exist_ok=True)
    for i, kset in enumerate(SETS, start=1):
        file_name = f"{kset.code}_TrendBandEA_XAUUSD_M5_Kamikaze_{kset.name}.set"
        out = OUT_DIR / file_name
        out.write_text(build(kset, base, i), encoding="utf-16")
        for t in targets:
            shutil.copy2(out, t / file_name)
        print(out.name)


if __name__ == "__main__":
    main()
