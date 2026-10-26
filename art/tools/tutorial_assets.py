#!/usr/bin/env python3
"""Build the tutorial / narrator UI art from the generated sources in art/inbox/ui/.

    python3 art/tools/tutorial_assets.py

Sources (in art/): inbox/ui/tutorial/, inbox/ui/head_office/, inbox/ui/tutorial_mascot/.
Writes into game/assets/ui/tutorial/:
  <icon>.png                 pointer arrow, map pin, checkboxes, orientation badge, advisor bulb, pennant (256 px)
  head_office(_talk).png     the subtitles' speaker portrait, both framed alike (256 px)
  mascot_<pose>.png          the branch manager pointing / with a clipboard / thumbs up (900 px tall)
Needs ImageMagick 7 (`magick`). The faint alpha haze the generator leaves around the art is cut away.
"""
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "art/inbox/ui"
OUT = ROOT / "game/assets/ui/tutorial"
ICONS = ["pointer_arrow", "marker_pin", "check_empty", "check_done", "orientation", "advisor", "objective"]
POSES = ["point", "clipboard", "thumbs"]
# Alpha below this is haze: dropped; the rest is stretched back to full range.
CLEAN = ["-channel", "A", "-level", "30%,100%", "+channel"]


def magick(*args: str) -> None:
	subprocess.run(["magick", *args], check=True)


def bbox(path: pathlib.Path) -> tuple[int, int, int, int]:
	out = subprocess.run(["magick", str(path), "-alpha", "extract", "-threshold", "30%", "-format", "%@", "info:"],
		check=True, capture_output=True, text=True).stdout.strip()
	wh, x, y = out.replace("+", " ").split()
	w, h = wh.split("x")
	return int(x), int(y), int(w), int(h)


def geometry(boxes: list) -> str:
	x0 = min(b[0] for b in boxes)
	y0 = min(b[1] for b in boxes)
	x1 = max(b[0] + b[2] for b in boxes)
	y1 = max(b[1] + b[3] for b in boxes)
	return f"{x1 - x0}x{y1 - y0}+{x0}+{y0}"


def square(src: pathlib.Path, crop: str, out: pathlib.Path, size: int = 256) -> None:
	inner = size - 16
	magick(str(src), *CLEAN, "-crop", crop, "+repage", "-resize", f"{inner}x{inner}", "-gravity", "center",
		"-background", "none", "-extent", f"{size}x{size}", str(out))


def main() -> None:
	OUT.mkdir(parents=True, exist_ok=True)
	for name in ICONS:
		f = SRC / "tutorial" / f"{name}.png"
		square(f, geometry([bbox(f)]), OUT / f"{name}.png")
	# Both intercom frames share one crop, so the talking lamp flickers in place.
	ho = [SRC / "head_office" / "head_office.png", SRC / "head_office" / "head_office_talk.png"]
	crop = geometry([bbox(f) for f in ho])
	for f in ho:
		square(f, crop, OUT / f.name)
	for pose in POSES:
		f = SRC / "tutorial_mascot" / f"mascot_{pose}.png"
		magick(str(f), *CLEAN, "-crop", geometry([bbox(f)]), "+repage", "-resize", "x900", str(OUT / f.name))
	print(f"wrote {len(ICONS) + len(ho) + len(POSES)} images to {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
	main()
