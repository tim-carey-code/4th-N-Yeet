#!/usr/bin/env python3
"""Builds the hit sounds as three layers each (#250): a body thump, a pad / cloth
crunch, and a short grunt or air whoosh, with clear size steps per HitTier.

Pure numpy synthesis, deterministic (seeded per cue and variant). No AI audio
service, no third-party samples: original work, dedicated CC0.

Cues: tackle_light (LIGHT), tackle (SOLID), big_hit (HEAVY), big_hit_monster
(MONSTER), block_hit. Each gets three candidate variants:
  a  balanced
  b  crunchy    (more pad crunch, brighter, tighter body; Tim picked it, wired in)
  c  boomy      (deeper, longer body, more air, less voice)

Writes assets/audio/sfx/<cue>.wav (variant WIRED) and, with --candidates,
assets/audio/sfx/hit_candidates/<cue>_<a|b|c>.wav (not committed), and a measurement table to
art/prompts/audio/hit_layers_report.md. Run from the repo root:
    python3 tools/audio/gen_hit_layers.py
"""
import os
import sys
import wave
import zlib

import numpy as np

SR = 44100
OUT = "assets/audio/sfx"
CAND = os.path.join(OUT, "hit_candidates")
REPORT = "art/prompts/audio/hit_layers_report.md"
WIRED = "b"  # the variant Tim picked, written to assets/audio/sfx/<cue>.wav
IMPACT_S = 0.012  # the moment of contact: the thump starts almost at once, no lead-in lag

# Per tier: duration, body (pitch start, pitch end, pitch tau s, decay tau s, sub?),
# crunch (bursts, centre Hz, decay s), voice kind and level, whoosh level,
# layer weights (body, crunch, voice, whoosh), target peak dBFS.
TIERS = {
	"tackle_light": dict(dur=0.34, body=(150, 90, 0.030, 0.05, 0.0), crunch=(1, 2600, 0.050),
			voice=("none", 0.0), whoosh=0.55, w=(1.0, 0.75, 0.0, 0.30), peak=-9.0),
	"tackle": dict(dur=0.50, body=(125, 66, 0.040, 0.08, 0.0), crunch=(2, 1900, 0.075),
			voice=("oof", 0.35), whoosh=0.55, w=(1.0, 0.70, 0.35, 0.28), peak=-8.0),
	"big_hit": dict(dur=0.75, body=(105, 46, 0.055, 0.12, 0.15), crunch=(3, 1400, 0.100),
			voice=("grunt", 0.75), whoosh=0.50, w=(1.0, 0.65, 0.50, 0.24), peak=-7.0),
	"big_hit_monster": dict(dur=1.15, body=(86, 33, 0.075, 0.19, 0.4), crunch=(4, 1000, 0.140),
			voice=("roar", 1.0), whoosh=0.55, w=(1.0, 0.60, 0.60, 0.20), peak=-6.3),
	"block_hit": dict(dur=0.28, body=(190, 120, 0.025, 0.035, 0.0), crunch=(1, 2100, 0.040),
			voice=("none", 0.0), whoosh=0.25, w=(1.0, 0.80, 0.0, 0.15), peak=-12.0),
}
# Variant tweaks: body weight, crunch weight, crunch brightness, body pitch scale,
# body decay scale, voice weight, whoosh weight.
VARIANTS = {
	"a": dict(bw=1.0, cw=1.0, bright=1.0, pitch=1.0, decay=1.0, vw=1.0, ww=1.0),
	"b": dict(bw=0.8, cw=1.5, bright=1.35, pitch=1.15, decay=0.8, vw=0.9, ww=0.9),
	"c": dict(bw=1.4, cw=0.8, bright=0.8, pitch=0.82, decay=1.35, vw=0.6, ww=1.4),
}


def rng_for(cue, variant):
	return np.random.default_rng(zlib.crc32(("hit:%s:%s" % (cue, variant)).encode()))


def band(x, lo, hi):
	"""FFT band-pass with a smooth edge; lo<=0 makes it a low-pass."""
	n = len(x)
	spec = np.fft.rfft(x)
	f = np.fft.rfftfreq(n, 1.0 / SR)
	g = np.ones_like(f)
	if lo > 0:
		g *= 1.0 / (1.0 + (lo / np.maximum(f, 1e-3)) ** 4)
	if hi > 0:
		g *= 1.0 / (1.0 + (f / hi) ** 4)
	return np.fft.irfft(spec * g, n)


def env_ad(n, attack, tau, offset=0):
	t = np.arange(n) / SR
	e = np.exp(-np.maximum(t - offset, 0) / tau)
	a = np.clip((t - offset) / max(attack, 1e-4), 0, 1)
	e = e * a
	e[t < offset] = 0
	return e


def body_layer(n, p, v, rng):
	f0, f1, ptau, dtau, sub = p["body"]
	f0, f1 = f0 * v["pitch"], f1 * v["pitch"]
	t = np.arange(n) / SR - IMPACT_S
	tt = np.maximum(t, 0)
	freq = f1 + (f0 - f1) * np.exp(-tt / ptau)
	phase = 2 * np.pi * np.cumsum(freq) / SR
	x = np.sin(phase) + 0.25 * np.sin(2 * phase + 0.6)
	x = np.tanh(1.3 * x) * env_ad(n, 0.002, dtau * v["decay"], IMPACT_S)
	if sub > 0:
		sfreq = 28 * v["pitch"] + 14 * np.exp(-tt / 0.2)
		sphase = 2 * np.pi * np.cumsum(sfreq) / SR
		x += sub * np.sin(sphase) * env_ad(n, 0.006, dtau * 1.9 * v["decay"], IMPACT_S)
	return x


def crunch_layer(n, p, v, rng):
	bursts, centre, decay = p["crunch"]
	centre *= v["bright"]
	x = np.zeros(n)
	for i in range(bursts):
		off = IMPACT_S + i * rng.uniform(0.012, 0.028)
		noise = rng.standard_normal(n)
		burst = band(noise, centre * rng.uniform(0.6, 0.9), centre * rng.uniform(1.8, 2.6))
		x += burst * env_ad(n, 0.0015, decay * rng.uniform(0.7, 1.2), off) * (0.8 ** i)
	# the pad slap: a short bright click on contact
	click = band(rng.standard_normal(n), 3000, 9000) * env_ad(n, 0.0005, 0.008, IMPACT_S)
	cloth = band(rng.standard_normal(n), 500, 2500) * env_ad(n, 0.01, decay * 2.2, IMPACT_S + 0.01)
	return x + 0.5 * click + 0.35 * cloth


def whoosh_layer(n, p, v, rng):
	"""Air and cloth thrown by the hit: a band of noise that swells over the first
	40 ms and falls away, so it starts with the contact and never delays it."""
	sweep = band(rng.standard_normal(n), 400, 3200)
	return sweep * env_ad(n, 0.04, 0.09 + 0.05 * p["dur"], 0.0)


def voice_layer(n, p, v, rng):
	kind, level = p["voice"]
	if kind == "none" or level <= 0:
		return np.zeros(n)
	length = {"oof": 0.12, "grunt": 0.22, "roar": 0.40}[kind]
	f0s, f0e = {"oof": (150, 105), "grunt": (125, 80), "roar": (100, 58)}[kind]
	t = np.arange(n) / SR
	local = np.maximum(t - IMPACT_S - 0.008, 0)
	f0 = f0e + (f0s - f0e) * np.exp(-local / (length * 0.5))
	phase = np.cumsum(f0) / SR
	glottal = 2 * (phase % 1.0) - 1  # sawtooth source
	glottal += 0.15 * rng.standard_normal(n)  # breath
	# vowel "uh/oh": two formants, falling as the mouth closes on the hit
	f1 = 700 - 250 * np.clip(local / length, 0, 1)
	voiced = np.zeros(n)
	for centre, g in ((f1, 1.0), (1150, 0.6), (2400, 0.2)):
		voiced += g * band(glottal, float(np.mean(centre)) * 0.75, float(np.mean(centre)) * 1.3)
	e = env_ad(n, 0.012, length * 0.45, IMPACT_S + 0.008)
	return voiced * e * level


def render(cue, variant):
	p, v = TIERS[cue], VARIANTS[variant]
	rng = rng_for(cue, variant)
	n = int(p["dur"] * SR)
	wb, wc, wv, ww = p["w"]
	x = (wb * v["bw"] * norm(body_layer(n, p, v, rng))
			+ wc * v["cw"] * norm(crunch_layer(n, p, v, rng))
			+ wv * v["vw"] * norm(voice_layer(n, p, v, rng))
			+ ww * v["ww"] * p["whoosh"] * norm(whoosh_layer(n, p, v, rng)))
	x = np.tanh(0.9 * x)  # glue
	fade = np.clip((n - np.arange(n)) / (0.03 * SR), 0, 1)
	x *= fade
	x = x - np.mean(x)
	peak = 10 ** (p["peak"] / 20.0)
	x = x / max(np.max(np.abs(x)), 1e-9) * peak
	return x


def norm(x):
	"""Scale a layer to unit RMS, so the weights are level ratios between layers."""
	m = np.sqrt(np.mean(x ** 2))
	return x / m if m > 0 else x


def write(path, x):
	os.makedirs(os.path.dirname(path), exist_ok=True)
	with wave.open(path, "wb") as w:
		w.setnchannels(1)
		w.setsampwidth(2)
		w.setframerate(SR)
		w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def measure(x):
	peak = 20 * np.log10(np.max(np.abs(x)))
	rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)))
	spec = np.abs(np.fft.rfft(x)) ** 2
	f = np.fft.rfftfreq(len(x), 1.0 / SR)
	centroid = float(np.sum(f * spec) / np.sum(spec))
	low = 10 * np.log10(np.sum(spec[f < 150]) / np.sum(spec))
	mid = 10 * np.log10(np.sum(spec[(f >= 150) & (f < 1500)]) / np.sum(spec))
	high = 10 * np.log10(np.sum(spec[f >= 1500]) / np.sum(spec))
	win = int(0.02 * SR)
	frames = np.sqrt(np.convolve(x ** 2, np.ones(win) / win, "same"))[::win // 2]
	above = np.where(frames > 10 ** (-24 / 20) * np.max(frames))[0]
	return dict(peak=peak, rms=rms, centroid=centroid, low=low, mid=mid, high=high,
			dur=(above[-1] + 1) * (win // 2) / SR)


def catalog_db(cue):
	"""The cue's volume_db in the shipped catalog, so tier steps are judged as heard."""
	import re
	text = open("data/audio/sfx_catalog.tres").read()
	m = re.search(r'id = &"%s"\n.*?volume_db = (-?[\d.]+)' % cue, text, re.S)
	return float(m.group(1)) if m else 0.0


def main():
	rows = []
	for cue in TIERS:
		for var in VARIANTS:
			x = render(cue, var)
			if "--candidates" in sys.argv:
				write(os.path.join(CAND, "%s_%s.wav" % (cue, var)), x)
			if var == WIRED:
				write(os.path.join(OUT, cue + ".wav"), x)
			m = measure(x)
			m["net_rms"] = m["rms"] + catalog_db(cue)
			rows.append((cue, var, m))
	order = ["tackle_light", "tackle", "big_hit", "big_hit_monster"]
	ok = True
	for var in VARIANTS:
		m = {c: next(r for r in rows if r[0] == c and r[1] == var)[2] for c in order}
		for a, b in zip(order, order[1:]):
			if not (m[b]["net_rms"] > m[a]["net_rms"] + 1.5 and m[b]["centroid"] < m[a]["centroid"]
					and m[b]["dur"] > m[a]["dur"]):
				ok = False
				print("STEP TOO SMALL (%s): %s -> %s" % (var, a, b), file=sys.stderr)
	lines = ["# Hit layers: measurements (#250)", "",
			"Measured from the generated files; nobody has listened to them yet. A tier",
			"step is only accepted when the net RMS (file plus catalog volume) rises by 1.5 dB or more, the",
			"spectral centroid falls and the tail (to -24 dB below the loudest 20 ms)", "gets longer.", "",
			"| cue | variant | peak dBFS | RMS dBFS | net RMS (with catalog dB) | <150 Hz dB | 150-1500 Hz dB | >1500 Hz dB | centroid Hz | tail s (to -24 dB) |",
			"|---|---|---|---|---|---|---|---|---|---|"]
	for cue, var, m in rows:
		lines.append("| %s | %s | %.1f | %.1f | %.1f | %.1f | %.1f | %.1f | %d | %.2f |"
				% (cue, var, m["peak"], m["rms"], m["net_rms"], m["low"], m["mid"], m["high"],
				m["centroid"], m["dur"]))
	lines += ["", "Tier steps %s." % ("all pass" if ok else "FAILED, see the generator output")]
	os.makedirs(os.path.dirname(REPORT), exist_ok=True)
	open(REPORT, "w").write("\n".join(lines) + "\n")
	print("\n".join(lines))
	return 0 if ok else 1


if __name__ == "__main__":
	sys.exit(main())
