"""Sound effect recipes. Every recipe is a function (rnd, variant) -> mono buffer at SR.

  python3 art/audio/sfx.py [--only name,name] [--list]

Writes game/assets/audio/sfx/<name>_<n>.wav (22050 Hz, 16-bit mono), normalised to the
recipe's peak level (-3 dBFS unless stated). Relative in-game loudness is set in
game/src/audio/sound_bank.gd, not here.
"""

from __future__ import annotations

import math
import os
import random
import sys
from multiprocessing import Pool

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import (SR, adsr, bell, biquad, brown, chorus, crackle, db, echo, env_points, exp_decay,  # noqa: E402
	fade, fm, highpass, lowpass, midi_hz, mix, mul, noise, normalize, osc, perc, pink, place, ramp,
	reverb, silence, softclip, svf, trim_silence, voice, write_wav, ns)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
# The game's sound effects now come from ElevenLabs; these synth recipes are kept
# as a reference and render to art/work/ (gitignored).
OUT = os.path.join(ROOT, "art", "work", "synth_sfx")

RECIPES: dict = {}


def recipe(name: str, variants: int = 1, peak: float = -3.0):
	def deco(fn):
		RECIPES[name] = (fn, variants, peak)
		return fn
	return deco


def seed(rnd: random.Random) -> int:
	return rnd.randint(0, 1 << 30)


# --- Shared pieces ------------------------------------------------------------


def thump(f0: float, f1: float, dur: float, curve: float = 3.0) -> list:
	"""Pitch-dropping sine body: kicks, thuds, impacts."""
	return mul(osc("sine", ramp(f0, f1, dur), dur), perc(dur, 0.002, curve))


def burst(rnd, dur: float, fc: float, q: float = 1.0, mode: str = "bp", curve: float = 3.0) -> list:
	"""Filtered noise burst."""
	return mul(svf(noise(dur, seed=seed(rnd)), fc, q, mode), perc(dur, 0.001, curve))


def whoosh(rnd, dur: float, f0: float, f1: float, q: float = 1.2, peak_at: float = 0.5) -> list:
	nz = pink(dur, seed=seed(rnd))
	body = svf(nz, ramp(f0, f1, dur), q, "bp")
	env = env_points([(0, 0), (dur * peak_at, 1), (dur, 0)], dur)
	return mul(body, [e * e for e in env])


def clink(rnd, freq: float, dur: float = 0.35, bright: float = 1.0) -> list:
	"""Small metal (coin, gold nugget). Short inharmonic partials."""
	b = bell(freq, dur, ratios=(1.0, 2.71, 5.15, 8.3), amps=(1.0, 0.55 * bright, 0.25 * bright, 0.1 * bright),
		decays=(0.12, 0.07, 0.04, 0.025), max_freq=8000)
	tick = burst(rnd, 0.01, freq * 1.5, 2.0)
	return mix(b, (tick, 0, -10))


def chime(freq: float, dur: float = 1.2, soft: float = 1.0) -> list:
	"""Glassy bell: near-harmonic partials, long decay."""
	return bell(freq, dur, ratios=(1.0, 2.0, 3.01, 4.2), amps=(1.0, 0.3 * soft, 0.12 * soft, 0.05 * soft),
		decays=(0.6, 0.35, 0.2, 0.1))


def squeak(rnd, f0: float, f1: float, dur: float, vowels="i", scale: float = 1.6) -> list:
	"""Tiny cartoon voice blip."""
	v = voice(ramp(f0, f1, dur), dur, vowels, scale=scale, vib_rate=9.0, vib_depth=0.4, seed=seed(rnd), breath=0.05)
	return mul(v, adsr(dur, 0.01, 0.03, 0.85, dur * 0.4))


def tail(x: list, room: float = 0.5, wet: float = 0.2, t: float = 0.6, damp: float = 0.5) -> list:
	"""Add a reverb tail that fades out to silence (no cut-off ring at the end)."""
	y = reverb(x, room, damp, wet, tail=t)
	return trim_silence(fade(y, 0.0, min(len(y) / SR * 0.5, t * 0.8 + 0.05)), 3e-4)


# --- Imps ---------------------------------------------------------------------


@recipe("dig_earth", 5)
def dig_earth(rnd, v):
	body = thump(rnd.uniform(130, 170), rnd.uniform(50, 65), 0.14, 2.5)
	hit = burst(rnd, 0.07, rnd.uniform(700, 1100), 0.8, "lp", 3.0)
	pick = clink(rnd, rnd.uniform(1300, 1700), 0.05, 0.4)
	dirt = mul(lowpass(crackle(0.3, 110, seed=seed(rnd)), 2400), perc(0.3, 0.02, 2.0))
	return tail(mix((hit, 0, 0), (body, 0, -2), (pick, 0, -15), (dirt, 0.02, -6)), 0.3, 0.12, 0.3)


@recipe("dig_gold", 4)
def dig_gold(rnd, v):
	body = thump(rnd.uniform(140, 170), 60, 0.12, 2.5)
	hit = burst(rnd, 0.05, 900, 0.8, "lp", 3.0)
	f = rnd.uniform(1050, 1350)
	ring = bell(f, 0.6, ratios=(1.0, 2.76, 5.4), amps=(1.0, 0.45, 0.15), decays=(0.22, 0.1, 0.05))
	ting = clink(rnd, f * rnd.choice((1.5, 1.68, 2.0)), 0.25, 0.6)
	sparkle = mul(lowpass(crackle(0.25, 40, seed=seed(rnd), size=(0.2, 0.5)), 5000), perc(0.25, 0.01, 2))
	return tail(mix((hit, 0, -3), (body, 0, -5), (ring, 0.004, -2), (ting, 0.07, -8), (sparkle, 0.03, -14)), 0.4, 0.15, 0.4)


@recipe("wall_dug", 3)
def wall_dug(rnd, v):
	dur = 1.1
	sub = thump(rnd.uniform(85, 100), 32, 0.5, 2.0)
	rumble = mul(lowpass(brown(dur, seed=seed(rnd)), 500), exp_decay(dur, 0.3, 0.01))
	debris = mul(lowpass(crackle(dur, 70, seed=seed(rnd)), 2600), env_points([(0, 0), (0.05, 1), (0.7, 0.4), (dur, 0)], dur))
	out = mix((rumble, 0, 0), (sub, 0, -1), (debris, 0.0, -4))
	for _ in range(5):
		rock = burst(rnd, rnd.uniform(0.03, 0.06), rnd.uniform(600, 1500), 2.0, "bp", 3)
		place(out, rock, ns(rnd.uniform(0.08, 0.7)), db(rnd.uniform(-10, -4)))
	return tail(out, 0.6, 0.2, 0.6)


@recipe("claim", 3, peak=-4.0)
def claim(rnd, v):
	scale = [0, 2, 4, 7, 9, 12, 14, 16]
	root = 72 + rnd.choice((0, 2, -3))
	start = rnd.randint(0, 2)
	out = silence(1.2)
	for k in range(4):
		m = root + scale[start + k + (1 if k == 3 else 0)]
		b = mul(osc("tri", midi_hz(m), 0.5), exp_decay(0.5, 0.15, 0.004))
		b = mix(b, (mul(osc("sine", midi_hz(m + 12), 0.5), exp_decay(0.5, 0.08, 0.004)), 0, -9))
		place(out, b, ns(0.05 + k * 0.06), db(-2 - k))
	swell = whoosh(rnd, 0.6, 400, 1800, 1.5, 0.35)
	place(out, swell, 0, db(-12))
	glints = mul(highpass(crackle(0.9, 25, seed=seed(rnd), size=(0.2, 0.6)), 2500), perc(0.9, 0.1, 1.5))
	place(out, lowpass(glints, 6000), ns(0.1), db(-16))
	return tail(chorus(out, 1.3, 0.002, 0.008, 0.4), 0.7, 0.3, 0.8, 0.6)


@recipe("coins", 3)
def coins(rnd, v):
	out = silence(0.9)
	t = 0.0
	for k in range(rnd.randint(9, 13)):
		c = clink(rnd, rnd.uniform(2100, 3100), 0.3, rnd.uniform(0.5, 1.0))
		place(out, c, ns(t), db(-k * 0.6 - rnd.uniform(0, 4)))
		t += rnd.uniform(0.015, 0.06) * (1 + k * 0.08)
	shh = mul(svf(noise(0.4, seed=seed(rnd)), 3200, 1.0, "bp"), env_points([(0, 0), (0.02, 1), (0.4, 0)], 0.4))
	place(out, shh, 0, db(-16))
	return tail(lowpass(out, 7500), 0.3, 0.1, 0.3)


@recipe("coin", 4)
def coin(rnd, v):
	return tail(lowpass(clink(rnd, rnd.uniform(2200, 3000), 0.3, 0.9), 7500), 0.3, 0.1, 0.3)


@recipe("step", 4)
def step(rnd, v):
	hit = burst(rnd, 0.035, rnd.uniform(900, 1400), 0.7, "lp", 2.5)
	pad = thump(rnd.uniform(210, 260), 120, 0.05, 2)
	return fade(mix((hit, 0, 0), (pad, 0, -4)), 0.001, 0.005)


@recipe("step_heavy", 3)
def step_heavy(rnd, v):
	body = thump(rnd.uniform(85, 100), 42, 0.2, 2.2)
	grit = burst(rnd, 0.08, 500, 0.7, "lp", 2.5)
	return tail(mix((body, 0, 0), (grit, 0, -4)), 0.3, 0.1, 0.25)


@recipe("reinforce_tap", 3)
def reinforce_tap(rnd, v):
	tok = mul(osc("sine", ramp(rnd.uniform(560, 680), 500, 0.06), 0.06), perc(0.06, 0.001, 3))
	clack = burst(rnd, 0.03, rnd.uniform(1300, 1900), 2.5, "bp", 3)
	scrape = mul(svf(noise(0.14, seed=seed(rnd)), ramp(1800, 2600, 0.14), 3.0, "bp"), env_points([(0, 0), (0.05, 1), (0.14, 0)], 0.14))
	return tail(mix((tok, 0, -2), (clack, 0, 0), (scrape, 0.04, -14)), 0.3, 0.12, 0.25)


@recipe("reinforce_done", 2)
def reinforce_done(rnd, v):
	body = thump(110, 45, 0.3, 2.2)
	clack = burst(rnd, 0.05, 1200, 1.5, "bp", 3)
	set_ = burst(rnd, 0.04, 900, 1.5, "bp", 3)
	shine = mul(osc("tri", midi_hz(rnd.choice((76, 79))), 0.6), exp_decay(0.6, 0.18, 0.01))
	return tail(mix((body, 0, 0), (clack, 0, -2), (set_, 0.09, -4), (shine, 0.12, -13)), 0.5, 0.18, 0.5)


# --- Hand ---------------------------------------------------------------------


@recipe("hand_pickup", 3)
def hand_pickup(rnd, v):
	w = whoosh(rnd, 0.22, 350, 2400, 1.4, 0.6)
	f = rnd.uniform(560, 680)
	sq = squeak(rnd, f, f * rnd.uniform(1.7, 2.0), 0.16, [(0, "e"), (1, "i")], 1.7)
	return tail(mix((w, 0, 0), (sq, 0.07, -3)), 0.3, 0.1, 0.25)


@recipe("hand_drop", 3)
def hand_drop(rnd, v):
	body = thump(rnd.uniform(150, 180), 55, 0.2, 2.5)
	dust = burst(rnd, 0.12, 600, 0.7, "lp", 2.5)
	f = rnd.uniform(470, 560)
	oof = squeak(rnd, f, f * 0.7, 0.17, [(0, "o"), (0.6, "u"), (1, "u")], 1.5)
	return tail(mix((body, 0, 0), (dust, 0, -5), (oof, 0.025, -2)), 0.3, 0.1, 0.25)


@recipe("slap", 4)
def slap(rnd, v):
	pre = whoosh(rnd, 0.06, 800, 2500, 1.0, 0.9)
	crack = mul(svf(noise(0.06, seed=seed(rnd)), 2600, 0.6, "lp"), perc(0.06, 0.0005, 5))
	skin = burst(rnd, 0.05, rnd.uniform(1300, 1800), 3.0, "bp", 4)
	body = thump(rnd.uniform(190, 230), 110, 0.08, 3)
	hit = mix((crack, 0, 0), (skin, 0, -3), (body, 0, -4))
	out = mix((pre, 0, -10), (softclip(hit, 1.6), 0.055, 0))
	return tail(lowpass(out, 7000), 0.35, 0.15, 0.3)


@recipe("summon", 2)
def summon(rnd, v):
	dur = 1.1
	puff = mul(svf(noise(0.6, seed=seed(rnd)), ramp(3200, 250, 0.6), 0.8, "lp"), perc(0.6, 0.01, 2.2))
	f0 = rnd.uniform(280, 320)
	pitch = env_points([(0, f0), (0.35, f0 * 2.0), (0.9, f0 * 1.5)], 0.9)
	ghost = mul(osc("sine", pitch, 0.9, vib_rate=6.0, vib_depth=0.6), env_points([(0, 0), (0.15, 1), (0.6, 0.8), (0.9, 0)], 0.9))
	ghost = mix(ghost, (mul(osc("sine", [p * 1.5 for p in pitch], 0.9, vib_rate=6.3, vib_depth=0.6),
		env_points([(0, 0), (0.2, 1), (0.9, 0)], 0.9)), 0, -12))
	sparkle = chime(midi_hz(84), 0.8, 0.5)
	out = mix((puff, 0, 0), (ghost, 0.05, -6), (sparkle, 0.3, -16), length=dur)
	return tail(out, 0.75, 0.32, 1.0, 0.6)


# --- Rooms and economy ----------------------------------------------------------


@recipe("build", 3)
def build(rnd, v):
	def knock():
		return mix(thump(rnd.uniform(210, 240), 150, 0.1, 3), (burst(rnd, 0.04, 650, 2.0, "bp", 3), 0, -4))
	ding = chime(midi_hz(rnd.choice((84, 86, 88))), 1.0)
	out = mix((knock(), 0, 0), (knock(), 0.14, -2), (ding, 0.32, -4))
	return tail(out, 0.5, 0.18, 0.6)


def register(rnd) -> list:
	out = silence(1.0)
	for k in range(6):
		place(out, burst(rnd, 0.012, 2000 + k * 120, 4.0, "bp", 3), ns(k * 0.022), db(-8))
	drawer = mix(thump(130, 60, 0.15, 2.5), (burst(rnd, 0.1, 900, 0.7, "lp", 2.5), 0, -3))
	place(out, drawer, ns(0.15), db(-2))
	ching = mix(bell(2093, 0.8, ratios=(1.0, 2.0, 2.76), amps=(1, 0.3, 0.2), decays=(0.35, 0.2, 0.1)),
		(bell(2637, 0.8, ratios=(1.0, 2.0, 2.76), amps=(1, 0.3, 0.2), decays=(0.3, 0.15, 0.1)), 0.06, -2))
	place(out, ching, ns(0.17), db(-4))
	for k in range(5):
		place(out, clink(rnd, rnd.uniform(2400, 3000), 0.2, 0.6), ns(0.3 + k * 0.05 + rnd.uniform(0, 0.03)), db(-14))
	return lowpass(out, 7500)


@recipe("sell", 2)
def sell(rnd, v):
	return tail(register(rnd), 0.4, 0.15, 0.5)


@recipe("vending", 3)
def vending(rnd, v):
	motor = mul(lowpass(osc("saw", rnd.uniform(85, 100), 0.22), 500), env_points([(0, 0), (0.03, 1), (0.2, 1), (0.22, 0)], 0.22))
	clunk = mix(thump(rnd.uniform(110, 125), 55, 0.18, 2.5),
		(mul(svf(noise(0.15, seed=seed(rnd)), 420, 9.0, "bp"), perc(0.15, 0.001, 2.5)), 0, 2),
		(mul(svf(noise(0.12, seed=seed(rnd)), 730, 9.0, "bp"), perc(0.12, 0.001, 3)), 0, -1))
	bounce = mix(thump(140, 80, 0.07, 3), (mul(svf(noise(0.06, seed=seed(rnd)), 820, 7.0, "bp"), perc(0.06, 0.001, 3)), 0, 0))
	out = mix((motor, 0, -10), (clunk, 0.24, 0), (bounce, 0.38, -6), (bounce, 0.46, -13))
	return tail(out, 0.35, 0.12, 0.3)


def brass(freq: float, dur: float, bright: float = 1.0) -> list:
	"""Saw through an envelope-tracking lowpass: a little brass 'blat'."""
	env = adsr(dur, 0.03, 0.12, 0.75, 0.12)
	cut = [freq * (1.5 + 5.0 * bright * e) for e in env]
	src = mix(osc("saw", freq, dur, vib_rate=5.5, vib_depth=0.08), (osc("saw", freq * 1.004, dur), 0, -3))
	return mul(svf(src, cut, 0.9, "lp"), env)


@recipe("payday", 1)
def payday(rnd, v):
	out = mix(register(rnd), length=2.6)
	notes = [(67, 0.45, 0.12), (72, 0.57, 0.12), (76, 0.69, 0.12), (79, 0.81, 0.9)]
	for m, t, d in notes:
		place(out, brass(midi_hz(m), d + 0.1), ns(t), db(-5))
		place(out, brass(midi_hz(m - 12), d + 0.1, 0.6), ns(t), db(-11))
	for m in (64, 67, 72):
		place(out, brass(midi_hz(m), 0.9, 0.7), ns(0.81), db(-10))
	roll = silence(0.4)
	for k in range(14):
		place(roll, burst(rnd, 0.04, 1800, 0.8, "bp", 3), ns(k * 0.026), db(-6 - (14 - k) * 0.4))
	place(out, roll, ns(0.4), db(-12))
	place(out, burst(rnd, 0.3, 2500, 0.7, "bp", 2), ns(0.81), db(-10))
	return tail(out, 0.6, 0.22, 0.9)


@recipe("payday_unpaid", 1)
def payday_unpaid(rnd, v):
	"""Sad trombone: wah, wah, wah, waaaah."""
	notes = [(58, 0.0, 0.42), (57, 0.48, 0.42), (56, 0.96, 0.42), (55, 1.44, 1.3)]
	out = silence(3.0)
	for i, (m, t, d) in enumerate(notes):
		f = midi_hz(m)
		last = i == len(notes) - 1
		pitch = env_points([(0, f * 1.03), (0.06, f), (d, f * (0.97 if last else 1.0))], d)
		src = osc("saw", pitch, d, vib_rate=5.0 if last else 0.0, vib_depth=0.35 if last else 0.0)
		env = adsr(d, 0.04, 0.1, 0.8, 0.12 if not last else 0.5)
		# The plunger mute: a wah that opens and closes per note.
		wah_pts = [(0, 350), (0.12, 1300), (d * 0.7, 900), (d, 400)] if not last else \
			[(0, 350), (0.15, 1300), (0.5, 800), (0.9, 1200), (d, 300)]
		wah = svf(src, env_points(wah_pts, d), 2.2, "lp")
		place(out, mul(wah, env), ns(t), db(-1))
	return tail(out, 0.5, 0.2, 0.6)


# --- Creatures: voices ----------------------------------------------------------
# Gibberish voices (Animal Crossing / Banjo style): short syllables strung together at
# runtime with random pitch. Per creature: base pitch, formant scale, gruffness.

VOICES = {
	"imp": {"f0": 420, "scale": 1.5, "growl": 0.0, "vib": 0.3, "breath": 0.06},
	"hound": {"f0": 150, "scale": 0.9, "growl": 0.55, "vib": 0.1, "breath": 0.2},
	"succubus": {"f0": 270, "scale": 1.15, "growl": 0.0, "vib": 0.5, "breath": 0.1},
	"troll": {"f0": 92, "scale": 0.78, "growl": 0.35, "vib": 0.15, "breath": 0.12},
	"goblin": {"f0": 330, "scale": 1.32, "growl": 0.1, "vib": 0.2, "breath": 0.05},
}
SYLLABLES = [("b", "a", "o"), ("m", "u", "uh"), ("g", "o", "a"), ("w", "a", "e"), ("d", "e", "i"),
	("n", "uh", "o"), ("h", "o", "u"), ("bl", "a", "uh")]


def consonant(rnd, c: str, f0: float) -> list:
	if c in ("b", "d", "g", "bl"):
		fc = {"b": 500, "d": 1600, "g": 1100, "bl": 600}[c]
		return mix(burst(rnd, 0.018, fc, 1.2, "bp", 3), (thump(f0 * 1.2, f0, 0.02, 2), 0, -8))
	if c == "h":
		return mul(svf(noise(0.04, seed=seed(rnd)), 1500, 0.6, "bp"), env_points([(0, 0), (0.02, 1), (0.04, 0.3)], 0.04))
	return []  # m, n, w: voiced, handled by the vowel glide


def syllable(rnd, who: str, k: int, dur: float | None = None, f_mul: float = 1.0) -> list:
	p = VOICES[who]
	c, v1, v2 = SYLLABLES[k % len(SYLLABLES)]
	dur = dur or rnd.uniform(0.1, 0.15)
	f0 = p["f0"] * f_mul * rnd.uniform(0.95, 1.05)
	pitch = env_points([(0, f0 * 0.92), (dur * 0.3, f0 * 1.05), (dur, f0 * 0.9)], dur)
	start = "u" if c in ("m", "w") else ("uh" if c == "n" else v1)
	vow = voice(pitch, dur, [(0, start), (0.25, v1), (1, v2)], scale=p["scale"], growl=p["growl"],
		vib_depth=p["vib"], breath=p["breath"], seed=seed(rnd))
	vow = mul(vow, adsr(dur, 0.012 if c in ("m", "n", "w") else 0.004, 0.04, 0.8, dur * 0.35))
	cons = consonant(rnd, c, f0)
	return mix((cons, 0, -6), (vow, 0.012 if cons else 0, 0))


for _who in VOICES:
	def _make(who):
		@recipe("voice_" + who, len(SYLLABLES), peak=-4.0)
		def _r(rnd, v):
			return tail(syllable(rnd, who, v), 0.2, 0.06, 0.12)
		return _r
	_make(_who)


@recipe("strike_chant", 2)
def strike_chant(rnd, v):
	"""STRIKE! STRIKE! A small picket line of trolls."""
	out = silence(1.5)
	for rep in range(2):
		t0 = 0.04 + rep * 0.62
		for who_f, off, g in ((1.0, 0.0, 0), (1.12, 0.015, -4), (0.9, 0.03, -5)):
			f0 = VOICES["troll"]["f0"] * 1.5 * who_f * rnd.uniform(0.97, 1.03)
			s = mul(svf(noise(0.07, seed=seed(rnd)), 4200, 1.5, "bp"), env_points([(0, 0), (0.05, 1), (0.07, 0)], 0.07))
			t = burst(rnd, 0.015, 2200, 1.5, "bp", 3)
			d = 0.3
			pitch = env_points([(0, f0 * 1.05), (0.08, f0 * 1.15), (d, f0 * 0.85)], d)
			vow = voice(pitch, d, [(0, "uh"), (0.2, "a"), (0.75, "i"), (1, "i")], scale=0.85, growl=0.25,
				vib_depth=0.1, breath=0.12, seed=seed(rnd))
			vow = mul(softclip(vow, 2.0), adsr(d, 0.01, 0.05, 0.85, 0.05))
			k = burst(rnd, 0.025, 1700, 1.5, "bp", 3)
			word = mix((s, 0, -10), (t, 0.065, -8), (vow, 0.075, 0), (k, 0.075 + d, -6))
			place(out, word, ns(t0 + off), db(g))
		stomp = thump(95, 45, 0.18, 2)
		place(out, stomp, ns(t0 + 0.08), db(-6))
	return tail(out, 0.5, 0.2, 0.5)


def hurt(rnd, who: str) -> list:
	p = VOICES[who]
	f0 = p["f0"] * rnd.uniform(1.35, 1.6)
	d = 0.24
	pitch = env_points([(0, f0 * 0.9), (0.05, f0 * 1.15), (d, f0 * 0.75)], d)
	vow = voice(pitch, d, [(0, "a"), (0.5, "o"), (1, "u")], scale=p["scale"], growl=p["growl"] * 0.6,
		vib_depth=p["vib"], breath=p["breath"], seed=seed(rnd))
	return mul(vow, adsr(d, 0.006, 0.05, 0.85, 0.09))


for _who in VOICES:
	def _make_hurt(who):
		@recipe("hurt_" + who, 2, peak=-4.0)
		def _r(rnd, v):
			return tail(hurt(rnd, who), 0.25, 0.08, 0.15)
		return _r
	_make_hurt(_who)


@recipe("hound_bark", 4)
def hound_bark(rnd, v):
	f0 = rnd.uniform(190, 250)
	d = rnd.uniform(0.15, 0.2)
	pitch = env_points([(0, f0 * 0.85), (0.03, f0 * 1.1), (d, f0 * 0.65)], d)
	vow = voice(pitch, d, [(0, "uh"), (0.35, "a"), (1, "u")], scale=0.95, growl=0.35, vib_depth=0.0,
		breath=0.3, seed=seed(rnd))
	vow = softclip(mul(vow, adsr(d, 0.004, 0.04, 0.8, 0.06)), 2.5)
	puff = burst(rnd, 0.04, 700, 0.8, "bp", 2)
	out = mix((puff, 0, -8), (vow, 0.005, 0))
	if v % 2 == 1:  # double bark
		out = mix(out, (out[:], 0.22, -2))
	return tail(out, 0.45, 0.15, 0.4)


@recipe("hound_growl", 2)
def hound_growl(rnd, v):
	d = 0.8
	f0 = rnd.uniform(85, 100)
	pitch = env_points([(0, f0 * 0.9), (0.2, f0 * 1.05), (d, f0 * 0.95)], d)
	g = voice(pitch, d, [(0, "uh"), (0.5, "o"), (1, "uh")], scale=0.85, growl=0.75, vib_depth=0.2, breath=0.35, seed=seed(rnd))
	g = mul(lowpass(softclip(g, 2.0), 2200), adsr(d, 0.08, 0.1, 0.85, 0.2))
	return tail(g, 0.3, 0.1, 0.3)


@recipe("snore", 3, peak=-6.0)
def snore(rnd, v):
	inh, exh = rnd.uniform(0.9, 1.1), rnd.uniform(0.7, 0.9)
	rattle_hz = rnd.uniform(24, 32)
	src = pink(inh, seed=seed(rnd))
	am = [0.55 + 0.45 * math.sin(2 * math.pi * rattle_hz * i / SR) for i in range(len(src))]
	snort = mul(svf(mul(src, am), env_points([(0, 300), (inh, 520)], inh), 2.5, "bp"),
		env_points([(0, 0), (inh * 0.6, 1), (inh, 0)], inh))
	snort = mix(snort, (mul(lowpass(osc("saw", rnd.uniform(60, 75), inh), 400), env_points([(0, 0), (inh * 0.6, 0.6), (inh, 0)], inh)), 0, -10))
	puff = mul(svf(pink(exh, seed=seed(rnd)), 900, 0.7, "lp"), env_points([(0, 0), (0.1, 1), (exh, 0)], exh))
	whistle = mul(osc("sine", ramp(rnd.uniform(800, 1000), 650, exh), exh), env_points([(0, 0), (0.1, 1), (exh, 0)], exh))
	return fade(mix((snort, 0, 0), (puff, inh + 0.15, -6), (whistle, inh + 0.15, -24)), 0.02, 0.05)


@recipe("munch", 3)
def munch(rnd, v):
	out = silence(0.8)
	for k in range(rnd.randint(3, 4)):
		crunch = mul(lowpass(crackle(0.09, 900, seed=seed(rnd)), 3200), perc(0.09, 0.004, 1.8))
		body = thump(rnd.uniform(160, 200), 110, 0.06, 2)
		place(out, mix((crunch, 0, 0), (body, 0, -6)), ns(k * rnd.uniform(0.15, 0.19)), db(-k * 1.0))
	return trim_silence(out)


@recipe("punch", 4)
def punch(rnd, v):
	pre = whoosh(rnd, 0.07, 500, 1800, 1.0, 0.85)
	body = thump(rnd.uniform(140, 170), 45, 0.16, 2.5)
	smack = burst(rnd, 0.035, rnd.uniform(1000, 1500), 0.9, "bp", 3)
	hit = softclip(mix((body, 0, 0), (smack, 0, -3)), 2.0)
	return tail(lowpass(mix((pre, 0, -12), (hit, 0.06, 0)), 6500), 0.35, 0.12, 0.3)


@recipe("ko", 1)
def ko(rnd, v):
	out = silence(2.0)
	place(out, punch(rnd, 0), 0)
	whistle = mul(osc("sine", ramp(1500, 380, 0.65, curve="lin"), 0.65, vib_rate=7, vib_depth=0.3), adsr(0.65, 0.02, 0.05, 0.9, 0.08))
	place(out, whistle, ns(0.15), db(-7))
	fall = mix(thump(100, 38, 0.35, 2), (burst(rnd, 0.15, 500, 0.7, "lp", 2), 0, -4))
	place(out, fall, ns(0.82), db(-1))
	place(out, fall[:ns(0.15)], ns(1.02), db(-12))
	for k in range(3):
		place(out, bell(midi_hz(88), 0.6, ratios=(1.0, 2.4, 3.9), amps=(1, 0.4, 0.2), decays=(0.25, 0.12, 0.06)),
			ns(1.05 + k * 0.17), db(-12))
	return tail(out, 0.5, 0.15, 0.5)


@recipe("quit", 2)
def quit_(rnd, v):
	out = silence(2.0)
	slam = mix(thump(85, 40, 0.35, 2.5), (burst(rnd, 0.2, 1300, 0.7, "lp", 3), 0, -2),
		(burst(rnd, 0.06, 2200, 2.0, "bp", 3), 0.0, -9))
	place(out, slam, 0)
	for k in range(4):
		place(out, burst(rnd, 0.015, rnd.uniform(1500, 2500), 3.0, "bp", 3), ns(0.08 + k * 0.035), db(-16))
	swirl = whoosh(rnd, 0.9, 250, 1600, 2.0, 0.4)
	swirl = mul(swirl, [0.7 + 0.3 * math.sin(2 * math.pi * 9 * i / SR) for i in range(len(swirl))])
	place(out, chorus(swirl, 2.0, 0.003, 0.006, 0.5), ns(0.3), db(-3))
	return tail(out, 0.6, 0.25, 0.7)


@recipe("portal_spawn", 2)
def portal_spawn(rnd, v):
	out = silence(2.4)
	swirl = whoosh(rnd, 0.9, 200, 2200, 1.6, 0.75)
	swirl = mul(swirl, [0.65 + 0.35 * math.sin(2 * math.pi * 11 * i / SR) for i in range(len(swirl))])
	place(out, chorus(swirl, 1.5, 0.003, 0.006, 0.5), 0, db(-2))
	hum = mul(osc("sine", ramp(70, 110, 1.0), 1.0), env_points([(0, 0), (0.7, 1), (1.0, 0)], 1.0))
	place(out, hum, 0, db(-6))
	root = 76 if v == 0 else 74
	for k, m in enumerate((0, 4, 7, 12)):
		place(out, chime(midi_hz(root + m), 1.2), ns(0.78 + k * 0.07), db(-7 - k))
	return tail(out, 0.7, 0.28, 1.0, 0.6)


@recipe("level_up", 1)
def level_up(rnd, v):
	out = silence(2.2)
	for k, m in enumerate((72, 76, 79, 84)):
		n = mul(svf(osc("pulse", midi_hz(m), 0.2, duty=0.3), 3000, 0.7, "lp"), adsr(0.2, 0.005, 0.05, 0.6, 0.08))
		place(out, n, ns(k * 0.085), db(-3))
	for m in (72, 76, 79, 84, 88):
		place(out, chime(midi_hz(m), 1.4, 0.6), ns(0.36), db(-9))
	glints = mul(highpass(crackle(1.0, 30, seed=seed(rnd), size=(0.3, 0.7)), 3000), perc(1.0, 0.05, 1.5))
	place(out, lowpass(glints, 6500), ns(0.36), db(-15))
	return tail(out, 0.6, 0.25, 0.9)


# --- UI -----------------------------------------------------------------------


@recipe("ui_click", 2)
def ui_click(rnd, v):
	tick = burst(rnd, 0.012, 2600 if v == 0 else 2200, 1.5, "bp", 3)
	tone = mul(osc("sine", ramp(1300, 1000, 0.04), 0.04), perc(0.04, 0.001, 3))
	return fade(mix((tick, 0, 0), (tone, 0, -3)), 0.0, 0.004)


@recipe("ui_hover", 1)
def ui_hover(rnd, v):
	return fade(mul(osc("sine", 1900, 0.025), perc(0.025, 0.001, 4)), 0.0, 0.003)


@recipe("ui_tab", 1)
def ui_tab(rnd, v):
	a = mul(osc("tri", midi_hz(79), 0.07), perc(0.07, 0.002, 2.5))
	b = mul(osc("tri", midi_hz(86), 0.12), perc(0.12, 0.002, 2.5))
	return fade(mix((a, 0, 0), (b, 0.05, -1), (burst(rnd, 0.01, 2400, 1.5, "bp", 3), 0, -6)), 0, 0.005)


@recipe("ui_error", 1)
def ui_error(rnd, v):
	out = silence(0.36)
	for k in range(2):
		d = 0.13
		bz = mix(osc("square", 110, d), (osc("square", 116.5, d), 0, -2))
		bz = mul(svf(bz, 1100, 0.8, "lp"), adsr(d, 0.005, 0.02, 0.9, 0.02))
		place(out, bz, ns(k * 0.17))
	return out


@recipe("ui_notify", 1)
def ui_notify(rnd, v):
	pop = mul(osc("sine", ramp(480, 1250, 0.07), 0.07), env_points([(0, 0), (0.004, 1), (0.07, 0)], 0.07))
	bloop = mul(osc("sine", ramp(700, 1700, 0.09), 0.09), env_points([(0, 0), (0.004, 1), (0.09, 0)], 0.09))
	return tail(mix((pop, 0, 0), (bloop, 0.08, -2)), 0.3, 0.12, 0.3)


# --- Build --------------------------------------------------------------------


def render(job):
	name, v = job
	fn, variants, pk = RECIPES[name]
	rnd = random.Random("%s:%d" % (name, v))
	random.seed("%s:%d:g" % (name, v))
	x = fn(rnd, v)
	x = highpass(x, 30.0)
	x = fade(x, 0.0, 0.003)
	x = normalize(x, pk)
	path = os.path.join(OUT, "%s_%d.wav" % (name, v + 1))
	write_wav(path, x)
	return path


def main(argv):
	only = None
	if "--list" in argv:
		for k, (fn, n, pk) in RECIPES.items():
			print("%-18s x%d  peak %.0f dB" % (k, n, pk))
		return
	if "--only" in argv:
		only = set(argv[argv.index("--only") + 1].split(","))
	jobs = [(k, v) for k, (fn, n, pk) in RECIPES.items() if not only or k in only for v in range(n)]
	os.makedirs(OUT, exist_ok=True)
	with Pool() as pool:
		for p in pool.imap_unordered(render, jobs):
			print("wrote", os.path.relpath(p, ROOT))


if __name__ == "__main__":
	main(sys.argv[1:])
