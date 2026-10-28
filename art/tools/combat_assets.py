#!/usr/bin/env python3
"""COMBAT: game-ready art for fights and rival keepers, from art/inbox/ui/{rivals,combat}/).

    python3 art/tools/combat_assets.py

Writes into game/assets/:
  ui/portraits/rival_<persona>.png   round badges like the creature portraits (ui_assets.py)
  ui/rivals/rival_<persona>.png      the trimmed bust (512 px high) for the RivalCard
  ui/icons/spell_<name>.png          battle spell icons (256 px, like ui_assets.icons)
  fx/combat/ko.png, flee.png         in-world stickers; scrap_1..3.png paper scraps for hit particles
Needs ImageMagick 7 (`magick`).
"""
import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ui_assets  # noqa: E402

ROOT = ui_assets.ROOT
SRC = ROOT / "art/inbox/ui"
UI = ROOT / "game/assets/ui"
FX = ROOT / "game/assets/fx/combat"

# Badge colour behind each rival (Rivals.PERSONAS "color", a little lighter).
RIVALS = {"turtle": "#A9BBAE", "rusher": "#F4A06A", "poacher": "#E7A6D3", "schemer": "#8FC2A2"}
INK = ui_assets.INK
magick = ui_assets.magick
cut = ui_assets.cut


def badge(src: pathlib.Path, color: str, out: pathlib.Path, n: int = 256) -> None:
	tmp = out.with_suffix(".tmp.png")
	# The head and shoulders: a square from the top of the trimmed bust.
	magick(*cut(src), "-gravity", "north", "-background", "none", "-extent", "%[fx:max(w,h)]x%[fx:max(w,h)]",
		"-resize", f"{n}x{n}", str(tmp))
	r = n / 2
	magick("-size", f"{n}x{n}", "xc:none",
		"-fill", color, "-draw", f"circle {r},{r} {r},{12}",
		str(tmp), "-compose", "over", "-composite",
		"(", "-size", f"{n}x{n}", "xc:black", "-fill", "white", "-draw", f"circle {r},{r} {r},{12}", ")",
		"-alpha", "off", "-compose", "copy_opacity", "-composite",
		"-compose", "over",
		"-fill", "none", "-stroke", INK, "-strokewidth", "9", "-draw", f"circle {r},{r} {r},{12}",
		"-stroke", "white", "-strokewidth", "7", "-draw", f"circle {r},{r} {r},{4.5}",
		str(out))
	tmp.unlink()


def scraps(src: pathlib.Path) -> None:
	"""Split the paper-scrap sheet into its pieces (connected alpha blobs, largest three)."""
	out = subprocess.run(["magick", str(src), "-alpha", "extract", "-threshold", "10%", "-define",
		"connected-components:verbose=true", "-define", "connected-components:area-threshold=4000",
		"-connected-components", "8", "null:"], check=True, capture_output=True, text=True).stdout
	boxes = []
	for line in out.splitlines()[1:]:
		parts = line.split()
		if len(parts) < 5 or not parts[-1].startswith(("gray(255", "srgb(255")):
			continue
		geo = parts[1]
		area = int(parts[3])
		boxes.append((area, geo))
	boxes.sort(reverse=True)
	for n, (_, geo) in enumerate(boxes[:3], 1):
		magick(str(src), "-crop", geo, "+repage", "-resize", "96x96", "-gravity", "center", "-background", "none",
			"-extent", "96x96", str(FX / f"scrap_{n}.png"))


def main() -> None:
	(UI / "rivals").mkdir(parents=True, exist_ok=True)
	(UI / "portraits").mkdir(parents=True, exist_ok=True)
	FX.mkdir(parents=True, exist_ok=True)
	for name, color in RIVALS.items():
		src = SRC / "rivals" / f"rival_{name}.png"
		badge(src, color, UI / "portraits" / f"rival_{name}.png")
		magick(*cut(src), "-resize", "x512", str(UI / "rivals" / f"rival_{name}.png"))
	for name in ["spell_team_building", "spell_mandatory_fun", "spell_retreat"]:
		magick(*cut(SRC / "combat" / f"{name}.png"), "-resize", "240x240", "-gravity", "center",
			"-background", "none", "-extent", "256x256", str(UI / "icons" / f"{name}.png"))
	magick(*cut(SRC / "combat/fx_ko.png"), "-resize", "512x", str(FX / "ko.png"))
	magick(*cut(SRC / "combat/fx_flee.png"), "-resize", "160x160", str(FX / "flee.png"))
	scraps(SRC / "combat/fx_scrap.png")


if __name__ == "__main__":
	main()
