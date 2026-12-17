"""Baut aus einer vorhandenen Set-Datei eine Tester-Set-Datei mit Optimierungsbereichen.

Aufruf:
    python -I tools/make_opt_set.py <Basis.set> <Ziel.set> Name=Wert ... Name=Start:Schritt:Ende ...

    Name=Wert              setzt einen festen Wert (Optimierung aus)
    Name=Start:Schritt:Ende   optimiert den Parameter von Start bis Ende in Schritten
    Name=opt               optimiert einen Schalter (true/false) über beide Werte

Beispiel (Gold-Sets 4010 / 3004 / 2009 als ein Lauf mit 8 Durchgängen):
    python -I tools/make_opt_set.py 4010.set BTC0.set InpExportTag=BTC0_M5 \
        InpRewardRisk=4:3:7 InpUseVolFilter=opt InpUseAdxFilter=opt

Die Set-Dateien von MetaTrader 5 sind UTF-16 LE. Eine Zeile hat die Form
    Name=Wert||Start||Schritt||Ende||Y/N
(Texte nur Name=Wert). Zeilen ohne "||" in der Basis werden um Bereiche ergänzt.
"""
import sys


def parse_override(arg):
    """Zerlegt 'Name=...' in (Name, Wert, Bereich oder None, Schalter-Optimierung)."""
    name, _, value = arg.partition("=")
    if value == "opt":
        return name, None, None, True
    if value.count(":") == 2:
        start, step, stop = value.split(":")
        return name, start, (start, step, stop), False
    return name, value, None, False


def full_form_off(value):
    """Wert -> [Wert, Start, Schritt, Ende, 'N'] für Schalter und Zahlen; Texte bleiben [Wert]."""
    if value in ("true", "false"):
        return [value, "false", "0", "true", "N"]
    try:
        float(value)
    except ValueError:
        return [value]
    return [value, value, "1", value, "N"]


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 1
    base, target, overrides = argv[1], argv[2], [parse_override(a) for a in argv[3:]]
    with open(base, encoding="utf-16") as fh:
        lines = fh.read().splitlines()

    out, seen = [], set()
    for line in lines:
        if line.startswith(";") or "=" not in line:
            out.append(line)
            continue
        name, _, rest = line.partition("=")
        parts = rest.split("||")
        # Alle Optimierungen der Basis ausschalten, damit nur die gewünschten laufen.
        # Eine Zeile nur mit Wert lässt im Tester den alten Haken stehen, deshalb
        # bekommen Schalter und Zahlen immer die volle Form mit "N".
        if len(parts) == 5:
            parts[4] = "N"
        elif len(parts) == 1:
            parts = full_form_off(parts[0])
        for o_name, o_val, o_rng, o_bool in overrides:
            if o_name != name:
                continue
            seen.add(name)
            if o_bool:  # Schalter: false .. true
                parts = [parts[0], "false", "0", "true", "Y"]
            elif o_rng:
                parts = [o_rng[0], o_rng[0], o_rng[1], o_rng[2], "Y"]
            elif len(parts) == 5:
                parts[0] = o_val
            else:
                parts = [o_val]
        out.append(name + "=" + "||".join(parts))

    # Parameter, die in der Basis fehlen (z. B. ältere Set-Datei ohne neue Eingaben),
    # werden angehängt. Sonst bliebe im Tester der zuletzt benutzte Wert stehen.
    for o_name, o_val, o_rng, o_bool in overrides:
        if o_name in seen:
            continue
        if o_bool:
            out.append(o_name + "=false||false||0||true||Y")
        elif o_rng:
            out.append(o_name + "=" + "||".join([o_rng[0], o_rng[0], o_rng[1], o_rng[2], "Y"]))
        else:
            out.append(o_name + "=" + o_val)
        print("angehängt:", o_name)
    with open(target, "w", encoding="utf-16", newline="\r\n") as fh:
        fh.write("\n".join(out) + "\n")
    print("geschrieben:", target)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
