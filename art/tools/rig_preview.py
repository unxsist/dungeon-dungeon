#!/usr/bin/env python3
"""Composite a generated rig exactly as PaperPuppet assembles it (rest pose, no animation).

  rig_preview.py NAME [OUT.png]

Draws parts in layer order (lowest first), back parts darkened like in the game, and marks
each joint with a small cross. Writes art/work/NAME/rig_preview.png by default.
"""
import json
import os
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RASTER = 2


def main() -> None:
    name = sys.argv[1]
    d = os.path.join(ROOT, "game", "assets", "puppets", name)
    rig = json.load(open(os.path.join(d, "rig.json")))
    parts = {p["name"]: p for p in rig["parts"]}

    def absolute(p: dict) -> tuple[float, float, float]:
        x, y = p["pos"]
        layer = p["layer"]
        if p["parent"]:
            px, py, _ = absolute(parts[p["parent"]])
            x, y = x + px, y + py
        return x, y, layer

    placed = []
    for p in rig["parts"]:
        if p["name"] == "sign":
            continue  # only shown while striking
        x, y, layer = absolute(p)
        w, h = subprocess.run(["magick", "identify", "-format", "%w %h", os.path.join(d, p["tex"] + ".png")],
                              capture_output=True, text=True, check=True).stdout.split()
        w, h = int(w) / RASTER, int(h) / RASTER
        left = x - p["pivot"][0]
        top = y + p["pivot"][1]  # y up; pivot measured down from the texture top
        placed.append((layer, p, left, top, w, h, x, y))

    pad = 40
    min_x = min(l for _, _, l, _, _, _, _, _ in placed) - pad
    max_x = max(l + w for _, _, l, _, w, _, _, _ in placed) + pad
    max_y = max(t for _, _, _, t, _, _, _, _ in placed) + pad
    min_y = min(t - h for _, _, _, t, _, h, _, _ in placed) - pad
    s = RASTER
    cw, ch = int((max_x - min_x) * s), int((max_y - min_y) * s)
    args = ["magick", "-size", f"{cw}x{ch}", "xc:#5a3a32"]
    crosses = []
    for layer, p, left, top, w, h, x, y in sorted(placed, key=lambda t: t[0]):
        px, py = int((left - min_x) * s), int((max_y - top) * s)
        tex = os.path.join(d, p["tex"] + ".png")
        if p["back"]:
            args += ["(", tex, "-channel", "RGB", "-evaluate", "multiply", "0.78", "+channel", ")"]
        else:
            args += [tex]
        args += ["-geometry", f"+{px}+{py}", "-composite"]
        jx, jy = int((x - min_x) * s), int((max_y - y) * s)
        crosses.append((jx, jy))
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "art", "work", name, "rig_preview.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    for jx, jy in crosses:
        args += ["-stroke", "#00ffff", "-strokewidth", "3", "-draw", f"line {jx - 8},{jy} {jx + 8},{jy}",
                 "-draw", f"line {jx},{jy - 8} {jx},{jy + 8}"]
    args += [out]
    subprocess.run(args, check=True)
    print(out)


if __name__ == "__main__":
    main()
