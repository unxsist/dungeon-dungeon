#!/usr/bin/env python3
"""Game-ready menu art (MENUS) from the generated sources in art/inbox/ui/menu*/:

  game/assets/ui/menu/menu_*.png, tab_*.png, speed_*.png   256 px icons
  game/assets/ui/menu/now_hiring.png, bunting.png, ...     title-screen art

  python3 art/tools/menu_assets.py
"""

import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "art/inbox/ui"
OUT = ROOT / "game/assets/ui/menu"

# name -> resize geometry
SINGLES = {
    "now_hiring": "640x",
    "bunting": "1800x",
    "stamp_filed": "512x",
    "mascot_coffee": "x900",
    "mascot_badge": "x900",
    "id_card": "900x",
}


def magick(*args: str) -> None:
    subprocess.run(["magick", *args], check=True)


def bbox(path: pathlib.Path) -> str:
    """Crop geometry of the visible art: ignores the faint alpha haze the generator leaves around it."""
    out = subprocess.run(["magick", str(path), "-alpha", "extract", "-threshold", "8%", "-format", "%@", "info:"],
                         check=True, capture_output=True, text=True)
    return out.stdout.strip()


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for group in ["menu_icons", "menu_icons2"]:
        for f in sorted((SRC / group).glob("*.png")):
            magick(str(f), "-crop", bbox(f), "+repage", "-resize", "240x240", "-gravity", "center",
                   "-background", "none", "-extent", "256x256", str(OUT / f.name))
            print("icon", f.name)
    for name, geo in SINGLES.items():
        f = SRC / "menu" / f"{name}.png"
        magick(str(f), "-crop", bbox(f), "+repage", "-resize", geo, str(OUT / f.name))
        print("art", f.name)


if __name__ == "__main__":
    main()
