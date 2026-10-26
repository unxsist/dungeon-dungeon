"""Look at sounds without hearing them: waveform + spectrogram PNGs, loudness stats, loop seams.

  python3 art/audio/analyze.py game/assets/audio/sfx/*.wav       # stats table
  python3 art/audio/analyze.py --png OUT_DIR FILES...              # plus one PNG per file
  python3 art/audio/analyze.py --sheet OUT.png FILES...            # one labelled contact sheet

Each plot: top = waveform envelope (red lines at -3 dBFS, orange at -1 dBFS), middle =
spectrogram (0..8 kHz linear, grid every 2 kHz; 0..sr/2 for the right strip), bottom strip =
the loop seam (last 20 ms | first 20 ms, centred), so a click at the wrap point is visible.
"""

from __future__ import annotations

import cmath
import math
import os
import struct
import subprocess
import sys
import tempfile
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synth  # noqa: E402

# --- PNG ----------------------------------------------------------------------


def write_png(path: str, w: int, h: int, px: bytearray) -> None:
	"""px: RGB bytes, row-major."""
	raw = bytearray()
	for y in range(h):
		raw.append(0)
		raw.extend(px[y * w * 3:(y + 1) * w * 3])

	def chunk(t: bytes, d: bytes) -> bytes:
		return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

	data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
	data += chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
	with open(path, "wb") as f:
		f.write(data)


class Canvas:
	def __init__(self, w: int, h: int, bg=(18, 14, 20)):
		self.w, self.h = w, h
		self.px = bytearray(bytes(bg) * (w * h))

	def set(self, x: int, y: int, c) -> None:
		if 0 <= x < self.w and 0 <= y < self.h:
			i = (y * self.w + x) * 3
			self.px[i:i + 3] = bytes(c)

	def vline(self, x: int, y0: int, y1: int, c) -> None:
		for y in range(min(y0, y1), max(y0, y1) + 1):
			self.set(x, y, c)

	def hline(self, y: int, x0: int, x1: int, c, dash: int = 0) -> None:
		for x in range(x0, x1):
			if not dash or (x // dash) % 2 == 0:
				self.set(x, y, c)

	def save(self, path: str) -> None:
		write_png(path, self.w, self.h, self.px)


# --- FFT ----------------------------------------------------------------------


def fft(a: list) -> list:
	n = len(a)
	if n == 1:
		return a
	even = fft(a[0::2])
	odd = fft(a[1::2])
	out = [0j] * n
	for k in range(n // 2):
		t = cmath.exp(-2j * math.pi * k / n) * odd[k]
		out[k] = even[k] + t
		out[k + n // 2] = even[k] - t
	return out


def colormap(v: float):
	"""0..1 -> dark purple, magenta, orange, pale yellow."""
	v = max(0.0, min(1.0, v))
	stops = [(0.0, (10, 6, 18)), (0.35, (90, 20, 110)), (0.65, (220, 70, 50)), (0.85, (250, 170, 40)), (1.0, (255, 250, 200))]
	for (a, ca), (b, cb) in zip(stops, stops[1:]):
		if v <= b:
			t = (v - a) / (b - a)
			return tuple(int(ca[i] + (cb[i] - ca[i]) * t) for i in range(3))
	return stops[-1][1]


# --- Stats --------------------------------------------------------------------


def to_mono(x):
	if isinstance(x, tuple):
		return [(a + b) * 0.5 for a, b in zip(*x)]
	return x


def stats(x, sr: int) -> dict:
	chans = list(x) if isinstance(x, tuple) else [x]
	m = to_mono(x)
	n = len(m)
	pk = max(synth.peak(c) for c in chans)
	rms = math.sqrt(sum(v * v for v in m) / max(1, n))
	dc = sum(m) / max(1, n)
	clip = sum(1 for c in chans for v in c if abs(v) >= 0.999)
	# Loop seam: jump across the wrap vs the typical sample-to-sample step.
	steps = [abs(m[i + 1] - m[i]) for i in range(0, n - 1, max(1, n // 4000))]
	typical = sorted(steps)[int(len(steps) * 0.9)] if steps else 0.0
	seam = max(abs(c[0] - c[-1]) for c in chans) if n else 0.0
	# High-frequency share (energy above 6 kHz) from a few FFT frames.
	hf = tot = 0.0
	size = 1024
	frames = max(1, min(40, n // size))
	for f in range(frames):
		s = (n - size) * f // max(1, frames - 1) if n > size else 0
		seg = m[s:s + size] + [0.0] * max(0, size - len(m[s:s + size]))
		win = [seg[i] * (0.5 - 0.5 * math.cos(2 * math.pi * i / size)) for i in range(size)]
		spec = fft(win)
		for k in range(1, size // 2):
			e = abs(spec[k]) ** 2
			tot += e
			if k * sr / size > 6000:
				hf += e
	return {
		"dur": n / sr, "peak_db": 20 * math.log10(pk) if pk > 0 else -120.0,
		"rms_db": 20 * math.log10(rms) if rms > 0 else -120.0, "dc": dc, "clip": clip,
		"seam": seam, "seam_ratio": seam / typical if typical > 0 else 0.0,
		"hf": hf / tot if tot > 0 else 0.0,
	}


# --- Plot ---------------------------------------------------------------------


def plot(x, sr: int, path: str, w: int = 720) -> None:
	m = to_mono(x)
	n = len(m)
	wave_h, spec_h, seam_h = 90, 128, 40
	c = Canvas(w, wave_h + spec_h + seam_h + 4)
	# Waveform envelope.
	mid = wave_h // 2
	for px in range(w):
		a = n * px // w
		b = max(a + 1, n * (px + 1) // w)
		seg = m[a:b] or [0.0]
		lo, hi = min(seg), max(seg)
		col = (255, 60, 60) if max(-lo, hi) >= 0.999 else (120, 220, 170)
		c.vline(px, int(mid - hi * mid), int(mid - lo * mid), col)
	for lvl, col in ((synth.db(-3), (200, 40, 40)), (synth.db(-1), (230, 140, 30))):
		c.hline(int(mid - lvl * mid), 0, w, col, dash=4)
		c.hline(int(mid + lvl * mid), 0, w, col, dash=4)
	c.hline(mid, 0, w, (60, 60, 70), dash=2)
	# Spectrogram, 0..8 kHz.
	size = 512
	top = wave_h + 2
	fmax = min(8000.0, sr / 2)
	bins = int(fmax * size / sr)
	for px in range(w):
		s = int((n - size) * px / max(1, w - 1)) if n > size else 0
		seg = m[s:s + size]
		seg = seg + [0.0] * (size - len(seg))
		win = [seg[i] * (0.5 - 0.5 * math.cos(2 * math.pi * i / size)) for i in range(size)]
		spec = fft(win)
		for py in range(spec_h):
			k = 1 + int((spec_h - 1 - py) * (bins - 1) / (spec_h - 1))
			mag = abs(spec[k]) / (size / 4)
			dbv = 20 * math.log10(mag + 1e-9)
			c.set(px, top + py, colormap((dbv + 80) / 80))
	for khz in range(2000, int(fmax), 2000):
		y = top + spec_h - 1 - int(khz / fmax * (spec_h - 1))
		c.hline(y, 0, w, (80, 80, 90), dash=3)
	# Loop seam: last 20 ms | first 20 ms.
	k = min(n // 2, int(0.02 * sr))
	seam = m[n - k:] + m[:k] if k > 0 else []
	top = wave_h + spec_h + 4
	smid = top + seam_h // 2
	for px in range(w):
		if not seam:
			break
		i = len(seam) * px // w
		v = seam[i]
		c.set(px, int(smid - v * (seam_h // 2 - 1)), (240, 230, 120))
	c.vline(w // 2, top, top + seam_h - 1, (90, 90, 160))
	c.save(path)


def load(path: str):
	return synth.read_any(path)


def _one(job):
	f, out_dir = job
	x, sr = load(f)
	st = stats(x, sr)
	p = None
	if out_dir:
		p = os.path.join(out_dir, os.path.splitext(os.path.basename(f))[0] + ".png")
		plot(x, sr, p)
	return f, st, p


def main(argv: list) -> None:
	png_dir = sheet = None
	files = []
	i = 0
	while i < len(argv):
		if argv[i] == "--png":
			png_dir = argv[i + 1]
			i += 2
		elif argv[i] == "--sheet":
			sheet = argv[i + 1]
			i += 2
		else:
			files.append(argv[i])
			i += 1
	tmp = tempfile.mkdtemp() if sheet and not png_dir else None
	out_dir = png_dir or tmp
	if out_dir:
		os.makedirs(out_dir, exist_ok=True)
	from multiprocessing import Pool
	with Pool() as pool:
		results = pool.map(_one, [(f, out_dir) for f in files])
	pngs = []
	print("%-34s %6s %7s %7s %6s %5s %6s %5s" % ("file", "dur", "peak", "rms", "hf%", "clip", "seam", "x"))
	for f, st, p in results:
		print("%-34s %6.2f %7.1f %7.1f %6.1f %5d %6.3f %5.1f" % (os.path.basename(f), st["dur"], st["peak_db"],
			st["rms_db"], st["hf"] * 100, st["clip"], st["seam"], st["seam_ratio"]))
		if p:
			pngs.append((p, "%s  %.2fs  pk %.1f  rms %.1f" % (os.path.basename(f), st["dur"], st["peak_db"], st["rms_db"])))
	if sheet and pngs:
		cmd = ["magick", "montage"]
		for p, label in pngs:
			cmd += ["-label", label, p]
		cmd += ["-tile", "3x", "-geometry", "+6+6", "-background", "#222", "-fill", "#ddd", "-pointsize", "14", sheet]
		subprocess.run(cmd, check=True)
		print("sheet:", sheet)


if __name__ == "__main__":
	main(sys.argv[1:])
