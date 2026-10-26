"""Procedural background music: seamless loops at 32 kHz stereo (Ogg Vorbis).

  python3 art/audio/music.py [--only hold_music,overtime] [--stems]

hold_music  "Please Hold (Your Soul Is Important To Us)": swing lounge in D minor, 100 BPM,
            32 bars (AABA), organ / harpsichord / upright bass / brushes, vibes, theremin and
            a choir in the bridge, a church bell for the doom. 76.8 s.
overtime    "Mandatory Overtime": a creepy little 3/4 waltz in A minor, 138 BPM, 48 bars,
            harpsichord lead, pizzicato bass, celesta, organ and a tuba-ish oom-pah. ~62.6 s.

Stems are levelled by RMS (no ears needed), panned, sent to a shared reverb, summed and the
overhang past the loop point is folded back to the start so the loop is seamless.
"""

from __future__ import annotations

import math
import os
import random
import sys
from multiprocessing import Pool

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import (adsr, bell, chorus, db, env_points, exp_decay, fold_loop, highpass, loop_filter,  # noqa: E402
	lowpass, midi_hz, mul, noise, normalize, ns, osc, perc, pink, place, pluck, ramp, reverb_stereo,
	softclip, svf, voice, write_ogg, write_wav)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "audio", "music")
SR = 32000
TAU = 2 * math.pi

# --- Instruments (mono, return list at SR) -------------------------------------


def organ(m: int, dur: float, vel: float = 1.0, perc_on: bool = True) -> list:
	"""Drawbar organ (16' 8' 4' 2 2/3' 2' 1 1/3') with a decaying 3rd-harmonic percussion."""
	f = midi_hz(m)
	rel = 0.07
	n = ns(dur + rel, SR)
	bars = ((0.5, 0.35), (1.0, 1.0), (2.0, 0.5), (3.0, 0.28), (4.0, 0.2), (6.0, 0.06))
	out = [0.0] * n
	sin = math.sin
	ph0 = random.random()
	for r, a in bars:
		fr = f * r
		if fr > 7000:
			continue
		w = TAU * fr / SR
		for i in range(n):
			out[i] += a * sin(w * i + ph0 * r)
	if perc_on:
		w = TAU * f * 3 / SR
		k = 1.0 / (0.12 * SR)
		for i in range(min(n, ns(0.6, SR))):
			out[i] += 0.45 * sin(w * i) * math.exp(-i * k)
	env = adsr(dur + rel, 0.008, 0.05, 0.9, rel, SR)
	return [o * e * vel * 0.3 for o, e in zip(out, env)]


def harpsichord(m: int, dur: float, vel: float = 1.0, ring: float = 0.25) -> list:
	"""Two plucked choirs (8' + 4'), nasal pick position, damper at note off."""
	f = midi_hz(m)
	total = dur + ring
	a = pluck(f, total, SR, decay=0.9985, bright=0.95, seed=random.randint(0, 1 << 30), pick_pos=0.13)
	b = pluck(f * 2, total, SR, decay=0.998, bright=0.9, seed=random.randint(0, 1 << 30), pick_pos=0.2)
	x = [p + q * 0.3 for p, q in zip(a, b)]
	env = env_points([(0, 1), (dur, 1), (total, 0)], total, SR)
	x = mul(x, env)
	return [v * vel for v in highpass(x, 120.0, SR)]


def upright(m: int, dur: float, vel: float = 1.0) -> list:
	f = midi_hz(m)
	total = dur + 0.06
	s = pluck(f, total, SR, decay=0.999, bright=0.3, seed=random.randint(0, 1 << 30), pick_pos=0.22)
	body = mul(osc("sine", f, total, SR), exp_decay(total, 0.45, 0.004, SR))
	thump = mul(osc("sine", ramp(f * 2, f, 0.03, SR), 0.03, SR), perc(0.03, 0.001, 2, SR))
	x = [p * 0.9 + q * 0.7 for p, q in zip(s, body)]
	for i, v in enumerate(thump):
		x[i] += v * 0.3
	env = env_points([(0, 1), (dur, 1), (total, 0)], total, SR)
	return [v * vel for v in lowpass(mul(x, env), 1400, SR)]


def vibes(m: int, dur: float, vel: float = 1.0) -> list:
	f = midi_hz(m)
	total = min(dur + 0.8, 2.5)
	x = bell(f, total, SR, ratios=(1.0, 3.93, 9.24), amps=(1.0, 0.22, 0.05), decays=(1.3, 0.35, 0.08))
	trem = [0.78 + 0.22 * math.sin(TAU * 5.2 * i / SR) for i in range(len(x))]
	return [v * t * vel for v, t in zip(x, trem)]


def celesta(m: int, dur: float, vel: float = 1.0) -> list:
	f = midi_hz(m)
	total = min(dur + 0.5, 1.6)
	return [v * vel for v in bell(f, total, SR, ratios=(1.0, 2.0, 3.0, 4.1), amps=(1.0, 0.25, 0.12, 0.04),
		decays=(0.7, 0.25, 0.12, 0.06))]


def church_bell(m: int, vel: float = 1.0) -> list:
	f = midi_hz(m)
	return [v * vel for v in bell(f, 5.0, SR, ratios=(0.5, 1.0, 1.19, 1.5, 2.0, 2.5, 3.0),
		amps=(0.45, 1.0, 0.5, 0.3, 0.55, 0.18, 0.12), decays=(3.5, 2.2, 1.6, 1.2, 1.4, 0.7, 0.5))]


def tuba(m: int, dur: float, vel: float = 1.0) -> list:
	f = midi_hz(m)
	total = dur + 0.05
	env = adsr(total, 0.03, 0.08, 0.7, 0.07, SR)
	src = osc("saw", f, total, SR)
	cut = [f * (1.2 + 3.0 * e) for e in env]
	return [v * vel for v in mul(svf(src, cut, 0.8, "lp", SR), env)]


def theremin(notes, length: float, start: float) -> list:
	"""One continuous voice: notes [(t, dur, midi)] in seconds relative to start, gliding."""
	n = ns(length, SR)
	pitch = [0.0] * n
	amp = [0.0] * n
	glide = 0.09
	notes = sorted(notes)
	for k, (t, d, m) in enumerate(notes):
		f = midi_hz(m)
		prev = midi_hz(notes[k - 1][2]) if k > 0 and abs(notes[k - 1][0] + notes[k - 1][1] - t) < 0.01 else f
		a, b = ns(t - start, SR), ns(t - start + d, SR)
		for i in range(max(0, a), min(n, b)):
			u = (i - a) / SR
			pitch[i] = prev * (f / prev) ** min(1.0, u / glide)
			amp[i] = 1.0
	# Fill rest pitches so glides start from the last note; smooth the amplitude.
	last = midi_hz(notes[0][2])
	for i in range(n):
		if amp[i] == 0.0 and pitch[i] == 0.0:
			pitch[i] = last
		else:
			last = pitch[i]
	amp = lowpass(lowpass(amp, 6.0, SR), 6.0, SR)
	out = [0.0] * n
	ph = 0.0
	sin = math.sin
	for i in range(n):
		u = i / SR
		vib = 2 ** (0.3 * sin(TAU * 5.7 * u) / 12.0)
		ph += pitch[i] * vib / SR
		out[i] = (sin(TAU * ph) + 0.12 * sin(2 * TAU * ph) + 0.04 * sin(3 * TAU * ph)) * amp[i]
	return out


def choir(ms, dur: float, vel: float = 1.0) -> list:
	out = None
	for k, m in enumerate(ms):
		for det in (0.997, 1.003):
			v = voice(midi_hz(m) * det, dur, [(0, "a"), (0.5, "o"), (1, "a")], scale=1.0, sr=SR, breath=0.04,
				vib_rate=5.0 + k * 0.3, vib_depth=0.15, seed=random.randint(0, 99999))
			out = v if out is None else [a + b for a, b in zip(out, v)]
	env = adsr(dur, 0.6, 0.2, 0.85, 0.8, SR)
	return [v * e * vel for v, e in zip(out, env)]


# Drums -------------------------------------------------------------------------


def kick(vel: float = 1.0) -> list:
	d = 0.3
	return [v * vel for v in mul(osc("sine", ramp(85, 45, d, SR), d, SR), perc(d, 0.003, 2.5, SR))]


def brush_slap(vel: float = 1.0) -> list:
	d = 0.22
	x = svf(noise(d, SR, seed=random.randint(0, 99999)), 2200, 0.6, "bp", SR)
	return [v * vel for v in mul(x, perc(d, 0.004, 3.5, SR))]


def brush_swish(d: float, vel: float = 1.0) -> list:
	x = svf(pink(d, SR, seed=random.randint(0, 99999)), ramp(1800, 3200, d, SR), 0.8, "bp", SR)
	return [v * vel for v in mul(x, env_points([(0, 0), (d * 0.6, 1), (d, 0)], d, SR))]


def ride(vel: float = 1.0) -> list:
	d = 0.45
	ping = bell(2950, d, SR, ratios=(1.0, 1.47, 2.09), amps=(1.0, 0.6, 0.4), decays=(0.25, 0.15, 0.08), max_freq=9000)
	wash = mul(svf(noise(d, SR, seed=random.randint(0, 99999)), 5200, 1.5, "bp", SR), exp_decay(d, 0.12, 0.001, SR))
	return [(p * 0.5 + w * 0.6) * vel for p, w in zip(ping, wash)]


def rim(vel: float = 1.0) -> list:
	d = 0.08
	x = svf(noise(d, SR, seed=random.randint(0, 99999)), 1700, 4.0, "bp", SR)
	t = mul(osc("sine", 820, d, SR), perc(d, 0.001, 4, SR))
	return [(a * 0.8 + b * 0.6) * vel for a, b in zip(mul(x, perc(d, 0.001, 4, SR)), t)]


# --- Arrangement helpers ---------------------------------------------------------


class Song:
	def __init__(self, bpm: float, beats_per_bar: int, bars: int, swing: float = 0.5):
		self.beat = 60.0 / bpm
		self.bpb = beats_per_bar
		self.bars = bars
		self.swing = swing
		self.length = bars * beats_per_bar * self.beat
		self.n = int(round(self.length * SR))
		self.tail = 3.5
		self.stems: dict = {}

	def t(self, bar: int, beat: float) -> float:
		i = math.floor(beat)
		f = beat - i
		f = f / 0.5 * self.swing if f <= 0.5 else self.swing + (f - 0.5) / 0.5 * (1 - self.swing)
		return (bar * self.bpb + i + f) * self.beat

	def stem(self, name: str) -> list:
		if name not in self.stems:
			self.stems[name] = [0.0] * (self.n + ns(self.tail, SR))
		return self.stems[name]

	def add(self, name: str, buf: list, at_s: float, g: float = 1.0) -> None:
		place(self.stem(name), buf, int(round(at_s * SR)), g, wrap=self.n)

	def mix(self, levels: dict, reverb_cfg=(0.7, 0.5), stems_dir: str | None = None):
		"""levels: stem -> (target rms dBFS, pan, reverb send, chorus?)."""
		total = self.n + ns(self.tail, SR)
		dry_l = [0.0] * total
		dry_r = [0.0] * total
		send = [0.0] * total
		for name, buf in self.stems.items():
			rms_db, p, rv, leslie = levels[name]
			active = [v for v in buf if v != 0.0]
			rms = math.sqrt(sum(v * v for v in active) / max(1, len(active))) if active else 0.0
			g = db(rms_db) / rms if rms > 0 else 0.0
			x = [v * g for v in buf]
			if leslie:
				xl = chorus(x, 5.6, 0.0007, 0.003, 0.45, SR, 0.0)
				xr = chorus(x, 5.6, 0.0007, 0.003, 0.45, SR, math.pi * 0.7)
			else:
				xl = xr = x
			a = (p + 1) * math.pi / 4
			gl, gr = math.cos(a) * 1.414, math.sin(a) * 1.414
			for i in range(total):
				dry_l[i] += xl[i] * gl
				dry_r[i] += xr[i] * gr
				send[i] += x[i] * rv
			if stems_dir:
				os.makedirs(stems_dir, exist_ok=True)
				write_wav(os.path.join(stems_dir, name + ".wav"), normalize(fold_loop(x, self.n), -6.0), SR)
		wl, wr = reverb_stereo(send, reverb_cfg[0], reverb_cfg[1], 1.0, 0.0, SR, tail=0.0, combs=6)
		L = fold_loop([a + b for a, b in zip(dry_l, wl)], self.n)
		R = fold_loop([a + b for a, b in zip(dry_r, wr)], self.n)
		out = loop_filter(lambda v: svf(highpass(v, 30.0, SR), 9000, 0.6, "lp", SR), (L, R))
		out = normalize(out, -1.0)
		out = (softclip(out[0], 1.3), softclip(out[1], 1.3))
		return normalize(out, -6.0)


# --- Song 1: Please Hold ----------------------------------------------------------

CH = {
	# name: (bass root, bass tones (for walking), rootless voicing)
	"Dm9": (38, (38, 41, 45, 48), (53, 57, 60, 64)),
	"DmM7": (38, (38, 41, 45, 49), (53, 57, 61, 64)),
	"Dm7": (38, (38, 41, 45, 48), (53, 57, 60, 62)),
	"Dm6": (38, (38, 41, 45, 47), (53, 57, 59, 62)),
	"Gm7": (43, (43, 46, 50, 41), (53, 57, 58, 62)),
	"A7b9": (45, (45, 49, 40, 43), (55, 58, 61, 64)),
	"Em7b5": (40, (40, 43, 46, 50), (55, 58, 62, 64)),
	"BbM7": (46, (46, 50, 41, 45), (57, 58, 62, 65)),
	"D7": (38, (38, 42, 45, 48), (54, 57, 60, 62)),
}

A_HARM = [["Dm9"], ["DmM7"], ["Dm7"], ["Dm6"], ["Gm7"], ["A7b9"], ["Dm7"], ["Em7b5", "A7b9"]]
B_HARM = [["BbM7"], ["BbM7"], ["Gm7"], ["Gm7"], ["Em7b5"], ["A7b9"], ["Dm7", "D7"], ["Gm7", "A7b9"]]
HARM = A_HARM + A_HARM[:7] + [["Dm9"]] + B_HARM + A_HARM[:7] + [["A7b9"]]

A_MEL = [
	[(0, 1.5, 69), (1.5, .5, 67), (2, .5, 65), (2.5, .5, 64), (3, 1, 62)],
	[(0, 1.5, 73), (1.5, .5, 69), (2, 1.5, 64), (3.5, .5, 65)],
	[(0, 1.5, 69), (1.5, .5, 72), (2, .5, 70), (2.5, .5, 69), (3, 1, 67)],
	[(0, 2, 71), (2, .5, 68), (2.5, .5, 69), (3, .5, 71), (3.5, .5, 74)],
	[(0, 1.5, 77), (1.5, .5, 74), (2, 1, 70), (3, .5, 67), (3.5, .5, 69)],
	[(0, 1.5, 70), (1.5, .5, 73), (2, .5, 76), (2.5, .5, 79), (3, .5, 77), (3.5, .5, 76)],
	[(0, 2.5, 74), (2.5, .5, 69), (3, .5, 72), (3.5, .5, 71)],
	[(0, 1, 70), (1, 1, 67), (2, 2, 69)],
]
A2_END = [(0, .5, 76), (.5, .5, 74), (1, 1, 73), (2, 2, 74)]
B_MEL = [
	[(0, 3, 74), (3, 1, 77)], [(0, 3, 81), (3, 1, 79)], [(0, 2, 77), (2, 1, 74), (3, 1, 70)], [(0, 4, 74)],
	[(0, 2, 70), (2, 1, 74), (3, 1, 79)], [(0, 2, 76), (2, 1, 73), (3, 1, 69)], [(0, 2, 74), (2, 2, 78)],
	[(0, 1.5, 79), (1.5, .5, 77), (2, 1, 76), (3, 1, 73)],
]
TURN = [(0, 1, 76), (1, 1, 73), (2, 1, 69), (3, .5, 67), (3.5, .5, 64)]


def walk(rnd, bar_chords, next_root: int, two_feel: bool) -> list:
	"""Bass notes [(beat, dur_beats, midi)] for one bar."""
	if two_feel:
		c = CH[bar_chords[0]]
		c2 = CH[bar_chords[-1]]
		return [(0, 1.8, c[0]), (2, 1.8, c2[1][2] if len(bar_chords) == 1 else c2[0])]
	notes = []
	slots = [0, 1, 2, 3]
	per = 4 // len(bar_chords)
	for k, name in enumerate(bar_chords):
		root, tones, _ = CH[name]
		for j in range(per):
			beat = k * per + j
			if j == 0:
				m = root
			elif beat == 3:
				m = next_root + rnd.choice((-1, 1, -1))
			else:
				m = tones[rnd.choice((1, 2, 3))]
			while m < 33:
				m += 12
			while m > 50:
				m -= 12
			notes.append((beat, 0.85, m))
	del slots
	return notes


def please_hold() -> tuple:
	random.seed("hold")
	rnd = random.Random("hold-walk")
	s = Song(100, 4, 32, swing=0.63)
	for bar in range(32):
		sec = "A" if bar < 8 else "A2" if bar < 16 else "B" if bar < 24 else "A3"
		chords = HARM[bar]
		nxt = CH[HARM[(bar + 1) % 32][0]][0]
		# Bass.
		for beat, d, m in walk(rnd, chords, nxt, sec == "A"):
			s.add("bass", upright(m, d * s.beat, rnd.uniform(0.85, 1.0)), s.t(bar, beat))
			if sec != "A" and beat == 2 and rnd.random() < 0.25:
				s.add("bass", upright(m + 7 if m + 7 <= 50 else m - 5, 0.3 * s.beat, 0.5), s.t(bar, 2.5))
		# Harpsichord comping.
		per = 4 // len(chords)
		for k, name in enumerate(chords):
			voicing = CH[name][2]
			if sec == "B":
				# Baroque broken chords in eighths.
				arp = list(voicing) + [voicing[1] + 12, voicing[2] + 12]
				for j in range(per * 2):
					m = arp[(j * 2 + (j // 3)) % len(arp)]
					s.add("harpsi", harpsichord(m + 12, 0.45 * s.beat, 0.7 if j % 2 else 0.85), s.t(bar, k * per + j * 0.5))
			else:
				hits = [(0, 0.7, 1.0), (1.5, 0.45, 0.8)] if per == 4 else [(0, 0.7, 1.0)]
				if per == 4 and bar % 2 == 1:
					hits.append((3.5, 0.35, 0.7))
				for b, d, v in hits:
					for i, m in enumerate(voicing):
						s.add("harpsi", harpsichord(m, d * s.beat, v * 0.8), s.t(bar, k * per + b) + i * 0.012)
		# Melody.
		if sec == "B":
			pass
		else:
			mel = A_MEL[bar % 8]
			if bar == 15:
				mel = A2_END
			if bar == 31:
				mel = TURN
			inst = "vibes" if sec == "A2" else "organ"
			for beat, d, m in mel:
				t0 = s.t(bar, beat)
				dur = s.t(bar, beat + d) - t0
				if inst == "organ":
					s.add("organ", organ(m, dur * 0.95, 1.0), t0)
					if sec == "A3":
						s.add("harpsi_mel", harpsichord(m + 12, dur * 0.9, 0.6), t0)
				else:
					s.add("vibes", vibes(m, dur, 1.0), t0)
			if sec == "A2":
				# Organ pad underneath the vibes.
				for k, name in enumerate(chords):
					for m in CH[name][2]:
						s.add("organ_pad", organ(m, per * s.beat * 0.98, 0.5, perc_on=False), s.t(bar, k * per))
		# Drums.
		s.add("kick", kick(1.0), s.t(bar, 0))
		if sec != "A":
			s.add("kick", kick(0.7), s.t(bar, 2))
		for b in (1, 3):
			s.add("snare", brush_slap(1.0), s.t(bar, b))
		for b in range(4):
			s.add("swish", brush_swish(s.beat, 0.9 if b % 2 else 0.6), s.t(bar, b))
		if sec != "A":
			for b, v in ((0, 1.0), (1, 0.8), (1.5, 0.55), (2, 0.9), (3, 0.8), (3.5, 0.55)):
				s.add("ride", ride(v), s.t(bar, b))
		if bar % 8 == 7:
			for b, v in ((3, 0.6), (3 + 1 / 3, 0.75), (3 + 2 / 3, 0.95)):
				s.add("snare", brush_slap(v), s.t(bar, 0) + b * s.beat)
		if bar % 4 == 2 and sec in ("A", "A3"):
			s.add("rim", rim(1.0), s.t(bar, 3.5))
	# The bridge: theremin, choir, and the bell of doom.
	b0 = s.t(16, 0)
	th = []
	for k, mel in enumerate(B_MEL):
		for beat, d, m in mel:
			t0 = s.t(16 + k, beat)
			th.append((t0, s.t(16 + k, beat + d) - t0, m))
	s.add("theremin", theremin(th, 8 * 4 * s.beat + 0.5, b0), b0)
	for k in range(8):
		for j, name in enumerate(B_HARM[k]):
			per = 4 // len(B_HARM[k])
			ms = [m + 12 for m in CH[name][2][:3]]
			s.add("choir", choir(ms, per * s.beat + 0.6, 1.0), s.t(16 + k, j * per))
	s.add("bell", church_bell(50, 1.0), s.t(16, 0))
	s.add("bell", church_bell(50, 0.6), s.t(0, 0))
	levels = {
		"organ": (-17, 0.25, 0.25, True), "organ_pad": (-27, -0.2, 0.3, True), "vibes": (-18, 0.2, 0.35, False),
		"harpsi": (-23, -0.35, 0.2, False), "harpsi_mel": (-28, -0.45, 0.25, False),
		"bass": (-17, 0.0, 0.08, False), "kick": (-24, 0.0, 0.05, False), "snare": (-27, 0.15, 0.2, False),
		"swish": (-36, -0.1, 0.15, False), "ride": (-31, 0.35, 0.15, False), "rim": (-28, -0.2, 0.25, False),
		"theremin": (-19, -0.15, 0.4, False), "choir": (-27, 0.1, 0.45, False), "bell": (-24, 0.0, 0.5, False),
	}
	return s, levels


# --- Song 2: Mandatory Overtime ------------------------------------------------------
# A minor waltz: | Am | E7/G# | Am/G | D/F# | Dm/F | Am/E | E7 | Am |  (x2), then a bridge in C.

W_CH = {
	"Am": (45, (57, 60, 64)), "E7": (40, (56, 59, 62)), "Am/G": (43, (57, 60, 64)), "D/F#": (42, (57, 62, 66)),
	"Dm/F": (41, (57, 62, 65)), "Am/E": (40, (57, 60, 64)), "C": (48, (55, 60, 64)), "G7": (43, (55, 59, 62)),
	"F": (41, (57, 60, 65)), "Bdim": (47, (56, 59, 62)), "E7b9": (40, (56, 59, 65)), "Dm": (38, (57, 62, 65)),
}
W_A = ["Am", "E7", "Am/G", "D/F#", "Dm/F", "Am/E", "E7", "Am"]
W_A2 = ["Am", "E7", "Am/G", "D/F#", "Dm/F", "Am/E", "E7b9", "Am"]
W_B = ["C", "G7", "C", "Am", "F", "Bdim", "E7", "E7b9"]
W_HARM = W_A + W_A2 + W_B + W_A + W_A2 + ["Dm", "Am/E", "E7", "Am", "F", "E7", "E7b9", "E7"]

# Melody per bar: (beat, dur, midi), 3 beats per bar.
W_MEL_A = [
	[(0, 1, 76), (1, .5, 75), (1.5, .5, 76), (2, 1, 72)],
	[(0, 2, 71), (2, 1, 68)],
	[(0, 1, 69), (1, .5, 71), (1.5, .5, 72), (2, 1, 76)],
	[(0, 2, 78), (2, 1, 74)],
	[(0, 1, 77), (1, .5, 76), (1.5, .5, 74), (2, 1, 72)],
	[(0, 1, 71), (1, 1, 72), (2, 1, 76)],
	[(0, 1.5, 76), (1.5, .5, 74), (2, 1, 71)],
	[(0, 3, 69)],
]
W_MEL_B = [
	[(0, 1, 79), (1, 1, 76), (2, 1, 72)],
	[(0, 1, 74), (1, 1, 77), (2, 1, 79)],
	[(0, 2, 84), (2, 1, 79)],
	[(0, 3, 81)],
	[(0, 1, 77), (1, 1, 81), (2, 1, 84)],
	[(0, 1, 83), (1, 1, 80), (2, 1, 77)],
	[(0, 1, 76), (1, 1, 80), (2, 1, 83)],
	[(0, 3, 77)],
]
W_MEL_END = [
	[(0, 1, 77), (1, 1, 74), (2, 1, 77)], [(0, 1, 76), (1, 1, 72), (2, 1, 69)], [(0, 1, 71), (1, 1, 68), (2, 1, 64)],
	[(0, 3, 69)], [(0, 1, 72), (1, 1, 69), (2, 1, 65)], [(0, 1, 68), (1, 1, 71), (2, 1, 74)],
	[(0, 1.5, 77), (1.5, 1.5, 76)], [(0, 1, 74), (1, 1, 71), (2, 1, 68)],
]


def overtime() -> tuple:
	random.seed("overtime")
	s = Song(138, 3, 48)
	for bar in range(48):
		name = W_HARM[bar]
		root, voicing = W_CH[name]
		sec = bar // 8
		# Oom-pah-pah: tuba on 1, harpsichord chords on 2 and 3.
		s.add("tuba", tuba(root - 12 if root > 44 else root, 0.8 * s.beat, 1.0), s.t(bar, 0))
		if bar % 2 == 1:
			s.add("tuba", tuba(root - 12 + 7 if root > 44 else root + 7, 0.6 * s.beat, 0.6), s.t(bar, 2))
		for b in (1, 2):
			for i, m in enumerate(voicing):
				s.add("harpsi", harpsichord(m, 0.4 * s.beat, 0.75 if b == 1 else 0.6), s.t(bar, b) + i * 0.008)
		s.add("pizz", upright(root, 0.5 * s.beat, 0.9), s.t(bar, 0))
		# Melody: harpsichord lead in A, celesta + organ in B, everyone at the end.
		if sec in (0, 1, 3, 4):
			mel = W_MEL_A[bar % 8]
		elif sec == 2:
			mel = W_MEL_B[bar % 8]
		else:
			mel = W_MEL_END[bar % 8]
		for beat, d, m in mel:
			t0 = s.t(bar, beat)
			dur = d * s.beat
			if sec in (0, 3):
				s.add("lead", harpsichord(m, dur * 0.9, 1.0), t0)
			elif sec in (1, 4):
				s.add("lead", harpsichord(m, dur * 0.9, 0.9), t0)
				s.add("celesta", celesta(m + 12, dur, 0.8), t0)
			elif sec == 2:
				s.add("organ", organ(m - 12, dur * 0.95, 1.0), t0)
				s.add("celesta", celesta(m, dur, 0.7), t0)
			else:
				s.add("organ", organ(m, dur * 0.95, 1.0), t0)
				s.add("lead", harpsichord(m - 12, dur * 0.9, 0.7), t0)
		if sec == 2 or sec == 5:
			for m in voicing:
				s.add("organ_pad", organ(m - 12, 3 * s.beat * 0.98, 0.5, perc_on=False), s.t(bar, 0))
		# Light percussion: kick on 1, brush on 2 and 3.
		s.add("kick", kick(0.9), s.t(bar, 0))
		s.add("snare", brush_slap(0.6), s.t(bar, 1))
		s.add("snare", brush_slap(0.45), s.t(bar, 2))
		if bar % 8 == 7:
			s.add("rim", rim(0.9), s.t(bar, 2.5))
	s.add("bell", church_bell(45, 0.8), s.t(0, 0))
	s.add("bell", church_bell(45, 0.6), s.t(24, 0))
	levels = {
		"tuba": (-20, 0.1, 0.1, False), "harpsi": (-24, 0.35, 0.2, False), "pizz": (-24, -0.1, 0.1, False),
		"lead": (-18, -0.3, 0.25, False), "celesta": (-22, 0.3, 0.4, False), "organ": (-19, 0.2, 0.3, True),
		"organ_pad": (-28, -0.2, 0.3, True), "kick": (-25, 0.0, 0.05, False), "snare": (-29, 0.15, 0.2, False),
		"rim": (-28, -0.2, 0.25, False), "bell": (-25, 0.0, 0.5, False),
	}
	return s, levels


SONGS = {"hold_music": please_hold, "overtime": overtime}


def render(job):
	name, stems = job
	s, levels = SONGS[name]()
	stems_dir = os.path.join(ROOT, "art", "work", "audio_stems", name) if stems else None
	out = s.mix(levels, stems_dir=stems_dir)
	path = os.path.join(OUT, "%s.ogg" % name)
	write_ogg(path, out, SR, 4.0)
	return path


def main(argv):
	names = list(SONGS)
	if "--only" in argv:
		names = argv[argv.index("--only") + 1].split(",")
	stems = "--stems" in argv
	with Pool() as pool:
		for p in pool.imap_unordered(render, [(n, stems) for n in names]):
			print("wrote", os.path.relpath(p, ROOT))


if __name__ == "__main__":
	main(sys.argv[1:])
