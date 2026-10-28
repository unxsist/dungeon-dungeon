#!/usr/bin/env python3
"""Build game-ready UI art from the generated sources in art/inbox/ui/.

    python3 art/tools/ui_assets.py [step ...]   (steps: cursors icons hellos_icons hellos frames console singles portraits)

Writes into game/assets/ui/:
  icons/<name>.png      trimmed, square, 256 px (resources, rooms, spells, status)
  frames/<name>.png     panel / button / ribbon 9-patch sources, 512 px wide (2x); the HUD's
                        console / topbar / slot / tab_off / plate
  logo.png, logo_small.png, mascot.png, memo.png, results_victory.png, results_defeat.png
  portraits/<creature>.png  round badge portraits cut from art/inbox/<creature>/sheet.png
and game/assets/cursors/cursor_<name>.png (128 px; prints the hotspots for HandController.CURSORS).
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


# HellOS: flat icons that replace the old paper stickers of the same
# name, and the HellOS art (the Impclip assistant, avatars, app tiles, the spinner, retro bits).
# (Points of interest keep their paper stickers: they float over the 3D dungeon.)
HELLOS_ICONS = ["hellos_kpi", "hellos_rooms", "hellos_spells", "hellos_traps", "hellos_status", "hellos_events"]
# Generated but not shipped (transparency holes; the HellOS mark stands in for Head Office).
HELLOS_SKIP = ["head_office", "stamp_approved"]
HELLOS_ART = ["hellos_apps", "hellos_specials", "hellos_extra", "hellos_fix"]


# The generator's transparency sometimes punches holes into solid shapes (a blotch of alpha in a disc):
# these sources get their enclosed holes filled with the shape's colour.
FILL_HOLES = {
    "head_office": "#F5B82E", "avatar_facilities": "#9C8B82", "avatar_rnd": "#62C8EA", "avatar_payroll": "#FF8A3D",
    "avatar_hr": "#E8452C", "avatar_compliance": "#F3E9DC", "spell_heal": "#3ECF8E",
}


def source(f: pathlib.Path) -> pathlib.Path:
    """The file to cut: f, or a copy with its enclosed transparent holes filled (FILL_HOLES)."""
    color = FILL_HOLES.get(f.stem)
    if not color:
        return f
    tmp = pathlib.Path("/tmp") / f"ui_assets_{f.parent.name}_{f.name}"
    work = pathlib.Path("/tmp") / f"ui_assets_holes_{f.stem}"
    # Holes: transparent pixels the outside can't reach (flood the outside from a corner of a
    # bordered copy, so shapes touching the canvas edge don't split the outside up).
    magick(str(f), "-alpha", "extract", "-threshold", "50%", "-bordercolor", "black", "-border", "4",
           "-fill", "gray50", "-draw", "color 0,0 floodfill", "-shave", "4x4",
           "-fill", "red", "-opaque", "white", "-fill", "white", "-opaque", "black", "-fill", "black", "+opaque", "white",
           f"{work}_h.png")
    # Around the holes, the half-transparent dark fringe gets the colour too.
    magick(f"{work}_h.png", "-morphology", "Dilate", "Disk:12", "(", str(f), "-alpha", "extract", "-threshold", "96%", "-negate", ")",
           "-compose", "multiply", "-composite", f"{work}_r.png")
    magick(str(f), "(", "-clone", "0", "-alpha", "off", "-fill", color, "-colorize", "100", f"{work}_h.png",
           "-morphology", "Dilate", "Disk:12", "-alpha", "off", "-compose", "copy_opacity", "-composite", ")",
           "+swap", "-compose", "over", "-composite",
           "(", "-clone", "0", "-alpha", "off", "-fill", color, "-colorize", "100", f"{work}_r.png", "-alpha", "off",
           "-compose", "copy_opacity", "-composite", ")", "-compose", "over", "-composite", str(tmp))
    return tmp


def icons(groups: list[str] | None = None) -> None:
    (OUT / "icons").mkdir(parents=True, exist_ok=True)
    # The old sticker groups first; the HellOS groups overwrite the names they redraw.
    for group in groups or ["resources", "status", "rooms", "rooms2", "rooms3", "spells", "spells2", "traps", "conflict", "hud",
                            "hud2", "explore", "events"] + HELLOS_ICONS:
        for f in sorted((SRC / group).glob("*.png")):
            magick(*cut(source(f)), "-resize", "240x240", "-gravity", "center",
                   "-background", "none", "-extent", "256x256", str(OUT / "icons" / f.name))


def hellos() -> None:
    """HellOS art into game/assets/ui/hellos/: trimmed, 512 px on the long side (the signature 768)."""
    (OUT / "hellos").mkdir(parents=True, exist_ok=True)
    for group in HELLOS_ART:
        for f in sorted((SRC / group).glob("*.png")):
            if f.stem.startswith("avatar_") or f.stem in HELLOS_SKIP:
                continue  # (chat avatars are composed in code from the flat icons: UiTheme.avatar)
            size = "768x768" if f.stem == "signature" else "512x512"
            magick(*cut(source(f)), "-resize", size, str(OUT / "hellos" / f.name))


def frames() -> None:
    (OUT / "frames").mkdir(parents=True, exist_ok=True)
    for name in ["panel", "panel_dark", "button", "ribbon"]:
        f = SRC / "panels" / f"{name}.png"
        width = 768 if name == "ribbon" else 384
        magick(*cut(f), "-resize", f"{width}x", str(OUT / "frames" / f"{name}.png"))


# The HUD's top bar and bottom console: name -> width in px (2x).
CONSOLE = {"console": 1024, "topbar": 1600, "slot": 256, "tab_off": 320, "plate": 384}


def console() -> None:
    (OUT / "frames").mkdir(parents=True, exist_ok=True)
    for name, width in CONSOLE.items():
        f = SRC / "console" / f"{name}.png"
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


# Cursors whose hotspot is a tip in the top-left corner; the others click at their centre.
TIP_CURSORS = ["point", "dig", "build", "sell", "trap"]
CURSOR_PX = 128


def alpha_mask(path: pathlib.Path) -> bytes:
    out = subprocess.run(["magick", str(path), "-alpha", "extract", "-depth", "8", "gray:-"],
                         check=True, capture_output=True)
    return out.stdout


def cursors() -> None:
    """Trimmed, fitted into 128 px squares: tip cursors pinned to the top-left corner (the tip is
    the hotspot), the rest centred. Prints the hotspots."""
    out_dir = ROOT / "game/assets/cursors"
    out_dir.mkdir(parents=True, exist_ok=True)
    for f in sorted(list((SRC / "cursors").glob("cursor_*.png")) + list((SRC / "cursors2").glob("cursor_*.png"))):
        name = f.stem.removeprefix("cursor_")
        dst = out_dir / f.name
        tip = name in TIP_CURSORS
        magick(*cut(f), "-resize", f"{CURSOR_PX - 4}x{CURSOR_PX - 4}", "-background", "none",
               "-gravity", "northwest" if tip else "center",
               *(["-splice", "2x2"] if tip else []), "-extent", f"{CURSOR_PX}x{CURSOR_PX}", str(dst))
        if tip:
            a = alpha_mask(dst)
            best = min(((x + y, x, y) for y in range(CURSOR_PX) for x in range(CURSOR_PX)
                        if a[y * CURSOR_PX + x] > 160), default=(0, 0, 0))
            hot = (best[1] + 3, best[2] + 3)
        else:
            hot = (CURSOR_PX // 2, CURSOR_PX // 2)
        print(f'cursor {name}: Vector2({hot[0]}, {hot[1]})')


STEPS = {"cursors": cursors, "icons": icons, "hellos_icons": lambda: icons(HELLOS_ICONS), "hellos": hellos, "frames": frames, "console": console, "singles": singles,
         "portraits": portraits}

if __name__ == "__main__":
    # Every step, or only the ones named: python3 art/tools/ui_assets.py icons hellos
    import sys
    for step in sys.argv[1:] or list(STEPS):
        STEPS[step]()
    print("UI assets written to", OUT)
