#!/usr/bin/env python3
"""Renamed copies of the user's fonts so the two 'HP15C Simulator Font' files never clash.
Only the name table changes (family/full/unique/PostScript); glyphs and copyright stay as they are.
The fonts are NOT part of the public package (no redistribution licence); see README.md here."""
from fontTools.ttLib import TTFont
JOBS = [("orig-HP15C-Simulator-Font-2005.ttf", "HP15C Simulator Display", "HP15CSimulatorDisplay.ttf"),
        ("orig-HP_15c_v2.0.ttf", "HP15C Simulator Keys", "HP15CSimulatorKeys.ttf")]
for src, fam, dst in JOBS:
    f = TTFont(src)
    ps = fam.replace(" ", "")
    for r in f["name"].names:
        new = {1: fam, 3: fam + " Regular", 4: fam, 6: ps, 16: fam, 17: "Regular"}.get(r.nameID)
        if new is not None:
            r.string = new.encode("utf-16-be") if r.platformID in (0, 3) else new.encode("mac_roman")
    f.save(dst)
    print(dst, fam)
