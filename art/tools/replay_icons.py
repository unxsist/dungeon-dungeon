#!/usr/bin/env python3
"""REPLAY icons: skirmish mutators and challenge medals.

    python3 art/tools/replay_icons.py

Trims the generated sources in art/inbox/ui/{mutators,challenges}/ and writes 256 px square icons
into game/assets/ui/icons/ (the same treatment as ui_assets.py icons). Needs ImageMagick 7.
"""
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "art/inbox/ui"
OUT = ROOT / "game/assets/ui/icons"


def bbox(path: pathlib.Path) -> str:
    out = subprocess.run(["magick", str(path), "-alpha", "extract", "-threshold", "8%", "-format", "%@", "info:"],
                         check=True, capture_output=True, text=True)
    return out.stdout.strip()


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for group in ["mutators", "challenges"]:
        for f in sorted((SRC / group).glob("*.png")):
            subprocess.run(["magick", str(f), "-crop", bbox(f), "+repage", "-resize", "240x240", "-gravity", "center",
                            "-background", "none", "-extent", "256x256", str(OUT / f.name)], check=True)
            print(f.name)


if __name__ == "__main__":
    main()
