#!/usr/bin/env python3
"""DRAMA: install the trait and career icons (art/inbox/ui/drama_traits, drama_career) as game/assets/ui/icons/<name>.png, trimmed and squared to 256 px the
same way art/tools/ui_assets.py does its icons.

    python3 art/tools/drama_icons.py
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
    for group in ["drama_traits", "drama_career"]:
        for f in sorted((SRC / group).glob("*.png")):
            subprocess.run(["magick", str(f), "-crop", bbox(f), "+repage", "-resize", "240x240", "-gravity", "center",
                            "-background", "none", "-extent", "256x256", str(OUT / f.name)], check=True)
            print(f.name)


if __name__ == "__main__":
    main()
