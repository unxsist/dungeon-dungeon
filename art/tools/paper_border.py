"""Split a paper cut-out piece into its painted core and its white paper border.

  <blender python> paper_border.py IN.png CORE_OUT.png SIL_OUT.png

Run with Blender's bundled Python (it has numpy):
  ~/.local/opt/blender-*/4.5/python/bin/python3.11 art/tools/paper_border.py ...

The border is the near-white ring connected to the transparent outside (the dark ink
outline separates it from white areas inside the drawing, like a shirt). CORE_OUT is the
piece with that ring removed; SIL_OUT is the piece's full silhouette in flat white, which
the game draws once behind all parts, so a character gets one continuous paper border
instead of a seam around every limb.
"""
import subprocess
import sys

import numpy as np

GROW = 3  # pixels added around the silhouette
RIM = 6   # how far in from the edge the white ring may start


def read_rgba(path: str) -> np.ndarray:
    wh = subprocess.run(["magick", "identify", "-format", "%w %h", path], capture_output=True, text=True,
                        check=True).stdout.split()
    w, h = int(wh[0]), int(wh[1])
    raw = subprocess.run(["magick", path, "-depth", "8", "rgba:-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.uint8).reshape(h, w, 4).copy()


def write_rgba(img: np.ndarray, path: str) -> None:
    h, w = img.shape[:2]
    # Always full RGBA: Godot's Compatibility renderer samples grey+alpha PNGs as red/green.
    subprocess.run(["magick", "-size", f"{w}x{h}", "-depth", "8", "rgba:-", "PNG32:" + path], input=img.tobytes(),
                   check=True)


def dilate(m: np.ndarray) -> np.ndarray:
    out = m.copy()
    out[1:, :] |= m[:-1, :]
    out[:-1, :] |= m[1:, :]
    out[:, 1:] |= m[:, :-1]
    out[:, :-1] |= m[:, 1:]
    return out


def main() -> None:
    src, core_out, sil_out = sys.argv[1:4]
    img = read_rgba(src)
    rgb = img[..., :3].astype(np.int16)
    alpha = img[..., 3]
    solid = alpha > 100
    lo = rgb.min(axis=2)
    hi = rgb.max(axis=2)
    whiteish = (lo > 196) & (hi - lo < 40)
    outside = ~solid
    near = outside.copy()
    for _ in range(RIM):
        near = dilate(near)
    # 1. The white ring: near-white pixels close to the edge, grown through near-white.
    ring = whiteish & near
    for _ in range(200):
        grown = dilate(ring) & whiteish
        if (grown == ring).all():
            break
        ring = grown
    # 2. Some art has a thin dark rim outside the white ring: remove whatever lies between the
    #    outside and the ring (only next to the ring, so rim-less art keeps its ink line).
    near_ring = ring.copy()
    for _ in range(RIM + 2):
        near_ring = dilate(near_ring)
    rim = outside.copy()
    for _ in range(RIM):
        rim = rim | (dilate(rim) & ~ring & near_ring & near)
    border = (ring | rim) & solid
    # Eat one more pixel into the anti-aliased transition so no light fringe remains.
    fringe = dilate(border) & solid & (lo > 150)
    border |= fringe
    core = img.copy()
    core[..., 3] = np.where(border, 0, alpha)
    write_rgba(core, core_out)
    sil = np.zeros_like(img)
    sil[..., :3] = 255
    # Thicken the outer paper border a little (the game shows it at small sizes).
    grown = solid
    for _ in range(GROW):
        grown = dilate(grown)
    sil[..., 3] = np.where(grown, 255, alpha)
    write_rgba(sil, sil_out)
    removed = border.sum() / max(1, solid.sum())
    print(f"border {removed:.0%} of piece")


if __name__ == "__main__":
    main()
