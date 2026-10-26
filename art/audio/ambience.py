"""Seamless ambience loops: dungeon drone (stereo), lava bubbling and the heart's heartbeat (mono,
played positionally in game).

  python3 art/audio/ambience.py [--only dungeon,lava,heartbeat]

Loops are rendered longer than the loop length and the overhang (reverb tails, events near the
end) is folded back onto the start, so the wrap point is continuous. Every LFO completes a
whole number of cycles per loop.
"""

from __future__ import annotations

import math
import os
import random
import sys
from multiprocessing import Pool

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import (adsr, loop_filter, bell, brown, crackle, db, echo, env_points, exp_decay, fold_loop, highpass,  # noqa: E402
	lowpass, mul, noise, normalize, ns, osc, perc, pink, place, ramp, reverb, reverb_stereo, svf, write_ogg)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "audio", "ambience")
SR = 22050

## Matches the heart model pulse in game/src/view/props.gd: pow(max(sin(t * 2.6), 0), 8).
HEART_PERIOD = 2.0 * math.pi / 2.6


def lfo(n: int, cycles: int, phase: float = 0.0, lo: float = 0.0, hi: float = 1.0) -> list:
	w = 2 * math.pi * cycles / n
	return [lo + (hi - lo) * (0.5 + 0.5 * math.sin(w * i + phase)) for i in range(n)]


def dungeon() -> tuple:
	L = 48.0
	n = ns(L, SR)
	tail = 4.0
	nt = n + ns(tail, SR)
	rnd = random.Random("dungeon")
	left = [0.0] * nt
	right = [0.0] * nt
	# Drone: a low open fifth with slow beating partners and swelling partials.
	for f, g, cyc, ph in ((55.0, 1.0, 3, 0.0), (55.0 * 1.5, 0.55, 4, 1.3), (110.0, 0.35, 5, 2.1), (164.8, 0.12, 7, 0.4),
			(220.0, 0.07, 2, 2.8)):
		for det, pan in ((0.999, -0.6), (1.0013, 0.6)):
			# Phase increments per loop must be whole cycles: snap the frequency.
			fs = round(f * det * L) / L
			w = 2 * math.pi * fs / SR
			amp = lfo(n, cyc, ph + pan, 0.35, 1.0)
			gl = g * (0.5 - pan * 0.35)
			gr = g * (0.5 + pan * 0.35)
			sin = math.sin
			for i in range(n):
				v = sin(w * i) * amp[i]
				left[i] += v * gl
				right[i] += v * gr
	# Cave air: brown noise through a slowly breathing lowpass (looped by crossfading the edges).
	for chan, sd in ((left, 21), (right, 22)):
		air = brown(L + 2.0, SR, seed=sd)
		cut = lfo(len(air), 3, 0.7 if sd == 21 else 2.0, 180, 520)
		air = svf(air, cut, 0.8, "lp")
		_loop_xfade(air, n, ns(2.0, SR))
		for i in range(n):
			chan[i] += air[i] * 0.55
	# Distant rumbles: low, slow swells of filtered noise.
	for k in range(5):
		d = rnd.uniform(3.5, 6.0)
		r = mul(lowpass(lowpass(brown(d, SR, seed=rnd.randint(0, 99999)), 140, SR), 140, SR),
			env_points([(0, 0), (d * 0.3, 1), (d, 0)], d, SR))
		at = ns(k * L / 5 + rnd.uniform(0, 4), SR)
		p = rnd.uniform(-0.5, 0.5)
		place(left, r, at, 1.6 * (0.6 - p * 0.4), wrap=n)
		place(right, r, at, 1.6 * (0.6 + p * 0.4), wrap=n)
	# Torch crackles: sparse, soft, panned.
	for chan, sd in ((left, 11), (right, 12)):
		cr = svf(crackle(L, 3.0, SR, seed=sd, size=(0.2, 0.7)), 1800, 0.7, "bp")
		place(chan, cr, 0, 0.18, wrap=n)
	# Water drips with a cave echo.
	for k in range(7):
		f0 = rnd.uniform(900, 1400)
		drip = mul(osc("sine", ramp(f0, f0 * 1.9, 0.05, SR), 0.05, SR), env_points([(0, 0), (0.003, 1), (0.05, 0)], 0.05, SR))
		drip = echo(drip, rnd.uniform(0.18, 0.26), 0.45, 0.6, 2500, SR, tail=1.5)
		at = ns(rnd.uniform(0, L), SR)
		p = rnd.uniform(-0.8, 0.8)
		place(left, drip, at, 0.05 * (1 - p), wrap=n)
		place(right, drip, at, 0.05 * (1 + p), wrap=n)
	wl, wr = reverb_stereo((left, right), 0.85, 0.6, 0.35, 1.0, SR, tail=tail, combs=6)
	out = (fold_loop(wl, n), fold_loop(wr, n))
	out = loop_filter(lambda v: highpass(v, 25.0, SR), out)
	return normalize(out, -6.0)


def _loop_xfade(x: list, n: int, xf: int) -> None:
	"""Make x[:n] loop by crossfading the overhang x[n:n+xf] into the start (equal power)."""
	for i in range(xf):
		t = i / xf
		a = math.sin(t * math.pi / 2)
		b = math.cos(t * math.pi / 2)
		x[i] = x[i] * a + x[n + i] * b


def lava() -> list:
	L = 12.0
	n = ns(L, SR)
	nt = n + ns(1.0, SR)
	rnd = random.Random("lava")
	out = [0.0] * nt
	# Thick, slow bed: low rumble with a wobble.
	bed = brown(L + 2.0, SR, seed=5)
	bed = svf(bed, lfo(len(bed), 2, 0.0, 120, 260), 0.9, "lp")
	_loop_xfade(bed, n, ns(2.0, SR))
	for i in range(n):
		out[i] += bed[i] * 0.8
	# Bubbles: rising sine blips (Minnaert-style), big ones lower and longer.
	t = 0.0
	while t < L:
		size = rnd.random()
		f0 = 70 + 230 * (1 - size) * rnd.uniform(0.7, 1.2)
		d = 0.06 + 0.16 * size
		rise = rnd.uniform(1.6, 2.6)
		b = mul(osc("sine", ramp(f0, f0 * rise, d, SR, "pow1.5"), d, SR), exp_decay(d, d * 0.35, 0.004, SR))
		place(out, b, ns(t, SR), (0.25 + 0.75 * size) * rnd.uniform(0.5, 1.0), wrap=n)
		# Pop: the bubble bursts with a tiny splash.
		if size > 0.55:
			sp = mul(svf(noise(0.05, SR, seed=rnd.randint(0, 99999)), 900, 1.0, "bp", SR), perc(0.05, 0.002, 3, SR))
			place(out, sp, ns(t + d * 0.8, SR), 0.25 * size, wrap=n)
		t += rnd.expovariate(5.0)
	# Sizzle: faint crackle on top.
	sz = svf(crackle(L, 14.0, SR, seed=9, size=(0.1, 0.4)), 2500, 0.8, "bp", SR)
	place(out, sz, 0, 0.12, wrap=n)
	out = reverb(out, 0.4, 0.6, 0.15, 1.0, SR, tail=0.0, combs=6)
	out = fold_loop(out, n)
	return normalize(loop_filter(lambda v: highpass(v, 30.0, SR), out), -4.0)


def heartbeat() -> list:
	"""Two beats per loop (the second slightly softer), lub at the start of each period."""
	P = HEART_PERIOD
	L = 2 * P
	n = int(round(L * SR))
	out = [0.0] * (n + ns(1.0, SR))
	rnd = random.Random("heart")
	for k in range(2):
		t0 = k * P + 0.02
		g = 1.0 if k == 0 else 0.9
		lub = mul(osc("sine", ramp(68, 40, 0.22, SR), 0.22, SR), perc(0.22, 0.006, 2.2, SR))
		lub_t = mul(svf(svf(noise(0.08, SR, seed=rnd.randint(0, 999)), 250, 0.7, "lp", SR), 250, 0.7, "lp", SR), perc(0.08, 0.01, 3, SR))
		dub = mul(osc("sine", ramp(82, 52, 0.16, SR), 0.16, SR), perc(0.16, 0.005, 2.5, SR))
		place(out, lub, ns(t0, SR), g)
		place(out, lub_t, ns(t0, SR), g * 0.4)
		place(out, dub, ns(t0 + 0.26, SR), g * 0.6)
	# The Branch Furnace roars softly underneath.
	roar = brown(L + 1.0, SR, seed=3)
	roar = svf(roar, 220, 0.7, "lp", SR)
	_loop_xfade(roar, n, ns(1.0, SR))
	swell = lfo(n, 2, -math.pi / 2, 0.6, 1.0)
	for i in range(n):
		out[i] += roar[i] * 0.12 * swell[i]
	out = reverb(out, 0.6, 0.6, 0.2, 1.0, SR, tail=0.0, combs=6)
	out = fold_loop(out, n)
	return normalize(loop_filter(lambda v: highpass(v, 25.0, SR), out), -3.0)


JOBS = {"dungeon": dungeon, "lava": lava, "heartbeat": heartbeat}


def render(name: str) -> str:
	random.seed(name)
	x = JOBS[name]()
	path = os.path.join(OUT, "amb_%s.ogg" % name)
	write_ogg(path, x, SR, 5.0)
	return path


def main(argv):
	names = list(JOBS)
	if "--only" in argv:
		names = argv[argv.index("--only") + 1].split(",")
	with Pool() as pool:
		for p in pool.imap_unordered(render, names):
			print("wrote", os.path.relpath(p, ROOT))


if __name__ == "__main__":
	main(sys.argv[1:])
