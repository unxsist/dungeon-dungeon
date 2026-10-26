#!/usr/bin/env python3
"""Build game-ready UI art from the generated sources in art/inbox/ui/.

    python3 art/tools/ui_assets.py

Writes into game/assets/ui/:
  icons/<name>.png      trimmed, square, 256 px (resources, rooms, spells, status)
  frames/<name>.png     panel / button / ribbon 9-patch sources, 512 px wide (2x)
  logo.png, logo_small.png, mascot.png, memo.png
  portraits/<creature>.png  round badge portraits cut from art/inbox/<creature>/sheet.png
Needs ImageMagick 7 (`magick`).
"""
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "art/inbox/ui"
OUT = ROOT / "game/assets/ui"

# Head crops (x, y, size) in the creature reference sheets, and the badge colour behind them.
PORTRAITS = {
    "imp": ((170, 90, 700), "#F2B320"),
    "goblin": ((180, 50, 720), "#7FC4A8"),
    "succubus": ((150, 10, 680), "#F0A6C8"),
    "troll": ((150, 30, 600), "#F2C94C"),
    "hellhound": ((540, 60, 680), "#F08A3C"),
}
INK = "#2A1414"


def magick(*args: str) -> None:
    subprocess.run(["magick", *args], check=True)


def icons() -> None:
    (OUT / "icons").mkdir(parents=True, exist_ok=True)
    for group in ["resources", "status", "rooms", "rooms2", "spells"]:
        for f in sorted((SRC / group).glob("*.png")):
            magick(str(f), "-trim", "+repage", "-resize", "240x240", "-gravity", "center",
                   "-background", "none", "-extent", "256x256", str(OUT / "icons" / f.name))


def frames() -> None:
    (OUT / "frames").mkdir(parents=True, exist_ok=True)
    for name in ["panel", "panel_dark", "button", "ribbon"]:
        f = SRC / "panels" / f"{name}.png"
        width = 768 if name == "ribbon" else 384
        magick(str(f), "-trim", "+repage", "-resize", f"{width}x", str(OUT / "frames" / f"{name}.png"))


def singles() -> None:
    magick(str(SRC / "logo/logo.png"), "-trim", "+repage", "-resize", "1400x", str(OUT / "logo.png"))
    magick(str(SRC / "logo/logo_small.png"), "-trim", "+repage", "-resize", "256x256", str(OUT / "logo_small.png"))
    magick(str(SRC / "mascot/mascot.png"), "-trim", "+repage", "-resize", "x900", str(OUT / "mascot.png"))
    magick(str(SRC / "mascot/memo.png"), "-trim", "+repage", "-resize", "512x", str(OUT / "memo.png"))


def portraits() -> None:
    """Round badge: coloured disc, the head clipped to the disc, an ink ring and a white paper rim."""
    (OUT / "portraits").mkdir(parents=True, exist_ok=True)
    tmp = OUT / "portraits/_tmp.png"
    n = 256
    for name, ((x, y, s), color) in PORTRAITS.items():
        sheet = ROOT / f"art/inbox/{name}/sheet.png"
        magick(str(sheet), "-crop", f"{s}x{s}+{x}+{y}", "+repage", "-resize", f"{n}x{n}", str(tmp))
        r = n / 2
        magick(
            "-size", f"{n}x{n}", "xc:none",
            # disc behind the head
            "-fill", color, "-draw", f"circle {r},{r} {r},{12}",
            str(tmp), "-compose", "over", "-composite",
            # clip to the disc
            "(", "-size", f"{n}x{n}", "xc:black", "-fill", "white", "-draw", f"circle {r},{r} {r},{12}", ")",
            "-alpha", "off", "-compose", "copy_opacity", "-composite",
            # ink ring and paper rim
            "-compose", "over",
            "-fill", "none", "-stroke", INK, "-strokewidth", "9", "-draw", f"circle {r},{r} {r},{12}",
            "-stroke", "white", "-strokewidth", "7", "-draw", f"circle {r},{r} {r},{4.5}",
            str(OUT / "portraits" / f"{name}.png"))
    tmp.unlink()


if __name__ == "__main__":
    icons()
    frames()
    singles()
    portraits()
    print("UI assets written to", OUT)
