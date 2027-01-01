#!/usr/bin/env python3
"""Erzeugt Resources/Symbole/{mdi,si}.json aus den entpackten npm-Paketen.

    python3 -I tools/symbole.py <@mdi/svg>/package <simple-icons>/package

Je Symbol: [Name, Pfad im 24×24-Raster, Suchwörter]. Die Lizenztexte landen in Lizenzen/.
"""
import json, re, sys
from pathlib import Path

ZIEL = Path(__file__).resolve().parent.parent
PFAD = re.compile(r'<path d="([MmZzLlHhVvCcSsQqTtAa0-9 ,.\-+eE]+)"')
NAME = re.compile(r"[a-z0-9_-]+")


def pfad(datei):
    treffer = PFAD.findall(datei.read_text(encoding="utf-8"))
    return treffer[0] if len(treffer) == 1 else None


def schreiben(name, liste):
    (ZIEL / "Resources/Symbole" / name).write_text(
        json.dumps(sorted(liste), ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(name, len(liste))


mdi, si = Path(sys.argv[1]), Path(sys.argv[2])
liste = []
for m in json.loads((mdi / "meta.json").read_text(encoding="utf-8")):
    n = m["name"]
    d = pfad(mdi / "svg" / f"{n}.svg") if NAME.fullmatch(n) else None
    if d and not m.get("deprecated"):
        liste.append([n, d, " ".join(m.get("aliases", []) + m.get("tags", [])).lower()])
schreiben("mdi.json", liste)

titel = {e.get("slug"): e["title"] for e in json.loads((si / "data/simple-icons.json").read_text(encoding="utf-8"))}
liste = []
for f in (si / "icons").glob("*.svg"):
    d = pfad(f) if NAME.fullmatch(f.stem) else None
    if d:
        liste.append([f.stem, d, titel.get(f.stem, "").lower()])
schreiben("si.json", liste)

(ZIEL / "Lizenzen/MaterialDesignIcons.txt").write_text((mdi / "LICENSE").read_text(encoding="utf-8"), encoding="utf-8")
(ZIEL / "Lizenzen/SimpleIcons.txt").write_text((si / "LICENSE.md").read_text(encoding="utf-8"), encoding="utf-8")
