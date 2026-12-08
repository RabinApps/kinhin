#!/usr/bin/env python3
"""One-time setup so `openpencil` can render SF Pro headlessly (no app needed).

The CLI bundles only Inter, ignores system fonts, and rejects variable fonts. This cuts static SF Pro Text/Display
instances out of macOS's variable SFNS.ttf (fontTools) into the CLI's assets folder and registers them in its
BUNDLED_FONTS table, the same way design/src/site/build.mjs documents for Geist. Nothing is written to the repo and the
font files are never committed. Idempotent; rerun after upgrading @open-pencil/cli.
"""
import re, shutil, subprocess, sys
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

SRC = "/System/Library/Fonts/SFNS.ttf"
root = Path(subprocess.check_output(["npm", "root", "-g"], text=True).strip())
core = next(p for p in (root / "@open-pencil/cli/node_modules/@open-pencil/core", root / "@open-pencil/core") if p.is_dir())
assets = core / "assets"
# The table moved from dist/text/fonts.js to dist/text/font/bundled.js in @open-pencil/cli 0.18.
fonts_js = next(p for p in (core / "dist/text/font/bundled.js", core / "dist/text/fonts.js") if p.exists())
FACES = {"Regular": 400, "Medium": 500, "SemiBold": 600, "Bold": 700}
FAMILIES = {"SF Pro Text": 17, "SF Pro Display": 28}  # optical size axis
entries = []
for fam, opsz in FAMILIES.items():
    for style, wght in FACES.items():
        fn = f"{fam.replace(' ', '')}-{style}.ttf"
        if not (assets / fn).exists():
            f = TTFont(SRC)
            instantiateVariableFont(f, {"wght": wght, "opsz": opsz, "wdth": 100, "GRAD": 400}, inplace=True)
            f.save(assets / fn)
        entries.append(f'\t"{fam}|{style}": "/{fn}"')
js = fonts_js.read_text()
if "SF Pro Text|Regular" not in js:
    js = re.sub(r'(const BUNDLED_FONTS = \{\n)', lambda m: m.group(1) + ",\n".join(entries) + ",\n", js, count=1)
    fonts_js.write_text(js)
print("SF Pro registered in", core)
