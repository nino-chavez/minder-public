#!/usr/bin/env python3
"""Prints Minder's brand colors as CSS custom properties, read from the app's
asset catalog (ios/Minder/Minder/Assets.xcassets/Minder*.colorset, light
appearance). Rendered assets take their colors from here, never from hand-typed
hex, which is what makes gate 3 of standards/asset-render-standard.md mechanical.
"""
import json, re, sys
from pathlib import Path

ASSETS = Path(__file__).resolve().parents[2] / "ios/Minder/Minder/Assets.xcassets"

def to_hex(c):
    return "#" + "".join(f"{round(float(c[k]) * 255):02x}" for k in ("red", "green", "blue"))

def tokens():
    out = {}
    for colorset in sorted(ASSETS.glob("Minder*.colorset")):
        name = re.sub(r"(?<!^)(?=[A-Z])", "-", colorset.stem).lower()   # MinderVioletSoft -> minder-violet-soft
        entries = json.loads((colorset / "Contents.json").read_text())["colors"]
        light = next(e for e in entries if not e.get("appearances"))
        out[name] = to_hex(light["color"]["components"])
    if not out:
        sys.exit(f"no Minder*.colorset found under {ASSETS}")
    return out

# Minder colour roles mapped onto render-kit's portrait walkthrough tokens (--wt-*).
WALKTHROUGH = {
    "wt-canvas": "minder-canvas", "wt-surface": "minder-surface", "wt-ink": "minder-ink",
    "wt-secondary-ink": "minder-secondary-ink", "wt-accent": "minder-violet",
    "wt-accent-soft": "minder-violet-soft", "wt-divider": "minder-divider",
    # Caption text on the violet accent (interactive player). The app tints buttons violet and
    # iOS labels them white; raised-surface is that white (8.9:1 on violet; render-kit's dark
    # default would be 2.0:1).
    "wt-on-accent": "minder-raised-surface",
}

if __name__ == "__main__":
    t = tokens()
    if "--walkthrough-json" in sys.argv:
        print(json.dumps({wt: t[m] for wt, m in WALKTHROUGH.items()}, indent=2))
    else:
        print(" ".join(f"--{k}: {v};" for k, v in t.items()))
