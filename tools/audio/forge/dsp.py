"""Small DSP kit for the SFX forge (#925): load CC0 sources, shape, layer, master.

Everything is mono float64 at 44.1 kHz. Filters and dynamics come from Spotify's
pedalboard (GPL-3.0 tool, used only at build time; nothing of it ships in the game).
"""
import hashlib
import os

import numpy as np
import pedalboard as pb
import soundfile as sf
from scipy.signal import resample_poly

SR = 44100

# Where fetch_sources.py puts the pinned CC0 library (see sources.lock.json).
SOURCE_ROOT = os.environ.get(
	"SFX_SOURCES", os.path.expanduser("~/.cache/4ny-sfx-sources/free-sfx-library"))

# Every source file a build touched: path -> sha256. build.py writes it to the lock file.
USED = {}
# Source files touched since the last reset (build.py records them per cue).
TOUCHED = set()
_CACHE = {}


def load(path, trim_db=-50.0):
	"""A source file (path relative to the library root) as mono at SR, lead silence trimmed."""
	key = (path, trim_db)
	TOUCHED.add(path)
	if key in _CACHE:
		return _CACHE[key].copy()
	full = os.path.join(SOURCE_ROOT, path)
	with open(full, "rb") as f:
		USED[path] = hashlib.sha256(f.read()).hexdigest()
	x, sr = sf.read(full, always_2d=True)
	x = x.mean(axis=1).astype(np.float64)
	if sr != SR:
		g = np.gcd(SR, sr)
		x = resample_poly(x, SR // g, sr // g)
	x = x - np.mean(x[: min(len(x), 2048)]) * 0.0
	if trim_db is not None:
		thr = 10 ** (trim_db / 20) * max(np.max(np.abs(x)), 1e-9)
		idx = np.argmax(np.abs(x) > thr)
		x = x[max(idx - int(0.002 * SR), 0):]
	x = x / max(np.max(np.abs(x)), 1e-9)
	_CACHE[key] = x
	return x.copy()


def secs(n):
	return np.zeros(int(round(n * SR)))


def pitch(x, semitones):
	"""Tape-style pitch shift (length changes with pitch, like a sampler)."""
	if abs(semitones) < 1e-3:
		return x
	ratio = 2 ** (semitones / 12.0)
	up, down = int(round(1000)), int(round(1000 * ratio))
	g = np.gcd(up, down)
	return resample_poly(x, up // g, down // g)


def _board(x, *plugins):
	y = pb.Pedalboard(list(plugins))(x.astype(np.float32)[None, :], SR)
	return y[0].astype(np.float64)


def hp(x, hz, order=2):
	for _ in range(order):
		x = _board(x, pb.HighpassFilter(cutoff_frequency_hz=hz))
	return x


def lp(x, hz, order=2):
	for _ in range(order):
		x = _board(x, pb.LowpassFilter(cutoff_frequency_hz=hz))
	return x


def bp(x, lo, hi, order=2):
	return lp(hp(x, lo, order), hi, order)


def peq(x, hz, gain_db, q=1.0):
	return _board(x, pb.PeakFilter(cutoff_frequency_hz=hz, gain_db=gain_db, q=q))


def low_shelf(x, hz, gain_db):
	return _board(x, pb.LowShelfFilter(cutoff_frequency_hz=hz, gain_db=gain_db))


def high_shelf(x, hz, gain_db):
	return _board(x, pb.HighShelfFilter(cutoff_frequency_hz=hz, gain_db=gain_db))


def comp(x, threshold_db=-18.0, ratio=4.0, attack_ms=4.0, release_ms=80.0):
	return _board(x, pb.Compressor(threshold_db=threshold_db, ratio=ratio,
			attack_ms=attack_ms, release_ms=release_ms))


def drive(x, amount_db=6.0, mix=1.0):
	"""Soft-clip saturation (tanh) with level matched back, blended with the dry sound."""
	g = 10 ** (amount_db / 20)
	pk = max(np.max(np.abs(x)), 1e-9)
	y = np.tanh(x / pk * g) / np.tanh(g) * pk
	return x * (1 - mix) + y * mix


def gain(x, db):
	return x * 10 ** (db / 20)


def norm(x, peak_db=0.0):
	return x / max(np.max(np.abs(x)), 1e-9) * 10 ** (peak_db / 20)


def fade(x, fade_in=0.0, fade_out=0.0):
	x = x.copy()
	ni, no = int(fade_in * SR), int(fade_out * SR)
	if ni > 1:
		x[:ni] *= np.linspace(0, 1, ni) ** 2
	if no > 1:
		x[-no:] *= np.linspace(1, 0, no) ** 2
	return x


def cut(x, length, fade_out=0.03):
	"""Keep the first `length` seconds and fade the end."""
	x = x[: int(length * SR)]
	return fade(x, 0.0, min(fade_out, len(x) / SR * 0.5))


def decay(x, hold, tau):
	"""Hold for `hold` s, then an exponential decay with time constant `tau` (tames long tails)."""
	t = np.arange(len(x)) / SR
	e = np.where(t < hold, 1.0, np.exp(-(t - hold) / tau))
	return x * e


def mix(*layers):
	"""Sum layers given as (signal, offset_seconds, gain_db)."""
	n = max(int(round(off * SR)) + len(sig) for sig, off, _ in layers)
	out = np.zeros(n)
	for sig, off, g in layers:
		i = int(round(off * SR))
		# Every layer gets a short fade at its end so a source cut never clicks.
		sig = fade(sig, 0.0, min(0.012, len(sig) / SR * 0.3))
		out[i: i + len(sig)] += sig * 10 ** (g / 20)
	return out


def limit(x, threshold_db=-6.0, release_ms=60.0):
	"""Brick-wall limiter: makes a layered hit dense and loud for its peak."""
	pk = max(np.max(np.abs(x)), 1e-9)
	y = _board(x / pk, pb.Limiter(threshold_db=threshold_db, release_ms=release_ms))
	return y * pk


def tail_trim(x, floor_db=-60.0, fade_out=0.02):
	"""Drop the silent tail below floor_db (relative to peak) and fade the end."""
	pk = max(np.max(np.abs(x)), 1e-9)
	above = np.nonzero(np.abs(x) > pk * 10 ** (floor_db / 20))[0]
	end = above[-1] + int(0.01 * SR) if len(above) else len(x)
	return fade(x[:end], 0.0, fade_out)


def master(x, peak_db, max_len=None, floor_db=-55.0):
	"""DC cut, tail trim, length cap, peak normalise. Starts at contact (no lead-in)."""
	x = hp(x, 22.0, order=1)
	x = tail_trim(x, floor_db)
	if max_len is not None and len(x) > max_len * SR:
		x = cut(x, max_len, 0.04)
	x = fade(x, 0.0008, 0.0)
	return norm(x, peak_db)


# --- Synth layers (original work) ---

def rng(seed):
	return np.random.default_rng(seed)


def sine_drop(f0, f1, dur, tau_pitch, tau_amp, attack=0.002):
	"""A sine whose pitch falls from f0 to f1: the body of a boom or a kick."""
	t = np.arange(int(dur * SR)) / SR
	f = f1 + (f0 - f1) * np.exp(-t / tau_pitch)
	ph = 2 * np.pi * np.cumsum(f) / SR
	env = np.exp(-t / tau_amp) * np.clip(t / attack, 0, 1)
	return np.sin(ph) * env


def noise(dur, r):
	return r.standard_normal(int(dur * SR))


def burst(dur, lo, hi, tau, r, attack=0.001):
	t = np.arange(int(dur * SR)) / SR
	env = np.exp(-t / tau) * np.clip(t / attack, 0, 1)
	return bp(noise(dur, r), lo, hi) * env


def rattle(dur, density, lo, hi, tau, r):
	"""Many tiny random clicks (chain-link, loose gear): noisy, no clear pitch."""
	n = int(dur * SR)
	t = np.arange(n) / SR
	clicks = np.zeros(n)
	count = int(density * dur)
	pos = r.integers(0, n, count)
	amp = r.uniform(0.2, 1.0, count) * np.exp(-pos / SR / tau)
	clicks[pos] = amp * r.choice([-1, 1], count)
	clicks = np.convolve(clicks, np.exp(-np.arange(int(0.0015 * SR)) / (0.0004 * SR)), "same")
	return bp(clicks, lo, hi) * np.clip(t / 0.003, 0, 1)


def squeak(f0, f1, dur, r, vibrato=40.0):
	"""A rubber sole squeak: a fast, bright chirp with a gritty buzz."""
	t = np.arange(int(dur * SR)) / SR
	f = f0 + (f1 - f0) * (t / dur) + 30 * np.sin(2 * np.pi * vibrato * t)
	ph = 2 * np.pi * np.cumsum(f) / SR
	tone = np.sign(np.sin(ph)) * 0.35 + np.sin(ph) + 0.5 * np.sin(2 * ph)
	env = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 0.6
	return bp(tone * env + 0.15 * noise(dur, r) * env, 900, 6000)


def airhorn(freqs, dur, r):
	"""A street air horn: detuned saw chord through a horn-like band and hard drive."""
	t = np.arange(int(dur * SR)) / SR
	out = np.zeros_like(t)
	for f in freqs:
		for d in (-0.6, 0.0, 0.7):
			ph = (f + d) * t + r.uniform()
			out += 2 * (ph - np.floor(ph + 0.5))
	env = np.clip(t / 0.02, 0, 1) * np.clip((dur - t) / 0.08, 0, 1)
	out = bp(out * env, 250, 3800)
	out = peq(out, 1200, 6, 0.8)
	return drive(out, 14)
