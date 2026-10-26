#!/usr/bin/env python3
"""Derive a tileable normal map from a painted texture.

    make_normal.py in.png out.png [--height luma|inv|sat|gold] [--strength 3.0] [--blur 1.5]

The height comes from the image itself (luma: bright = raised, inv: dark = raised,
sat: saturated = raised, e.g. bricks over grey mortar; gold: yellow nuggets raised over
the soil). Sobel gradients wrap around the edges so the result tiles like the source.
Output is an OpenGL-style (Y+) tangent-space normal map, which is what Godot expects.
Needs ImageMagick 7 (`magick`).
"""
import argparse
import subprocess


HEIGHT_OPS = {
	"luma": ["-colorspace", "Gray"],
	"inv": ["-colorspace", "Gray", "-negate"],
	"sat": ["-colorspace", "HSL", "-channel", "G", "-separate", "+channel"],
	# Yellow minus blue: gold nuggets stand out, soil and stones stay low.
	"gold": ["-fx", "clamp((r+g)*0.5-b*0.8)", "-colorspace", "Gray"],
}


def main() -> None:
	ap = argparse.ArgumentParser()
	ap.add_argument("src")
	ap.add_argument("dst")
	ap.add_argument("--height", default="luma", choices=HEIGHT_OPS)
	ap.add_argument("--strength", type=float, default=3.0)
	ap.add_argument("--blur", type=float, default=1.5)
	ap.add_argument("--size", type=int, default=1024)
	a = ap.parse_args()

	n = a.size
	cmd = ["magick", a.src, "-alpha", "off", "-resize", f"{n}x{n}!"] + HEIGHT_OPS[a.height]
	cmd += ["-virtual-pixel", "tile", "-blur", f"0x{a.blur}", "-depth", "8", "gray:-"]
	h = subprocess.run(cmd, check=True, capture_output=True).stdout
	assert len(h) == n * n, len(h)

	s = a.strength / 255.0
	out = bytearray(n * n * 3)
	for y in range(n):
		ym = ((y - 1) % n) * n
		y0 = y * n
		yp = ((y + 1) % n) * n
		for x in range(n):
			xm = (x - 1) % n
			xp = (x + 1) % n
			dx = (h[ym + xp] + 2 * h[y0 + xp] + h[yp + xp]) - (h[ym + xm] + 2 * h[y0 + xm] + h[yp + xm])
			dy = (h[yp + xm] + 2 * h[yp + x] + h[yp + xp]) - (h[ym + xm] + 2 * h[ym + x] + h[ym + xp])
			nx = -dx * s
			ny = dy * s  # image rows go down, tangent-space Y goes up
			inv = 1.0 / (nx * nx + ny * ny + 1.0) ** 0.5
			o = (y0 + x) * 3
			out[o] = int((nx * inv * 0.5 + 0.5) * 255.0)
			out[o + 1] = int((ny * inv * 0.5 + 0.5) * 255.0)
			out[o + 2] = int((inv * 0.5 + 0.5) * 255.0)
	subprocess.run(["magick", "-size", f"{n}x{n}", "-depth", "8", "rgb:-", a.dst], input=bytes(out), check=True)
	print("normal:", a.dst)


if __name__ == "__main__":
	main()
