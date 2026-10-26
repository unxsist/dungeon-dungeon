"""Tiny procedural sound synthesis toolkit (Python 3 stdlib only).

Buffers are plain lists of floats in [-1, 1]. Stereo buffers are (left, right) tuples.
Everything is deterministic for a given random seed, so rebuilding gives the same files.

Building blocks:
  signals    osc / tone / noise / pink / brown / sweep curves (ramp, env_points)
  envelopes  adsr, perc, exp_decay, env_points
  filters    lowpass / highpass (one-pole), biquad (lp/hp/bp/peak), svf (modulated cutoff),
             formant (vowels)
  physics    pluck (Karplus-Strong), bell (inharmonic partials), fm
  voice      voice (glottal pulse through vowel formants, gliding vowels)
  fx         echo, reverb (Freeverb), chorus, softclip
  mixing     mix, place, gain, normalize, fade, concat, stereo pan
  output     write_wav, write_ogg (via ffmpeg), fold_loop (seamless loops)
"""

from __future__ import annotations

import math
import os
import random
import struct
import subprocess
import tempfile
import wave

SR = 22050
TAU = 2.0 * math.pi

# --- Basics -------------------------------------------------------------------


def ns(dur: float, sr: int = SR) -> int:
	return max(0, int(round(dur * sr)))


def silence(dur: float, sr: int = SR) -> list:
	return [0.0] * ns(dur, sr)


def db(v: float) -> float:
	"""Decibels to linear gain."""
	return 10.0 ** (v / 20.0)


def midi_hz(m: float) -> float:
	return 440.0 * 2.0 ** ((m - 69) / 12.0)


def const(v: float, n: int) -> list:
	return [float(v)] * n


def as_curve(v, n: int) -> list:
	"""A number, a list (resampled to n) or a callable f(t01) -> per-sample list."""
	if isinstance(v, (int, float)):
		return [float(v)] * n
	if callable(v):
		return [v(i / max(1, n - 1)) for i in range(n)]
	if len(v) == n:
		return v
	if len(v) == 0:
		return [0.0] * n
	m = len(v) - 1
	out = []
	for i in range(n):
		x = i * m / max(1, n - 1)
		j = int(x)
		if j >= m:
			out.append(v[m])
		else:
			f = x - j
			out.append(v[j] * (1 - f) + v[j + 1] * f)
	return out


def ramp(a: float, b: float, dur: float, sr: int = SR, curve: str = "exp") -> list:
	"""Sweep from a to b. curve: lin, exp (geometric, good for pitch), or a power like 'pow2'."""
	n = ns(dur, sr)
	out = []
	for i in range(n):
		t = i / max(1, n - 1)
		if curve == "exp" and a > 0 and b > 0:
			out.append(a * (b / a) ** t)
		elif curve.startswith("pow"):
			out.append(a + (b - a) * t ** float(curve[3:]))
		else:
			out.append(a + (b - a) * t)
	return out


def env_points(points, dur: float, sr: int = SR) -> list:
	"""Piecewise linear curve through (time_s, value) points; holds the last value."""
	n = ns(dur, sr)
	out = [0.0] * n
	pts = sorted(points)
	k = 0
	for i in range(n):
		t = i / sr
		while k < len(pts) - 2 and t > pts[k + 1][0]:
			k += 1
		t0, v0 = pts[k]
		t1, v1 = pts[min(k + 1, len(pts) - 1)]
		if t <= t0:
			out[i] = v0
		elif t >= t1:
			out[i] = v1
		else:
			out[i] = v0 + (v1 - v0) * (t - t0) / (t1 - t0)
	return out


# --- Oscillators --------------------------------------------------------------


def _blep(t: float, dt: float) -> float:
	if t < dt:
		t /= dt
		return t + t - t * t - 1.0
	if t > 1.0 - dt:
		t = (t - 1.0) / dt
		return t * t + t + t + 1.0
	return 0.0


def osc(shape: str, freq, dur: float, sr: int = SR, phase: float = 0.0, duty: float = 0.5,
		vib_rate: float = 0.0, vib_depth: float = 0.0, jitter: float = 0.0, seed: int | None = None) -> list:
	"""Band-limited oscillator. shape: sine, tri, saw, square, pulse.
	freq: Hz (number, per-sample list or callable). vib_depth in semitones."""
	n = ns(dur, sr)
	f = as_curve(freq, n)
	rnd = random.Random(seed)
	out = [0.0] * n
	ph = phase % 1.0
	tri_state = 0.0
	sin = math.sin
	vib_w = TAU * vib_rate / sr
	jit = 0.0
	for i in range(n):
		fi = f[i]
		if vib_depth:
			fi *= 2.0 ** (vib_depth * sin(vib_w * i) / 12.0)
		if jitter:
			if i % 64 == 0:
				jit = rnd.uniform(-jitter, jitter)
			fi *= 1.0 + jit
		dt = fi / sr
		if shape == "sine":
			v = sin(TAU * ph)
		elif shape == "saw":
			v = 2.0 * ph - 1.0 - _blep(ph, dt)
		elif shape in ("square", "pulse", "tri"):
			d = duty if shape == "pulse" else 0.5
			v = 1.0 if ph < d else -1.0
			v += _blep(ph, dt)
			v -= _blep((ph + 1.0 - d) % 1.0, dt)
			if shape == "tri":
				# Leaky integration of the band-limited square.
				tri_state = dt * 4.0 * v + (1.0 - dt * 0.5) * tri_state
				v = tri_state
		else:
			raise ValueError(shape)
		out[i] = v
		ph += dt
		if ph >= 1.0:
			ph -= int(ph)
	return out


def tone(freq, dur: float, shape: str = "sine", sr: int = SR, **kw) -> list:
	return osc(shape, freq, dur, sr, **kw)


def noise(dur: float, sr: int = SR, seed: int | None = None) -> list:
	rnd = random.Random(seed)
	u = rnd.uniform
	return [u(-1.0, 1.0) for _ in range(ns(dur, sr))]


def pink(dur: float, sr: int = SR, seed: int | None = None) -> list:
	"""Paul Kellet's economy pink noise filter."""
	rnd = random.Random(seed)
	u = rnd.uniform
	b0 = b1 = b2 = 0.0
	out = []
	for _ in range(ns(dur, sr)):
		w = u(-1.0, 1.0)
		b0 = 0.99765 * b0 + w * 0.0990460
		b1 = 0.96300 * b1 + w * 0.2965164
		b2 = 0.57000 * b2 + w * 1.0526913
		out.append((b0 + b1 + b2 + w * 0.1848) * 0.25)
	return out


def brown(dur: float, sr: int = SR, seed: int | None = None) -> list:
	rnd = random.Random(seed)
	u = rnd.uniform
	v = 0.0
	out = []
	for _ in range(ns(dur, sr)):
		v = (v + u(-1.0, 1.0) * 0.06) * 0.995
		out.append(v * 3.0)
	return out


def crackle(dur: float, rate: float, sr: int = SR, seed: int | None = None, size=(0.3, 1.0)) -> list:
	"""Sparse random clicks (fire crackles, debris). rate: clicks per second."""
	rnd = random.Random(seed)
	n = ns(dur, sr)
	out = [0.0] * n
	p = rate / sr
	for i in range(n):
		if rnd.random() < p:
			amp = rnd.uniform(*size) * rnd.choice((-1, 1))
			ln = rnd.randint(4, 40)
			for k in range(ln):
				if i + k < n:
					out[i + k] += amp * (1 - k / ln) * rnd.uniform(-1, 1)
	return out


# --- Envelopes ----------------------------------------------------------------


def adsr(dur: float, a: float = 0.01, d: float = 0.1, s: float = 0.7, r: float = 0.1, sr: int = SR) -> list:
	"""dur includes the release."""
	n = ns(dur, sr)
	na, nd, nr = ns(a, sr), ns(d, sr), ns(r, sr)
	out = [0.0] * n
	rel_start = max(0, n - nr)
	for i in range(n):
		if i < na:
			v = i / max(1, na)
		elif i < na + nd:
			v = 1.0 - (1.0 - s) * (i - na) / max(1, nd)
		else:
			v = s
		if i >= rel_start:
			v *= 1.0 - (i - rel_start) / max(1, nr)
		out[i] = v
	return out


def perc(dur: float, attack: float = 0.002, curve: float = 4.0, sr: int = SR) -> list:
	"""Fast attack, then a decay to zero shaped by curve (higher = snappier)."""
	n = ns(dur, sr)
	na = max(1, ns(attack, sr))
	out = [0.0] * n
	for i in range(n):
		if i < na:
			out[i] = i / na
		else:
			t = (i - na) / max(1, n - na)
			out[i] = (1.0 - t) ** curve
	return out


def exp_decay(dur: float, tau: float, attack: float = 0.001, sr: int = SR) -> list:
	n = ns(dur, sr)
	na = max(1, ns(attack, sr))
	k = 1.0 / (tau * sr)
	out = [0.0] * n
	for i in range(n):
		v = math.exp(-max(0, i - na) * k)
		if i < na:
			v = i / na
		# Taper the last 5% so the decay always ends at zero.
		tail = (n - i) / (0.05 * n + 1)
		out[i] = v * min(1.0, tail)
	return out


# --- Filters ------------------------------------------------------------------


def lowpass(x: list, fc, sr: int = SR) -> list:
	"""One-pole lowpass (6 dB/oct). fc may be a number or a per-sample list."""
	n = len(x)
	f = as_curve(fc, n) if not isinstance(fc, (int, float)) else None
	a = 1.0 - math.exp(-TAU * fc / sr) if f is None else 0.0
	y = 0.0
	out = [0.0] * n
	exp = math.exp
	for i in range(n):
		if f is not None and (i & 15) == 0:
			a = 1.0 - exp(-TAU * f[i] / sr)
		y += a * (x[i] - y)
		out[i] = y
	return out


def highpass(x: list, fc: float, sr: int = SR) -> list:
	lp = lowpass(x, fc, sr)
	return [a - b for a, b in zip(x, lp)]


def biquad(x: list, kind: str, fc: float, q: float = 0.707, gain_db: float = 0.0, sr: int = SR) -> list:
	"""RBJ cookbook biquad: lp, hp, bp (0 dB peak), notch, peak, lowshelf, highshelf."""
	fc = min(fc, sr * 0.45)
	w0 = TAU * fc / sr
	cw, sw = math.cos(w0), math.sin(w0)
	alpha = sw / (2.0 * q)
	A = 10 ** (gain_db / 40.0)
	if kind == "lp":
		b0, b1, b2 = (1 - cw) / 2, 1 - cw, (1 - cw) / 2
		a0, a1, a2 = 1 + alpha, -2 * cw, 1 - alpha
	elif kind == "hp":
		b0, b1, b2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2
		a0, a1, a2 = 1 + alpha, -2 * cw, 1 - alpha
	elif kind == "bp":
		b0, b1, b2 = alpha, 0.0, -alpha
		a0, a1, a2 = 1 + alpha, -2 * cw, 1 - alpha
	elif kind == "notch":
		b0, b1, b2 = 1.0, -2 * cw, 1.0
		a0, a1, a2 = 1 + alpha, -2 * cw, 1 - alpha
	elif kind == "peak":
		b0, b1, b2 = 1 + alpha * A, -2 * cw, 1 - alpha * A
		a0, a1, a2 = 1 + alpha / A, -2 * cw, 1 - alpha / A
	elif kind in ("lowshelf", "highshelf"):
		sq = 2 * math.sqrt(A) * alpha
		s = 1 if kind == "lowshelf" else -1
		b0 = A * ((A + 1) - s * (A - 1) * cw + sq)
		b1 = 2 * s * A * ((A - 1) - s * (A + 1) * cw)
		b2 = A * ((A + 1) - s * (A - 1) * cw - sq)
		a0 = (A + 1) + s * (A - 1) * cw + sq
		a1 = -2 * s * ((A - 1) + s * (A + 1) * cw)
		a2 = (A + 1) + s * (A - 1) * cw - sq
	else:
		raise ValueError(kind)
	b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
	x1 = x2 = y1 = y2 = 0.0
	out = [0.0] * len(x)
	for i, v in enumerate(x):
		y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2, x1, y2, y1 = x1, v, y1, y
		out[i] = y
	return out


def svf(x: list, fc, q: float = 0.7, mode: str = "lp", sr: int = SR) -> list:
	"""Zavalishin TPT state variable filter, stable under fast cutoff modulation.
	fc: number or per-sample list. mode: lp, bp, hp."""
	n = len(x)
	f = as_curve(fc, n)
	k = 1.0 / q
	ic1 = ic2 = 0.0
	out = [0.0] * n
	tan = math.tan
	pi_sr = math.pi / sr
	g = a1 = a2 = a3 = 0.0
	for i in range(n):
		if (i & 7) == 0:
			g = tan(min(f[i], sr * 0.45) * pi_sr)
			a1 = 1.0 / (1.0 + g * (g + k))
			a2 = g * a1
			a3 = g * a2
		v0 = x[i]
		v3 = v0 - ic2
		v1 = a1 * ic1 + a2 * v3
		v2 = ic2 + a2 * ic1 + a3 * v3
		ic1 = 2.0 * v1 - ic1
		ic2 = 2.0 * v2 - ic2
		if mode == "lp":
			out[i] = v2
		elif mode == "bp":
			out[i] = v1
		else:
			out[i] = v0 - k * v1 - v2
	return out


VOWELS = {
	# F1, F2, F3 (Hz), roughly an adult voice; scaled per creature.
	"a": (800, 1150, 2900),
	"e": (480, 1720, 2520),
	"i": (300, 2200, 2960),
	"o": (450, 800, 2830),
	"u": (325, 700, 2530),
	"uh": (600, 1050, 2400),
	"oo": (300, 600, 2400),
}


def formant(x: list, vowel_track, scale: float = 1.0, q=(7.0, 9.0, 11.0), gains=(1.0, 0.6, 0.25), sr: int = SR) -> list:
	"""Run a source through three parallel formant band-passes.
	vowel_track: a vowel name or [(t01, vowel), ...] to glide between vowels."""
	n = len(x)
	if isinstance(vowel_track, str):
		vowel_track = [(0.0, vowel_track)]
	out = [0.0] * n
	for fi in range(3):
		pts = [(t * n / sr, VOWELS[v][fi] * scale) for t, v in vowel_track]
		tr = env_points(pts, n / sr, sr) if len(pts) > 1 else [pts[0][1]] * n
		tr = (tr + [pts[-1][1]] * n)[:n]
		band = svf(x, tr, q[fi], "bp", sr)
		g = gains[fi]
		for i in range(n):
			out[i] += band[i] * g
	return out


# --- Physical / spectral instruments -------------------------------------------


def pluck(freq: float, dur: float, sr: int = SR, decay: float = 0.996, bright: float = 0.6,
		seed: int | None = None, pick_pos: float = 0.0) -> list:
	"""Karplus-Strong plucked string with allpass fine tuning.
	decay: loop gain per period (closer to 1 = longer). bright: excitation brightness 0..1."""
	rnd = random.Random(seed)
	period = sr / freq
	# Loop delay is nd - 0.5 (the two-tap average reads one sample ahead) plus the allpass.
	nd = int(period + 0.5)
	frac = period + 0.5 - nd
	if frac < 0.1:
		nd -= 1
		frac += 1.0
	c = (1 - frac) / (1 + frac)
	exc = [rnd.uniform(-1, 1) for _ in range(nd)]
	# Shape the excitation: lowpass it for a duller pluck.
	y = 0.0
	a = 0.15 + 0.85 * bright
	for i in range(nd):
		y += a * (exc[i] - y)
		exc[i] = y
	if pick_pos > 0:
		d = max(1, int(nd * pick_pos))
		exc = [exc[i] - exc[i - d] if i >= d else exc[i] for i in range(nd)]
	m = sum(exc) / nd
	exc = [v - m for v in exc]
	buf = exc[:]
	n = ns(dur, sr)
	out = [0.0] * n
	idx = 0
	prev = 0.0
	ap_x1 = ap_y1 = 0.0
	for i in range(n):
		cur = buf[idx]
		out[i] = cur
		nxt = buf[(idx + 1) % nd]
		avg = decay * 0.5 * (cur + nxt)
		# First-order allpass for the fractional part of the delay.
		ap = c * avg + ap_x1 - c * ap_y1
		ap_x1, ap_y1 = avg, ap
		buf[idx] = ap
		idx = (idx + 1) % nd
		prev = cur
	return out


def bell(freq: float, dur: float, sr: int = SR, ratios=(1.0, 2.0, 2.76, 4.07, 5.4),
		amps=(1.0, 0.5, 0.45, 0.25, 0.15), decays=(1.0, 0.7, 0.5, 0.35, 0.25), max_freq: float = 7000.0) -> list:
	"""Additive inharmonic bell/clink. decays are time constants (s) per partial."""
	n = ns(dur, sr)
	out = [0.0] * n
	sin = math.sin
	exp = math.exp
	for r, a, d in zip(ratios, amps, decays):
		f = freq * r
		if f > max_freq or f > sr * 0.45:
			continue
		w = TAU * f / sr
		k = 1.0 / (d * sr)
		ph = random.random() * 0.0
		for i in range(n):
			out[i] += a * sin(w * i + ph) * exp(-i * k)
	# 2 ms attack to avoid a click, and a taper over the last 15% so it ends at zero.
	na = ns(0.002, sr)
	for i in range(min(na, n)):
		out[i] *= i / na
	nt = max(1, int(n * 0.15))
	for i in range(min(nt, n)):
		out[n - 1 - i] *= (i / nt) ** 2
	return out


def fm(carrier, ratio: float, index, dur: float, sr: int = SR, fb: float = 0.0) -> list:
	"""Two-operator FM. carrier Hz (number/list), index (number/list) in radians."""
	n = ns(dur, sr)
	fc = as_curve(carrier, n)
	ix = as_curve(index, n)
	out = [0.0] * n
	pc = pm = 0.0
	sin = math.sin
	last = 0.0
	for i in range(n):
		m = sin(TAU * pm + fb * last)
		last = m
		v = sin(TAU * pc + ix[i] * m)
		out[i] = v
		pc += fc[i] / sr
		pm += fc[i] * ratio / sr
		if pc > 1e6:
			pc -= int(pc)
			pm -= int(pm)
	return out


def voice(f0, dur: float, vowels, scale: float = 1.0, sr: int = SR, breath: float = 0.08,
		vib_rate: float = 5.5, vib_depth: float = 0.25, growl: float = 0.0, seed: int | None = None,
		bright: float = 1.0) -> list:
	"""Cartoon voice syllable: a glottal saw through gliding vowel formants.
	f0: pitch (number/list). vowels: name or [(t01, name), ...]. scale: formant scale (small
	creatures > 1). growl: amplitude modulation depth at ~35 Hz for gruff voices."""
	n = ns(dur, sr)
	src = osc("saw", f0, dur, sr, vib_rate=vib_rate, vib_depth=vib_depth, jitter=0.01, seed=seed)
	src = lowpass(src, 3500 * bright * scale, sr)
	if breath:
		nz = noise(dur, sr, seed)
		src = [s + b * breath for s, b in zip(src, nz)]
	if growl:
		sin = math.sin
		w = TAU * 33.0 / sr
		rnd = random.Random(seed)
		src = [s * (1.0 - growl * (0.5 + 0.5 * sin(w * i + 0.3 * rnd.random()))) for i, s in enumerate(src)]
	out = formant(src, vowels, scale, sr=sr)
	return out[:n]


# --- Effects ------------------------------------------------------------------


def echo(x: list, time: float, feedback: float = 0.35, mix: float = 0.3, damp: float = 3000.0,
		sr: int = SR, tail: float = 0.0) -> list:
	d = max(1, ns(time, sr))
	n = len(x) + ns(tail, sr)
	src = x + [0.0] * (n - len(x))
	buf = [0.0] * d
	out = [0.0] * n
	a = 1.0 - math.exp(-TAU * damp / sr)
	lp = 0.0
	j = 0
	for i in range(n):
		dv = buf[j]
		lp += a * (dv - lp)
		buf[j] = src[i] + lp * feedback
		out[i] = src[i] + lp * mix
		j = (j + 1) % d
	return out


_COMBS = (1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617)
_ALLPASSES = (556, 441, 341, 225)


def reverb(x: list, room: float = 0.6, damp: float = 0.4, wet: float = 0.25, dry: float = 1.0,
		sr: int = SR, tail: float = 1.5, spread: int = 0, combs: int = 8) -> list:
	"""Freeverb (mono). Returns len(x) + tail seconds."""
	scale = sr / 44100.0
	n = len(x) + ns(tail, sr)
	src = x + [0.0] * (n - len(x))
	acc = [0.0] * n
	fb = 0.7 + 0.28 * room
	d1 = damp * 0.4
	d2 = 1.0 - d1
	for c in _COMBS[:combs]:
		ln = max(1, int((c + spread) * scale))
		buf = [0.0] * ln
		j = 0
		store = 0.0
		for i in range(n):
			o = buf[j]
			store = o * d2 + store * d1
			buf[j] = src[i] * 0.015 + store * fb
			acc[i] += o
			j += 1
			if j == ln:
				j = 0
	for a in _ALLPASSES:
		ln = max(1, int((a + spread) * scale))
		buf = [0.0] * ln
		j = 0
		for i in range(n):
			bo = buf[j]
			v = acc[i]
			buf[j] = v + bo * 0.5
			acc[i] = bo - v
			j += 1
			if j == ln:
				j = 0
	k = wet * 8.0 / combs
	return [src[i] * dry + acc[i] * k for i in range(n)]


def reverb_stereo(x, room=0.6, damp=0.4, wet=0.25, dry=1.0, sr=SR, tail=1.5, combs=8):
	"""Stereo Freeverb: x mono list or (L, R). Returns (L, R)."""
	if isinstance(x, tuple):
		l, r = x
	else:
		l = r = x
	mono = [(a + b) * 0.5 for a, b in zip(l, r)]
	wl = reverb(mono, room, damp, 1.0, 0.0, sr, tail, 0, combs)
	wr = reverb(mono, room, damp, 1.0, 0.0, sr, tail, 23, combs)
	n = len(wl)
	lp = l + [0.0] * (n - len(l))
	rp = r + [0.0] * (n - len(r))
	return ([lp[i] * dry + wl[i] * wet for i in range(n)], [rp[i] * dry + wr[i] * wet for i in range(n)])


def chorus(x: list, rate: float = 0.8, depth: float = 0.004, base: float = 0.012, mix: float = 0.5,
		sr: int = SR, phase: float = 0.0) -> list:
	"""Modulated delay line (also a cheap rotary-speaker wobble)."""
	n = len(x)
	maxd = ns(base + depth, sr) + 2
	out = [0.0] * n
	w = TAU * rate / sr
	sin = math.sin
	for i in range(n):
		d = (base + depth * sin(w * i + phase)) * sr
		p = i - d
		j = int(p)
		f = p - j
		if j >= 1 and j + 1 < n:
			v = x[j] * (1 - f) + x[j + 1] * f
		else:
			v = 0.0
		out[i] = x[i] * (1 - mix) + v * mix
	return out


def softclip(x: list, drive: float = 1.0) -> list:
	t = math.tanh
	k = t(drive)
	return [t(v * drive) / k for v in x]


# --- Mixing -------------------------------------------------------------------


def mul(a: list, b) -> list:
	if isinstance(b, (int, float)):
		return [v * b for v in a]
	n = min(len(a), len(b))
	return [a[i] * b[i] for i in range(n)]


def gain(x: list, g_db: float) -> list:
	g = db(g_db)
	return [v * g for v in x]


def mix(*layers, length: float | None = None, sr: int = SR) -> list:
	"""mix((buf, offset_s, gain_db), buf, ...). Plain buffers mix at 0 s, 0 dB."""
	items = []
	for l in layers:
		if isinstance(l, tuple):
			buf, off, g = (l + (0.0,))[:3] if len(l) == 2 else l
			items.append((buf, ns(off, sr), db(g)))
		else:
			items.append((l, 0, 1.0))
	n = ns(length, sr) if length else max((len(b) + o for b, o, _ in items), default=0)
	out = [0.0] * n
	for buf, o, g in items:
		for i, v in enumerate(buf):
			k = i + o
			if k >= n:
				break
			out[k] += v * g
	return out


def place(dst: list, src: list, at: int, g: float = 1.0, wrap=False) -> None:
	"""Add src into dst starting at sample `at` (in place). wrap: True to fold overflow to the
	start of dst, or a loop length in samples to fold modulo that length."""
	n = len(dst)
	period = n if wrap is True else int(wrap)
	for i, v in enumerate(src):
		k = at + i
		if k >= n or (period and k >= period and wrap is not True):
			if not wrap:
				break
			k %= period
		dst[k] += v * g


def concat(*bufs) -> list:
	out = []
	for b in bufs:
		out.extend(b)
	return out


def peak(x) -> float:
	if isinstance(x, tuple):
		return max(peak(x[0]), peak(x[1]))
	return max((abs(v) for v in x), default=0.0)


def normalize(x, peak_db: float = -3.0):
	p = peak(x)
	if p <= 0:
		return x
	g = db(peak_db) / p
	if isinstance(x, tuple):
		return ([v * g for v in x[0]], [v * g for v in x[1]])
	return [v * g for v in x]


def dc_block(x: list, sr: int = SR) -> list:
	return highpass(x, 20.0, sr)


def fade(x: list, fin: float = 0.0, fout: float = 0.0, sr: int = SR) -> list:
	out = x[:]
	n = len(out)
	a, b = ns(fin, sr), ns(fout, sr)
	for i in range(min(a, n)):
		out[i] *= i / a
	for i in range(min(b, n)):
		out[n - 1 - i] *= i / b
	return out


def trim_silence(x: list, thresh: float = 1e-4, sr: int = SR, keep: float = 0.01) -> list:
	"""Cut the silent end (reverb tails that decayed below thresh)."""
	n = len(x)
	while n > 1 and abs(x[n - 1]) < thresh:
		n -= 1
	return fade(x[: min(len(x), n + ns(keep, sr))], 0.0, 0.005, sr)


def pan(x: list, p: float):
	"""Constant power pan, p in [-1, 1]. Returns (L, R)."""
	a = (p + 1) * math.pi / 4
	gl, gr = math.cos(a), math.sin(a)
	return ([v * gl for v in x], [v * gr for v in x])


def stereo_place(dst, src: list, at: int, g: float = 1.0, p: float = 0.0, wrap: bool = False) -> None:
	a = (p + 1) * math.pi / 4
	place(dst[0], src, at, g * math.cos(a) * 1.414, wrap)
	place(dst[1], src, at, g * math.sin(a) * 1.414, wrap)


def fold_loop(x: list, loop_n: int) -> list:
	"""Fold everything past loop_n onto the start, so tails ring across the loop seam."""
	out = x[:loop_n] + [0.0] * max(0, loop_n - len(x))
	for i in range(loop_n, len(x)):
		out[i % loop_n] += x[i]
	return out


def loop_filter(fn, x):
	"""Apply a stateful filter to a loop in steady state: run it over two periods and keep the
	second, so the filter state at the start matches the end. x: mono list or (L, R)."""
	if isinstance(x, tuple):
		return (loop_filter(fn, x[0]), loop_filter(fn, x[1]))
	n = len(x)
	return fn(x + x)[n:]


# --- Output -------------------------------------------------------------------


def _to_pcm(x: list, rnd: random.Random) -> bytes:
	u = rnd.random
	vals = []
	for v in x:
		s = int(round(v * 32767.0 + (u() - u())))
		vals.append(32767 if s > 32767 else (-32768 if s < -32768 else s))
	return struct.pack("<%dh" % len(vals), *vals)


def write_wav(path: str, x, sr: int = SR) -> None:
	"""16-bit PCM with TPDF dither. x: mono list or (L, R)."""
	os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
	rnd = random.Random(1)
	with wave.open(path, "wb") as w:
		if isinstance(x, tuple):
			w.setnchannels(2)
			inter = [0.0] * (2 * len(x[0]))
			inter[0::2] = x[0]
			inter[1::2] = x[1]
			data = _to_pcm(inter, rnd)
		else:
			w.setnchannels(1)
			data = _to_pcm(x, rnd)
		w.setsampwidth(2)
		w.setframerate(sr)
		w.writeframes(data)


def write_ogg(path: str, x, sr: int = SR, quality: float = 4.0) -> None:
	"""Vorbis via ffmpeg (offline). Falls back to .wav next to it if ffmpeg is missing."""
	os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
	with tempfile.TemporaryDirectory() as td:
		tmp = os.path.join(td, "in.wav")
		write_wav(tmp, x, sr)
		subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", tmp,
			"-c:a", "libvorbis", "-q:a", str(quality), path], check=True)


def read_wav(path: str):
	"""Returns (samples or (L, R), sr)."""
	with wave.open(path, "rb") as w:
		ch, sw, sr, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
		raw = w.readframes(n)
	assert sw == 2
	vals = struct.unpack("<%dh" % (len(raw) // 2), raw)
	f = [v / 32768.0 for v in vals]
	if ch == 2:
		return (f[0::2], f[1::2]), sr
	return f, sr


def read_any(path: str, sr: int | None = None):
	"""Decode any file (ogg too) through ffmpeg to mono/stereo floats."""
	if path.endswith(".wav"):
		return read_wav(path)
	with tempfile.TemporaryDirectory() as td:
		tmp = os.path.join(td, "out.wav")
		cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", path, "-c:a", "pcm_s16le"]
		if sr:
			cmd += ["-ar", str(sr)]
		subprocess.run(cmd + [tmp], check=True)
		return read_wav(tmp)
