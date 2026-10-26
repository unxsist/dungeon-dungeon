#!/usr/bin/env python3
"""Build game-ready UI art from the generated sources in art/inbox/ui/.

    python3 art/tools/ui_assets.py

Writes into game/assets/ui/:
  icons/<name>.png      trimmed, square, 256 px (resources, rooms, spells, status)
  frames/<name>.png     panel / button / ribbon 9-patch sources, 512 px wide (2x)
  logo.png, logo_small.png, mascot.png, memo.png, results_victory.png, results_defeat.png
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
    "angel": ((210, 110, 640), "#9FD3F2"),
    "paladin": ((380, 110, 500), "#9FD3F2"),
    "cherub": ((250, 110, 700), "#9FD3F2"),
}
INK = "#2A1414"


def magick(*args: str) -> None:
    subprocess.run(["magick", *args], check=True)


def bbox(path: pathlib.Path) -> str:
    """Crop geometry of the visible art: ignores the faint alpha haze the generator leaves around it."""
    out = subprocess.run(["magick", str(path), "-alpha", "extract", "-threshold", "8%", "-format", "%@", "info:"],
                         check=True, capture_output=True, text=True)
    return out.stdout.strip()


def cut(path: pathlib.Path) -> list[str]:
    return [str(path), "-crop", bbox(path), "+repage"]


def icons() -> None:
    (OUT / "icons").mkdir(parents=True, exist_ok=True)
    for group in ["resources", "status", "rooms", "rooms2", "spells", "spells2", "traps", "conflict"]:
        for f in sorted((SRC / group).glob("*.png")):
            magick(*cut(f), "-resize", "240x240", "-gravity", "center",
                   "-background", "none", "-extent", "256x256", str(OUT / "icons" / f.name))


def frames() -> None:
    (OUT / "frames").mkdir(parents=True, exist_ok=True)
    for name in ["panel", "panel_dark", "button", "ribbon"]:
        f = SRC / "panels" / f"{name}.png"
        width = 768 if name == "ribbon" else 384
        magick(*cut(f), "-resize", f"{width}x", str(OUT / "frames" / f"{name}.png"))


def singles() -> None:
    magick(*cut(SRC / "logo/logo.png"), "-resize", "1400x", str(OUT / "logo.png"))
    magick(*cut(SRC / "logo/logo_small.png"), "-resize", "256x256", str(OUT / "logo_small.png"))
    magick(*cut(SRC / "mascot/mascot.png"), "-resize", "x900", str(OUT / "mascot.png"))
    magick(*cut(SRC / "mascot/memo.png"), "-resize", "512x", str(OUT / "memo.png"))
    for name in ["victory", "defeat"]:
        magick(*cut(SRC / f"results/{name}.png"), "-resize", "x760", str(OUT / f"results_{name}.png"))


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
